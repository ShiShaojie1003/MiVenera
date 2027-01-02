import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:sliver_tools/sliver_tools.dart';
import 'package:venera/components/components.dart';
import 'package:venera/foundation/app.dart';
import 'package:venera/foundation/appdata.dart';
import 'package:venera/foundation/comic_source/comic_source.dart';
import 'package:venera/foundation/android_native_bridge.dart';
import 'package:venera/foundation/app_page_route.dart';
import 'package:venera/foundation/global_state.dart';
import 'package:venera/pages/aggregated_search_page.dart';
import 'package:venera/pages/search_result_page.dart';
import 'package:venera/pages/settings/settings_page.dart';
import 'package:venera/theme/miuix/miuix_shared_motion.dart';
import 'package:venera/theme/miuix/miuix_motion.dart';
import 'package:venera/theme/miuix/miuix_page_transitions.dart';
import 'package:venera/theme/miuix/miuix_search_pull_geometry.dart';
import 'package:venera/theme/miuix/miuix_motion_coordinator.dart';
import 'package:venera/utils/app_links.dart';
import 'package:venera/utils/ext.dart';
import 'package:venera/utils/tags_translation.dart';
import 'package:venera/utils/translations.dart';

import 'comic_details_page/comic_page.dart';
import 'comic_source_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.useSharedHero = true});

  /// Whether the toolbar action and this page's field share a Hero flight.
  ///
  /// The global search route now uses a direct field-to-fullscreen expand
  /// transition, so it disables the separate Hero flight to keep one motion
  /// instead of two overlapping interactions.
  final bool useSharedHero;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with WidgetsBindingObserver {
  late final SearchBarController controller;

  late List<String> searchSources;

  String searchTarget = "";

  SearchPageData get currentSearchPageData =>
      ComicSource.find(searchTarget)!.searchPageData!;

  bool aggregatedSearch = false;

  var focusNode = FocusNode();

  Animation<double>? _routeAnimation;
  ModalRoute<dynamic>? _route;
  int _focusGeneration = 0;
  bool _focusRequested = false;
  bool _focusReleased = false;

  /// IME/back coordination. The native predictive-back overlay is enabled
  /// while this page's field owns focus so a system back gesture can dismiss
  /// the search route even with the IME visible. The metrics fallback still
  /// pops the route if an OEM lets the IME consume the first back press.
  bool _backOverlayRequested = false;
  bool _keyboardVisible = false;
  bool _metricsInitialized = false;
  bool _appResumed = true;
  bool _suppressImeBackPop = false;
  bool _predictiveCloseHandled = false;

  /// Coordinator lease for the `globalSearch` transaction handed over by the
  /// pull-down preview.
  MiuixMotionCoordinator? _searchMotion;
  MiuixMotionLease? _searchLease;

  /// Painted progress the handoff started from. The search surface continues
  /// from this value to 1.0 as the route animation advances.
  double _searchHandoffProgress = 0.0;
  Rect _searchSourceRect = Rect.zero;
  Rect _searchDestinationRect = Rect.zero;

  /// Takes over the search transition handed to this route.
  ///
  /// Reading the route-scoped handoff lets the coordinator drop the frozen
  /// preview when the route finishes, while both stages keep the same
  /// transaction id and painted progress.
  void _attachSearchHandoff() {
    if (_searchLease != null) return;
    final token = MiuixSearchHandoff.maybeOf(context);
    if (token == null) return;
    final coordinator = token.coordinator;
    final lease = coordinator.begin(
      channel: MiuixMotionChannel.globalSearch,
      owner: this,
      initialProgress: token.progress,
      targetProgress: 1.0,
      source: MiuixMotionSource.hero,
      transactionId: token.transactionId,
    );
    // Publish the handoff progress immediately so the surface renders at the
    // exact frame the preview froze on, before the first route tick arrives.
    coordinator.updateDirect(lease, token.progress);
    _searchMotion = coordinator;
    _searchLease = lease;
    _searchHandoffProgress = token.progress.clamp(0.0, 1.0).toDouble();
    _searchSourceRect = token.sourceRect;
    _searchDestinationRect = token.destinationRect;
  }

  /// Commits or cancels the search transaction once the route settles.
  void _settleSearchLease({required bool committed}) {
    final lease = _searchLease;
    if (lease == null) return;
    _searchLease = null;
    if (committed) {
      lease.commit();
    } else {
      lease.cancel();
    }
    lease.release();
  }

  var options = <String>[];

  void update() {
    setState(() {});
  }

  void search([String? text]) {
    if (aggregatedSearch) {
      context
          .to(() => AggregatedSearchPage(keyword: text ?? controller.text))
          .then((_) => update());
    } else {
      context
          .to(
            () => SearchResultPage(
              text: text ?? controller.text,
              sourceKey: searchTarget,
              options: options,
            ),
          )
          .then((_) => update());
    }
  }

  var suggestions = <Pair<String, TranslationType>>[];

  bool canHandleUrl(String text) {
    if (!text.isURL) return false;
    for (var source in ComicSource.all()) {
      if (source.linkHandler != null) {
        var uri = Uri.parse(text);
        if (source.linkHandler!.domains.contains(uri.host)) {
          return true;
        }
      }
    }
    return false;
  }

  void findSuggestions() {
    var text = controller.text.split(" ").last;
    var suggestions = this.suggestions;

    suggestions.clear();

    if (canHandleUrl(controller.text)) {
      suggestions.add(Pair("**URL**", TranslationType.other));
    } else {
      var text = controller.text;

      for (var comicSource in ComicSource.all()) {
        if (comicSource.idMatcher?.hasMatch(text) ?? false) {
          suggestions.add(
            Pair("**${comicSource.key}**", TranslationType.other),
          );
        }
      }
    }

    if (!ComicSource.find(searchTarget)!.enableTagsSuggestions) {
      update();
      return;
    }

    bool check(String text, String key, String value) {
      if (text.removeAllBlank == "") {
        return false;
      }
      if (key.length >= text.length && key.substring(0, text.length) == text ||
          (key.contains(" ") &&
              key.split(" ").last.length >= text.length &&
              key.split(" ").last.substring(0, text.length) == text)) {
        return true;
      } else if (value.length >= text.length && value.contains(text)) {
        return true;
      }
      return false;
    }

    void find(Map<String, String> map, TranslationType type) {
      for (var element in map.entries) {
        if (suggestions.length > 100) {
          break;
        }
        if (check(text, element.key, element.value)) {
          suggestions.add(Pair(element.key, type));
        }
      }
    }

    find(TagsTranslation.femaleTags, TranslationType.female);
    find(TagsTranslation.maleTags, TranslationType.male);
    find(TagsTranslation.parodyTags, TranslationType.parody);
    find(TagsTranslation.characterTranslations, TranslationType.character);
    find(TagsTranslation.otherTags, TranslationType.other);
    find(TagsTranslation.mixedTags, TranslationType.mixed);
    find(TagsTranslation.languageTranslations, TranslationType.language);
    find(TagsTranslation.artistTags, TranslationType.artist);
    find(TagsTranslation.groupTags, TranslationType.group);
    find(TagsTranslation.cosplayerTags, TranslationType.cosplayer);
    update();
  }

  @override
  void initState() {
    findSearchSources();
    var defaultSearchTarget = appdata.settings['defaultSearchTarget'];
    if (defaultSearchTarget == "_aggregated_") {
      aggregatedSearch = true;
    } else if (defaultSearchTarget != null &&
        searchSources.contains(defaultSearchTarget)) {
      searchTarget = defaultSearchTarget;
    }
    controller = SearchBarController(onSearch: search);
    appdata.settings.addListener(updateSearchSourcesIfNeeded);
    WidgetsBinding.instance.addObserver(this);
    focusNode.addListener(_handleFocusChanged);
    super.initState();
  }

  @override
  void dispose() {
    _routeAnimation?.removeListener(_handleRouteAnimation);
    _syncBackOverlay(false);
    WidgetsBinding.instance.removeObserver(this);
    focusNode.removeListener(_handleFocusChanged);
    _settleSearchLease(committed: false);
    focusNode.dispose();
    appdata.settings.removeListener(updateSearchSourcesIfNeeded);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_metricsInitialized) {
      _metricsInitialized = true;
      _keyboardVisible = View.of(context).viewInsets.bottom > 0;
    }
    _attachSearchHandoff();
    final route = ModalRoute.of(context);
    _route = route;
    final animation = route?.animation;
    if (!identical(animation, _routeAnimation)) {
      _routeAnimation?.removeListener(_handleRouteAnimation);
      _routeAnimation = animation;
      _focusRequested = false;
      _focusReleased = false;
      animation?.addListener(_handleRouteAnimation);
      // During the first frame of a push the route can still be offstage, where
      // ModalRoute.animation reports an always-complete proxy. Focusing in that
      // window attaches to the FocusNode before the Hero destination is mounted;
      // the flight then removes the field and the keyboard never appears.
      if (animation == null ||
          (animation.isCompleted &&
              animation.status != AnimationStatus.reverse &&
              route?.offstage != true)) {
        _settleSearchLease(committed: true);
        _requestSearchFocus();
        return;
      }
    }
    if (animation != null && animation.status == AnimationStatus.reverse) {
      _settleSearchLease(committed: false);
      _cancelFocusRequest();
    }
    if (ModalRoute.of(context)?.isCurrent == false) {
      _syncBackOverlay(false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (!_appResumed) _syncBackOverlay(false);
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final visible = View.of(context).viewInsets.bottom > 0;
      final wasVisible = _keyboardVisible;
      _keyboardVisible = visible;
      if (visible) {
        _suppressImeBackPop = false;
        return;
      }
      if (!wasVisible ||
          _suppressImeBackPop ||
          !_appResumed ||
          _focusReleased ||
          !focusNode.hasFocus) {
        return;
      }
      final route = ModalRoute.of(context);
      if (route is! AppPageRoute || !route.isCurrent) return;
      final animation = route.animation;
      if (animation != null &&
          (animation.status != AnimationStatus.completed ||
              route.popGestureInProgress)) {
        return;
      }
      // The IME was dismissed by the system back passthrough while the field
      // still owned focus. Return to the previous page immediately instead of
      // leaving SearchPage open behind a hidden keyboard.
      _suppressImeBackPop = true;
      route.navigator?.maybePop();
    });
  }

  void _handleFocusChanged() {
    if (!mounted) return;
    final focused = focusNode.hasFocus;
    final route = _route ?? ModalRoute.of(context);
    final active =
        focused &&
        !_focusReleased &&
        (route == null || route.isCurrent) &&
        (route is! AppPageRoute ||
            route.animation?.status != AnimationStatus.reverse);
    _syncBackOverlay(active);
  }

  void _syncBackOverlay(bool active) {
    if (_backOverlayRequested == active) return;
    _backOverlayRequested = active;
    unawaited(AndroidNativeBridge.setSearchBackOverlay(active));
  }

  void _handleRouteAnimation() {
    final animation = _routeAnimation;
    if (animation == null) return;
    if (animation.status == AnimationStatus.reverse ||
        animation.status == AnimationStatus.dismissed) {
      _settleSearchLease(committed: false);
      _cancelFocusRequest();
      return;
    }
    final route = _route;
    if (route != null && route.popGestureInProgress) {
      if (!_predictiveCloseHandled && animation.value < 0.9995) {
        _predictiveCloseHandled = true;
        // A predictive-back gesture starts collapsing the page before Flutter
        // flips the route status to reverse. Drop focus so the IME slides away
        // with the capsule instead of covering the shrinking animation.
        _cancelFocusRequest();
      }
    } else {
      _predictiveCloseHandled = false;
    }
    final lease = _searchLease;
    if (lease != null && lease.isActive) {
      // One continuous progress: the surface follows the route animation from
      // the handed-off frame up to the settled field, so there is no restart
      // when the page starts sliding in.
      final t = animation.value.clamp(0.0, 1.0).toDouble();
      final progress =
          _searchHandoffProgress + (1.0 - _searchHandoffProgress) * t;
      _searchMotion!.updateDirect(lease, progress);
    }
    _focusReleased = false;
    if (animation.status == AnimationStatus.completed ||
        animation.value >= 1.0) {
      _settleSearchLease(committed: true);
      if (!_focusRequested) _requestSearchFocus();
    }
  }

  /// Invalidates any queued focus/IME work and drops focus while the route is
  /// being dismissed. Rapid open followed by back must never focus the field
  /// or show the keyboard after reverse has begun.
  void _cancelFocusRequest() {
    _syncBackOverlay(false);
    _suppressImeBackPop = true;
    if (_focusReleased) return;
    _focusReleased = true;
    _focusGeneration++;
    _focusRequested = false;
    miuixMotionLog('search.focus', {
      'generation': _focusGeneration,
      'result': 'cancelled',
    });
    focusNode.unfocus();
  }

  bool _isFocusRequestCurrent(int generation) {
    if (!mounted || generation != _focusGeneration) return false;
    final animation = _routeAnimation;
    return animation == null || animation.status != AnimationStatus.reverse;
  }

  void _requestSearchFocus() {
    if (_focusRequested || !mounted) return;
    final animation = _routeAnimation;
    if (animation != null && animation.status == AnimationStatus.reverse) {
      return;
    }
    _focusRequested = true;
    _focusReleased = false;
    final generation = _focusGeneration;
    miuixMotionLog('search.focus', {
      'generation': generation,
      'route': _routeAnimation?.value ?? 1.0,
      'result': 'requested',
    });
    // The search field is wrapped in a Hero. During the flight Flutter removes
    // the destination Hero child from the tree (the shuttle draws the shared
    // surface instead) and mounts a fresh EditableText once the flight ends.
    // Requesting focus before that remount leaves the FocusNode focused while
    // the new EditableText never opens its text input connection. Wait until
    // the animation-complete frame has rebuilt the Hero, then focus the real
    // field and make sure the platform IME is visible.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isFocusRequestCurrent(generation)) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isFocusRequestCurrent(generation)) return;
        if (!focusNode.hasFocus) {
          focusNode.requestFocus();
        }
        _syncBackOverlay(focusNode.hasFocus);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_isFocusRequestCurrent(generation) || !focusNode.hasFocus) {
            return;
          }
          _syncBackOverlay(true);
          SystemChannels.textInput
              .invokeMethod<void>('TextInput.show')
              .then((_) {
                miuixMotionLog('search.keyboard', {
                  'generation': generation,
                  'result': 'shown',
                });
              })
              .catchError((Object error) {
                miuixMotionLog('search.keyboard', {
                  'generation': generation,
                  'result': 'failed',
                });
              });
        });
      });
    });
  }

  void findSearchSources() {
    var all = ComicSource.all()
        .where((e) => e.searchPageData != null)
        .map((e) => e.key)
        .toList();
    var settings = appdata.settings['searchSources'] as List;
    var sources = <String>[];
    for (var source in settings) {
      if (all.contains(source)) {
        sources.add(source);
      }
    }
    searchSources = sources;
    if (!searchSources.contains(searchTarget)) {
      searchTarget = searchSources.firstOrNull ?? "";
    }
  }

  void updateSearchSourcesIfNeeded() {
    var old = searchSources;
    findSearchSources();
    if (old.isEqualTo(searchSources)) {
      return;
    }
    setState(() {});
  }

  void manageSearchSources() {
    showPopUpWidget(App.rootContext, setSearchSourcesWidget());
  }

  Widget buildEmpty() {
    var msg = "No Search Sources".tl;
    msg += '\n';
    VoidCallback onTap;
    if (ComicSource.isEmpty) {
      msg += "Please add some sources".tl;
      onTap = () {
        context.to(() => ComicSourcePage());
      };
    } else {
      msg += "Please check your settings".tl;
      onTap = manageSearchSources;
    }
    return NetworkError(
      message: msg,
      retry: onTap,
      withAppbar: true,
      buttonText: "Manage".tl,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (searchSources.isEmpty) {
      return Stack(
        children: [
          const Positioned.fill(child: _SearchPageBackdrop()),
          Positioned.fill(child: _SearchCloseFade(child: buildEmpty())),
        ],
      );
    }
    final body = NotificationListener<ScrollNotification>(
      onNotification: _handleContentScroll,
      child: SmoothCustomScrollView(
        scrollbarTopPadding: context.padding.top + 56,
        slivers: buildSlivers().toList(),
      ),
    );
    // An upward drag that starts inside the header zone collapses the search
    // state while it follows the finger; releasing below the threshold
    // springs it back, otherwise the route pops.
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const Positioned.fill(child: _SearchPageBackdrop()),
          body,
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: _SearchHeaderDragRegion(
              onExitDrag: _handleExitDrag,
              onDragCancel: _cancelExitDrag,
              onDragEnd: _finishExitDrag,
              onImeDismiss: _dismissIme,
            ),
          ),
        ],
      ),
    );
  }

  /// Closes the keyboard while the exit drag (or any user scroll) runs.
  void _dismissIme() {
    _cancelFocusRequest();
  }

  /// Content drags (both directions) close the keyboard; momentum after the
  /// finger lifts keeps scrolling without stealing focus back.
  bool _handleContentScroll(ScrollNotification notification) {
    _searchContentScrollDismissesIme(notification, _dismissIme);
    return false;
  }

  void _handleExitDrag(double dy) {
    final route = ModalRoute.of(context);
    if (route is! AppPageRoute) return;
    if (!route.isCurrent) return;
    _SearchPageExitDrag.active?.update(dy);
  }

  void _cancelExitDrag() {
    _SearchPageExitDrag.active?.cancel();
  }

  void _finishExitDrag(double dy, double velocity) {
    _SearchPageExitDrag.active?.end(dy, velocity);
  }

  Iterable<Widget> buildSlivers() sync* {
    final handoff = _searchMotion != null;
    yield SliverSearchBar(
      controller: controller,
      onChanged: (s) {
        findSuggestions();
      },
      focusNode: focusNode,
      heroTag: MiuixSharedTags.search,
      heroEnabled: widget.useSharedHero && !handoff,
      motion: _searchMotion,
      handoffSourceRect: _searchSourceRect.width > 0 ? _searchSourceRect : null,
      handoffDestinationRect: _searchDestinationRect.width > 0
          ? _searchDestinationRect
          : null,
    );
    final contentSlivers = <Widget>[];
    if (suggestions.isNotEmpty) {
      contentSlivers.add(buildSuggestions(context));
    } else {
      contentSlivers.add(buildSearchTarget());
      contentSlivers.add(
        SliverAnimatedPaintExtent(
          duration: const Duration(milliseconds: 200),
          child: buildSearchOptions(),
        ),
      );
      contentSlivers.add(_SearchHistory(search));
    }
    final content = MultiSliver(children: contentSlivers);
    yield _SearchPageContentReveal(
      routeAnimation: _routeAnimation,
      baseProgress: _searchHandoffProgress,
      sourceRect: _searchSourceRect,
      destinationRect: _searchDestinationRect,
      child: content,
    );
  }

  Widget buildSearchTarget() {
    var sources = searchSources.map((e) => ComicSource.find(e)!).toList();
    return SliverToBoxAdapter(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Aggregated search fans out across every configured source, so
            // the per-source selector is only meaningful while it is off.
            if (!aggregatedSearch) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.search),
                title: Text("Search in".tl),
                trailing: IconButton(
                  icon: const Icon(Icons.settings),
                  onPressed: manageSearchSources,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: sources.map((e) {
                  return OptionChip(
                    text: e.name,
                    isSelected: searchTarget == e.key,
                    onTap: () {
                      setState(() {
                        searchTarget = e.key;
                        useDefaultOptions();
                      });
                    },
                  );
                }).toList(),
              ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text("Aggregated Search".tl),
              leading: Checkbox(
                value: aggregatedSearch,
                onChanged: (value) {
                  setState(() {
                    aggregatedSearch = value ?? false;
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void useDefaultOptions() {
    final searchOptions = currentSearchPageData.searchOptions ?? [];
    options = searchOptions.map((e) => e.defaultValue).toList();
  }

  Widget buildSearchOptions() {
    if (aggregatedSearch) {
      return const SliverToBoxAdapter(child: SizedBox());
    }

    var children = <Widget>[];

    final searchOptions = currentSearchPageData.searchOptions ?? [];
    if (searchOptions.length != options.length) {
      useDefaultOptions();
    }
    if (searchOptions.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox());
    }
    for (int i = 0; i < searchOptions.length; i++) {
      final option = searchOptions[i];
      children.add(
        SearchOptionWidget(
          option: option,
          value: options[i],
          onChanged: (value) {
            options[i] = value;
            update();
          },
          sourceKey: searchTarget,
        ),
      );
    }

    return SliverToBoxAdapter(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget buildSuggestions(BuildContext context) {
    bool check(String text, String key, String value) {
      if (text.removeAllBlank == "") {
        return false;
      }
      if (key.length >= text.length && key.substring(0, text.length) == text ||
          (key.contains(" ") &&
              key.split(" ").last.length >= text.length &&
              key.split(" ").last.substring(0, text.length) == text)) {
        return true;
      } else if (value.length >= text.length && value.contains(text)) {
        return true;
      }
      return false;
    }

    void onSelected(String text, TranslationType? type) {
      var words = controller.text.split(" ");
      if (words.length >= 2 &&
          check(
            "${words[words.length - 2]} ${words[words.length - 1]}",
            text,
            text.translateTagsToCN,
          )) {
        controller.text = controller.text.replaceLast(
          "${words[words.length - 2]} ${words[words.length - 1]}",
          "",
        );
      } else {
        controller.text = controller.text.replaceLast(
          words[words.length - 1],
          "",
        );
      }
      final source = ComicSource.find(searchTarget);
      String insert;
      if (source?.onTagSuggestionSelected != null) {
        insert = source!.onTagSuggestionSelected!(type?.name ?? '', text);
      } else {
        var t = text;
        if (t.contains(' ')) t = "'$t'";
        insert = type != null ? "${type.name}:$t" : t;
      }
      controller.text += "$insert ";
      suggestions.clear();
      update();
      focusNode.requestFocus();
    }

    bool showMethod = MediaQuery.of(context).size.width < 600;
    bool showTranslation = App.locale.languageCode == "zh";
    Widget buildItem(Pair<String, TranslationType> value) {
      if (value.left == "**URL**") {
        return ListTile(
          leading: const Icon(Icons.link),
          title: Text("Open link".tl),
          subtitle: Text(
            controller.text,
            maxLines: 1,
            overflow: TextOverflow.fade,
          ),
          trailing: const Icon(Icons.arrow_right),
          onTap: () {
            setState(() {
              suggestions.clear();
            });
            handleAppLink(Uri.parse(controller.text));
          },
        );
      }

      if (RegExp(r"^\*\*.*\*\*$").hasMatch(value.left)) {
        var key = value.left.substring(2, value.left.length - 2);
        var comicSource = ComicSource.find(key);
        if (comicSource == null) {
          return const SizedBox();
        }
        return ListTile(
          leading: const Icon(Icons.link),
          title: Text("${"Open comic".tl}: ${comicSource.name}"),
          subtitle: Text(
            controller.text,
            maxLines: 1,
            overflow: TextOverflow.fade,
          ),
          trailing: const Icon(Icons.arrow_right),
          onTap: () {
            context.to(() => ComicPage(sourceKey: key, id: controller.text));
          },
        );
      }

      var subTitle = TagsTranslation.translationTagWithNamespace(
        value.left,
        value.right.name,
      );
      return ListTile(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Expanded(child: Text(value.left)),
            if (!showMethod) const SizedBox(width: 12),
            if (!showMethod && showTranslation)
              Text(
                subTitle,
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
          ],
        ),
        subtitle: (showMethod && showTranslation) ? Text(subTitle) : null,
        trailing: Text(value.right.name, style: const TextStyle(fontSize: 13)),
        onTap: () => onSelected(value.left, value.right),
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: ListTile(
            leading: const Icon(Icons.hub_outlined),
            title: Text("Suggestions".tl),
            trailing: Tooltip(
              message: "Clear".tl,
              child: IconButton(
                icon: const Icon(Icons.delete_sweep_outlined),
                onPressed: () {
                  suggestions.clear();
                  update();
                },
              ),
            ),
          ),
        ),
        SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final suggestion = suggestions[index];
              return _SearchSuggestionReveal(
                key: ValueKey(_suggestionKeyOf(suggestion)),
                index: index,
                child: buildItem(suggestion),
              );
            },
            findChildIndexCallback: (key) {
              if (key is! ValueKey<String>) return null;
              final index = suggestions.indexWhere(
                (suggestion) => _suggestionKeyOf(suggestion) == key.value,
              );
              return index < 0 ? null : index;
            },
            childCount: suggestions.length,
          ),
        ),
      ],
    );
  }
}

/// Stable business key for a suggestion row: type + text. Index-based keys
/// would restart the reveal animation for every existing row whenever typing
/// inserts or removes a suggestion above it.
String _suggestionKeyOf(Pair<String, TranslationType> suggestion) =>
    'suggestion-${suggestion.right.name}-${suggestion.left}';

class _SearchSuggestionReveal extends StatelessWidget {
  const _SearchSuggestionReveal({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  /// At most this many rows stagger their reveal; the rest appear without a
  /// per-item animation so fast typing never spawns dozens of controllers.
  static const int _staggerLimit = 5;

  @override
  Widget build(BuildContext context) {
    if (MiuixMotion.reduceMotionOf(context) || index >= _staggerLimit) {
      return child;
    }
    final duration = Duration(
      milliseconds: 160 + (index.clamp(0, 4).toInt() * 20),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: duration,
      curve: MiuixMotion.standard,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 6),
          child: child,
        ),
      ),
    );
  }
}

