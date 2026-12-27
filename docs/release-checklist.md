# 发布前检查清单

> 范围：本仓库当前 Flutter 应用（VeneraMi）。每项均对应仓库中真实存在的命令、文件或设置；未验证项如实标注。
> 写作时基线：`pubspec.yaml` version `3.1.3+277`；Android `applicationId = io.github.shishaojie.venerami`、`namespace = io.github.kyosee.venera`；发布签名配置见 `android/app/build.gradle`。版本号发布前请再次确认。

## 1. 代码与版本冻结

- [ ] 确认 `lib/`、`test/`、`android/`、`pubspec.yaml` 没有未提交的调试改动；`git status` 与 `git diff` 已审阅。
- [ ] 确认 `pubspec.yaml` 的 `version` 已按发布计划递增（当前基线 `3.1.3+277`，`versionName=3.1.3`、`versionCode=277` 由 Flutter 构建写入 `local.properties` 再传给 Gradle）。
- [ ] 确认 `android/app/src/main/AndroidManifest.xml` 的 `android:label` 为 `VeneraMi`。
- [ ] 确认 `flutter_miuix` 依赖版本与 `.toolchain/pub-cache` 中锁定版本一致（`pubspec.yaml` / `pubspec.lock`），CI 与本地使用同一 SDK。
- [ ] 文档已更新：`docs/design-system.md`、`docs/animation-spec.md`、`docs/opencode-go.md`、`docs/performance-guide.md`、`docs/migration-guide.md`、`docs/testing-guide.md`、`docs/release-checklist.md` 与当前代码一致（`docs/` 目前被 `.gitignore` 忽略，提交文档需 `git add -f docs`）。

## 2. 静态分析

- [ ] 在隔离环境（见 `docs/testing-guide.md` 第 2 节）执行：

```powershell
& $flutter analyze
```

- [ ] 结果为 `No issues found!`（至少无新增 error/warning；既有 ignore 项保持）。历史参考：`.toolchain/analyze-final.log`。若出现 error 不得发布。

## 3. 自动化测试

- [ ] 全量测试（需要较长时间，允许异步跑完）：

```powershell
& $flutter test *> .toolchain/test-release.log
```

- [ ] 本轮重点文件必须全绿：

```powershell
& $flutter test test/miuix_theme_test.dart test/miuix_hyperos_layout_test.dart test/settings_redesign_layout_test.dart test/opencode_go_test.dart
```

- [ ] 预期：`miuix_theme_test.dart` 6 个用例、`miuix_hyperos_layout_test.dart` 3 个用例、`opencode_go_test.dart` 35 个用例；`settings_redesign_layout_test.dart` 由尺寸/平台/分类循环生成大量用例。**最终复跑** `.toolchain/final-tests.log` 记录 `+85: All tests passed!`（2026-12-27 23:27，四个重点文件）；发布前仍建议全量复跑。
- [x] **2026-12-28 v3.1.3 回归**：13 个重点测试文件（含新增 `reader_miuix_chrome_test.dart`、`reader_settings_miuix_glass_test.dart`）结果 `+142: All tests passed!`；15 个变更 Dart/测试文件经 `dart analyze` 返回 `No issues found!`（日志 `.toolchain/analyze-3.1.3.log`）。全量 290+ 个测试文件未在发布前完整运行。
- [ ] 重点回归测试（与迁移/性能相关，建议一并跑）：`data_sync_version_test.dart`、`data_sync_cadence_test.dart`、`webdav_backup_settings_test.dart`、`translation_performance_config_test.dart`、`translation_worker_policy_test.dart`、`translation_acceleration_test.dart`、`gallery_reader_loading_test.dart`。
- [ ] 测试日志中无被忽略的 skip/永远不执行用例；测试数量未因改动意外减少。

## 4. Android Release 构建

### 4.1 签名前置检查

`android/app/build.gradle` 在配置阶段就强制校验，缺一不可：

- [ ] `android/key.properties` 存在（`rootProject.file("key.properties")` 相对 `android/`）。
- [ ] `storeFile`、`storePassword`、`keyAlias`、`keyPassword` 四个值均非空字符串。
- [ ] `storeFile` 指向的 keystore 文件真实存在。
- [ ] `key.properties` 与 keystore 均**未提交进版本库**、未打进发布附件；确认 `.gitignore` 已忽略（不要把密码发到群聊/Issue）。
- [ ] release 构建配置：`minifyEnabled true`、`shrinkResources true`，使用 `proguard-rules.pro`（已包含 flutter_onnxruntime 的保留规则）；注意 R8 对反射/原生库的影响。
- [ ] release `ndk.abiFilters`：`armeabi-v7a`、`arm64-v8a`、`x86_64`。

