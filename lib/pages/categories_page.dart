import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart' as fm;
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/pages/ranking_page.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_theme.dart';
import 'package:venera/utils/ext.dart';
import 'package:venera/utils/translations.dart';

import 'comic_source_page.dart';

/// Height of the overlaid tab pill row (matches [AppTabBar]'s row height).
const double _kCategoriesTabBarHeight = 48;

/// Top inset for category content on Miuix. The page's MediaQuery top padding
/// already includes the shared title row when the Miuix overlay header is
/// active, so the first section starts below the glass pills while scrolled
/// items continue underneath the pills and the shared blur band.
double _categoriesContentTopInset(BuildContext context) =>
    MediaQuery.paddingOf(context).top + _kCategoriesTabBarHeight;

/// Moves the overlaid pill row up with the shared rolling header's collapse
/// progress in the same frame as the drag, keeping its layout slot intact
/// while the content below scrolls under it and the shared blur band.
///
/// Plain Miuix without the overlay header and MaterialDesign keep the static
/// in-column layout untouched.
Widget _categoriesCollapsingTabBar(BuildContext context, Widget tabBar) {
  final collapse = MiuixRollingHeaderScope.collapseOf(context);
  if (collapse == null || !isUnderMiuixOverlayHeader(context)) {
    return tabBar;
  }
  return AnimatedBuilder(
    animation: collapse,
    child: tabBar,
    builder: (context, child) {
      final t = collapse.value.clamp(0.0, 1.0).toDouble();
      return Transform.translate(
        offset: Offset(0, -MiuixRollingHeaderDefaults.titleExtent * t),
        child: child,
      );
    },
  );
}

