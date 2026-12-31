# MiVenera Liquid Glass 深度接入状态（v3.3.11）

## 范围与基线

- 分支：`feature/liquid-glass-widgets-deep-integration`
- 基线提交：`0cf5dfe6`（MiVenera `3.3.10+297`）
- 依赖锁定：`liquid_glass_widgets: 1.35.0`
- 上游消费者规范：[`skills/liquid-glass-widgets/SKILL.md`](https://github.com/sdegenaar/liquid_glass_widgets/blob/main/skills/liquid-glass-widgets/SKILL.md)
- 上游架构与性能：[`ARCHITECTURE.md`](https://github.com/sdegenaar/liquid_glass_widgets/blob/main/docs/ARCHITECTURE.md)、[`PERFORMANCE.md`](https://github.com/sdegenaar/liquid_glass_widgets/blob/main/docs/PERFORMANCE.md)、[`ADAPTIVE_QUALITY.md`](https://github.com/sdegenaar/liquid_glass_widgets/blob/main/docs/ADAPTIVE_QUALITY.md)

接入以 upstream 的“glass is a platter, not a wrapper”为原则：悬浮导航/控件/弹层可用玻璃，滚动内容与设置卡片保持实色；避免玻璃层里再放玻璃按钮。

## 已完成

| 功能面 | 完成情况 |
|---|---|
| 外观与依赖 | `liquid_glass_widgets` 版本固定为 `1.35.0`；独立 `Liquid Glass` 外观与 Miuix/Material 并列。Miuix 搜索表面、侧栏和二级页面转场已限制在对应旧外观/新外观路径，避免第三外观回改旧外观。 |
| 初始化与可访问性 | 只在用户选择 Liquid Glass 后启动 shader warm-up 与 package scope；Android 不强制预热且不阻塞首帧。安装 `GlassAccessibilityScope`，并尊重系统 Reduce Motion、Reduce Transparency/高对比度。 |
| 质量策略 | iOS 27 light/dark 主题；全局 `GlassAdaptiveScope` 启用，帧预算按显示刷新率调整，启用 frost step 并允许 `premium → minimal` 降级。应用自己的 quality policy 将滚动内容限制为 solid/minimal，premium 仅给具备 Impeller 的静止 chrome；高刷 Skia 不再误选 premium。上游自适应阈值仍标记为 experimental，尚未用 MiVenera 真机校准。 |
| 顶部与搜索 | 保留 Miuix rolling header/渐变顶栏与共享 Hero；Liquid 高对比度下顶栏转为不模糊的可读实体表面。搜索 solid fallback 不再叠加 `BackdropFilter`。下拉搜索最低距离提升至 **96 logical px**，小距离即使速度很快也不提交；反向上滑取消。 |
| 底部导航 | Liquid 模式采用上游 `GlassTabBar.bottom`，不再在其外层套第二个玻璃 surface；保留原页面选择、标签/图标、scroll hide/restore、位移与命中语义。Miuix 仍使用其原有导航栏。 |
| 侧栏与卡片 | Liquid 侧栏由单一 `MiuixLiquidSideRail` surface 绘制；Miuix 侧栏继续走原平面容器。Explore 空/错误/加载状态在 Liquid 模式改为 matte 实色卡片，不再用大面积模糊。 |
| 设置、弹窗和控件 | 设置开关/滑块/选择 sheet 及全局弹窗、toast、操作菜单按现有集成继续使用 package 组件。`ContentDialog` 现在为 solid card，内层按钮为 solid 控件；顶部按钮和滚动筛选 chip 不再与父玻璃 surface 重复折射。 |
| 阅读器/详情 | 保留原业务阅读器与详情页状态；reader top fade 在 Liquid/Reduce Transparency 下不再进行整屏 BackdropFilter，实体内容卡片保留。 |
| 路由 | 只在 Liquid 设置二级/三级页面选择性使用 `GlassPageTransitionClip` 装饰；动画仍由 `AppPageRoute`/Miuix builder 单一驱动，Android predictive back 与 nested navigator 的单 pop guard 保留。 |
| 性能诊断 | 新增有界 `FrameTiming` raster 样本摘要（均值、p50/p90/p95/p99/max、超预算比率）；这是 app-wide Flutter raster 观测，不声称能隔离玻璃 GPU 成本。上游 adaptive scope 负责运行时质量上限。 |

## 未完成 / 欠缺

1. **真机性能基线与对比未完成。** 当前没有连接的 Android 设备（`adb devices` 为空）；未采集冷/热启动、首次 shader、UI/Raster P95、丢帧、内存/GPU overdraw，也没有接入前后对比数字。Widget tests 运行于 Flutter test renderer，不能代替 Impeller 真机测量。
2. **跨平台构建矩阵未完成。** Android release 已通过。Windows debug 构建尝试失败于当前工程/环境：generated CMake 引用不存在的 `rhttp/windows`、`zip_flutter/windows` plugin 目录；OCR native build 还缺 `x86_64-pc-windows-msvc` Rust 标准库 target。未验证 iOS/macOS（无 Xcode）、Linux（非 Linux 主机）及 Web（项目无 `web/` 目录）。
3. **尚有 Material 风格复杂页面/弹层。** 例如若干业务专用 Dialog、阅读统计日期选择 sheet、部分设置行及 `showInputDialog` 内 Material `TextField` 尚未全部迁移到 `GlassDialog`/`GlassModalSheet`/`GlassTextField`。它们当前保留业务 UI，不阻塞主导航与常用控件的接入。
4. **PlatformView 背景适配待补。** 当前没有为 WebView 上方的 package glass surface 统一启用 `platformViewBackdrop`；需要针对登录 WebView/浮层逐页验证，不能在全部 surface 上全局打开。
5. **专用监控器是显式 opt-in。** `LiquidGlassPerformanceMonitor` 需要调用方主动 `start()`；当前线上主流程不会把它的 percentile 输出展示到 UI/文件。自动 runtime quality 由 package `GlassAdaptiveScope` 提供。

## 有冲突的上游方案与取舍

### `GlassNavigationShell` / `GlassPageRoute` / `GlassPageTransitionsBuilder` 全局接管

**冲突：** upstream `GlassPageRoute` 是 `CupertinoPageRoute`，自带 Cupertino 时长/曲线和 iOS 边缘手势，不包含 MiVenera 的 `MiuixPredictiveBackRouteMixin`、nested navigator covered-route guard、`preventRebuild` 与自定义回弹。全局套 `GlassNavigationShell` 还会与 `NaviPane` 的嵌套 Navigator、页面缓存、滚动位置与自定义 rolling header 重复管理。Android 上还会失去当前 route-owned predictive-back observer。

**解决方案：** 不以 `GlassPageRoute` 替换 `AppPageRoute`，也不把 `GlassNavigationShell`/`GlassScaffold` 包在整个应用树外层。保留原路由/导航状态机；通过同一 route `Animation<double>` 给 Liquid Glass 页面裁切与边缘光效提供进度，不添加第二个 route controller/手势识别器。当前只在设置二级/三级页面启用圆角裁切，其他页面仍需逐页评估。

### `GlassScaffold` / `GlassAppBar.pinned` 替换滚动渐变头部

**冲突：** MiVenera 顶部有共享折叠标题、渐变模糊带、筛选行和下拉跟手搜索。全换 `GlassAppBar`/`GlassScaffold` 会重复绘制顶部 chrome，破坏折叠/滚动坐标同步和搜索 Hero；Miuix 的 progressive blur 也不能无损映射为单个 pinned bar。

**解决方案：** 保留滚动头部/渐变带作为结构层；只迁移悬浮按钮、筛选控件与可安全降级的 surface。Liquid Reduce Transparency/high contrast 使用平面高可读 fallback，避免叠两条完整 blur 管线。

### 原生玻璃强度与低端性能

**冲突：** upstream iOS 27 默认让部分 navigation chrome/overlays 使用 `premium`，但它是 Impeller 多 pass；MiVenera 覆盖 Android、桌面及可能的 Skia renderer，且没有该项目的真机基线。upstream `adaptiveQuality` 的阶段阈值也仍为 experimental。

**解决方案：** 保留 standard/minimal/solid 的低成本路径，用 `GlassAdaptiveScope` 按刷新率监测/降级，quality policy 再限制内容和非 Impeller 平台；没有物理设备数据前不宣称达到 60/120 Hz 门槛。

## 自动化验证与 APK

- 相关回归合并测试：**104 项全部通过**（Liquid Glass quality/surface/route/chrome/bottom bar/dialog/content fallbacks/top-pull search + navigation scroll + predictive-back + Miuix theme）。
- `flutter analyze --no-pub lib` 及新增/修改的 Liquid Glass tests：**0 error / 0 warning**；15 条 info 为项目既有提示。
- `dart format --output=none --set-exit-if-changed`：**通过，0 个未格式化文件**。
- `flutter pub get`：成功，锁定 `liquid_glass_widgets 1.35.0`；`pubspec.lock` 未发生变更。
- Android release：`3.3.11+298`，拆分架构与 universal APK；`aapt2` versionName/versionCode 检查通过，4 个 APK 的 V2 签名与 `SHA256SUMS.txt` 校验通过。
- APK 路径：`.toolchain/release-assets/v3.3.11-build298/`。
- GitHub：本次没有提交、推送、打 tag 或上传 Release。