### 4.2 构建命令与产物

```powershell
& $flutter build apk --release *> .toolchain/build-release.log
```

- [x] 命令成功结束（v3.1.3 最终构建：2026-12-28 06:28，日志 `.toolchain/release-build-3.1.3-final.log`，`BUILD_EXIT=0`，Gradle 约 1445.5 秒）。**本次成功构建的复现条件**：使用 `C:\Users\shish\.rustup\toolchains\stable-x86_64-pc-windows-gnu`（`RUSTUP_TOOLCHAIN=stable-x86_64-pc-windows-gnu`，该工具链自带三个 Android target），`ANDROID_HOME/ANDROID_SDK_ROOT=C:\Android\Sdk`，`FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`（首次未用镜像时下载 Flutter engine jar 被 `Connection reset` 失败）。**注意**：构建日志中 Cargokit 仍尝试执行 `rustup toolchain install 1.95` 并因 `C:\Users\shish\.rustup\tmp` 权限报错，但 Gradle 返回 0；本次 APK 打包的 `librhttp.so` 是此前 12-26 的缓存产物（本次 UI 改动不涉及 Rust 源码）。正式发布前建议在可写 Rust 1.95 环境清理 native 缓存并重建一次。
- [x] 主产物存在：`build/app/outputs/flutter-apk/app-release.apk`（100,083,578 字节，约 95.4MB，2026-12-28 06:28）；`apksigner verify --print-certs` 通过，V2 证书 `CN=VeneraMi Local Build, OU=Local, O=VeneraMi, L=Local, ST=Local, C=CN`，SHA-256 `85dfebfcf9b33889ef987a058790ef7faa7b36e4504dc7f4832f87dda698db92`；`aapt2 dump badging` 显示 `io.github.shishaojie.venerami`、`versionCode=2770`、`versionName=3.1.3`、`minSdkVersion=24`、`targetSdkVersion=36`；通用 APK SHA-256 `E252ABE3FA8FD5538E2FCDEA0161624AF9ED39908D459197478128779C9A1956`。
- [x] 构建同时产出按 ABI 拆分的 `app-arm64-v8a-release.apk`（40,318,530 字节，versionCode 2772）、`app-armeabi-v7a-release.apk`（38,649,982 字节，versionCode 2771）、`app-x86_64-release.apk`（42,578,538 字节，versionCode 2773）；四个 APK 的 `apksigner verify` 均通过（同一 V2 证书）。发布附件使用复制后的 `MiVenera-v3.1.3-android-*.apk` 文件名与 `SHA256SUMS.txt`。
- [x] 确认 APK 使用 release 签名而非 debug：`apksigner verify --print-certs` 四个 APK 均通过，证书 SHA-256 与上一版一致。
- [ ] 在全新安装（先卸载旧版或改用不同 applicationId 的设备）上安装一次，确认覆盖升级与全新安装都正常；applicationId 与原版 VeneraX 不同，可与原版并存。
- [ ] 记录构建环境：Flutter SDK 版本、JDK、Android SDK/NDK 版本（`.toolchain/android-ndk`、`android/` 下 Gradle 配置），以便复现。
- [ ] 若需分架构/Play 包，注意 `build.gradle` 版本码规则：release 任务中 `versionCode = variant.versionCode * 10`（ABI 拆分附加 1–4 偏移），发布到应用市场前核对版本码单调递增。

## 5. 安全与隐私检查

- [ ] **API Key 不进日志**：代码层面，OpenCode Go 的错误格式化与日志已做脱敏（`OpenCodeGoUrls.redact` 去除 URL userinfo/query/fragment；`OpenCodeGoErrorFormatter.sanitize` 将已知 apiKey 替换为 `***`，并正则处理 `Bearer ***`、`sk-/ses-` 形式令牌；`LlmStreamDiagnostics` 只记非敏感计数）。发布前仍应：
  - 在测试构建上触发一次鉴权失败（错误 key）与一次正常翻译，抓取日志（应用内日志导出/`flutter logs`/`adb logcat`），全量搜索 `sk-`、`ses-`、`Bearer `、`authorization`、`apiKey`、用户密码，确认无明文。
  - 注意日志脱敏不保证覆盖所有自定义头（非 `sk-/ses-` 前缀的未知令牌若被服务端原样回显可能漏网，见 `docs/opencode-go.md` 第 11 节）；不要把自定义 `Authorization`/`x-opencode-session` 写进可分享的复现材料。
