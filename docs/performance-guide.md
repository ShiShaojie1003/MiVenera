# 性能指南（基于当前代码）

> 本文区分「当前已实现」与「后续建议」。未在代码中发现的自动降级/性能开关不会写成已完成。
> 依据：`lib/foundation/appdata.dart`、`lib/foundation/cache_manager.dart`、`lib/init.dart`、`lib/components/miuix_gradient_bar.dart`、`lib/pages/reader/*`、`lib/foundation/image_translation/translation_performance_config.dart`、`lib/foundation/image_translation/llm_translator.dart`、`lib/pages/settings/*`。

## 1. 当前可用的性能相关设置（默认值）

| 设置项（设置键） | 默认 | 位置 / 说明 |
| --- | --- | --- |
| 缓存上限 `cacheSize` | 2048 MB | 设置 → Storage → Cache；1 小时后（默认）自动清理，见 `cache_manager.dart` |
| 下载线程 `downloadThreads` | 5 | 下载设置，1–16 |
| 同时下载漫画数 `maxParallelDownloads` | 1 | 1–3；另 `downloadWifiOnly=false` 可在计量网络暂停 |
| 预加载图片数 `preloadImageCount` | 4 | 阅读设置 “Number of images preloaded”，1–16，可按漫画/设备单独设置 |
| 限制图片宽度 `limitImageWidth` | true | 阅读设置，仅连续（上到下）模式；受限宽度后 `imageWidthPercent`（视口高度百分比，40–150，默认 70，步进 5；代码 clamp 0.4–1.5）。宽度上限按视口高度比例计算，70% 及以上宽高比时不再额外限制 |
| 阅读翻页动画 `enablePageAnimation` | true | 阅读设置；关闭后页面过渡由 200ms 降至 50ms（阅读器内） |
| 阅读器图片增强 `enableReaderImageEnhance` 等 | 关闭 / 强度 0.5 | 可选 unsharp mask、清晰度、对比度、鲜艳度；开启会有渲染开销 |
| 墨水屏刷新 `einkFullRefresh` | false | 翻页后纯色刷新；`einkRefreshColor` white/black/blackThenWhite；`einkRefreshInterval` 1–10 页；`einkRefreshDuration` 50–1000ms；部分设备支持 `einkRipplePageTurn`（slower/standard/faster） |
| 假日特效 `holidayEffects` | true | 外观 → Holiday effects；可关闭 |
| 启动检查更新 `checkUpdateOnStart` | true | 可在设置中关闭以减少启动网络请求 |
| 详细网络日志 `verboseNetworkLog` | false | 默认关闭；排查时再打开（日志更多） |
| 忽略坏证书 `ignoreBadCertificate` | false | 安全相关，非性能项 |
| 图片翻译档位 `imageTranslationPerformancePreset` | balanced | 见第 4 节 |
| 图片翻译预取并发 `imageTranslationImageConcurrency` | 3（实际会按档位被写入/覆盖） | 抓取原图每源并发，clamp 1..6；遇 429/503 由 AIMD 自动降并发 |
| 图片翻译 LLM 并发 `imageTranslationLlmConcurrency` | 2 | clamp 1..4，按服务商分桶 + AIMD |
| OCR worker `imageTranslationOcrWorkers` | 0（自动） | 见第 4 节 |
| 预翻译合批页数 `imageTranslationPreBatchPages` | 1 | 后台预翻译每批合并多少页气泡；阅读器内即时翻译始终逐页 |
| 翻译嵌字 `imageTranslationInpaintMode` | smart | smart=纯 Dart 笔画估计+邻域填充；patch=纯色块盖字（保底） |

> 这些键在 `lib/foundation/appdata.dart:403-655` 有注释说明。`sync_skip.dart` 列出了不参与跨设备同步的设备本地键（含 `cacheSize`、`limitImageWidth`、`imageWidthPercent`、`preloadImageCount` 等），跨设备同步时不会覆盖对端设备调优。

## 2. 图片缓存与内存

- **磁盘缓存**：`CacheManager` 单例（`lib/foundation/cache_manager.dart`），默认目录 `${App.cachePath}/cache`，索引 `${App.dataPath}/cache.db`；如设置自定义缓存目录则改用 `<custom>/venera-cache/cache` 与 `cache.db`，自定义目录不可用时回退默认路径并记录日志。
  - 上限来自 `cacheSize`（MB），`CacheManager().setLimitSize(appdata.settings['cacheSize'])` 在 `lib/init.dart:101` 启动时调用；修改设置时立即 `setLimitSize` 并（确认对话框后）清理超出部分。
  - 启动扫描 `_scanDir` 在独立连接/isolate 中统计受管文件大小，并删除目录中数据库未登记的“孤儿”文件及对应索引，随后 `checkCache()` 清理过期/超限条目。默认写入有效期 `7 * 24 * 60 * 60 * 1000` ms。
  - `CacheManager` 内部 `_limitSize` 初始 2GB，仅作为设置读取前的兜底。
