# 测试指南

> 本文记录本仓库当前可用的 Flutter 测试命令、隔离环境、已有测试文件与截图预览产物。
> 编写本文档时**没有重新运行** `flutter test` / `flutter build`（按要求只读检查）；文中引用的「通过」来自 `.toolchain/` 下已有的运行日志，属于历史快照，不代表当前工作树的必然结果，复跑请以实际输出为准。
> **最终复跑补充（2026-12-27 23:27）**：Miuix/HyperOS 改造完成后已重跑四个重点测试文件，结果 `+85: All tests passed!`，日志见 `.toolchain/final-tests.log`；随后对测试文件做了格式化并重跑通过。全量 293 个测试文件未执行。另见第 7 节末尾。

## 1. 工具链与目录

- Flutter SDK 位于仓库内 `.toolchain/flutter/`，入口 `.toolchain/flutter/bin/flutter.bat`；不要把 `flutter` 解析到系统全局安装。
- 相关目录（均已存在于 `.toolchain/`）：`flutter`、`pub-cache`、`appdata`、`localappdata`、`home`、`tmp`、`gradle-home`、`android-user`、`android-ndk`、`ui-preview`、`dist-3.0.6-backup`、`ref-hy`、`ref-venera-miuix`、`pkg-miuix` 等。
- 历史日志（仅供参考）：`analyze*.log`、`test*.log`、`tests-verify*.log`、`build-release*.log`、`visual-audit-run.log`、`layout-audit-report.md`、`ref-ui-report.md`、`miuix-api-report.md`。

## 2. PowerShell 隔离环境（运行测试前设置）

Windows 上 Flutter/Dart/pub/Gradle 会在 `%APPDATA%`、`%LOCALAPPDATA%`、`%USERPROFILE%`、`%TMP%` 等位置读写配置与缓存。为避免污染真实用户目录，也为了在受限环境可写，统一指向仓库内 `.toolchain` 子目录：

```powershell
Set-Location 'D:\Document\GitHub\MIvenera'
$tool = Join-Path (Get-Location) '.toolchain'
$dirs = @('appdata','localappdata','home','tmp')
foreach ($d in $dirs) { New-Item -ItemType Directory -Force -Path (Join-Path $tool $d) | Out-Null }

$env:APPDATA      = Join-Path $tool 'appdata'
$env:LOCALAPPDATA = Join-Path $tool 'localappdata'
$env:USERPROFILE  = Join-Path $tool 'home'
$env:HOME         = Join-Path $tool 'home'
$env:TMP          = Join-Path $tool 'tmp'
$env:TEMP         = Join-Path $tool 'tmp'
# 可选：复用仓库内缓存，避免访问真实 pub/gradle 缓存
$env:PUB_CACHE        = Join-Path $tool 'pub-cache'
$env:GRADLE_USER_HOME = Join-Path $tool 'gradle-home'

$flutter = Join-Path $tool 'flutter\bin\flutter.bat'
& $flutter --version
```

说明：

- `APPDATA` / `LOCALAPPDATA` / `USERPROFILE` / `HOME` / `TMP` / `TEMP` 必须同时设置；只设置其中一部分时，Flutter 仍可能在其他位置落文件。
- 上述环境变量只对当前 PowerShell 进程及其子进程生效；新开窗口需重新执行。
- 若执行 Android 构建/测试，还需要可用的 JDK 与 Android SDK，并按本机 SDK 位置设置 `ANDROID_HOME`（仓库 `.toolchain/android-ndk` 存在，但本文档未核实完整 SDK 路径与 JDK 版本；不要照抄不存在的路径）。
- `flutter.bat` 首次运行可能向 `PUB_CACHE` 拉取或还原依赖；依赖快照已在 `.toolchain/pub-cache`，离线环境可加 `--offline` 参数尝试（是否完全离线可跑未在本文档验证）。

## 3. 常用命令

```powershell
# 静态分析（发布前必跑）
& $flutter analyze

# 全量测试（耗时较长，293 个 *_test.dart，建议异步执行并保留日志）
& $flutter test

# 只跑本轮 Miuix / OpenCode Go 相关测试（较快）
& $flutter test test/miuix_theme_test.dart test/miuix_hyperos_layout_test.dart test/settings_redesign_layout_test.dart test/opencode_go_test.dart

# 单个文件
& $flutter test test/opencode_go_test.dart

# 保留日志
& $flutter test *> .toolchain/test-run.log
```

- 测试为 Flutter widget/unit test（`flutter test`，默认在宿主 VM 上跑），不需要 Android 设备/模拟器。
- `dart analyze` 与 `flutter analyze` 均可做静态分析；发布前建议用工具链内的 flutter 执行 `flutter analyze`，确保与 SDK/分析器版本一致。

## 4. 本轮重点测试文件与覆盖点

测试总数以 `test/` 下实际 `*_test.dart` 为准：编写本文档时共 **293 个测试文件**（当前工作树正在演进，数量可能增加）。本轮新增/重点的四个文件：

### 4.1 `test/miuix_theme_test.dart`（6 个测试）

