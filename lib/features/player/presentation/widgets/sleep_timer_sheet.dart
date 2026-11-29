import 'package:flutter/material.dart';
import 'package:nova_player/l10n/app_localizations.dart';

class SleepTimerSheet extends StatefulWidget {
  const SleepTimerSheet({
    super.key,
    this.isActive = false,
    required this.onSelectDuration,
    required this.onSelectEndOfTrack,
    required this.onCancel,
  });

  final bool isActive;
  final ValueChanged<Duration> onSelectDuration;
  final VoidCallback onSelectEndOfTrack;
  final VoidCallback onCancel;

  @override
  State<SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends State<SleepTimerSheet> {
  static const Color _spotifyGreen = Color(0xFF1ED760);
  static const List<int> _presets = [5, 10, 15, 30, 45, 60];

  bool _showCustom = false;
  double _customMinutes = 25;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Theme(
      data: theme.copyWith(
        sliderTheme: theme.sliderTheme.copyWith(
          activeTrackColor: _spotifyGreen,
          thumbColor: _spotifyGreen,
          inactiveTrackColor: _spotifyGreen.withValues(alpha: 0.24),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsetsDirectional.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                l10n.sleepTimerTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mins in _presets)
                    ActionChip(
                      key: Key('sleep_preset_$mins'),
                      label: Text(l10n.sleepTimerMinutes(mins)),
                      onPressed: () =>
                          widget.onSelectDuration(Duration(minutes: mins)),
                    ),
                  ActionChip(
                    key: const Key('sleep_end_of_track'),
                    label: Text(l10n.sleepTimerEndOfTrack),
                    onPressed: widget.onSelectEndOfTrack,
                  ),
                  ActionChip(
                    key: const Key('sleep_custom_toggle'),
                    backgroundColor: _showCustom ? _spotifyGreen : null,
                    labelStyle: _showCustom
                        ? const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w600,
                          )
                        : null,
                    label: Text(l10n.sleepTimerCustom),
                    onPressed: () => setState(() => _showCustom = !_showCustom),
                  ),
                ],
              ),
              if (_showCustom) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        key: const Key('sleep_custom_slider'),
                        value: _customMinutes,
                        min: 1,
                        max: 120,
                        divisions: 119,
                        onChanged: (v) => setState(() => _customMinutes = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(l10n.sleepTimerMinutes(_customMinutes.round())),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('sleep_custom_confirm'),
                      style: FilledButton.styleFrom(
                        backgroundColor: _spotifyGreen,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () => widget.onSelectDuration(
                        Duration(minutes: _customMinutes.round()),
                      ),
                      child: Text(l10n.sleepTimerSet),
                    ),
                  ],
                ),
              ],
              if (widget.isActive) ...[
                const SizedBox(height: 14),
                OutlinedButton(
                  key: const Key('sleep_cancel_button'),
                  onPressed: widget.onCancel,
                  child: Text(l10n.sleepTimerCancel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
