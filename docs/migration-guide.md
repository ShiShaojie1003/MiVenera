# 迁移指南：从原版 Venera / 旧 Material 外观到 VeneraMi

> 适用对象：已在使用原版 Venera / VeneraX，或使用本仓库早期默认 Material 外观的用户。
> 本文只描述当前仓库已有能力；尚未提供的迁移工具会明确标注为「未实现」。
> 依据：`pubspec.yaml`、`android/app/build.gradle`、`android/app/src/main/AndroidManifest.xml`、`lib/foundation/app.dart`、`lib/foundation/appdata.dart`、`lib/utils/data.dart`、`lib/utils/sync_skip.dart`、`lib/pages/settings/data_sync.dart`、`lib/pages/settings/app.dart`、`lib/pages/settings/reader.dart`、`lib/components/miuix_gradient_bar.dart`、`lib/pages/reader/reader_glass.dart`、`lib/theme/miuix/miuix_theme.dart`。

## 1. 安装与兼容性

| 项目 | 当前值 |
| --- | --- |
| 应用名 | `VeneraMi`（`AndroidManifest.xml` 的 `android:label`） |
| Dart 包名 | `venera`（`pubspec.yaml`） |
| 版本 | 以 `pubspec.yaml` 的 `version` 为准（写作时为 `3.1.3+277`，`versionCode` 由 Flutter 构建传入） |
| applicationId | `io.github.shishaojie.venerami` |
| Android namespace | `io.github.kyosee.venera`（仅代码/R 包名，不影响安装隔离） |
| 最低/目标 SDK | Flutter 默认 `flutter.minSdkVersion` / `flutter.targetSdkVersion`（`build.gradle` 未硬编码） |
| 发布签名 | `android/app/build.gradle` 强制要求 `android/key.properties`，且必须含非空 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`；缺失会直接抛 `GradleException`，不会静默用 debug 签名 |

- **可与原版 VeneraX 并行安装**：applicationId 与原版不同（`build.gradle` 注释明确说明）。代价是两者是不同应用，系统不会把原版的数据自动交给 VeneraMi。
- **不能覆盖安装原版**：如果直接安装，会作为第二个应用出现，数据相互独立。
- **Material 回退在应用内**：不需要安装旧版本，切换 `systemStyle` 即可回到旧默认外观（见第 5 节）。

## 2. 数据在哪里

数据路径由 `App.init()`（`lib/foundation/app.dart:120-145`）解析：

- 普通安装（Android）：`getApplicationSupportDirectory()` 作为 `dataPath`（应用私有支持目录），`getApplicationCacheDirectory()` 作为 `cachePath`；另通过 `getExternalStorageDirectory()` 设置 `externalStoragePath`。
- 便携模式：若 `App.portableStorage` 已设置（`lib/pages/portable_startup.dart` 与 `settings/data_sync.dart` 的 `PortableModeSetting`），`portable_storage.dart` 覆盖路径，数据放在便携存储目录；只有 `App.isWindows && App.portableStorage != null` 时设置页显示便携模式项。
- 缓存数据库默认 `${dataPath}/cache.db`，图片/网络缓存默认 `${cachePath}/cache`；若配置了自定义缓存目录则用 `<custom>/venera-cache/cache` 与 `cache.db`（`lib/foundation/cache_manager.dart:177-198`）。
- 业务数据（收藏、历史、稍后读、本地漫画、来源、域名、翻译结果、设置/隐式数据等）由 `App.initComponents()` 初始化：`data.init()`、`history.init()`、`readLater.init()`、`favorites.init()`、`domain.init(dataPath)`、`local.init()`、`TranslationStore().init()`（`lib/foundation/app.dart:147-172`）。这些数据库和文件都位于 `dataPath` 下，而非某个单独的「原版数据目录」。

> 结论：两个不同 applicationId 的应用各自拥有独立的私有目录，**不能仅靠切换应用内样式把原版数据"带过来"**；需要走第 3 节的导出/导入或 WebDAV。

## 3. 迁移方式一：本地备份导出 / 导入（已实现）

入口：设置 → Data →「Data import & export」（`lib/pages/settings/data_sync.dart:398` 起）。

1. **在原版/旧设备导出**：点「Export App Data」→ 调用 `exportAppData(sync: false)`（`lib/utils/data.dart:333`）。生成的临时归档后缀为 `.venera`（`$time.venera`）再由界面提供保存/分享；随后通过系统文件选择器保存到可传输的位置。
2. **在新设备/新应用导入**：点「Import App Data」→ `ImportTaskManager.instance.startImport(...)` 在后台解压应用，界面用进度对话框显示「Importing backup」并提示导入期间可继续使用（`data_sync.dart:22-80, 460-490`）。导入是带阶段（解压 → 应用）的异步任务；失败或完成会弹出结果，并且如果检测到已有导入任务会提示「An import task is already running」。
3. **只迁移翻译结果**：还有「Export Translation Results」/「Export App Data」旁的独立入口（`exportTranslations()`，`lib/utils/data.dart:585`，产物 `translations_$stamp.venera`）。说明文案明确：只保存已翻译页面，用「Import App Data」在另一设备导入时会**合并**已有翻译，不改动该设备其它数据。
4. **导入行为**：
   - 导入前对现有数据的数据库做快照（`lib/utils/data.dart:85` 的 `writeDatabaseSnapshot`）。
   - 备份导入受 `dataVersion` 保护：`appdata.dart` 注释说明导入/较旧备份不会把本地版本回退（导入前会比较版本）。
   - 若备份携带 `implicitData`，其中声明的键会被采纳（`appdata.dart:110` 附近）；部分设备本地键通过 `_disableSync`/`sync_skip.dart` 跳过，不随备份覆盖对端（含 `cacheSize`、`limitImageWidth`、图片翻译档位等设备调优）。
5. **原生翻译缓存/词典等重数据**不会因为只导入设置而神奇出现；如果备份中包含翻译结果（见导出说明），会按导入逻辑合并。

> 未在代码中发现的「一键从原版 Venera 私有目录直接读取」功能：不存在。跨 applicationId 迁移必须走导出/导入（或 WebDAV）。

## 4. 迁移方式二：WebDAV 同步（已实现）

入口：设置 → Data →「WebDAV Sync」（`data_sync.dart:355`，显示 "Set" 或已配置状态），以及「WebDAV Comic Library」（`:382`）用于漫画库/封面等远端内容。

- **配置**：`appdata.settings['webdav']` 默认 `[]`（未配置），配置后为三项字符串（URL/账号/密码形式，具体表单字段见 `lib/pages/settings/webdav.dart`）。`implicitData['webdavAutoSync']` 在首次升级时根据是否已配置推导；`implicitData['webdavSyncMode']` 同理（`lib/init.dart:138-165`）。
- **自动同步**：如开启，启动阶段会尝试同步；`lib/utils/data_sync.dart` 处理下载远端备份并应用，导入期间有 `isApplyingBackup` 等状态位防止并发写。
- **行为细节**：
  - 默认 `webdavUseProxy=true`：WebDAV 请求是否走应用代理。
  - `webdavBackupRetention` 默认 `10`（按平台保留的服务器端备份数量，#114）。
  - 远端备份命名与校验规则见 `lib/utils/webdav_covers.dart`：`.venera` 归档，名称 token 形如 `c0/c1`、`c<32 hex>`、`b<...>`；旧式 `数字-数字.venera` 兼容逻辑存在。
  - 与本地备份同样受 `dataVersion` 和 `sync_skip.dart` 的设备本地键保护；设置页有同步偏好「Sync preferences：Local comics, image packs, skipped items and proxy」。
- **跨应用迁移**：WebDAV 是「同一份远端备份被两端分别导入/同步」的方案，不要求两端 applicationId 相同。新应用配置同一 WebDAV 后同步即可拉取远端备份；若原版写出的备份格式与本仓库版本兼容（同为 Venera 系列 `.venera` 归档与 `dataVersion` 机制），可直接复用。**若原版版本更旧、备份 `dataVersion` 低于本仓库，迁移逻辑会执行升级/采纳，而不是逐字段原样覆盖**（见 `appdata.dart` 的 `dataVersion`、`implicitData` 处理）。
- 注意：WebDAV 密码属于敏感配置，会随同步数据/备份保存（`appdata.dart:38` 注释提到 WebDAV 凭证、dataVersion 在下次启动同步）；请勿把含凭证的备份文件公开分享。

## 5. 迁移方式三：只切换外观（应用内样式）

入口：设置 → Appearance（`lib/pages/settings/app.dart`）。

- 默认样式由 `appdata.settings[AppSystemStyle.key]` 决定，默认 `'default'`（旧 Material），可选 `'miuix'`。设置项即 `kSystemStyleKey = 'systemStyle'`（`lib/theme/miuix/miuix_theme.dart` 顶部常量区）。
- **切到 Miuix/HyperOS**：选中「Miuix」；选择会保存并触发界面重建。此时：
  - `MiuixTheme.apply` 生成 `ThemeData`（浅色画布 `#F2F2F7`、白卡片；深色 `#000` 画布、`#1C1C1E` 分组卡片），并把 `pageTransitionsTheme` 全部平台设为 `MiuixPageTransitionsBuilder`。
  - `main.dart` 在 `isMiuixStyle` 时用 `MiuixTheme(colors: hyperOsMiuixColors(...))` 包裹应用；主界面底部变为玻璃胶囊（高 64、左右/底部边距 14/12、最大宽 440），顶部变为渐变模糊顶栏（前景行高 56，页面滚动内容从背景带下方穿过）；阅读器在 Miuix 下使用玻璃顶/底栏与玻璃按钮，阅读设置使用玻璃面板（细节见 `docs/design-system.md`）。