- **内存图片解码**：阅读器按模式控制预取/解码窗口：
  - `gallery_mode.dart:127-136`：下载预取窗口 `preCacheCount`，解码窗口 `decodeAhead = preCacheCount.clamp(1, 2)`，即最多提前解码 2 页，避免分辨率解码占用过多内存。
  - `continuous_mode.dart`：预取当前页之后的 `preCacheCount` 页；缓存范围 `cacheExtent = viewExtent * preCacheCount.clamp(2, 6)`；相关图片 widget 在 `comic_image.dart` 按缓存尺寸计算布局。
- **下载缓存**：`cacheSize` 只限制 `CacheManager` 管理的缓存（图片/网络缓存）；下载的漫画保存在用户本地存储路径，不计入该上限。清理缓存不会删除本地漫画。
- **缓存清理入口**：设置 → Storage → Cache（显示当前值，确认后设置并清理）；具体提示文案与按钮以 `pages/settings/data_sync.dart:330` 起为准。应用重启时会再次按上限清理。

## 3. 模糊、玻璃与低端设备

- **模糊/玻璃的实际使用范围**：Miuix 样式下以下位置会使用实时模糊（详见 `docs/design-system.md`）：
  - Miuix 主界面底部玻璃导航（`MiuixGlassNavigationBar`，`flutter_miuix` 材质）：经 `MiuixLayerBackdropCapture` 采样底栏背后的页面内容；
  - Miuix 主界面顶部渐变顶栏（`MiuixGradientTopBar`，自定义 `BackdropFilter`/`ShaderMask`）：24sigma 渐变模糊（背景带高 `状态栏 + 56 + 24`）；
  - Miuix 阅读器顶栏/底栏（阅读器 chrome 打开时）与 Auto 条：自定义 `ReaderGlassTopFade`/`ReaderGlassSurface` 的 `BackdropFilter`（顶栏 fade 与悬浮底栏/Auto 面板 sigma 24、标题胶囊 20、圆形按钮 14；底栏页码胶囊 `blur: 0` 不加模糊）；
  - Miuix 阅读设置面板：`_MiuixReaderSurface` 的 `BlurEffect(blur: 26)`；玻璃卡片 `_MiuixReaderGlassCard` 只做半透明渐变与阴影，不额外加 `BackdropFilter`。
  - Default 样式不使用上述 Miuix 渐变顶栏、玻璃底栏、阅读器玻璃层与阅读设置玻璃面板；阅读器旧 Material 顶/底栏仍沿用原有的 `BlurEffect` 路径（非 Miuix 新增）。设置页样式预览里的 `blurRadius` 只是静态预览阴影/模糊绘制，不是实时模糊层。
- **没有自动低端设备降级**：未发现根据 RAM、CPU 核心数、Android `isLowRamDevice`、省电模式、温度或帧率自动关闭玻璃/阴影/转场的代码。
- **没有高成本特效开关**：没有“关闭液态玻璃/模糊/减少特效”的设置项；`reduceMotion` 类键不存在。可间接减轻负担的只有：切回 Default style（不使用 Miuix 渐变顶栏、玻璃底栏、阅读器玻璃层与阅读设置玻璃面板）、系统“移除动画”（仅部分组件响应，页面转场不响应，见 `docs/animation-spec.md`）、关闭阅读器图片增强与假日特效。
- **已实现的显式降级路径**：阅读器图片增强默认关闭；e-ink 全刷默认关闭；`enablePageAnimation` 可关闭；翻译 OCR/LLM/图片并发有档位与硬上限；网络失败用有界重试。
- **待办/后续建议**：若真机低端机出现掉帧，可考虑（均**未实现**）：
  1. 将 `MediaQuery.disableAnimationsOf` 接入 Miuix 转场与导航 `AnimatedSwitcher`；
  2. 增加“减少动效/精简玻璃”设置，并对 `MiuixLayerBackdropCapture`、`MiuixGradientTopBar` 及阅读器/阅读设置的 `BackdropFilter` 做降级；
  3. 为低内存设备降低 `preloadImageCount` 默认值的设备画像策略；
  4. 对翻译 worker 数做内存压力感知。

## 4. 图片翻译性能（已实现）

`lib/foundation/image_translation/translation_performance_config.dart` 定义档位，选择档位会写入四个参数（`custom` 时读取用户值）：

| 档位 | batchPages（桌面/移动） | ocrWorkers（桌面/移动） | imageConcurrency（桌面/移动） | llmConcurrency（桌面/移动） |
| --- | --- | --- | --- | --- |
| saver | 1 / 1 | 1 / 1 | 1 / 1 | 1 / 1 |
| balanced（默认） | 4 / 2 | 0 / 0（0=自动） | 3 / 2 | 2 / 2 |
| fast | 8 / 4 | 3 / 2 | 6 / 3 | 4 / 3 |
| custom | 1–20 / 1–8 | 0–6 / 0–2 | 1–6 / 1–3 | 1–4 / 1–3 |

