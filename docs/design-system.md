# Miuix / HyperOS 设计系统（当前实现）

> 本文档对应当前仓库代码（版本 `3.1.3+277`，Flutter 3.44.3）。所有结论均来自实现，不存在的组件会明确标注为「未实现 / 后续事项」。
> 文中的行号以当前工作树为准，代码变动后请以源码为准。

## 1. 系统样式切换

- 样式枚举与读取集中在 `lib/theme/miuix/miuix_theme.dart`：
  - `enum AppSystemStyle { defaultStyle('default', 'Default style'), miuix('miuix', 'Miuix / HyperOS 4 style') }`
  - 存储键：`systemStyle`（`kSystemStyleKey`）。
  - 当前值由 `isMiuixStyle` 从 `appdata.settings` 读取；未知值回退默认样式。
- 设置入口：`lib/pages/settings/app.dart` 的 Appearance 分组，副标题 “Choose the default look or Miuix / HyperOS 4”，提供两个带预览图的选项卡（Default style / Miuix）。
- 装配入口：`lib/main.dart:363-375` 在存在 `Miuix` 样式时用 `MiuixTheme.apply(getTheme(...))` 构建 `theme` / `darkTheme`，并在 `MaterialApp.builder`（`:434-443`）外层再包一层 `flutter_miuix` 的 `MiuixTheme`，注入 `hyperOsMiuixColors`、`defaultTextStyles()` 和当前亮度。
- 没有 `lib/theme/hyperos_tokens.dart` 文件。HyperOS 色板（`hyperOsMiuixColors`）、`MiuixTokens`、`MiuixTheme.apply`、`MiuixPageTransitionsBuilder` 的导入都位于 `lib/theme/miuix/`；组件重新导出见 `lib/components/components.dart:12`（`import 'package:flutter_miuix/miuix.dart' as miuix;`）。

## 2. 颜色 Token

### 2.1 HyperOS 中性色（`hyperOsMiuixColors({seed, dark})`）

在 `miuix.miuixColorsFromSeed(seed, dark)` 基础上覆盖：

| 语义 | 浅色 | 深色 |
| --- | --- | --- |
| canvas / background | `#F2F2F7` | `#000000` |
| card / surface | `#FFFFFF` | `#1C1C1E` |
| raised | `#E5E5EA` | `#2C2C2E` |
| highest | `#D1D1D6` | `#3A3A3C` |
| onSurface 主文字 | `#1C1C1E` | `#F5F5F7` |
| secondary 次文字 | `#48484A` | `#C7C7CC` |
| variant / 说明文字 | `#6C6C70` | `#98989F` |
| disabled | `#8E8E93` | `#7C7C80` |
| outline | `#C7C7CC` | `#48484A` |
| divider | `#D1D1D6` | `#38383A` |

主色（primary / secondary / tertiary）来自用户主题色或 Android 动态取色（`lib/main.dart` 中 `DynamicColorBuilder` + `translateColorSetting()`），Miuix 只接管中性表面角色，不覆盖主色。

### 2.2 Material `ColorScheme` 中性角色（`MiuixTheme._scheme`）

- `surface` = card 色；`onSurface` / `onSurfaceVariant` 如上表。
- `surfaceContainerLowest`：深 `#000` / 浅 `#FFF`；`surfaceContainerLow` 与 `surfaceContainer` = card；`surfaceContainerHigh` = raised；`surfaceContainerHighest` = highest；`surfaceDim` 深 `#000` / 浅 `#E5E5EA`；`surfaceBright` 深 `#3A3A3C` / 浅 `#FFF`。
- `outline` / `outlineVariant` = 上表 outline / divider；`surfaceTint` 透明。
- `primaryContainer` = `alphaBlend(primary, surface, dark ? 0.30 : 0.13)`；`secondaryContainer` / `tertiaryContainer` 混入比例 0.26 / 0.12；`onXContainer` = 对应容器色向白（深色）或黑（浅色）插值 0.55 / 0.32。
- `inverseSurface` 深 `#F2F2F7` / 浅 `#1C1C1E`，`onInverseSurface` 反之。

