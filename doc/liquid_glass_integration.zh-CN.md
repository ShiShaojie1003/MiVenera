# Liquid Glass Widgets 渐进式接入说明

分支：`feature/liquid-glass-widgets-integration`
基线：`843e4077`（v3.3.7）+ 分支首个提交 `chore: capture v3.3.8 baseline`
接入版本：`liquid_glass_widgets: 1.35.0`（解析结果与锁定一致，见 `pubspec.lock`）

## 1. 依赖与初始化

- `pubspec.yaml` 仅新增 `liquid_glass_widgets: 1.35.0`；未引入其它玻璃组件库。
- 该版本要求 Flutter `>=3.41.0`，项目当前 Flutter `3.44.3` / Dart `3.12.2`，满足约束。
- 包自带 6 个 shader，由包自身的 `flutter.shaders` 声明随应用打包；Android 未引入任何 Gradle/原生插件（包仅声明 iOS 插件）。
- 初始化入口：`lib/components/liquid_glass/liquid_glass_bootstrap.dart`
  - 在 `main()` 的 `WidgetsFlutterBinding.ensureInitialized()` 之后以 `unawaited(LiquidGlassBootstrap.start())` 启动，带 1.2 s 超时，不阻塞首帧。
  - 使用包的 `GlassWarmUpMode.auto`：iOS/macOS 预热门槛较低，Android 默认跳过即时预热、按需加载，符合"Android 不强制大量 Shader 预热"的要求；即使调用方传入 `always`，在 Android 上也会降级为 `auto`。
  - 任何异常都被吞掉并记录在 `LiquidGlassBootstrap.lastError`，界面自动回退到 MiVenera 原有玻璃实现。
  - `LiquidGlassBootstrap.wrap()` 在 `MaterialApp.builder` 内安装包的配置作用域（`respectSystemAccessibility: true`，并把 `Theme.maybeBrightnessOf` 传入作为亮度解析器）。

## 2. 统一动画适配层

- 文件：`lib/components/liquid_glass/liquid_glass_motion_adapter.dart`
- 接口：`LiquidGlassMotionAdapter`（`value` / `velocity` / `isInteractive` / `setInteractiveValue` / `settleTo` / `cancelAndHold` / `snapTo`）。
- 实现：`MiuixLiquidGlassMotionAdapter` 直接观察 `MiuixMotionCoordinator` 的通道状态：
  - 单一驱动：协调器是唯一状态源；传入 `TickerProvider` 时会创建一个**被动**的 `GlassMorphController`，只把已绘制进度写入它的 `animation.value`，从不调用 `open()/close()` 启动第二套弹簧。
  - 重新定向不归零：`_ensureLease` 以当前已绘制值为 `initialProgress` 发起新租约；`settleTo` 复用活动租约并用 `springTo` 注入松手速度。
  - `cancelAndHold` 通过 `lease.cancel()` 停表保帧；`snapTo` 走新增的 `MiuixMotionCoordinator.snap()`。
  - Reduce Motion 下由协调器直接落到目标值，同时保留完整租约生命周期。
- 已接入：`NaviPaneState` 的顶部下拉搜索预览（替换原先手工 `begin/updateDirect/springTo` 调用），使真实交互路径跑在 `Coordinator → Adapter → GlassMorphController` 链路上。
- `MiuixMotionCoordinator` 增量改动：新增 `snap(lease, progress)` 与 `MiuixMotionChannel.sideRail` 枚举值（均为附加 API，不改变既有语义）。

## 3. 质量策略

- 文件：`lib/components/liquid_glass/liquid_glass_quality_policy.dart`
- 四档：`premium / standard / minimal / solid`；`toGlassQuality()` 映射到包的 `GlassQuality`，`solid` 返回 `null` 由调用方画实体表面。
- 规则：
  1. Reduce Transparency / 高对比度 → 全部 `solid`；
  2. 无 shader 支持 → 顶栏/侧栏/底栏/搜索/弹窗/FAB 降级 `minimal`（单次 `BackdropFilter`），列表项/阅读区/网格 → `solid`；
  3. 内容角色永不 `premium`，滚动中一律 `solid`，静止时 `minimal`；
  4. 铬角色仅在静止且非变形、且为 Apple 平台或高刷新率（≥90Hz）时取 `premium`，滚动/变形中降为 `standard`。