- `appdata.dart` 注释说明：OCR worker 为 0 时自动选择；移动端日文模型始终单 worker，其他移动 OCR 最多 2，桌面最多 6；预取并发遇 429/503 时由 AIMD 自动降并发。
- LLM 并发按服务商分桶限流（`_gate` + AIMD），阅读器内即时翻译与后台预翻译共享限流器；单次调用有总尝试数（6）、内容失败次数、总墙钟预算、连接/接收超时，避免单个请求长期占槽。
- 后台预翻译才可按 `imageTranslationPreBatchPages` 合批；阅读器内即时翻译逐页调用，首屏延迟更可控。
- `imageTranslationInpaintMode`：smart 为默认（纯 Dart 估计文字笔画并用邻域填充抹除原文，必要时描边/半透明底），patch 为纯色块保底；渲染缓存键包含该模式标记，切换后从已存文本重渲，不重跑 OCR/翻译。
- 可手工在翻译设置调整档位；`TranslationPerformanceConfig.apply` 会保存设置并写入对应参数。设备本地参数，不随备份同步到其他设备（预设键本身也在同步跳过列表中，见 `sync_skip.dart`）。

## 5. 大列表与渲染相关现状

- 阅读器图库模式使用分页/预取窗口（见第 2 节），连续模式使用按视口 + 预加载数计算的 `cacheExtent`，不会一次性解码整本漫画。
- 收藏/历史/发现等大列表沿用原 Venera 的列表组件实现；本轮 Miuix 改造未改写其数据层与分页策略，也未新增统一的 `ListView.builder` 惰性加载重构。仓库中未发现针对这些列表的新增强制窗口化/回收策略（如需可后续审计 `lib/pages/*` 的列表构造）。
- 设置页分类列表本身是小规模固定条目，Miuix 单栏模式用 `ListView` 直接构造全部组；不构成性能热点。
- 导航内容切换使用 140ms `AnimatedSwitcher`，仅在切页时重建一次，不常驻动画。
- 图片组件（`lib/components/image.dart`）用 200ms `AnimatedSwitcher` 做加载过渡；无额外的内存缓存策略覆盖。
- 网络层使用 `AppDio`（Dio）：`enableDnsOverrides`/`dnsOverrides` 默认关闭，`sni` 默认 true，`verboseNetworkLog` 默认 false；超时与重试主要用于 LLM 请求（见 `docs/opencode-go.md`）。

## 6. 配置建议（面向用户）

- **低端机/省电流畅优先**：保持 Default style，或至少不开启假日特效；阅读时把 `preloadImageCount` 降到 2–4；图片翻译选 `saver` 档；开启墨水屏刷新仅限 e-ink 设备。
- **大屏/桌面**：可提高 `preloadImageCount`（最多 16）与翻译 `fast` 档；缓存上限按磁盘余量调整（样例默认 2048 MB）。
- **调试**：临时打开 `verboseNetworkLog`；排查完关闭，避免日志写放大和敏感请求信息暴露面扩大。
- **内存紧张**：开启阅读器“Limit image width”（continuous 模式）并调低宽度百分比到 40–70%，最多解码窗口固定为 2 页，重启应用后 `CacheManager` 会重新扫描并按 `cacheSize` 清理。

## 7. 已验证 / 未验证事项

- 已有自动化：`test/miuix_theme_test.dart`、`test/miuix_hyperos_layout_test.dart`、`test/settings_redesign_layout_test.dart`（主题与布局）；`.toolchain/tests-verify-final.log` 记录 85 个测试通过。没有发现性能基准（benchmark）、帧耗时（frame timing）或内存占用自动化测试。
- 截图预览 `.toolchain/ui-preview` 仅验证静态布局，不代表真机帧率、玻璃采样/实时模糊开销或大列表滚动性能。
- **需真机复核**：低端 Android 上 Miuix 玻璃底栏、渐变顶栏、阅读器与阅读设置玻璃层的帧率与内存（尚未做实机基准测试），以及翻译多 worker 的内存峰值、大图缓存清理行为；在没有真实设备/模拟器系统镜像时这些均不能从现有 widget 截图得出。

## 8. 未实现 / 后续建议清单

1. 无低端设备自动降级与省电模式识别。
2. 无用户可选的 reduce motion / 关闭玻璃模糊开关（详见 `docs/animation-spec.md` 第 4.2 节）。
3. `MediaQuery.disableAnimationsOf` 未覆盖 Miuix 路由、导航切换动画与图片淡入。
4. 无内置性能剖析面板、帧率/内存指标采集、性能回归测试。
5. 无图片内存 LRU 上限的用户设置（目前仅通过预加载/解码窗口间接控制）。
6. 无网络/翻译用量的本地统计与成本提示。