class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage>
    with
        TickerProviderStateMixin,
        AutomaticKeepAliveClientMixin<CategoriesPage> {
  var categories = <String>[];

  late TabController controller;

  List<TabPageSelectorItem> selectorItems = const [];

  List<Widget>? _categoryPages;
  List<String>? _categoryPagesSource;

  List<Widget> _categoryPageChildren() {
    if (_categoryPages == null ||
        !categories.isEqualTo(_categoryPagesSource!)) {
      _categoryPagesSource = List<String>.of(categories);
      _categoryPages = [
        for (final category in categories) _CategoryPage(category),
      ];
    }
    return _categoryPages!;
  }

  List<TabPageSelectorItem> _buildSelectorItems(List<String> items) {
    final byKey = <String, ComicSource>{};
    for (final source in ComicSource.all()) {
      final categoryData = source.categoryData;
      if (categoryData != null) byKey[categoryData.key] = source;
    }
    return [
      for (final key in items)
        if (byKey[key] case final source?)
          TabPageSelectorItem(
            label: source.name,
            subtitle: source.categoryData!.title == source.name
                ? null
                : source.categoryData!.title,
            searchTerms: '${source.key} $key',
          ),
    ];
  }

  void onSettingsChanged() {
    var categories = List.from(
      appdata.settings["categories"],
    ).whereType<String>().toList();
    var allCategories = ComicSource.all()
        .map((e) => e.categoryData?.key)
        .where((element) => element != null)
        .map((e) => e!)
        .toList();
    categories = categories
        .where((element) => allCategories.contains(element))
        .toList();
    if (!categories.isEqualTo(this.categories)) {
      var oldController = controller;
      var newController = TabController(
        length: categories.length,
        vsync: this,
        animationDuration: const Duration(milliseconds: 200),
      );
      final newSelectorItems = _buildSelectorItems(categories);
      setState(() {
        this.categories = categories;
        selectorItems = newSelectorItems;
        controller = newController;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldController.dispose();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    var categories = List.from(
      appdata.settings["categories"],
    ).whereType<String>().toList();
    var allCategories = ComicSource.all()
        .map((e) => e.categoryData?.key)
        .where((element) => element != null)
        .map((e) => e!)
        .toList();
    this.categories = categories
        .where((element) => allCategories.contains(element))
        .toList();
    selectorItems = _buildSelectorItems(this.categories);
    appdata.settings.addListener(onSettingsChanged);
    controller = TabController(
      length: this.categories.length,
      vsync: this,
      animationDuration: const Duration(milliseconds: 200),
    );
  }

  void addPage() {
    showPopUpWidget(App.rootContext, setCategoryPagesWidget());
  }

  @override
  void dispose() {
    appdata.settings.removeListener(onSettingsChanged);
    controller.dispose();
    super.dispose();
  }

  Widget buildEmpty() {
    var msg = "No Category Pages".tl;
    msg += '\n';
    VoidCallback onTap;
    if (ComicSource.isEmpty) {
      msg += "Please add some sources".tl;
      onTap = () {
        context.to(() => ComicSourcePage());
      };
    } else {
      msg += "Please check your settings".tl;
      onTap = addPage;
    }
    final error = NetworkError(
      message: msg,
      retry: onTap,
      withAppbar: false,
      buttonText: "Manage".tl,
    );
    if (!isMiuixStyle || !isUnderMiuixOverlayHeader(context)) {
      return error;
    }
    // The shared blurred header covers the status bar, the title row and the
    // extra 52px band reserved for this page's tab bar. Keep the empty state
    // below it without painting a glass surface.
    return Padding(
      padding: EdgeInsets.only(
        top: context.padding.top + 52 + 8,
        bottom: context.padding.bottom + 8,
      ),
      child: error,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final showsMiuixMore =
        isMiuixStyle && fm.MiuixTheme.maybeOf(context) != null;
    if (showsMiuixMore) {
      MiuixRollingHeaderScope.registerOverflowEntries(
        context,
        categories.isEmpty
            ? const <MenuEntry>[]
            : [
                MenuEntry(
                  icon: Icons.format_list_bulleted_rounded,
                  text: 'Select Source'.tl,
                  onClick: () => showTabPageSelector(
                    context,
                    controller: controller,
                    items: selectorItems,
                    onManage: addPage,
                  ),
                ),
              ],
      );
    }
    if (categories.isEmpty) {
      return buildEmpty();
    }

    final bar = AppTabBar(
      controller: controller,
      key: PageStorageKey(categories.toString()),
      tabs: List.generate(
        categories.length,
        (index) => Tab(
          text: selectorItems[index].subtitle ?? selectorItems[index].label,
          key: Key(categories[index]),
        ),
      ),
      trailing: showsMiuixMore
          ? null
          : TabPageSelectorButton(
              controller: controller,
              items: selectorItems,
              onManage: addPage,
            ),
    );
    final pages = MiuixFilterPager(
      child: TabBarView(
        controller: controller,
        children: _categoryPageChildren(),
      ),
    );
    if (!isMiuixStyle) {
      return Material(
        child: Column(
          children: [
            bar.paddingTop(context.padding.top),
            Expanded(child: pages),
          ],
        ),
      );
    }
    // Miuix: the pill row floats above the category pages at the bottom of the
    // shared gradient header band. The pages fill the pane and inset their
    // first section below the pills, so scrolled tags pass behind the pills
    // and the title row where the shared MiuixGradientTopBar blurs and tints
    // them, instead of being clipped at a hard edge under the pills.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(child: pages),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _categoriesCollapsingTabBar(
              context,
              Material(
                type: MaterialType.transparency,
                child: bar,
              ).paddingTop(context.padding.top),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

typedef ClickTagCallback = void Function(String, String?);

class _CategoryPage extends StatelessWidget {
  _CategoryPage(this.category) : data = getCategoryDataWithKey(category);

  final String category;

  final CategoryData data;

  @override
  Widget build(BuildContext context) {
    var children = <Widget>[];
    if (data.enableRankingPage || data.buttons.isNotEmpty) {
      children.add(buildTitle(context, data.title));
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (data.enableRankingPage)
                buildTag("Ranking".tl, () {
                  context.to(() => RankingPage(categoryKey: data.key));
                }),
              for (var buttonData in data.buttons)
                buildTag(buttonData.label.tl, buttonData.onTap),
            ],
          ),
        ),
      );
    }

    for (var part in data.categories) {
      if (part.enableRandom) {
        children.add(
          StatefulBuilder(
            builder: (context, updater) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  buildTitleWithRefresh(
                    context,
                    part.title,
                    () => updater(() {}),
                  ),
                  buildTags(part.categories),
                ],
              );
            },
          ),
        );
      } else {
        children.add(buildTitle(context, part.title));
        children.add(buildTags(part.categories));
      }
    }
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
    if (!isMiuixStyle) {
      return MiuixRollingHeaderScrollListener(
        child: SingleChildScrollView(child: content),
      );
    }
    final bottom = isUnderMiuixOverlayHeader(context)
        ? context.padding.bottom
        : 0.0;
    return MiuixRollingHeaderScrollListener(
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: MiuixHeaderPendingInset(
          builder: (context, pending) => Padding(
            padding: EdgeInsets.only(
              top: _categoriesContentTopInset(context) - pending,
              bottom: bottom,
            ),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget buildTitle(BuildContext context, String title) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title.tl,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }

  Widget buildTitleWithRefresh(
    BuildContext context,
    String title,
    void Function() onRefresh,
  ) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.tl,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            onPressed: onRefresh,
            tooltip: "Refresh".tl,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ).paddingLeft(16).paddingRight(8),
    );
  }

  Widget buildTags(List<CategoryItem> categories) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: List<Widget>.generate(
          categories.length,
          (index) => buildCategory(categories[index]),
        ),
      ),
    );
  }

  Widget buildCategory(CategoryItem c) {
    return buildTag(c.label, () {
      var context = App.mainNavigatorKey!.currentContext!;
      c.target.jump(context);
    });
  }

  Widget buildTag(String label, VoidCallback onClick) {
    return Builder(
      builder: (context) {
        return Material(
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          color: context.colorScheme.surfaceContainerHigh,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onClick,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  bool get enableTranslation => App.locale.languageCode == 'zh';
}