class SearchOptionWidget extends StatelessWidget {
  const SearchOptionWidget({
    super.key,
    required this.option,
    required this.value,
    required this.onChanged,
    required this.sourceKey,
  });

  final SearchOptions option;

  final String value;

  final void Function(String) onChanged;

  final String sourceKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(option.label.ts(sourceKey)),
        ),
        if (option.type == 'select')
          Wrap(
            runSpacing: 8,
            spacing: 8,
            children: option.options.entries.map((e) {
              return OptionChip(
                text: e.value.ts(sourceKey),
                isSelected: value == e.key,
                onTap: () {
                  onChanged(e.key);
                },
              );
            }).toList(),
          ),
        if (option.type == 'multi-select')
          Wrap(
            runSpacing: 8,
            spacing: 8,
            children: option.options.entries.map((e) {
              return OptionChip(
                text: e.value.ts(sourceKey),
                isSelected: (jsonDecode(value) as List).contains(e.key),
                onTap: () {
                  var list = jsonDecode(value) as List;
                  if (list.contains(e.key)) {
                    list.remove(e.key);
                  } else {
                    list.add(e.key);
                  }
                  onChanged(jsonEncode(list));
                },
              );
            }).toList(),
          ),
        if (option.type == 'dropdown')
          Select(
            current: option.options[value],
            values: option.options.values.toList(),
            onTap: (index) {
              onChanged(option.options.keys.elementAt(index));
            },
            minWidth: 96,
          ),
      ],
    );
  }
}

