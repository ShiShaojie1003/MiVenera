# Miuix / HyperOS 设计系统（当前实现）

> 本文档对应当前仓库代码（版本 `3.1.2+276`，Flutter 3.44.3）。所有结论均来自实现，不存在的组件会明确标注为「未实现 / 后续事项」。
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

> 注意：悬浮玻璃底栏使用的是 `flutter_miuix` 的 `MiuixGlassMaterials.puredThinGlass(dark)` 等官方材质，并不直接读取上面的 `glassTint` 等自定义 token（见 `navigation_bar.dart:407-417`）。这些 token 目前是主题层的预留/兼容字段，供后续自定义玻璃组件使用。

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
- 导航栏常量（`lib/components/navigation_bar.dart`）：底栏高 `64`、顶部栏高 `48`、侧栏折叠宽 `72`、展开宽 `224`。
- 玻璃底栏：外部左右边距 **14**，底部距安全区 **12**，最大宽度 **440** 并水平居中；内部条目由 `flutter_miuix` 决定。内容区在 Miuix 且显示底栏时底部额外预留 **76**（`mediaQuery.padding.bottom + 76`）以避免最后一项被底栏遮挡。
- 侧栏：水平内边距 12，顶部依次 8px 间距、顶部安全区高度、Logo 搜索行高 52（移动端）/ 46（桌面）。分组卡片内边距 `vertical 6, horizontal 4`；导航项内边距 `vertical 4`，选中/条目高度 38、水平 12。
- 响应式断点：`changePoint = 600`、`changePoint2 = 1300`（`lib/foundation/consts.dart:2,7`）。宽度 ≤600 用顶部栏 + 底部玻璃导航；>600 切侧栏（控制器从 0 动画到 2），>1300 侧栏展开并显示文字（到 3）。判断条件为严格大于（`width > changePoint`）。顶栏/底栏在 `controller.value < 2` 时显示，即宽屏切侧栏后自动隐藏。
- 安全区：底部栏整体位于 `SafeArea(top:false)` 内，高度 64 本身不含系统手势区；顶部安全区由 `paddingTop(MediaQuery.padding.top)` 处理。内容额外预留 76px 底部滚动空间。

## 6. 组件实现状态

### 6.1 已实现

- **底栏（Miuix）**：`MiuixGlassNavigationBar`（`navigation_bar.dart:403-438`）
  - 高 64、圆角 999、`puredThinGlass(dark)` 材质、`MiuixGlassStrokes.forTheme(dark)` 描边、`MiuixGlassShadows.floating` 浮动阴影、alpha 0.94、选中指示色 `primaryContainer`、按压指示色 alpha 0.82、选中色 onPrimaryContainer、未选中 onSurface。
  - 图标 24px，选中项才显示文字标签（未选中 label 为 null）。
  - 玻璃背景通过 `MiuixLayerBackdrop` + `MiuixLayerBackdropCapture` 采样底栏后面的内容像素，`Stack` 叠加实现实时模糊（`:1025`、`:1080`）。
- **顶栏（Miuix）**：`buildMiuixTop()`（`:361-399`）
  - 高 48、左右 padding 16、纯色 `colors.surface` 背景（注释称之为 HyperOS 扁平画布）。
  - 标题 `MiuixText` 20sp w700，省略号；操作按钮是 `MiuixIconButton`（minWidth/minHeight 40、透明背景、图标 22）。
- **侧栏（Miuix）**：`buildLeft()`（`:451-518`）及 `_buildSidebarGroup`、`_SideNaviWidget`、`_PaneActionWidget`
  - 扁平画布 + 分组卡片（圆角 20、surfaceContainerLow）；宽 72 ↔ 224 随控制器在 250ms 内插值。
  - Logo 行：`MiuixPressable`（圆角 16、overlay primary、sink 反馈）点击回首页；展开态显示 “VeneraMi”。
  - 导航项：`MiuixPressable`（圆角 999、sink 反馈）、图标 + 文字，选中使用 `indicatorColor` 胶囊；菜单/动作项圆角 12。
