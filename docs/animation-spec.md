# 动画规范与降级（当前实现）

> 只记录仓库中真实存在的动画与降级逻辑；“规划 / 未实现”部分单列，避免把设计目标当成现状。
> 依据：`lib/theme/miuix/miuix_page_transitions.dart`、`lib/foundation/app_page_route.dart`、`lib/components/navigation_bar.dart`、`lib/components/image.dart`、`lib/pages/reader/*`、`lib/main.dart`。

## 1. 页面转场

### 1.1 Miuix 路由（`AppPageRoute` + `MiuixPageTransitionsBuilder`）

`lib/foundation/app_page_route.dart` 决定何时使用 Miuix 转场：

- **时长**：`isMiuixStyle ? 420ms : 240ms`（进入）；`isMiuixStyle ? 360ms : 240ms`（返回）。`transitionDuration` / `reverseTransitionDuration`。
- **构建器选择**（`buildTransitions`）：
  - `isMiuixStyle` → `MiuixPageTransitionsBuilder`（所有平台，包含 Android / iOS / 桌面）。
  - 否则 Android：`enablePredictiveBack == false ? FadeForwardsPageTransitionsBuilder() : PredictiveBackPageTransitionsBuilder()`。
  - 否则其他平台：`SlidePageTransitionBuilder()`（iOS 走原始曲线，其他平台 `Curves.ease`）。
- **iOS 侧滑返回**：非 Miuix 且启用边缘手势时，`enableEdgeBackGesture` 包裹 `IOSBackGestureDetector`；宽度 20px，水平优先 1.5 倍，松手前向时间 `lerp(800ms, 0, progress)` 上限 300ms，曲线 `Curves.fastLinearToSlowEaseIn`，进度 > 0.5 回弹否则 pop（见 `app_page_route.dart` 常量 `_kMaxDroppedSwipePageForwardAnimationTime` / `_kMaxPageBackAnimationTime` / `_kMinFlingVelocity`）。
- **Miuix 转场形态**（`miuix_page_transitions.dart`）：
  - 曲线 `Cubic(0.22, 1, 0.36, 1)`（easeOutQuint 风格），用于进入与下层页。
  - 横向位移：`travel = (1 - t) * direction - 0.25 * covered * direction`。新页从屏幕尾部滑入；被覆盖的下层页反向移动 25%。
  - 圆角：`radius = 20 * (1 - t)^2`（进入侧的两个角），仅在半径 > 0.05 时生效，形成“大圆角卡片合上”的观感。
  - 阴影：`BoxShadow(blurRadius: 28, spreadRadius: -8, offset: (-10*direction, 0), color: black alpha (dark?0.36:0.16)*(1-t))`。
  - 遮罩：被覆盖页上叠加 `IgnorePointer` 黑色蒙层，alpha `(dark?0.32:0.14) * covered`；`covered = secondaryAnimation.value`。
  - RTL 时 direction 取反。
- **AppPageRoute 其他机制**：`canTransitionTo` 排除 `PageRoute` 且非 `fullscreenDialog` 的下一路由；`popGestureEnabled` 检查祖先路由覆盖状态，避免一次返回连弹多层。Miuix 模式下这类手势逻辑沿用。

### 1.2 非 Miuix 回退转场

- Android 默认（`enablePredictiveBack=true`，默认值见 `appdata.dart:453`）：系统预测返回；关闭开关后改用 `FadeForwardsPageTransitionsBuilder`；`main.dart` 的 `getTheme` 也会对 Android 平台页应用 FadeForwards（仅当关闭预测返回）。
- iOS / 其他平台：`SlidePageTransitionBuilder`，新页从左到右滑入（RTL 反向），下层页向左移动 0.4 倍；`PhysicalModel(elevation: 6)` 投影。返回反向播放。
- 时长 240ms。

## 2. 导航栏动画

`lib/components/navigation_bar.dart`：

