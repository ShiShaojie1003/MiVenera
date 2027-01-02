part of 'components.dart';

/// Lightweight preview shown under the search field while the four main tabs
/// are pulled down.
///
/// This is deliberately built from solid surface colours instead of glass
/// widgets: it is dense content over an already blurred page, so adding
/// refractive glass here would both hurt readability and break the rule
/// against nested glass. The widget is passed as the cached `child` of the
/// pull [ValueListenableBuilder], so dragging never rebuilds its list of
/// sources and history rows.
class _TopPullSearchPreviewContent extends StatelessWidget {
  const _TopPullSearchPreviewContent();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sources = _previewSearchSources();
    final history = appdata.searchHistory.take(3).toList(growable: false);
    final defaultTarget = appdata.settings['defaultSearchTarget'];
    final aggregated = defaultTarget == '_aggregated_';
    final selectedKey = defaultTarget is String && defaultTarget.isNotEmpty
        ? defaultTarget
        : sources.firstOrNull?.key;

    final children = <Widget>[];
    if (aggregated) {
      children.add(
        _previewHeader(
          context,
          icon: Icons.hub_outlined,
          label: "Aggregated Search".tl,
        ),
      );
    } else if (sources.isNotEmpty) {
      children.add(
        _previewHeader(context, icon: Icons.search, label: "Search in".tl),
      );
      children.add(const SizedBox(height: 8));
      children.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final source in sources.take(8))
              _TopPullPreviewChip(
                text: source.name,
                selected: source.key == selectedKey,
              ),
          ],
        ),
      );
    }

    if (history.isNotEmpty) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 12));
      children.add(
        _previewHeader(
          context,
          icon: Icons.history,
          label: "Search History".tl,
        ),
      );
      children.add(const SizedBox(height: 8));
      for (final keyword in history) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: scheme.outlineVariant, width: 2),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(left: 10, top: 2, bottom: 2),
                child: Text(
                  keyword,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    color: scheme.onSurface.withValues(alpha: 0.88),
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    if (children.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      key: const ValueKey('miuix_top_pull_search_content'),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _previewHeader(
    BuildContext context, {
    required IconData icon,
    required String label,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class _TopPullPreviewChip extends StatelessWidget {
  const _TopPullPreviewChip({required this.text, required this.selected});

  final String text;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.62,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? scheme.secondaryContainer
              : scheme.surfaceContainerHighest.withValues(alpha: 0.58),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? scheme.secondaryContainer
                : scheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.25,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? scheme.onSecondaryContainer : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

List<ComicSource> _previewSearchSources() {
  final all = ComicSource.all().where((e) => e.searchPageData != null);
  final settings = appdata.settings['searchSources'];
  if (settings is! List) return const <ComicSource>[];
  final byKey = <String, ComicSource>{
    for (final source in all) source.key: source,
  };
  return <ComicSource>[
    for (final key in settings)
      if (key is String && byKey[key] != null) byKey[key]!,
  ];
}
