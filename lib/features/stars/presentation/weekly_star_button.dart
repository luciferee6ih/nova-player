// The weekly star toggle ("Top of the week"). A sparkle rather than a star
// on purpose: Android NOVA already draws Favorites as a star.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/l10n/app_localizations.dart';

import '../data/star_models.dart';
import '../data/stars_repository.dart';
import '../providers/stars_providers.dart';

/// Gold, the same as the #1 rank in NOVA Analyze.
const Color kWeeklyStarColor = Color(0xFFFFD54A);

String weeklyStarErrorText(AppLocalizations l10n, StarsException e) =>
    switch (e.kind) {
      StarsErrorKind.weeklyLimit => l10n.weeklyStarLimit(e.limit ?? 30),
      StarsErrorKind.rateLimited => l10n.weeklyStarRateLimited,
      StarsErrorKind.network => l10n.weeklyStarFailed,
      StarsErrorKind.unauthorized ||
      StarsErrorKind.badRequest ||
      StarsErrorKind.server => l10n.weeklyStarUnavailable,
    };

/// Toggles the star and shows a snack bar when it had to roll back.
Future<void> toggleWeeklyStar(
  BuildContext context,
  WidgetRef ref,
  StarTrack track,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = AppLocalizations.of(context)!;
  final starring = !ref.read(starredProvider).isStarred(track.trackId);
  if (starring) {
    AppHaptics.medium();
  } else {
    AppHaptics.selection();
  }
  final error = await ref.read(starredProvider.notifier).toggle(track);
  if (error == null || messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(weeklyStarErrorText(l10n, error)),
        behavior: SnackBarBehavior.floating,
      ),
    );
}

/// Compact icon button. Renders nothing when NOVA_API_BASE is not set.
class WeeklyStarButton extends ConsumerWidget {
  const WeeklyStarButton({
    super.key,
    required this.track,
    this.size = 22,
    this.dimension = 44,
    this.idleColor,
  });

  final StarTrack track;
  final double size;
  final double dimension;
  final Color? idleColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(starsEnabledProvider)) return const SizedBox.shrink();
    final id = track.trackId;
    ref.read(starredProvider.notifier).ensure(id);
    final (starred, busy) = ref.watch(
      starredProvider.select((s) => (s.isStarred(id), s.isBusy(id))),
    );
    final reduce = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
    );
    final l10n = AppLocalizations.of(context)!;
    final icon = Icon(
      starred ? Icons.auto_awesome : Icons.auto_awesome_outlined,
      key: ValueKey(starred),
      size: size,
      color: starred
          ? kWeeklyStarColor
          : (idleColor ?? Colors.white.withValues(alpha: 0.55)),
    );
    return Semantics(
      toggled: starred,
      child: SizedBox.square(
        dimension: dimension,
        child: IconButton(
          key: const Key('weekly_star_button'),
          tooltip: starred ? l10n.weeklyStarRemove : l10n.weeklyStarAdd,
          padding: EdgeInsets.zero,
          // Ignore taps while the request is in flight; the icon already
          // shows the optimistic state.
          onPressed: busy ? () {} : () => toggleWeeklyStar(context, ref, track),
          icon: reduce
              ? icon
              : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: icon,
                ),
        ),
      ),
    );
  }
}