### 2.3 `MiuixTokens`（ThemeExtension，`miuix_theme.dart:570-668`）

字段：`brightness`、`glassTint`、`glassTintStrong`、`glassHighlight`、`glassOutline`、`glassRefraction`、`glassShadow`、`navPill`、`navSelected`、`navUnselected`。

| Token | 浅色 | 深色 |
| --- | --- | --- |
| glassTint | 白 | `#24262B` |
| glassTintStrong | `#EDF1F8` | `#191B1F` |
| glassHighlight | 白 alpha 0.80 | 白 alpha 0.26 |
| glassOutline | outline alpha 0.55 | 白 alpha 0.14 |
| glassRefraction | primary alpha 0.10 | primary alpha 0.22 |
| glassShadow | 黑 alpha 0.13 | 黑 alpha 0.42 |
| navPill | `alphaBlend(primary, 0.16, #F1F4FA)` | `alphaBlend(primary, 0.32, #2B2E35)` |
| navSelected | primary | primary |
| navUnselected | onSurfaceVariant | onSurfaceVariant |

获取方式：`MiuixTokens.of(context)`，主题中缺失时用当前 `colorScheme` 兜底生成。

> 注意：悬浮玻璃底栏使用的是 `flutter_miuix` 的 `MiuixGlassMaterials.puredThinGlass(dark)` 等官方材质，并不直接读取上面的 `glassTint` 等自定义 token（见 `navigation_bar.dart:407-442`）。主顶栏和阅读器玻璃层为自定义实现（`BackdropFilter`/`ShaderMask`，见 `lib/components/miuix_gradient_bar.dart`、`lib/pages/reader/reader_glass.dart`）。`MiuixTokens` 的玻璃字段仅部分被自定义阅读器组件使用（`glassShadow`、`glassTint`、`glassTintStrong`、`glassRefraction`、`glassOutline`），其余仍为预留扩展点。

## 3. 圆角体系

| 组件 | 圆角 | 来源 |
| --- | --- | --- |
| 设置分组卡片（Miuix 单栏） | **24** | `settings_page.dart:471`（`BorderRadius.circular(24)`） |
| 设置旧样式卡片 / 双栏卡片 | 12（Miuix 选中项等另见 `_categoryTile` 的 14） | 设置页 `buildCategories` |
| Card | 20 | `miuix_theme.dart` `cardTheme` |
| Dialog | 28 | `dialogTheme` |
| BottomSheet 顶部 | 28 | `bottomSheetTheme` |
| PopupMenu / SnackBar | 18 | 对应主题 |
| 输入框 | 16 | `inputDecorationTheme` |
| Filled / Elevated / Outlined Button、TextButton | 18 | 按钮主题 |
| ListTile、侧栏搜索按压区域 | 16 | `listTileTheme` / 侧栏 Logo |
| Chip | 12 | `chipTheme` |
| 侧栏分组卡片 | 20 | `navigation_bar.dart` `_buildSidebarGroup` |
| 侧栏导航项选中胶囊 / 底栏胶囊 / 底栏外形 | 999（全圆角） | 侧栏 `_SideNaviWidget`、`MiuixGlassShape(cornerRadius: 999)` |
| 旧底栏选中指示块 | 12 | `_SingleBottomNaviWidget` |
| 设置页关闭双栏时分组卡片 | 24 | 见上 |
| 阅读器标题胶囊 / 页码胶囊 / 圆形玻璃按钮 | 999（全圆角） | `scaffold.dart` 顶栏标题胶囊、底栏页码 `ReaderGlassSurface`；`reader_glass.dart` `ReaderGlassCircleButton` |
| 阅读器悬浮底栏 | 30 | `scaffold.dart:1763` |
| 阅读器 Auto 条玻璃面板 | 26 | `scaffold.dart:1788` |
| 阅读设置玻璃卡片 / 搜索框 | 26 / 24 | `settings/reader.dart` `_MiuixReaderGlassCard` / `_MiuixReaderSearchField` |
| 阅读设置玻璃面板（`inSheet` 且宽 > 420） | 28（否则 0，方角） | `settings/reader.dart:2212` `_MiuixReaderSurface` |