class _SearchHistory extends StatefulWidget {
  const _SearchHistory(this.search);

  final void Function(String) search;

  @override
  State<_SearchHistory> createState() => _SearchHistoryState();
}

class _SearchHistoryState extends State<_SearchHistory> {
  @override
  Widget build(BuildContext context) {
    return SliverList(
      delegate: SliverChildBuilderDelegate((context, index) {
        if (index == 0) {
          return const SizedBox(height: 16);
        }
        if (index == 1) {
          return ListTile(
            leading: const Icon(Icons.history),
            contentPadding: EdgeInsets.zero,
            title: Text("Search History".tl),
            trailing: Flyout(
              flyoutBuilder: (context) {
                return FlyoutContent(
                  title: "Clear Search History".tl,
                  actions: [
                    FilledButton(
                      child: Text("Clear".tl),
                      onPressed: () {
                        appdata.clearSearchHistory();
                        context.pop();
                        setState(() {});
                      },
                    ),
                  ],
                );
              },
              child: Builder(
                builder: (context) {
                  return Tooltip(
                    message: "Clear".tl,
                    child: IconButton(
                      icon: const Icon(Icons.delete_sweep_outlined),
                      onPressed: () {
                        context.findAncestorStateOfType<FlyoutState>()!.show();
                      },
                    ),
                  );
                },
              ),
            ),
          );
        }
        return buildItem(index - 2);
      }, childCount: 2 + appdata.searchHistory.length),
    ).sliverPaddingHorizontal(16);
  }