- **宽屏切换**：`controller` 时长 **250ms**，范围 0..3。`targetFormContext` 由窗口宽度决定（>600 → 2，>1300 → 3）。`onRebuild` 检测目标变化后 `controller.animateTo`；宽度变化时侧栏宽 `72 + 152 * (value-2).clamp(0,1)`、侧栏文字显隐跟随同一控制器。宽度 ≤600 时回到顶栏 + 玻璃底栏。
- **页面切换内容过渡**：Miuix 下内容区由 `AnimatedSwitcher(duration: 140ms, switchInCurve/OutCurve: MiuixMotion.standardDecelerate)` 包裹，`FadeTransition` + `SlideTransition`（`Offset(0, 0)→(0, 0.012)` 轻微上滑）。非 Miuix 下同一 `AnimatedSwitcher` 仍存在（同一时长/曲线），即默认样式也带 140ms 内容淡入。
- **底栏**：`MiuixGlassNavigationBar`（`flutter_miuix`）内部负责选中项的指示动画、按压反馈（sink）与液态玻璃效果；仓库侧没有为底栏单独编写时长常量。未选中项不显示标签，选中项显示标签，切换由包内动画完成。
- **旧底栏**（`_SingleBottomNaviWidget`）：自绘 `AnimationController` 140ms、`Curves.ease`，选中指示块宽度 `32 + 32*value`（32→64）、高 28、圆角 12、颜色 `secondaryContainer`；仅默认样式使用。
- **侧栏项**：选中胶囊由 `MiuixPressable`（`MiuixMotion.standardDecelerate`，`feedbackType.sink`）与 `AnimatedContainer` 驱动；无额外时长常量。旧侧栏项用 `InkWell` 水波纹（Material）。
- **顶栏**：无独立动画。

## 3. 组件与内容动画

- **开关（Switch）**：设置项使用 Material `Switch`（`setting_components.dart:73`），其滑块/轨道动画由 Flutter `switchTheme` 默认实现（约 200ms 级别，仓库未覆写时长）；`miuix_theme.dart` 只定制了颜色。**没有**自研 Miuix 开关动画。
- **图片加载过渡**：`lib/components/image.dart:336` 的 `AnimatedSwitcher(duration: 200ms, reverseDuration: 200ms)`，由占位/加载态切换到最终图片时淡入（默认 `AnimatedSwitcher` 过渡）；圆角裁剪在切换层内部（issue #399）。未按 reduceMotion 关闭。
- **翻译进度覆盖层**：`lib/components/translation_progress_surface.dart:43`，当 `value == null` 或 `MediaQuery.disableAnimationsOf(context)` 时跳过动画（遵循系统“移除动画”）。
- **WebDAV 同步旋转指示**：`lib/pages/settings/app.dart:1371-1406`，`AnimationController(1100ms).repeat()` + `RotationTransition`；`MediaQuery.disableAnimationsOf(context)` 为真时停止旋转。
- **假日装饰**：`lib/components/holiday_card.dart:176`、`holiday_decorations.dart:255` 读取 `MediaQuery.disableAnimationsOf(context)` 作为 reduced 降级（是否全部动画分支关闭以源码为准）。
- **抽选弹窗**：`lib/pages/random_comic_draw_dialog.dart:120` 读取 `reducedMotion`；`lib/pages/disclaimer.dart:221` 按 `disableAnimationsOf` 缩短时长。
- **阅读器**：
  - 翻页/滚动动画：`reader.dart:1244` `enablePageAnimation(cid, type)` 读取 `enablePageAnimation`（阅读设置、可按漫画/设备单独设置），开启时页面动画时长 200ms，关闭时 50ms（`reader.dart:669-671`、`gallery_mode.dart:972-974`）；控制层动画 140ms（`reader/scaffold.dart:3`，缓动 `Curves.easeOutCubic`）；阅读器旋转过渡 `rotation_transition.dart` 160ms，且 `disableAnimations` 时不播放。
  - 连续阅读滚动：自动滚动平滑 160ms（下限 10ms，线性）；手势/章节切换有 300/600ms 延迟常量；这些属于交互节奏而非视觉特效。