## 4. 字体与类型

- 不打包自定义字体，使用系统字体。桌面（Linux / Windows）优先 `Noto Sans CJK`，回退 `Segoe UI, Noto Sans SC, Noto Sans TC, Noto Sans, Microsoft YaHei, PingFang SC, Arial, sans-serif`（`lib/main.dart:287-343` 的 `getTheme`）。
- 文字色：浅色 `#1C1C1E`、深色 `#F5F5F7`（onSurface）；次要文字 `#6C6C70` / `#98989F`。
- Miuix `MiuixTheme.apply` 调整的 Material 文本样式：
  - headlineSmall：w700，字距 -0.4；titleLarge：w700，字距 -0.3；titleMedium：w600，字距 -0.1；titleSmall：w600；labelLarge：w600。
  - 按钮：14sp / w600；ListTile 标题 `bodyLarge` 15sp / w500，副标题 `bodySmall` 12.5sp / 行高 1.35 / onSurfaceVariant；Tab 14sp 选中 w700、未选中 w500；Dialog 标题 `titleLarge`；AppBar 标题 21sp；默认图标 24。
- 设置页具体字号：
  - 新分类列表组标题 13sp w500，onSurfaceVariant alpha 0.82，字距 0.1。
  - 分类行标题 16sp w600 行高 1.22（最多 2 行省略）；说明 12.5sp 行高 1.28（最多 2 行省略）；右侧箭头 22px，variant alpha 0.62。底部版本号 12sp alpha 0.75。
  - 旧列表组标题 12sp；行采用 Material `ListTile`（leading 图标 21px）。
- 顶栏标题：Miuix 为 `MiuixText` 20sp w700；默认样式为 `Text` 18sp bold 居中。
- 侧栏 Logo 文字：22sp w800，仅在侧栏展开到 224px（窗口 > 1300）时显示；折叠到 72px 时只显示图标（侧栏项文字在折叠态隐藏）。

## 5. 间距与布局

- 设置页（Miuix 单栏，`_buildMiuixCategories`）：`ListView` 内边距 `fromLTRB(16, 10, 16, 36)`；分组标题 `fromLTRB(8, 2, 8, 8)`（后续组顶部 22）。分类行：`ConstrainedBox(minHeight: 68)`，内边距 `fromLTRB(18, 11, 12, 11)`；组内**没有**分隔线。
- 设置页（默认 / 双栏）：滚动区左右 padding 20（双栏 12），组标题 12sp，组内 `Divider(height: 1, thickness: 0.6, indent: 48)`；卡片是 `Material` 包 `ListTile`。
- 导航栏常量（`lib/components/navigation_bar.dart`）：底栏高 `64`；旧/默认样式顶部栏高 `48`（`_kTopBarHeight`），Miuix 主界面渐变顶栏前景行高 `56`（`lib/components/miuix_gradient_bar.dart` `barHeight`），背景带总高 `状态栏 + 56 + 24`。侧栏折叠宽 `72`、展开宽 `224`。
- 玻璃底栏：外部左右边距 **14**，底部距安全区 **12**，最大宽度 **440** 并水平居中；内部条目由 `flutter_miuix` 决定。内容区在 Miuix 且显示底栏时底部额外预留 **76**（`mediaQuery.padding.bottom + 76`）以避免最后一项被底栏遮挡。
- 侧栏：水平内边距 12，顶部依次 8px 间距、顶部安全区高度、Logo 搜索行高 52（移动端）/ 46（桌面）。分组卡片内边距 `vertical 6, horizontal 4`；导航项内边距 `vertical 4`，选中/条目高度 38、水平 12。
- 响应式断点：`changePoint = 600`、`changePoint2 = 1300`（`lib/foundation/consts.dart:2,7`）。宽度 ≤600 用顶部栏 + 底部玻璃导航；>600 切侧栏（控制器从 0 动画到 2），>1300 侧栏展开并显示文字（到 3）。判断条件为严格大于（`width > changePoint`）。顶栏/底栏在 `controller.value < 2` 时显示，即宽屏切侧栏后自动隐藏。
- 安全区：底部栏整体位于 `SafeArea(top:false)` 内，高度 64 本身不含系统手势区。Miuix 主界面页面铺满整面，内容通过 `MediaQuery` 预留 `padding.top = 状态栏 + 56`、`padding.bottom = 原底部安全区 + 76`；顶栏背景带从 y=0 开始并覆盖状态栏区域。旧/默认路径保持 `Column` 布局：顶栏外加 `padding.top`、底栏外加 `padding.bottom`。