  Widget buildItem(int index) {
    void showMenu(Offset offset) {
      showMenuX(context, offset, [
        MenuEntry(
          icon: Icons.copy,
          text: 'Copy'.tl,
          onClick: () {
            Clipboard.setData(
              ClipboardData(text: appdata.searchHistory[index]),
            );
          },
        ),
        MenuEntry(
          icon: Icons.delete,
          text: 'Delete'.tl,
          onClick: () {
            appdata.removeSearchHistory(appdata.searchHistory[index]);
            appdata.saveData();
            setState(() {});
          },
        ),
      ]);
    }

    return Builder(
      builder: (context) {
        return InkWell(
          onTap: () {
            widget.search(appdata.searchHistory[index]);
          },
          onLongPress: () {
            var renderBox = context.findRenderObject() as RenderBox;
            var offset = renderBox.localToGlobal(Offset.zero);
            showMenu(
              Offset(
                offset.dx + renderBox.size.width / 2 - 121,
                offset.dy + renderBox.size.height - 8,
              ),
            );
          },
          onSecondaryTapUp: (details) {
            showMenu(details.globalPosition);
          },
          child: Container(
            decoration: BoxDecoration(
              // color: context.colorScheme.surfaceContainer,
              border: Border(
                left: BorderSide(
                  color: context.colorScheme.outlineVariant,
                  width: 2,
                ),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(appdata.searchHistory[index], style: ts.s14),
          ),
        ).paddingBottom(8).paddingHorizontal(4);
      },
    );
  }
}

/// Fades the no-sources state during the reverse morph. It covers the
/// NetworkError surface, which is drawn as its own opaque page.
class _SearchCloseFade extends StatelessWidget {
  const _SearchCloseFade({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = MiuixSearchTransitionScope.maybeOf(context);
    if (scope == null || !scope.closeMorph) return child;
    return IgnorePointer(
      child: Opacity(
        opacity: scope.progress.clamp(0.0, 1.0).toDouble(),
        child: child,
      ),
    );
  }
}

/// Full-page search surface behind the header and sliver content.
///
/// During the reverse morph it fades from the normal scaffold surface to
/// transparent so the previous page is revealed while the capsule shrinks
/// back into the toolbar search button.
class _SearchPageBackdrop extends StatelessWidget {
  const _SearchPageBackdrop();

  @override
  Widget build(BuildContext context) {
    final scope = MiuixSearchTransitionScope.maybeOf(context);
    final base = Theme.of(context).scaffoldBackgroundColor;
    final closeMorph = scope?.closeMorph ?? false;
    final progress = closeMorph
        ? scope!.progress.clamp(0.0, 1.0).toDouble()
        : 1.0;
    return IgnorePointer(
      child: ColoredBox(
        key: const ValueKey('miuix_search_backdrop'),
        color: closeMorph ? base.withValues(alpha: progress) : base,
      ),
    );
  }
}

/// Sliver content below the search field.
///
/// Opening keeps the pull-handoff reveal driven by the route animation.
/// Closing switches to the transition-owned progress so every row fades out
/// with the same finger-following value as the shrinking search capsule.
class _SearchPageContentReveal extends StatelessWidget {
  const _SearchPageContentReveal({
    required this.routeAnimation,
    required this.baseProgress,
    required this.sourceRect,
    required this.destinationRect,
    required this.child,
  });

  final Animation<double>? routeAnimation;
  final double baseProgress;
  final Rect sourceRect;
  final Rect destinationRect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = MiuixSearchTransitionScope.maybeOf(context);
    if (scope != null && scope.closeMorph) {
      final opacity = scope.progress.clamp(0.0, 1.0).toDouble();
      return SliverOpacity(
        key: const ValueKey('miuix_search_closing_content'),
        opacity: opacity,
        sliver: child,
      );
    }
    final animation = routeAnimation;
    if (animation == null) return child;
    // The field above is one continuous surface; the rest of the search page
    // reveals on the route progress (not on a paginated threshold) so no
    // content is destroyed/recreated halfway through the push. The child
    // slivers are built once and only the sliver wrappers update per frame.
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value.clamp(0.0, 1.0).toDouble();
        // A pull handoff already painted part of the search surface before
        // this route existed. Reveal the content from that same progress so
        // the field and the slivers below it merge continuously instead of
        // restarting the fade when the route animation begins at zero.
        final base = baseProgress.clamp(0.0, 1.0).toDouble();
        final progress = (base + (1.0 - base) * t).clamp(0.0, 1.0).toDouble();
        final geometry = MiuixSearchPullGeometry.forContent(
          progress: progress,
          sourceRect: sourceRect,
          destinationRect: destinationRect,
        );
        return SliverOpacity(
          opacity: geometry.contentOpacity.clamp(0.0, 1.0).toDouble(),
          sliver: SliverPadding(
            // Preview content fades upward while hidden, but a sliver padding
            // cannot be negative; the search page content can settle in place.
            padding: EdgeInsets.only(
              top: geometry.contentOffset > 0 ? geometry.contentOffset : 0.0,
            ),
            sliver: child!,
          ),
        );
      },
    );
  }
}

