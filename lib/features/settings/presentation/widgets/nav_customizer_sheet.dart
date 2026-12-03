import 'package:nova_player/core/theme/nova_ink.dart';
import 'package:nova_player/features/client/config/client_gate.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/theme/nova_colors.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

/// Settings > Appearance > Customise bars: glass, labels, blur, tint and
/// corner radius of the offline bar and the Client bar, and the order of
/// the offline tabs. Every change is reported through [onChanged] at once
/// (the bars follow live under the sheet).
class NavCustomizerSheet extends StatefulWidget {
  const NavCustomizerSheet({
    super.key,
    required this.value,
    required this.onChanged,
    this.glassBlocked = false,
  });

  final NavAppearance value;
  final ValueChanged<NavAppearance> onChanged;

  /// Reduce effects is on (or the phone counts as slower): the bars stay
  /// solid whatever the glass switch says, and the sheet says so.
  final bool glassBlocked;

  @override
  State<NavCustomizerSheet> createState() => _NavCustomizerSheetState();
}

class _NavCustomizerSheetState extends State<NavCustomizerSheet> {
  static const Color _spotifyGreen = kNovaGreen;
  late NavAppearance _current;

  /// The tabs listed for reordering (no Client while it is gated off).
  List<OfflineTab> get _shownOrder =>
      visibleOfflineTabs(_current.offlineTabOrder);

  @override
  void initState() {
    super.initState();
    _current = widget.value;
  }

  @override
  void didUpdateWidget(covariant NavCustomizerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _current = widget.value;
    }
  }

  void _emit(NavAppearance next) {
    setState(() => _current = next);
    widget.onChanged(next);
  }

  // The same labels and glyphs as the bar itself ("replay" is the Songs
  // tab there).
  String _tabLabel(AppLocalizations l10n, OfflineTab tab) => switch (tab) {
    OfflineTab.home => l10n.navHome,
    OfflineTab.replay => l10n.songs,
    OfflineTab.library => l10n.navLibrary,
    OfflineTab.client => l10n.navClient,
  };

  IconData _tabIcon(OfflineTab tab) => switch (tab) {
    OfflineTab.home => LucideIcons.house,
    OfflineTab.replay => LucideIcons.music,
    OfflineTab.library => LucideIcons.libraryBig,
    OfflineTab.client => LucideIcons.radioTower,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Theme(
      data: theme.copyWith(
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? NovaInk.fg
                : const Color(0xFF9E9E9E),
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? _spotifyGreen
                : const Color(0xFF2C2C2E),
          ),
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
        sliderTheme: theme.sliderTheme.copyWith(
          activeTrackColor: _spotifyGreen,
          thumbColor: _spotifyGreen,
          inactiveTrackColor: _spotifyGreen.withValues(alpha: 0.24),
          overlayColor: _spotifyGreen.withValues(alpha: 0.16),
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsetsDirectional.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: NovaInk.fg.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SwitchListTile(
                key: const Key('nav_glass_switch'),
                contentPadding: EdgeInsetsDirectional.zero,
                title: Text(l10n.settingsGlassBar),
                subtitle: widget.glassBlocked
                    ? Text(
                        l10n.navbarGlassReduced,
                        key: const Key('nav_glass_blocked_note'),
                      )
                    : null,
                value: _current.glassEnabled,
                onChanged: (v) => _emit(_current.copyWith(glassEnabled: v)),
              ),
              SwitchListTile(
                key: const Key('nav_labels_switch'),
                contentPadding: EdgeInsetsDirectional.zero,
                title: Text(l10n.settingsShowLabels),
                value: _current.showLabels,
                onChanged: (v) => _emit(_current.copyWith(showLabels: v)),
              ),
              const SizedBox(height: 8),
              _SliderRow(
                sliderKey: const Key('nav_blur_slider'),
                label: l10n.settingsBlurStrength,
                valueLabel: _current.blurSigma.toStringAsFixed(0),
                value: _current.blurSigma,
                min: 4.0,
                max: 24.0,
                divisions: 20,
                // Blur and tint only exist on glass.
                onChanged: _current.glassEnabled
                    ? (v) => _emit(_current.copyWith(blurSigma: v))
                    : null,
              ),
              _SliderRow(
                sliderKey: const Key('nav_tint_slider'),
                label: l10n.settingsTintOpacity,
                valueLabel: '${(_current.tintOpacity * 100).round()}%',
                value: _current.tintOpacity,
                min: 0.15,
                max: 0.85,
                divisions: 14,
                onChanged: _current.glassEnabled
                    ? (v) => _emit(_current.copyWith(tintOpacity: v))
                    : null,
              ),
              _SliderRow(
                sliderKey: const Key('nav_radius_slider'),
                label: l10n.settingsCornerRadius,
                valueLabel: _current.cornerRadius.toStringAsFixed(0),
                value: _current.cornerRadius,
                min: 16.0,
                max: 36.0,
                divisions: 20,
                onChanged: (v) => _emit(_current.copyWith(cornerRadius: v)),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.settingsTabOrder,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ReorderableListView.builder(
                key: const Key('nav_tab_reorder_list'),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: _shownOrder.length,
                onReorder: (oldIndex, newIndex) {
                  final shown = List<OfflineTab>.of(_shownOrder);
                  if (oldIndex < 0 || oldIndex >= shown.length) return;
                  if (newIndex > oldIndex) newIndex -= 1;
                  final moved = shown.removeAt(oldIndex);
                  shown.insert(newIndex.clamp(0, shown.length), moved);
                  // A gated-off Client keeps its stored slot at the end.
                  final updated = [
                    ...shown,
                    for (final t in _current.offlineTabOrder)
                      if (!shown.contains(t)) t,
                  ];
                  if (!updated.contains(OfflineTab.client)) return;
                  _emit(_current.copyWith(offlineTabOrder: updated));
                },
                itemBuilder: (context, index) {
                  final tab = _shownOrder[index];
                  return Container(
                    key: ValueKey('offline_tab_${tab.name}'),
                    margin: const EdgeInsetsDirectional.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: NovaInk.fg.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsetsDirectional.only(
                        start: 14,
                        end: 8,
                      ),
                      leading: Icon(
                        _tabIcon(tab),
                        size: 20,
                        color: tab == OfflineTab.client
                            ? _spotifyGreen
                            : NovaInk.fg70,
                      ),
                      title: Text(_tabLabel(l10n, tab)),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsetsDirectional.all(8),
                          child: Icon(Icons.drag_handle_rounded),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.sliderKey,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final Key sliderKey;
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;

  /// Null disables the slider (shown dimmed).
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: enabled ? null : TextStyle(color: NovaInk.fg38),
              ),
            ),
            Text(valueLabel, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        Slider(
          key: sliderKey,
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