## 6. 组件实现状态

### 6.1 已实现

- **底栏（Miuix）**：`MiuixGlassNavigationBar`（`navigation_bar.dart:403-442`）
  - 高 64、圆角 999、`puredThinGlass(dark)` 材质、`MiuixGlassStrokes.forTheme(dark)` 描边、`MiuixGlassShadows.floating` 浮动阴影、alpha 0.94、选中指示色 `primaryContainer`、按压指示色 alpha 0.82、选中色 onPrimaryContainer、未选中 onSurface。
  - 图标 24px，选中项才显示文字标签（未选中 label 为 null）。
  - 玻璃背景通过 `MiuixLayerBackdrop` + `MiuixLayerBackdropCapture` 采样底栏后面的内容像素，`Stack` 叠加实现实时模糊（`:1029`、`:1084-1121`）。`MiuixLayerBackdropCapture` 包裹整页，底栏与整页共用同一个 `_backdrop`。
- **顶栏（Miuix）**：`buildMiuixTop()`（`:362-403`）只构建前景行，背景由 `MiuixGradientTopBar`（`lib/components/miuix_gradient_bar.dart:109-147`）绘制：
  - `MiuixGradientTopBar` 从 y=0 起，高 `状态栏 + 56 + 24`；背景为 24sigma `BackdropFilter`（`TileMode.mirror`）+ `ShaderMask`（`BlendMode.dstIn`，前 55% 满强度后淡出）渐变遮罩 + `surface` 以 73% alpha 起始的竖向渐变着色（随色带向下淡出），底部 24dp 溢出淡出以免出现硬边。仅前景 `child` 接收指针事件，背景带用 `IgnorePointer`。
  - 前景行高 56、左右 padding 16；标题 `MiuixText` 20sp w700，省略号，包在 `IgnorePointer` 中不拦截点击/滚动；操作按钮是 `MiuixIconButton`（minWidth/minHeight 40、透明背景、图标 22）。
  - 主界面布局（`_NaviMainViewState`，`:1066-1123`）：`MiuixLayerBackdropCapture` 铺满整面，页面内容（`ColoredBox(color: colors.surface)` 作底）通过 `MediaQuery` 获得 `padding.top = 状态栏 + 56`、`padding.bottom = 原底部安全区 + 76`；`MiuixGradientTopBar` 位于 capture 之外的 `Stack` 顶层，避免底栏采样到顶栏自身。仅 `isMiuixStyle && controller.value < 2` 走该分支；非 Miuix 仍走旧 `buildTop()`/`buildBottom()` 的 `Column`。
- **侧栏（Miuix）**：`buildLeft()`（`:451-518`）及 `_buildSidebarGroup`、`_SideNaviWidget`、`_PaneActionWidget`
  - 扁平画布 + 分组卡片（圆角 20、surfaceContainerLow）；宽 72 ↔ 224 随控制器在 250ms 内插值。
  - Logo 行：`MiuixPressable`（圆角 16、overlay primary、sink 反馈）点击回首页；展开态显示 “VeneraMi”。
  - 导航项：`MiuixPressable`（圆角 999、sink 反馈）、图标 + 文字，选中使用 `indicatorColor` 胶囊；菜单/动作项圆角 12。