/// User-driven scroll on the search page dismisses the keyboard.
///
/// Only real drags count: ballistic continuation of a finished gesture keeps
/// scrolling the suggestions without killing focus, matching system apps.
bool _searchContentScrollDismissesIme(
  ScrollNotification notification,
  void Function() onDismiss,
) {
  if (notification.depth != 0) return false;
  DragUpdateDetails? drag;
  if (notification is ScrollUpdateNotification) {
    drag = notification.dragDetails;
  } else if (notification is OverscrollNotification) {
    drag = notification.dragDetails;
  } else if (notification is ScrollStartNotification) {
    if (notification.dragDetails != null) onDismiss();
    return false;
  }
  if (drag != null && drag.delta.dy.abs() >= 0.5) onDismiss();
  return false;
}

/// Raw-pointer vertical drag region stacked over the search page header.
///
/// It claims only downward-to-upward drags that start in the top band
/// (status bar padding plus the search bar row), so list scrolling, chips and
/// buttons below keep every other gesture. The drag drives the route's
/// predictive-back gesture API directly: the shared Hero follows the route
/// controller, so the search field shrinks back into the source circle with
/// the finger.
class _SearchHeaderDragRegion extends StatefulWidget {
  const _SearchHeaderDragRegion({
    required this.onExitDrag,
    required this.onDragEnd,
    required this.onDragCancel,
    required this.onImeDismiss,
  });

