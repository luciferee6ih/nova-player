part of 'android_search_tab.dart';

class _SearchHeader extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onBack;

  const _SearchHeader({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // 1.4: glass back button and the iOS 26 glass search field.
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 16, 6),
      child: Row(
        children: [
          GlassIconButton(
            key: const ValueKey('search_back'),
            icon: Icons.arrow_back_ios_new_rounded,
            iconSize: 19,
            tooltip: l10n.back,
            onPressed: onBack,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GlassSearchField(
              controller: controller,
              focusNode: focusNode,
              hintText: l10n.searchLibraryHint,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              onClear: onClear,
            ),
          ),
        ],
      ),
    );
  }
}

/// Replaces the search field while songs are selected.
class _SelectionBar extends StatelessWidget {
  final int count;
  final VoidCallback onCancel;
  final VoidCallback onSelectAll;
  final VoidCallback onAddToPlaylist;

  const _SelectionBar({
    super.key,
    required this.count,
    required this.onCancel,
    required this.onSelectAll,
    required this.onAddToPlaylist,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 8, 6),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(LucideIcons.x, size: 22),
              color: Colors.white,
              tooltip: l10n.cancel,
              onPressed: onCancel,
            ),
            Expanded(
              child: Text(
                l10n.selectedCount(count),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.jostStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(onPressed: onSelectAll, child: Text(l10n.selectAll)),
            IconButton(
              icon: const Icon(LucideIcons.listPlus, size: 22),
              color: accent,
              tooltip: l10n.addToPlaylists,
              onPressed: onAddToPlaylist,
            ),
          ],
        ),
      ),
    );
  }
}

/// The row of result-kind filters under the search field.
class _KindChips extends StatelessWidget {
  final Map<_SearchKind, int> counts;
  final _SearchKind selected;
  final ValueChanged<_SearchKind> onSelected;

  const _KindChips({
    required this.counts,
    required this.selected,
    required this.onSelected,
  });

  String _label(AppLocalizations l10n, _SearchKind kind) => switch (kind) {
    _SearchKind.all => l10n.searchFilterAll,
    _SearchKind.songs => l10n.songs,
    _SearchKind.artists => l10n.artists,
    _SearchKind.albums => l10n.albums,
    _SearchKind.playlists => l10n.playlists,
    _SearchKind.genres => l10n.genres,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final kinds = counts.keys.toList();
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        itemCount: kinds.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final kind = kinds[index];
          final isSelected = kind == selected;
          final foreground = isSelected ? Colors.black : Colors.white;
          // Solid glass chips (no blur: the row scrolls), the selected one
          // in NOVA green.
          return GlassPressable(
            onTap: isSelected ? null : () => onSelected(kind),
            child: LiquidGlass.capsule(
              shadow: false,
              quality: GlassQuality.solid,
              tint: isSelected ? GlassTokens.accent : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _label(l10n, kind),
                      style: AppFonts.jostStyle(
                        color: foreground,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (kind != _SearchKind.all) ...[
                      const SizedBox(width: 6),
                      Text(
                        '${counts[kind]}',
                        style: AppFonts.jostStyle(
                          color: foreground.withValues(alpha: 0.65),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