覆盖：Miuix 主题安装与转场注册、HyperOS 配色 token、外观设置保存、玻璃底栏胶囊外观、胶囊居中且最大宽 440px、页面转场滑入动画。

- `Miuix theme installs tokens and the Miuix page transition`
- `HyperOS Miuix colors keep the neutral canvas and grouped surfaces`
- `Appearance shows a style selector and saves the Miuix choice`
- `Miuix navigation floats a glass capsule with a selected label`
- `Miuix floating capsule is centered and capped at 440px`
- `Miuix page transition slides the incoming page in`

### 4.2 `test/miuix_hyperos_layout_test.dart`（3 个测试声明）

覆盖：HyperOS 设置页分类聚合为一张连续圆角卡片（浅色画布/白卡片断言、居中标题）、深色画布与分组卡片、Miuix 分类行滚动/进入详情/返回。

- `HyperOS settings groups every category into one continuous rounded card`
- `HyperOS settings keeps the black canvas and dark grouped cards`
- `Miuix category rows scroll, open their detail page and return back`

该文件通过 `_pumpMiuixSettings` 以 `Size(390, 1400)` 等高视口渲染，断言 `theme.colorScheme.surface == 0xFFF2F2F7`、`surfaceContainerLow == 0xFFFFFFFF` 等实际 token。

### 4.3 `test/settings_redesign_layout_test.dart`（7 个 `testWidgets` 声明，多平台/多尺寸循环生成大量用例）

覆盖设置重设计的布局回归与截图生成（`test/flutter_test_config.dart` 会把截图写到 `.toolchain/ui-preview`）：

- 多个平台/宽度 × 各设置分类 × 文本缩放的渲染矩阵：`$label ${size.width} ${category} renders at $textScale text scale`（含 320 宽 × 1.3 文本缩放的可访问性大字体场景）
- `android 320 opens $section with enlarged text`：320 宽 + 1.3 倍字体下逐个打开子页再返回，断言无异常
- `windows dark reading settings renders with enlarged text`：Windows 1100×900 深色阅读设置 + 1.3 字体
- `windows 2560 ${category} uses the full settings pane`：超宽窗口 2560×1400 的设置页
- `wide E-ink screen entry fills its entire final row`：宽屏条目占满整行
- `400px reader sidebar stays compact inside a 2560px window`：阅读设置侧栏固定 400px
- `image pack sync stays disabled until local comic sync is on`：本地漫画同步关闭时图片包同步禁用

注意：该文件的用例名称含运行时插值（尺寸、分类、区块名），且通过 `TargetPlatformVariant` 指定平台；实际执行数远大于源码声明的 7 处。文本均走 `tl` 本地化，测试里把语言设为 `en-US`。

### 4.4 `test/opencode_go_test.dart`（35 个测试）

覆盖：OpenCode Go 服务商端点规范化与脱敏、请求头合并、模型列表解析（OpenAI/旧式/裸数组、URL 推导、错误映射、鉴权失败、空模型、无效 JSON）、session ID 稳定/作用域隔离/重置、流式 SSE 与 JSON 回退、空回复/错误格式分类、敏感信息脱敏、并发信号量、AIMD 退避等。完整 35 个用例名见 `docs/opencode-go.md` 第 9 节。

## 5. 其它与本轮需求相关的已有测试（节选，按主题）

| 主题 | 测试文件示例 |
| --- | --- |
| 主题/导航/设置 | `app_slider_theme_test.dart`、`navigation_bar_labels_test.dart`、`main_navigation_back_test.dart`、`settings_navigation_test.dart`、`settings_menu_order_test.dart`、`settings_slider_save_test.dart`、`customization_settings_test.dart`、`settings_scope_test.dart`、`reader_settings_search_test.dart` |
| 数据同步/备份 | `data_sync_version_test.dart`、`data_sync_cadence_test.dart`、`backup_export_dialog_test.dart`、`backup_source_types_test.dart`、`webdav_backup_settings_test.dart` |
| 图片翻译 | `translation_performance_config_test.dart`、`translation_worker_policy_test.dart`、`translation_acceleration_test.dart`、`translation_acceleration_settings_test.dart`、`translation_config_per_comic_test.dart`、`translation_layout_matrix_test.dart`、`translation_line_layout_test.dart`、`translation_page_counts_test.dart`、`translation_prefs_import_test.dart`、`translation_sources_test.dart`、`translation_store_schema_test.dart`、`translation_targets_test.dart`、`translation_dialogue_detection_test.dart`、`translation_vertical_detection_test.dart`、`translation_enhancement_models_test.dart`、`translation_group_pause_test.dart`、`translation_task_card_test.dart`、`translation_workspace_history_test.dart`、`image_translation_rate_limiter_test.dart`、`pre_translation_*_test.dart`、`llm_prompt_store_test.dart`、`public_translator_test.dart`、`script_translator_test.dart` |
| 阅读器 | `gallery_reader_loading_test.dart`、`continuous_reader_*_test.dart`、`avif_reader_test.dart`、`retranslate_page_test.dart`、`reader_translation_shortcut_test.dart` |
| 更新 | `app_update_changelog_test.dart`、`app_update_dialog_test.dart`、`app_update_download_test.dart` |