  final void Function(double dy) onExitDrag;

  final void Function(double dy, double velocity) onDragEnd;

  final VoidCallback onDragCancel;

  final VoidCallback onImeDismiss;

  @override
  State<_SearchHeaderDragRegion> createState() =>
      _SearchHeaderDragRegionState();
}

class _SearchHeaderDragRegionState extends State<_SearchHeaderDragRegion> {
  int? _pointer;
  double _dy = 0.0;
  double _velocity = 0.0;
  Duration? _lastAt;
  bool _armed = false;

  void _handlePointerDown(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _dy = 0.0;
    _velocity = 0.0;
    _lastAt = null;
    _armed = false;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    if (!_armed) {
      // Arm only on a clearly upward intent; a downward move in the header
      // band must keep working as an overscroll pull for the page behind.
      if (event.delta.dy >= 0) {
        if (_dy > 0.0) {
          _dy = 0.0;
        }
        return;
      }
      if (event.delta.dy > -6.0) return;
      _armed = true;
      widget.onImeDismiss();
      _SearchPageExitDrag.begin(context);
    }
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    final lastAt = _lastAt;
    if (lastAt != null) {
      final dt = (now - lastAt).inMicroseconds / 1000000.0;
      if (dt > 0.0001 && dt < 0.25) {
        final instant = -event.delta.dy / dt;
        _velocity = (instant * 0.4 + _velocity * 0.6).clamp(-8000.0, 8000.0);
      }
    }
    _lastAt = now;
    _dy += -event.delta.dy;
    widget.onExitDrag(_dy);
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (!_armed) return;
    _armed = false;
    widget.onDragEnd(_dy, _velocity);
    _dy = 0.0;
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (!_armed) return;
    _armed = false;
    widget.onDragCancel();
    _dy = 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final height = top + 56.0;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerUp,
      onPointerCancel: _handlePointerCancel,
      child: SizedBox(height: height, width: double.infinity),
    );
  }
}

