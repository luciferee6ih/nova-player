import 'package:flutter/material.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

class NavCustomizerSheet extends StatefulWidget {
  const NavCustomizerSheet({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final NavAppearance value;
  final ValueChanged<NavAppearance> onChanged;

  @override
  State<NavCustomizerSheet> createState() => _NavCustomizerSheetState();
}

class _NavCustomizerSheetState extends State<NavCustomizerSheet> {
  static const Color _spotifyGreen = Color(0xFF1ED760);
  late NavAppearance _current;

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

  String _tabLabel(AppLocalizations l10n, OfflineTab tab) => switch (tab) {
    OfflineTab.home => l10n.navHome,
    OfflineTab.replay => l10n.navReplay,
    OfflineTab.library => l10n.navLibrary,
    OfflineTab.client => l10n.navClient,
  };

  IconData _tabIcon(OfflineTab tab) => switch (tab) {
    OfflineTab.home => Icons.home_rounded,
    OfflineTab.replay => Icons.history_rounded,
    OfflineTab.library => Icons.library_music_rounded,
    OfflineTab.client => Icons.cloud_queue_rounded,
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
                ? Colors.white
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
                    color: Colors.white.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SwitchListTile(
                key: const Key('nav_glass_switch'),
                contentPadding: EdgeInsetsDirectional.zero,
                title: Text(l10n.settingsGlassBar),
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
                onChanged: (v) => _emit(_current.copyWith(blurSigma: v)),
              ),
              _SliderRow(
                sliderKey: const Key('nav_tint_slider'),
                label: l10n.settingsTintOpacity,
                valueLabel: '${(_current.tintOpacity * 100).round()}%',
                value: _current.tintOpacity,
                min: 0.15,
                max: 0.85,
                divisions: 14,
                onChanged: (v) => _emit(_current.copyWith(tintOpacity: v)),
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
                itemCount: _current.offlineTabOrder.length,
                onReorder: (oldIndex, newIndex) {
                  final updated = List<OfflineTab>.of(_current.offlineTabOrder);
                  if (newIndex > oldIndex) newIndex -= 1;
                  final moved = updated.removeAt(oldIndex);
                  updated.insert(newIndex, moved);
                  if (!updated.contains(OfflineTab.client)) return;
                  _emit(_current.copyWith(offlineTabOrder: updated));
                },
                itemBuilder: (context, index) {
                  final tab = _current.offlineTabOrder[index];
                  return Container(
                    key: ValueKey('offline_tab_${tab.name}'),
                    margin: const EdgeInsetsDirectional.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsetsDirectional.only(
                        start: 14,
                        end: 8,
                      ),
                      leading: Icon(_tabIcon(tab), size: 20),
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
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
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
