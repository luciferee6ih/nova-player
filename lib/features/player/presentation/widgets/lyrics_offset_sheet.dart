import 'package:flutter/material.dart';
import 'package:nova_player/l10n/app_localizations.dart';

class LyricsOffsetSheet extends StatefulWidget {
  const LyricsOffsetSheet({
    super.key,
    required this.initialOffsetSeconds,
    required this.onChanged,
  });

  final double initialOffsetSeconds;
  final ValueChanged<double> onChanged;

  @override
  State<LyricsOffsetSheet> createState() => _LyricsOffsetSheetState();
}

class _LyricsOffsetSheetState extends State<LyricsOffsetSheet> {
  static const Color _spotifyGreen = Color(0xFF1ED760);
  late double _offset;

  @override
  void initState() {
    super.initState();
    _offset = _snap(widget.initialOffsetSeconds);
  }

  double _snap(double raw) {
    final clamped = raw.clamp(-2.0, 2.0);
    final rounded = (clamped * 10).round() / 10.0;
    return rounded == 0.0 ? 0.0 : rounded;
  }

  void _update(double next) {
    final snapped = _snap(next);
    setState(() => _offset = snapped);
    widget.onChanged(snapped);
  }

  String _formatSigned(double val) {
    final prefix = val > 0 ? '+' : '';
    return '$prefix${val.toStringAsFixed(1)}';
  }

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
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.lyricsOffsetTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('lyrics_offset_reset'),
                    onPressed: () => _update(0.0),
                    child: Text(
                      l10n.lyricsOffsetReset,
                      style: const TextStyle(color: _spotifyGreen),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Center(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    l10n.lyricsOffsetSeconds(_formatSigned(_offset)),
                    key: const Key('lyrics_offset_value'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('lyrics_offset_decrement'),
                      onPressed: () => _update(_offset - 0.1),
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Expanded(
                      child: Slider(
                        key: const Key('lyrics_offset_slider'),
                        value: _offset,
                        min: -2.0,
                        max: 2.0,
                        divisions: 40,
                        onChanged: _update,
                      ),
                    ),
                    IconButton(
                      key: const Key('lyrics_offset_increment'),
                      onPressed: () => _update(_offset + 0.1),
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