/// Drag-exit session bound to the live search route.
///
/// The route's gesture API is reused so the transition, the shared Hero and
/// the settle spring all follow one [MiuixMotionTrack].
class _SearchPageExitDrag {
  _SearchPageExitDrag._(this._route, this._navigator, this._startProgress);

  final AppPageRoute<dynamic> _route;

  final NavigatorState _navigator;

  /// Route progress when this drag started. A second drag can interrupt a
  /// cancelled drag's spring while it is still partway closed, so travel must
  /// continue from the painted progress instead of assuming a full-open page.
  final double _startProgress;

  static _SearchPageExitDrag? active;

  /// Upward distance (px) that maps the exit drag to the full collapse.
  static const double exitDistance = 140.0;

  static void begin(BuildContext context) {
    if (active != null) return;
    final route = ModalRoute.of(context);
    if (route is! AppPageRoute || !route.isCurrent) return;
    final navigator = Navigator.of(context);
    final start = (route.animation?.value ?? 1.0).clamp(0.02, 1.0).toDouble();
    active = _SearchPageExitDrag._(route, navigator, start);
    route.handleStartBackGesture(progress: start);
  }

  /// [dy] is the upward distance travelled so far (px, >= 0).
  void update(double dy) {
    final route = _route;
    if (!route.isCurrent) {
      active = null;
      return;
    }
    // Keep a sliver of progress while dragging: letting the controller reach
    // exactly 0 mid-drag would mark the route dismissed before the commit pop
    // runs and the spring settle would finalize it a second time. The commit
    // spring still takes it to 0 on release.
    final progress = (_startProgress - dy / _SearchPageExitDrag.exitDistance)
        .clamp(0.02, 1.0);
    route.handleUpdateBackGestureProgress(progress: progress);
  }

  void end(double dy, double velocity) {
    active = null;
    final route = _route;
    if (!route.isCurrent) {
      _navigator.didStopUserGesture();
      return;
    }
    final progress = (_startProgress - dy / _SearchPageExitDrag.exitDistance)
        .clamp(0.02, 1.0);
    final commit = progress <= 0.45 || velocity >= 900.0;
    if (commit) {
      route.handleCommitBackGesture();
    } else {
      route.handleCancelBackGesture();
    }
  }

  void cancel() {
    active = null;
    final route = _route;
    if (!route.isCurrent) {
      _navigator.didStopUserGesture();
      return;
    }
    route.handleCancelBackGesture();
  }
}