- **回退 Material（默认样式）**：在 Appearance 里改回「Default」。立即生效：
  - 不再套 `MiuixTheme`，使用 `getTheme(...)`（`lib/main.dart:330-341`）。getTheme 的 `pageTransitionsTheme` 仅在 `App.isAndroid && !appdata.settings['enablePredictiveBack']` 时设置 `FadeForwardsPageTransitionsBuilder`，否则保持各平台默认；Miuix 路由文件只在 `isMiuixStyle` 时被选中。
  - 导航回到旧版顶栏/底栏（`navigation_bar.dart` 的 `buildTop`/`buildBottom` 旧路径：顶栏高 48、纯色 Material 背景、18sp 粗体标题；底栏高 64 并带顶部 1px 边框，选中项为圆角 12 的指示块；页面与顶/底栏在 `Column` 中排布，顶栏外加 `padding.top`、底栏外加 `padding.bottom`），不再有 Miuix 渐变模糊顶栏与玻璃底栏。
  - 设置页使用旧卡片（圆角 12）、`ListTile`、原生 `Switch`/`Slider`（这些控件在 Miuix 下其实也仍是 Material 控件，见 `docs/design-system.md`）。
  - 阅读器回到旧 Material 顶/底栏（`BlurEffect` + 半透明 surface，保留原有路径），阅读设置回到旧 Material 设置树；不再出现 Miuix 阅读器玻璃按钮与阅读设置玻璃面板。