- **设置页**：单栏模式（`isMiuixStyle && !enableTwoViews`）使用扁平画布 + 圆角 24 分组卡片 + 无 leading 图标的极简行（详见第 5 节）。Appearance 内的样式预览 `_MiuixStylePreview` / `_MiuixPreviewTile`（`app.dart:1986` 起）也是自定义实现。
- **主题化 Material 控件**：Card、Dialog、BottomSheet、PopupMenu、SnackBar、输入框、按钮、Chip、ListTile、Switch、Checkbox、Radio、Slider、TabBar、Progress、Tooltip、BottomNavigationBar、NavigationBar、SearchBar、Scrollbar、文本选择等（详见 `miuix_theme.dart` 中的组件主题）。全局关闭 Material 水波纹（`NoSplash.splashFactory`），hover 用 primary alpha 0.05。
- **按压反馈**：侧栏导航项、Logo、Miuix 图标按钮使用 `MiuixPressable` 的 `sink` 反馈；设置分类行、普通按钮仍使用 Material `InkWell` / 主题化控件。
- **图片、列表等页面其余部分**：仍使用原 Venera 的 Material 组件，只是接受 Miuix 主题 token。

### 6.2 未实现 / 与需求文案的差距

- **未实现独立的 Miuix 装饰性顶栏/渐变顶栏**：`buildMiuixTop` 是纯色 surface。`release-notes/v3.1.2.zh-CN.md` 中“Hy 风格渐变顶栏与渐变侧边栏”的文案与当前代码不符，应视为发布文案偏差或后续工作。
- **未实现渐变侧边栏**：侧栏是扁平 surface 画布 + 分组卡片；只有 `MiuixTokens` 中的渐变/玻璃字段，没有应用到侧栏背景。
- **没有独立的 Miuix 开关组件**：设置项仍用 Material `Switch`（`lib/pages/settings/setting_components.dart:73`），仅通过 `switchTheme` 修改配色。`MiuixPressable` 等只用于导航区域。
- **没有自定义玻璃对话框/菜单/输入框**：默认沿用 Material 主题化的圆角与配色，未全部替换为 `flutter_miuix` 组件。
- **`MiuixTokens` 玻璃字段未接入自定义组件**：底栏材质由包内 `puredThinGlass` 决定；这些 token 为预留扩展点。
- **未实现系统级无障碍字号/对比度 token**：文本放大依赖系统 `MediaQuery.textScaler`（Material 默认行为），Miuix 层没有单独的大字体排版档位（待真机/组件测试复核）。
- **需求中提到的 `lib/theme/hyperos_tokens.dart` 文件名不存在**；实际 token 位于 `lib/theme/miuix/miuix_theme.dart`。

## 7. 旧 Material 样式回退

- 在 Appearance → System style 选择 **Default style**，即写入 `systemStyle = "default"`，重新进入/重建后：
  - `main.dart` 不再调用 `MiuixTheme.apply`，也不再包 `flutter_miuix` 的 `MiuixTheme`，使用原 `getTheme`（Material 3 + `SeedColorScheme.fromSeeds`）。
  - 导航栏走旧路径：`buildTop()`（高 48、18sp 粗体标题）、`buildBottom()`（Material `BottomNavigationBar`，选中指示块圆角 12）、侧栏无分组卡片（平铺项，圆角 12 的 `InkWell` 行）、设置页使用 `_categoryTile` / 卡片圆角 12 的旧布局。
  - 页面路由使用旧的 `AppPageRoute` 动画（Android 预测返回；关闭时 FadeForwards；其他平台 Slide）并恢复 `enablePredictiveBack` 行为。
  - 颜色、字体等回退到用户主题色与 Material 默认排版；旧设置数据键值不受影响（`systemStyle` 之外相同）。回退路径见 `docs/migration-guide.md`。
- 回退不会丢失任何数据，只是视觉与动效变化；再次切回 Miuix 即可恢复。

## 8. 相关源码索引

- `lib/theme/miuix/miuix_theme.dart`：`AppSystemStyle`、`hyperOsMiuixColors`、`MiuixTheme.apply`、`_scheme`、`MiuixTokens`。
- `lib/theme/miuix/miuix_page_transitions.dart`：`MiuixPageTransitionsBuilder`（见 `docs/animation-spec.md`）。
- `lib/main.dart`：主题装配、动态取色、`getTheme`。
- `lib/components/navigation_bar.dart`：`NaviPane` 顶/底/侧栏与玻璃底栏。
- `lib/pages/settings/settings_page.dart`、`lib/pages/settings/app.dart`、`lib/pages/settings/setting_components.dart`：设置分组卡片、样式预览、开关。
- `test/miuix_theme_test.dart`、`test/miuix_hyperos_layout_test.dart`、`test/settings_redesign_layout_test.dart`：主题与布局断言（见 `docs/testing-guide.md`）。