- [ ] **备份导出/导入文件包含敏感数据**：`imageTranslationProviders[].key` 以明文存储在应用数据中，并随 `.venera` 备份/WebDAV 同步/翻译结果导出。发布说明中提醒用户妥善保管备份文件，不要上传公开网盘或作为 Issue 附件。
- [ ] **WebDAV 凭证**保存在 `settings['webdav']` 并参与数据同步；不要把含凭证的 `data`/备份文件提交到仓库。
- [ ] 测试期间使用的 API key 不写入 `test/`、`.toolchain/` 或文档；发布前清理测试设备上的临时配置。
- [ ] 默认设置未开启不安全选项：`ignoreBadCertificate=false`、`verboseNetworkLog=false`、`enableDnsOverrides=false`、`socks5Proxy=false`、`openSystemProxy` 为默认值（如有改动需说明）。
- [ ] 开启 `verboseNetworkLog` 仅用于临时排查，发布版本默认关闭。
- [ ] 网络权限/明文流量配置（`AndroidManifest.xml`）未被意外放宽；无新增未审查的第三方原生库权限。

## 6. 可访问性与多形态回归（必须真机/模拟器）

以下均**不能**由现有 widget 截图完全证明，发布前逐项勾选：

- [ ] **TalkBack**：打开系统 TalkBack，依次浏览首页玻璃底栏（每个标签可读且有选中态）、发现页、设置页分类及子页开关/滑块、阅读器翻页区、弹窗按钮。关注：底栏玻璃层是否遮挡语义节点、选中标签是否重复朗读、`Semantics(label:)` 文案是否为翻译后的本地化文本（`navigation_bar_labels` 等测试仅覆盖标签逻辑，不覆盖真实 TalkBack 播报）。
- [ ] **大字体**：系统字体/显示大小调到最大（含 1.3× 及以上，测试矩阵覆盖 320 宽 + 1.3×；真机需再看 1.5×/2.0×）：设置页卡片不溢出、标题不被截断、按钮可点击；玻璃底栏选中标签不溢出胶囊。
- [ ] **横屏**：手机横屏下首页/发现/设置/阅读器（特别是玻璃底栏缩高、安全区左右 inset、侧栏阈值 600/1300 的切换）；当前 `.toolchain/ui-preview` 没有横屏截图产物，需补测。
- [ ] **平板 / 折叠屏**：约 600–900dp 宽度下侧栏/底栏切换、设置单栏/双栏（`enableTwoViews`）布局；900px 仅有 `nav_dark_900.png` 一张预览，其余形态需真机覆盖。
- [ ] **低版本 Android**：在可安装的最低支持版本（以 `flutter.minSdkVersion` 与实际 minSdk 为准）上冷启动、玻璃底栏渲染、页面转场、系统返回手势/预测返回、软键盘、存储权限。低版本可能不支持预测返回/液态玻璃效果，需确认有降级且不崩溃。
- [ ] **宽屏桌面（可选）**：Windows 2560 宽窗口设置页、400px 阅读设置侧栏（有 `settings_redesign_layout_test` 布局测试，但真机窗口缩放/输入法需手测）。
- [ ] **深浅色**：系统切换深/浅色后立即检查首页、发现、设置、阅读器；`.toolchain/ui-preview` 的 `settings_light_390.png`/`settings_dark_390.png`、`nav_light_390.png`/`nav_dark_390.png`/`nav_dark_390_explore.png`/`nav_dark_390_scrolled.png` 仅作为静态对照，不是真机验收。
- [ ] **动效降级**：系统开启“移除动画”后，检查哪些动画仍播放；当前 Miuix 页面转场、导航 AnimatedSwitcher、玻璃底栏内部动效不响应 disableAnimations，属已知差距（`docs/animation-spec.md`），发布说明不得宣称“完全支持减弱动态效果”。低端设备帧率、内存与玻璃采样开销无自动化验证。
- [ ] **安全区**：刘海/挖孔/手势导航条机型上玻璃底栏、设置页 insets（有 `*_insets.png` 预览需真机复核）。