- **设置页**：单栏模式（`isMiuixStyle && !enableTwoViews`）使用扁平画布 + 圆角 24 分组卡片 + 无 leading 图标的极简行（详见第 5 节）。Appearance 内的样式预览 `_MiuixStylePreview` / `_MiuixPreviewTile`（`app.dart:1986` 起）也是自定义实现。
- **阅读界面（Miuix / HyperOS 玻璃样式）**：仅 `isMiuixStyle` 时启用 `lib/pages/reader/reader_glass.dart` 的自定义玻璃组件，不是 `flutter_miuix` 的 shader 材质；`ReaderGlassSurface` 是 `ClipRRect` + `BackdropFilter`（默认 sigma 24、圆角 999、1px 边框、半透明渐变填充 + `BoxShadow`）的自定义实现；`ReaderGlassPalette` 提供明暗两套渐变、边框、前景与 scrim 颜色（`glassShadow` 取 `MiuixTokens`，缺省回退黑 alpha 0.13/0.42）。
  - 顶栏 `buildMiuixTop()`（`lib/pages/reader/scaffold.dart:338-435`）：全宽 `ReaderGlassTopFade`（24sigma `BackdropFilter` + `ShaderMask` `dstIn` 在 45% 后淡出 + `topScrim` 三段渐变）；一行内是圆形返回按钮（44dp `ReaderGlassCircleButton`，blur 14）、两行书名/章节标题胶囊（`ReaderGlassSurface`，圆角 999、blur 20、padding 16/7，书名 15sp w600，章节 11.5sp）、启用图片翻译时显示的翻译控件（`_buildMiuixTranslationControls()` 的玻璃圆钮/进度块），以及更多按钮（菜单含章节评论（可用时）与 `buildMoreMenuEntries()`：可用时的查看本页翻译/重新翻译本页、下载、桌面全屏、分享）。
  - 底栏 `buildMiuixBottom()`（`:1635-1799`）：`SafeArea(top:false, minimum: fromLTRB(12, 0, 12, 12))` 居中悬浮；`ReaderGlassSurface` 圆角 30、blur 24；最大宽 560，紧凑横屏（`compactBars`）720。普通布局两行：上一页/进度 `Slider`/页码胶囊（blur 0）/下一页，以及带标签的圆形玻璃动作（`ReaderGlassActionLabel` + `ReaderGlassCircleButton`）：Night mode、Favorite、Auto、Chapters（有章节时）、Settings、More，共 5 或 6 个。紧凑横屏为单行：前后翻页 + 滑块 + 页码 + 可横向滚动的 44dp 动作圆钮（不显示标签）。More 菜单含：Reading Orientation（移动端）、Undo/Shift pages by one（图库且每页多图时）、Save Image。Auto 开启时，`buildAutoTurnBar()` 显示在底栏上方单独的玻璃面板（`ReaderGlassSurface`，圆角 26、blur 24、最大宽同上）。
  - 仅顶/底栏及上述玻璃按钮改造；阅读器其余部分仍按原实现：章节抽屉、设置面板的侧栏宿主（`showSideBar`）、夜间模式着色滤镜（仍是 `ColoredBox` 叠加）、页码/状态信息、图片翻译结果弹层、翻页动画等不是玻璃层。非 Miuix 时 `buildTop()`/`buildBottom()` 的旧 Material 路径（`BlurEffect` + 半透明 surface）保留。