- **设置页分类切换**：宽屏双栏时直接 `setState(currentPage)`；窄屏 `context.to(...)` 走路由转场。未发现分类卡片自身的过渡动画。
- **主页/发现页列表**：除导航内容 `AnimatedSwitcher` 外，未发现专属 Miuix 列表入场动画；原 Venera 的列表与轮播逻辑保持不变。

## 4. 降级与开关现状

### 4.1 已实现

| 能力 | 机制 | 位置 |
| --- | --- | --- |
| 系统“移除动画” | `MediaQuery.disableAnimationsOf` 用于 WebDAV 旋转器、翻译进度层、假日装饰、抽选弹窗、免责声明计时、阅读器旋转过渡、README 等 | 各组件；导航/页面路由**未接入** |
| 阅读器页面动画开关 | 阅读设置 `enablePageAnimation`（默认 true）控制阅读器内 200ms/50ms 过渡；可按设备/漫画单独设置 | `reader.dart:1244`、`pages/settings/reader.dart:556-567` |
| Android 预测返回开关 | `enablePredictiveBack`（默认 true）；关闭后回退 FadeForwards | `appdata.dart:453`、`pages/settings/app.dart:316-319`、`app_page_route.dart:225` |
| 回退默认样式 | 关闭 Miuix 后不再使用 Miuix 转场与玻璃底栏，改用 240ms 旧转场与 Material 底栏 | `main.dart`、`navigation_bar.dart` |
| 图片过渡 | 200ms AnimatedSwitcher，无条件分支 | `image.dart:336` |

### 4.2 未实现 / 后续事项（不得写成已完成）

- **Miuix 页面转场不读取 `MediaQuery.disableAnimationsOf`**：系统开启“移除动画”后，`MiuixPageTransitionsBuilder` 仍按 420ms/360ms 播放位移、圆角与阴影；`AppPageRoute` 也未缩短时长。后续应在 `buildTransitions` 中检测 `MediaQuery.disableAnimationsOf(context)` 并返回无动画（或 Duration.zero）。同理 `AnimatedSwitcher` 140ms 导航内容过渡、玻璃底栏/侧栏的包内动画未显式降级。
- **没有用户可选的“减少动画 / reduce motion”设置项**：`appdata.dart` 默认值中无 `reduceMotion` 类键；设置页亦无开关（`enablePageAnimation` 仅覆盖阅读器页面切换，不影响 Miuix 路由、底栏、图片淡入）。该项属规划/未实现。
- **没有“低端设备自动降级”**：仓库中未见基于内存、核心数、`PowerMode`、Android `isLowRamDevice`、帧率或温度检测来自动关闭玻璃模糊/阴影/转场的代码；玻璃仅由 Miuix 样式与宽屏布局决定。
- **没有“高成本特效”开关**：没有“关闭液态玻璃/模糊/阴影以省电”的设置项；`MiuixTokens` 中的玻璃参数只是主题字段，未形成开关。低端机实际只能通过系统“移除动画”（仅对部分组件生效）或切回默认样式来降低开销。
- **玻璃底栏 / 侧栏动效未接入系统 disableAnimations**：其动画位于 `flutter_miuix` 包内，仓库未检测或透传 `disableAnimations`；`_backdrop` 的采样渲染也无降级路径。需真机验证低端机帧率后决定是否增加降级开关。

## 5. 回归检查建议

- `flutter test test/miuix_theme_test.dart test/miuix_hyperos_layout_test.dart test/settings_redesign_layout_test.dart` 覆盖主题与布局；动画本身无独立自动化测试，需真机/截图回归。
- 手动回归：浅/深色下进入设置详情页与返回；宽屏 600/1300 断点横跳时侧栏动画；开启系统“移除动画”后观察页面转场是否仍播放（当前会播放，属已知差距）；阅读器关闭 `enablePageAnimation` 后翻页时长变化；Android 关闭 `enablePredictiveBack` 后转场变化。
- 截图预览产物位于 `.toolchain/ui-preview`（见 `docs/testing-guide.md`），为静态 widget 截图，不验证动画时长。