> 完整清单请用 `Get-ChildItem test -Filter *_test.dart -Recurse` 获取；上表只列出与发布/迁移/性能文档相关的代表性文件，不声称穷尽。`test/fixtures/` 与 `test/ohos/` 为辅助目录。

## 6. 截图预览目录 `.toolchain/ui-preview`

由 widget 测试渲染并落盘的静态 PNG（不是真机截图）。编写本文档时现有产物：

| 文件 | 对应场景 |
| --- | --- |
| `settings_light_390.png` | 设置页，浅色，390 宽 |
| `settings_dark_390.png` | 设置页，深色，390 宽 |
| `settings_dark_390_insets.png` | 设置页深色 + 系统安全区（insets） |
| `nav_light_390.png` | 玻璃底栏首页，浅色 390 |
| `nav_dark_390.png` | 玻璃底栏首页，深色 390 |
| `nav_dark_390_explore.png` | 玻璃底栏「发现/Explore」页深色 390 |
| `nav_dark_390_scrolled.png` | 首页滚动后，深色 390（验证玻璃层内容滚动透过/裁剪） |
| `nav_dark_390_insets.png` | 首页深色 390 + 安全区 insets |
| `nav_dark_900.png` | 900px 宽屏（侧栏/居中布局）深色 |
| `_audit_crop_*.png` | 审计用局部裁切：`_audit_crop_900_top.png`、`_audit_crop_capsule_dark.png`、`_audit_crop_capsule_explore.png`、`_audit_crop_capsule_light.png`、`_audit_crop_explore_selected_4x.png`、`_audit_crop_home_selected_4x.png`、`_audit_crop_scrolled_capsule_2x.png` |

生成源码：`test/miuix_theme_test.dart`、`test/miuix_hyperos_layout_test.dart`、`test/settings_redesign_layout_test.dart` 及其辅助配置（`test/flutter_test_config.dart`，负责把 golden 截图输出到 `.toolchain/ui-preview`）。测试用 `TargetPlatformVariant` 指定平台，并对捕获的 widget 做 `RepaintBoundary.toImage` 落盘。

缺失/说明：目录中当前**没有**单独的「发现页浅色」或「横屏」截图文件；横屏/平板/小屏更大字体由 `settings_redesign_layout_test.dart` 的矩阵在测试运行时覆盖并生成 `windows-*` 等命名截图（本轮快照里未见这些额外产物，若需请复跑该测试）。`layout-audit-report.md` 与 `ref-ui-report.md` 为对应的文字审计记录。

## 7. 历史运行结果快照（非本轮重跑）

- `.toolchain/tests-verify-final.log` 末尾：`00:21 +85: All tests passed!`（85 个用例，含 Miuix 主题/布局、设置重设计与 OpenCode Go 测试）。
- `.toolchain/tests-verify-miuix.log`：`+8: All tests passed!`（主题/布局相关运行）。
- `.toolchain/tests-verify-targeted.log`：`+84: All tests passed!`。
- `.toolchain/visual-audit-run.log`：`+6: All tests passed!`（截图审计运行）。
- `.toolchain/tests-verify-miuix_theme.log` 曾记录一次失败：`Miuix navigation floats a glass capsule with a selected label`（较早日志，后续 `tests-verify-miuix.log` 已全绿；若复跑失败先看该用例）。
- 这些日志时间早于/接近当前工作树（写作时 `pubspec.yaml` 版本为 `3.1.2+276`，测试文件数在增长），**发布前必须重新运行**。
- **最终复跑（当前工作树）**：2026-12-27 23:27 以隔离环境重跑 `test/miuix_theme_test.dart`、`test/miuix_hyperos_layout_test.dart`、`test/navigation_bar_labels_test.dart`、`test/settings_redesign_layout_test.dart`，结果 `+85: All tests passed!`，日志 `.toolchain/final-tests.log`；测试文件格式化后再次运行仍全部通过。此次运行前仅改动了 UI 与测试代码，未改动核心数据/翻译逻辑。全量 293 个测试文件仍未执行。Release 构建已于 2026-12-28 00:10 成功产出新 APK（见 `docs/release-checklist.md` 第 4.2 节），但未在真机/模拟器上安装运行。

## 8. 局限与注意

- `flutter test` 只验证 Dart/Widget 逻辑与离屏渲染，不能验证真实 Android 渲染管线的玻璃采样性能、TalkBack 播报、系统字体缩放的真实表现、输入法、返回手势与低版本 Android 行为。
- 截图是测试环境字体（Ahem/默认字体）渲染，不代表设备上的字形与中文字体回退。
- `.toolchain/ui-preview` 中缺失的截图（如横屏、平板、深色发现页等）需要按第 3 节命令复跑生成，或由真机验证补充。
- 本仓库测试依赖 `.toolchain` 隔离环境；在干净机器上首次运行需确保 Flutter SDK、pub 缓存及必要的原生依赖齐全，否则会出现下载/路径类失败，不要将其误判为代码回归。