- **阅读设置（`ReaderSettings`，仅 Miuix）**：`lib/pages/settings/reader.dart:2035-2843` 的独立 Miuix 渲染树，复用原设置行与回调；非 Miuix 仍返回原 Material 树（`:1773` `if (!isMiuixStyle) return legacyPage;`）。
  - 搜索面板 `_buildMiuixSearchPanel()`：`_MiuixReaderSurface(inSheet: true)` + 自绘 `_MiuixReaderTopBar`（标题 23sp w700、44dp 圆钮返回）+ `_MiuixReaderSearchField`（高 48、圆角 24、半透明底 + 0.8px 边框 + 阴影）+ 搜索结果放在 `_MiuixReaderGlassCard` 中；无查询时仍可分组浏览与搜索。
  - `_MiuixReaderSurface`：`BlurEffect(blur: 26)`（`ClipRRect` + `BackdropFilter`）作背后模糊；竖向底色浅色为白 alpha 0.94 → `#F1F2F6` alpha 0.96，深色为 `alphaBlend(glassTint@0.82, #141519)` → `alphaBlend(glassTintStrong@0.88, #0D0E10)`；再叠左上径向高光（深色 `glassRefraction` alpha 0.20/0.04/透明，浅色白 alpha 0.90 / `glassRefraction` alpha 0.05 / 透明）。圆角仅 `inSheet && MediaQuery.width > 420` 时为 28，其余为 0（方角）。
  - `_MiuixReaderGlassCard`：圆角 26；浅色底白 alpha 0.82 / 深色底 `#2A2C32` alpha 0.62，0.8px 边框（浅色白 0.95 / 深色白 0.09），阴影 `blurRadius 20, offset (0, 8)`（浅色 `glassShadow` alpha 0.06 / 深色黑 alpha 0.20），叠加对角高光渐变（浅色白 0.35→0，深色白 0.065→0.015）；卡片本身不再加 `BackdropFilter`。分组行之间由 `_miuixReaderRows` 插入 0.6px 分隔线（缩进 18）。
  - `_miuixReaderTheme` 仍以 Material 控件承载开关、滑块、按钮、弹窗等（`Theme` 覆盖 `switchTheme`/`sliderTheme`/`textButtonTheme`/`dialogTheme` 等），保留搜索、分组（含 “More settings”）、开关、滑块等全部原交互。
- **主题化 Material 控件**：Card、Dialog、BottomSheet、PopupMenu、SnackBar、输入框、按钮、Chip、ListTile、Switch、Checkbox、Radio、Slider、TabBar、Progress、Tooltip、BottomNavigationBar、NavigationBar、SearchBar、Scrollbar、文本选择等（详见 `miuix_theme.dart` 中的组件主题）。全局关闭 Material 水波纹（`NoSplash.splashFactory`），hover 用 primary alpha 0.05。
- **按压反馈**：侧栏导航项、Logo、Miuix 图标按钮使用 `MiuixPressable` 的 `sink` 反馈；设置分类行、普通按钮仍使用 Material `InkWell` / 主题化控件。
- **图片、列表等页面其余部分**：仍使用原 Venera 的 Material 组件，只是接受 Miuix 主题 token。

### 6.2 未实现 / 与需求文案的差距

- **独立/渐变顶栏已实现（仅 Miuix 模式）**：Miuix 主界面使用 `MiuixGradientTopBar` 自定义渐变模糊顶栏。`release-notes/v3.1.2.zh-CN.md` 中“Hy 风格渐变顶栏与玻璃图标按钮”的表述已由当前 Miuix 主顶栏与阅读器玻璃按钮实现；但同句的“渐变侧边栏”仍与当前代码不符（侧栏仍是扁平画布 + 分组卡片），属于发布文案偏差或后续工作。
- **未实现渐变侧边栏**：侧栏是扁平 surface 画布 + 分组卡片；只有 `MiuixTokens` 中的渐变/玻璃字段，没有应用到侧栏背景。
- **没有独立的 Miuix 开关组件**：设置项仍用 Material `Switch`（`lib/pages/settings/setting_components.dart:73`），仅通过 `switchTheme` 修改配色。`MiuixPressable` 等只用于导航区域。
- **没有自定义玻璃对话框/菜单/输入框**：默认沿用 Material 主题化的圆角与配色，未全部替换为 `flutter_miuix` 组件。
- **`MiuixTokens` 玻璃字段仅部分接入**：底栏材质仍由包内 `puredThinGlass` 决定；`ReaderGlassPalette` 读取 `glassShadow`，阅读设置 `_MiuixReaderSurface` 读取 `glassTint`/`glassTintStrong`/`glassRefraction`，`_MiuixReaderGlassCard` 读取 `glassShadow`，`_MiuixReaderSearchField` 读取 `glassOutline`；其余仍为预留。
- **未实现系统级无障碍字号/对比度 token**：文本放大依赖系统 `MediaQuery.textScaler`（Material 默认行为），Miuix 层没有单独的大字体排版档位（待真机/组件测试复核）。
- **需求中提到的 `lib/theme/hyperos_tokens.dart` 文件名不存在**；实际 token 位于 `lib/theme/miuix/miuix_theme.dart`。