- **旧 Material 外观下数据完全不变**：样式只影响渲染与导航/路由，不影响设置键语义、数据库与备份内容；来回切换不会丢数据。系统栏样式在 Miuix 下改为透明/无分隔线（`systemOverlayStyle`），回退后恢复旧样式。

## 6. 兼容性说明

| 维度 | 现状 |
| --- | --- |
| 与原版 VeneraX 共存 | 支持，applicationId 不同；两者数据目录独立，不会互相读写 |
| 从原版迁移数据 | 通过 `.venera` 备份导入或 WebDAV；无自动直读迁移 |
| 备份版本兼容 | 备份内含 `dataVersion`；导入/下载时做版本判断，旧备份不会回退本地版本；`implicitData` 管理的键按规则采纳；`sync_skip.dart` 列出设备本地键不同步 |
| 图片翻译数据 | 导出翻译结果（`exportTranslations`）单独可用，导入是合并而非覆盖 |
| 设置键兼容 | 本次 Miuix 只新增 `systemStyle` 等设置键，旧键与默认值保持（`appdata.dart:403-655`）；未发现删除旧设置键的重命名迁移 |
| Material 回退完整性 | 保留旧主题 `getTheme`、旧导航 `buildTop/buildBottom` 与旧设置页布局；但购物/阅读器等内部使用的新增功能（如翻译性能档位）无论样式如何都存在，不随回退消失 |
| 系统要求 | 以 Flutter 默认 minSdk 为准；未在本文档中实测最低 Android 版本，发布前需按 `docs/release-checklist.md` 在低版本 Android 回归 |

## 7. 已知缺口 / 未实现

1. **没有从原版 Venera 应用私有目录自动发现并直读迁移**的功能；跨应用必须导出/导入或 WebDAV。
2. **没有导入前逐项字段差异预览**（界面只给阶段进度与最终结果）；需要保留旧设备数据直到新设备确认成功。
3. **没有迁移失败的自动回滚 UI 说明**；代码在导入前做数据库快照（`writeDatabaseSnapshot`），但回滚入口/恢复流程未在设置页发现，需手工恢复或依赖导入前导出。
4. **WebDAV 端到端迁移未在本仓库自动化测试**（`test/` 中未发现 WebDAV 同步集成测试），兼容性结论来自源码与 `dataVersion` 机制，需要真机实测。
5. **旧 Material 外观下不享受 Miuix 页面转场、渐变顶栏、玻璃底栏、阅读器玻璃层与阅读设置玻璃面板**，这是预期行为；如果用户期望保留 Material 配色但使用新转场，当前没有这种混合选项。