- 统一表面组件：`lib/components/liquid_glass/miuix_liquid_glass_surface.dart`
  - 一次解析策略，渲染 `AdaptiveGlass`（`LiquidRoundedSuperellipse` 形状 + `LiquidGlassSettings`），`solid` 时调用 `solidFallback`（通常是原有的 `AppGlassSurface` 无模糊版本）或平铺实体表面。
  - 支持 `activity: AnimationController`：仅在动画开始/结束瞬间重建一次以切换质量档位，不逐帧重建。
  - 不在任何路径上叠加第二个模糊层。

## 4. 顶部搜索栏

- `MiuixSearchHeroSurface`（`lib/components/miuix_glass_controls.dart`）的内层由 `AppGlassSurface` 改为 `MiuixLiquidGlassSurface(role: searchBar)`，保留 `AppGlassSurface` 作为 `solidFallback`。
- 工具栏搜索按钮、下拉预览、`MiuixSharedHero` 飞行层、搜索页常驻输入框继续共用同一个表面组件，仍是单一 `searchProgress`（`globalSearch` 通道）。
- 顶部渐变带仍由原有的 `MiuixGradientBarBackdrop` 单独负责（未叠加包内的 `ProgressiveBlur`，也未额外添加 `BackdropFilter`）；搜索胶囊是唯一的交互式玻璃表面。

## 5. 底部导航胶囊

- `lib/components/navigation_bar.dart`：原外层 `BackdropFilter` 替换为 `MiuixLiquidGlassSurface(role: bottomBar, radius: 32, blurSigma: 18, activity: _bottomBarController)`；原有的 `plugin` 回退结构保留在 `solidFallback` 中。
- 同一 `_bottomBarController.value`（`bottomBarProgress` 0→1）驱动：Y 轴平移、透明度（新增 `Opacity`，`1 - 0.35·p`）、命中忽略与语义排除；胶囊动画播放期间质量档位自动降为 `standard`。
- 未使用 `Visibility` / `Offstage`，页面切换、滚动显隐、快速反向与既有测试保持不变。

## 6. 左侧侧栏

- `lib/components/liquid_glass/miuix_liquid_side_rail.dart`：
  - `MiuixSideRailMetrics`：`widthFor / labelOpacityFor / labelOffsetFor / iconOffsetFor / cornerRadiusFor / refractionFor` 全部由单一 `progress` 推导（72dp ↔ 224dp）。
  - `MiuixLiquidSideRail`：以 `MiuixLiquidGlassSurface(role: sideRail)` 渲染，内容包 `RepaintBoundary`，`solidFallback` 保持原 HyperOS 平面侧栏。
- `NaviPaneState.buildLeft()`：Miuix 样式且侧栏可见时使用玻璃侧栏，否则保留原来的纯色容器（窄屏时侧栏完全在屏幕外，不再为隐藏侧栏付模糊/着色器开销）。
- 侧栏标签与 logo 文字随 `railProgress` 淡入并轻微位移，不再在 `value == 3` 时突然出现。

## 7. 页面转场

- `lib/components/liquid_glass/liquid_glass_page_transition.dart`：`MiuixLiquidGlassPageTransitionsBuilder`
  - 位移、被覆盖页视差与 Android 预测性返回仍由 `MiuixPageTransitionsBuilder` 单一驱动；
  - 仅在有运动且质量档位非 `solid`、且未开启 Reduce Motion 时，在移动页面之上追加一层**不裁剪**的矢量圆角高光（`MiuixGlassPageRimPainter`，随 `animation` 逐帧重绘，无 `ClipRRect`/`saveLayer`、无额外 `BackdropFilter`），峰值位于行程中段、静止时为 0。
- 选择性启用：仅设置页二级/三级路由（`_pushSettingsRoute`）。其余路由保持原 Miuix 侧推，未做全量更换。

## 8. 验证记录

### 静态检查

```
flutter analyze --no-pub lib test/liquid_glass_*_test.dart test/navigation_tab_motion_test.dart
→ 0 error / 0 warning（仅既有 info）
```

### 自动化测试（全部通过）

| 文件 | 覆盖 |
|---|---|
| `test/liquid_glass_quality_policy_test.dart` | 策略矩阵：铬/内容/滚动/变形/无 shader/高对比度/Reduce Transparency/映射 |
| `test/liquid_glass_motion_adapter_test.dart` | 交互值钳制、重新定向连续、松手速度、`cancelAndHold`、`snapTo`、Reduce Motion、morph 镜像、预测返回 |
| `test/liquid_glass_surface_test.dart` | `solid` 回退、`AdaptiveGlass` 档位映射、高对比度降级、侧栏宽度/进度量、`RepaintBoundary`、Bootstrap 幂等与 `wrap` |
| `test/liquid_glass_page_transition_test.dart` | 过渡中挂载高光、Reduce Motion / 高对比度时不挂载 |
| 回归：`navigation_tab_motion_test`、`navigation_bottom_scroll_test`、`top_pull_search_test`、`browse_miuix_glass_test`、`home_miuix_glass_test`、`miuix_capsule_motion_test`、`settings_navigation_test`、`settings_redesign_layout_test`、`miuix_interruptible_route_motion_test` 等 | 导航、搜索、胶囊、设置过渡行为与旧版一致 |