## 7. 旧 Material 样式回退

- 在 Appearance → System style 选择 **Default style**，即写入 `systemStyle = "default"`，重新进入/重建后：
  - `main.dart` 不再调用 `MiuixTheme.apply`，也不再包 `flutter_miuix` 的 `MiuixTheme`，使用原 `getTheme`（Material 3 + `SeedColorScheme.fromSeeds`）。
  - 导航栏走旧路径：`buildTop()`（高 48、18sp 粗体标题）、`buildBottom()`（Material 底栏，高 64 + 顶部 1px 边框，旧式选中指示块圆角 12）、侧栏无分组卡片（平铺项，圆角 12 的 `InkWell` 行）、设置页使用 `_categoryTile` / 卡片圆角 12 的旧布局。
  - 阅读器回到旧 Material 顶/底栏（`BlurEffect` + 半透明 surface）、阅读设置回到原 Material 树；Miuix 阅读器玻璃按钮与 `MiuixGradientTopBar` 不再出现。
  - 页面路由使用旧的 `AppPageRoute` 动画（Android 预测返回；关闭时 FadeForwards；其他平台 Slide）并恢复 `enablePredictiveBack` 行为。
  - 颜色、字体等回退到用户主题色与 Material 默认排版；旧设置数据键值不受影响（`systemStyle` 之外相同）。回退路径见 `docs/migration-guide.md`。
- 回退不会丢失任何数据，只是视觉与动效变化；再次切回 Miuix 即可恢复。

## 8. 相关源码索引

- `lib/theme/miuix/miuix_theme.dart`：`AppSystemStyle`、`hyperOsMiuixColors`、`MiuixTheme.apply`、`_scheme`、`MiuixTokens`。
- `lib/theme/miuix/miuix_page_transitions.dart`：`MiuixPageTransitionsBuilder`（见 `docs/animation-spec.md`）。
- `lib/main.dart`：主题装配、动态取色、`getTheme`。
- `lib/components/navigation_bar.dart`：`NaviPane` 顶/底/侧栏与玻璃底栏。
- `lib/components/miuix_gradient_bar.dart`：`MiuixGradientTopBar` / `MiuixGradientBarBackdrop`（24sigma 渐变模糊顶栏）。
- `lib/pages/reader/reader_glass.dart`、`lib/pages/reader/scaffold.dart`：Miuix 阅读器玻璃顶/底栏与 `ReaderSettingsPanel` 入口。
- `lib/pages/settings/reader.dart`：`ReaderSettings` 的 Miuix 搜索/分组设置视图（`_MiuixReaderSurface` 等）与保留的旧 Material 分支。
- `lib/pages/settings/settings_page.dart`、`lib/pages/settings/app.dart`、`lib/pages/settings/setting_components.dart`：设置分组卡片、样式预览、开关。
- `test/miuix_theme_test.dart`、`test/miuix_hyperos_layout_test.dart`、`test/settings_redesign_layout_test.dart`：主题与布局断言（见 `docs/testing-guide.md`）。