## 7. 迁移与数据兼容回归

- [ ] 从上一发布版覆盖升级：数据（收藏、历史、稍后读、来源、翻译结果、设置）保留；新增 `systemStyle` 默认仍为 `default`，老用户升级后外观不变。
- [ ] 切换 Appearance → Miuix → 回退 Default，数据不丢、导航/转场恢复旧行为（见 `docs/migration-guide.md` 第 5 节）。
- [ ] 原版 Venera 导出的 `.venera` 备份导入：版本兼容、合并提示正常；`dataVersion` 较旧的备份不回退本地较新数据。
- [ ] WebDAV 同步端到端验证（上传/下载/自动同步/删除远端备份不影响本地）——`test/` 中没有 WebDAV 集成测试，只在 `webdav_backup_settings_test.dart` 中有设置相关覆盖，真机必须手测。
- [ ] 导出文件包含 API key/WebDAV 凭证时用户已获提示；不要将真实备份加入发布附件。

## 8. 已知限制（发布说明/验收记录必须写明）

1. **无真实 Android 设备/模拟器系统镜像时**：当前只能以 widget 测试和 `.toolchain/ui-preview` 静态截图（设置页浅/深色、深色 insets，玻璃底栏首页浅/深色、发现页、滚动后、安全区和 900px 宽屏）验收主题与布局；**不能**据此宣称已通过真机验收。TalkBack、大字体、横屏、平板/折叠屏、低版本 Android、首帧帧率与玻璃性能、软键盘与输入法、系统返回、低内存行为、真实 WebDAV/OpenCode Go 联调均需真机复核。`.toolchain/emulator-pixel.log`/`.err` 显示曾有模拟器尝试，但未有系统镜像即成功启动并完成验收的证据。
2. **Miuix 范围有限**：Miuix 改造当前只覆盖主题 token、路由转场、导航（玻璃底栏/宽屏侧栏）与设置页外壳布局；列表项控件仍是 Material `ListTile`/`Switch`/`Slider`（没有自研 Miuix 开关/滑块动画）；未改写全部 Material 回退。
3. **无 reduceMotion 设置、无低端设备自动降级、无高成本特效开关**；系统 disableAnimations 只对部分组件生效（详见 `docs/animation-spec.md` §4.2）。
4. **OpenCode Go 未实现项**：无用量/余额/价格本地统计、模型列表无缓存、模型能力过滤未实现、错误文案为英文、无“每请求新 session”或按漫画轮换 session（采用应用级 v4 + 作用域级稳定 v5 ID）、脱敏对未知自定义头存在边界（见 `docs/opencode-go.md` §11）。
5. **设置项键/文件路径与最初需求文档有出入**：实际主题文件是 `lib/theme/miuix/miuix_theme.dart`（不是 `lib/theme/miuix_theme.dart` 或 `lib/theme/hyperos_tokens.dart`）；`lib/components/navigation_bar.dart` 存在；相关文档已按实际路径编写。
6. **备份/迁移**：无自动从原版应用私有目录直读迁移、无导入差异预览或 UI 级回滚入口；WebDAV 迁移兼容性未自动化测试。
7. **构建环境**：release 构建依赖签名材料与 Flutter/Android 工具链；仓库历史日志中出现过 `rustup not found in PATH` 的失败记录，新环境按最新成功日志准备环境后再构建；构建耗时可达约 30 分钟，请预留时间。
8. **测试运行成本**：`flutter test` 全量 293 个测试文件（数量在增长）耗时较长；文档阶段未重跑，发布前必须在目标提交上重新执行并归档日志。

## 9. 发布物归档清单

- [ ] `app-release.apk`（及需要的分 ABI APK / sha1）放入发布页；不附带 keystore、`key.properties`、签名密码、测试用 API key、真实用户备份。
- [ ] 更新 changelog（`CHANGELOG`/`.github/scripts/gen-changelog.mjs` 生成的记录按项目流程更新；核对 `docs/` 中提到的版本与 changelog 一致）。
- [ ] 归档本次 `analyze` 日志、`flutter test` 日志、release 构建日志、真机/截图验收记录（含设备型号/Android 版本/是否模拟器），以及未完成项的说明。
- [ ] 发布公告中说明已知限制：低端设备/减弱动效未自动降级、Miuix 仅覆盖部分 UI、无用量统计、备份含密钥需妥善保管。