### 构建

- Android release（`flutter build apk --release --split-per-abi` 与 `flutter build apk --release`）：成功。产物打包到 `.toolchain/release-assets/v3.3.9-build296/`，`aapt2 dump badging` 与 `apksigner verify` 全部通过，`sha256sum -c SHA256SUMS.txt` 全部 OK：
  - `MiVenera-v3.3.9-build296-android-arm64-v8a.apk`（versionCode 2962，40,749,777 B）
  - `MiVenera-v3.3.9-build296-android-armeabi-v7a.apk`（versionCode 2961，39,095,437 B）
  - `MiVenera-v3.3.9-build296-android-x86_64.apk`（versionCode 2963，43,009,949 B）
  - `MiVenera-v3.3.9-build296-android-universal.apk`（versionCode 2960，101,027,289 B）
- Shader 打包校验：APK 的 `assets/flutter_assets/packages/liquid_glass_widgets/shaders/` 下包含全部 6 个 shader：`lightweight_glass.frag`、`interactive_indicator.frag`、`liquid_glass_geometry_blended.frag`、`liquid_glass_render.frag`、`progressive_blur.frag`、`lens_content_warp.frag`。
- iOS / macOS / Windows / Linux：本机为 Windows 且无 Xcode / Linux 工具链，未执行编译。包只在 iOS 声明原生插件（`LiquidGlassWidgetsPlugin`），Android 无原生改动；其余平台走 Dart 代码路径。
- Web：项目当前未启用 Web 平台目录（无 `web/`），未验证。
- 构建日志中的 Cargokit/rustup 临时文件报错（os error 5）在接入前的 v3.3.8 构建就已存在，不影响最终 APK。

### 性能

- **未完成真机 profile/release 帧耗时采样**（本环境无连接设备，无法运行 DevTools / `flutter run --profile`）。因此不引用第三方 README 数据，也没有接入前后对比数字。
- 已做的结构性性能约束：内容区不叠加玻璃；隐藏侧栏不建玻璃；胶囊动画期间不逐帧重建表面；过渡高光不裁剪页面；`AdaptiveGlass` 使用 `useOwnLayer: false` 仅在变形时关闭自有图层，静态铬保持自有图层。

## 9. 未完成项 / 已知风险

1. 真机帧耗时、首帧、Shader 编译时间未测量（见上）。
2. 侧栏仍是"窗口宽度驱动的折叠"而非可拖拽侧栏：`MiuixLiquidSideRail` 只消费外部进度；`MiuixSideRailMetrics`/适配层已为后续拖拽跟手预留，但未新增手势。
3. 未把 `GlassNavigationShell` / `GlassScaffold` / `GlassTabBar` 直接套在现有导航上——`NaviPane` 的状态机与页面缓存全部保留。
4. `MiuixGlassPageTransitionsBuilder` 只应用于设置二级/三级页面；首页→搜索、详情→阅读器等路由保持原 Miuix 侧推，需要逐页验证后再决定是否启用。
5. 少数第三方玻璃控件（弹窗、菜单、FAB）仍使用 MiVenera 自有实现；本次仅接入搜索栏、底栏、侧栏与设置二级转场。
6. 在 `flutter_tester`（Skia、无 shader 支持）中，玻璃表面走的是 `minimal` 磨砂回退；`standard`/`premium` 路径只在 shader 可用的真机上运行时才会出现。

## 10. 回滚

- 整体回滚：切回基线或删除分支，例如 `git checkout main`（基线 `843e4077`），或 `git revert` 本分支上的提交。
- 仅关闭液态玻璃：把 `main.dart` 中的 `LiquidGlassBootstrap.start()` / `wrap()` 两处禁用即可全部回到 `solidFallback` / 原实现；各个调用点均保留 `solidFallback`（`AppGlassSurface` / 原平面侧栏 / 原底栏结构）。
- 移除依赖：删除 `pubspec.yaml` 中 `liquid_glass_widgets: 1.35.0` 并删除 `lib/components/liquid_glass/` 下 6 个文件（同时移除 `components.dart`、`main.dart`、`search/detail/settings` 中的引用）。
