// "Top of the week" / "تاپ هفته": the songs NOVA listeners starred most
// since Saturday 00:00 Tehran. Built from the settings page pieces and the
// NOVA Analyze ranking card so it reads like the rest of the app.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/features/analyze/presentation/widgets/analyze_common.dart';
import 'package:nova_player/features/settings/presentation/widgets/settings_widgets.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/widgets/common/app_loading_indicator.dart';
import 'package:nova_player/ui/widgets/common/app_refresh_indicator.dart';
import 'package:nova_player/ui/widgets/common/empty_state_card.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

import 'package:nova_player/features/client/playback/client_playback.dart';

import '../data/star_models.dart';
import '../domain/week_label.dart';
import '../providers/stars_providers.dart';
import 'weekly_star_button.dart';

const List<Color> _rankColors = [
  Color(0xFFFFD54A), // gold
  Color(0xFFD8D8D8), // silver
  Color(0xFFE0A458), // bronze
];

class TopWeekScreen extends ConsumerStatefulWidget {
  const TopWeekScreen({super.key});

  @override
  ConsumerState<TopWeekScreen> createState() => _TopWeekScreenState();
}

class _TopWeekScreenState extends ConsumerState<TopWeekScreen> {
  /// Track id of the row whose stream is being resolved (spinner on it).
  String? _loadingId;

  Future<void> _tap(List<TopWeekItem> items, int index) async {
    final id = items[index].trackId;
    if (_loadingId == id) return;
    setState(() => _loadingId = id);
    await _play(context, ref, items, index);
    if (mounted && _loadingId == id) setState(() => _loadingId = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final async = ref.watch(topWeekProvider);
    final colorScheme = Theme.of(context).colorScheme;

    Widget body;
    if (async.hasValue && async.value != null) {
      final week = async.value!;
      body = AppRefreshIndicator(
        onRefresh: () => ref.read(topWeekProvider.notifier).refresh(),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(
            parent: NovaScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 140),
          itemCount: 1 + (week.items.isEmpty ? 1 : week.items.length),
          itemBuilder: (context, i) {
            if (i == 0) return _WeekHeader(week: week);
            if (week.items.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyStateCard(
                  icon: Icons.auto_awesome_outlined,
                  title: l10n.topWeekEmpty,
                  subtitle: l10n.topWeekEmptyDesc,
                  accentColor: kWeeklyStarColor,
                ),
              );
            }
            final item = week.items[i - 1];
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _TopWeekRow(
                key: ValueKey('top_week_row_${item.trackId}'),
                item: item,
                loading: _loadingId == item.trackId,
                onTap: () => _tap(week.items, i - 1),
              ),
            );
          },
        ),
      );
    } else if (async.hasError) {
      body = Center(
        child: EmptyStateCard(
          icon: LucideIcons.cloudOff,
          title: l10n.topWeekError,
          subtitle: l10n.weeklyStarFailed,
          action: FilledButton(
            onPressed: () {
              AppHaptics.light();
              ref.invalidate(topWeekProvider);
            },
            child: Text(l10n.retry),
          ),
        ),
      );
    } else {
      body = const AppLoadingIndicator();
    }

    return Theme(
      data: settingsTheme(Theme.of(context)),
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
                child: SettingsHeader(
                  title: l10n.topWeekTitle,
                  onBack: () {
                    AppHaptics.light();
                    Navigator.of(context).maybePop();
                  },
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rows play like the Client tab: local copies first, else the stream.
Future<void> _play(
  BuildContext context,
  WidgetRef ref,
  List<TopWeekItem> items,
  int index,
) async {
  AppHaptics.light();
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final result = await ref
      .read(clientPlaybackProvider)
      .playTopWeek(items, index);
  final message = switch (result) {
    ClientPlayResult.played || ClientPlayResult.superseded => null,
    ClientPlayResult.offline => l10n.offlineClientNeedsConnection,
    ClientPlayResult.notPlayable => l10n.clientNotPlayable(items[index].title),
  };
  if (message == null) return;
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}

class _WeekHeader extends StatelessWidget {
  const _WeekHeader({required this.week});
  final TopWeek week;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final lang = Localizations.localeOf(context).languageCode;
    final left = timeLeftInWeek(week.weekEnd, DateTime.now());
    final leftText = left.days > 0
        ? l10n.topWeekDaysLeft(left.days)
        : l10n.topWeekHoursLeft(left.hours);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AnalyzeSectionHeader(
        title: weekRangeLabel(week.weekStart, week.weekEnd, lang),
        subtitle: '$leftText · ${l10n.topWeekResets}',
      ),
    );
  }
}

class _TopWeekRow extends StatelessWidget {
  const _TopWeekRow({
    super.key,
    required this.item,
    required this.onTap,
    this.loading = false,
  });
  final TopWeekItem item;
  final VoidCallback onTap;

  /// Its stream is being resolved: a spinner over the artwork.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rankColor = item.rank >= 1 && item.rank <= 3
        ? _rankColors[item.rank - 1]
        : null;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: loading ? null : onTap,
        child: AnalyzeCard(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 8, 4, 8),
          radius: 16,
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  '${item.rank}',
                  textAlign: TextAlign.center,
                  style: AppFonts.jostStyle(
                    color: rankColor ?? Colors.white.withValues(alpha: 0.4),
                    fontSize: rankColor != null ? 17 : 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox.square(
                dimension: 46,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    OptimizedImage(
                      imageUrl: item.artwork,
                      width: 46,
                      height: 46,
                      cacheWidth: (46 * dpr).round(),
                      cacheHeight: (46 * dpr).round(),
                      borderRadius: BorderRadius.circular(
                        UiUtils.artCorner(11),
                      ),
                    ),
                    if (loading)
                      DecoratedBox(
                        key: const ValueKey('top_week_row_loading'),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(
                            UiUtils.artCorner(11),
                          ),
                        ),
                        child: const Center(
                          child: SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Color(0xFF1ED760),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.jostStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.artist.isEmpty
                          ? l10n.topWeekStarsCount(item.stars)
                          : '${item.artist} · ${l10n.topWeekStarsCount(item.stars)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.jostStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              WeeklyStarButton(
                track: item.toStarTrack(),
                size: 20,
                dimension: 40,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
