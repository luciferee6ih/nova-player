// The v2 "Client" tab: online music next to the offline library.
//
// Top bar: source switch (YouTube Music / Spotify), search and mood chips.
// Sections: search / mood results, Top of the week (weekly stars), trending
// from the NOVA Worker, YouTube Music picks or the user's Spotify liked
// songs. Worker sections hide when NOVA_API_BASE is empty. Every row plays
// through the app's own queue (client_playback.dart).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/presentation/weekly_star_button.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/widgets/common/app_refresh_indicator.dart';

import '../data/models/client_models.dart';
import '../playback/client_playback.dart';
import '../providers/client_providers.dart';
import '../providers/spotify_connect_providers.dart';
import '../trending/trending_providers.dart';
import '../trending/trending_repository.dart';
import 'client_widgets.dart';
import 'spotify_connect_page.dart';

/// How many Top-of-the-week rows the tab shows before "See all".
const int kClientTopWeekPreview = 5;

/// Liked songs of the signed-in Spotify user (empty when signed out).
final spotifyLikedProvider = FutureProvider<List<ClientTrack>>((ref) {
  if (!ref.watch(spotifyConnectProvider.select((s) => s.connected))) {
    return const [];
  }
  return ref.watch(catalogRepositoryProvider).spotifyLikedSongs();
}, retry: (count, error) => null);

/// The mood chips: label and the YouTube Music query behind it.
List<(String, String)> _moods(AppLocalizations l10n) => [
  (l10n.moodRelax, 'relaxing music'),
  (l10n.moodEnergize, 'energetic hits'),
  (l10n.moodWorkout, 'workout music'),
  (l10n.moodFocus, 'focus music'),
  (l10n.moodSleep, 'sleep music'),
  (l10n.moodSad, 'sad songs'),
];

class ClientHomeTab extends ConsumerStatefulWidget {
  const ClientHomeTab({super.key});

  @override
  ConsumerState<ClientHomeTab> createState() => _ClientHomeTabState();
}

class _ClientHomeTabState extends ConsumerState<ClientHomeTab> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  int? _mood;

  /// Key of the row whose stream is being resolved (spinner on it).
  String? _loadingKey;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onQuery(String q) {
    setState(() => _mood = null);
    ref.read(searchQueryProvider.notifier).set(q);
  }

  void _onMood(int index, String query) {
    AppHaptics.selection();
    final same = _mood == index;
    _search.clear();
    setState(() => _mood = same ? null : index);
    ref.read(searchQueryProvider.notifier).set(same ? '' : query);
  }

  void _push(Widget page) {
    AppHaptics.light();
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Future<void> _play(
    String key,
    String title,
    Future<ClientPlayResult> Function() start,
  ) async {
    if (_loadingKey != null) return;
    AppHaptics.light();
    setState(() => _loadingKey = key);
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    ClientPlayResult result;
    try {
      result = await start();
    } catch (_) {
      result = ClientPlayResult.notPlayable;
    }
    if (!mounted) return;
    setState(() => _loadingKey = null);
    final message = switch (result) {
      ClientPlayResult.played => null,
      ClientPlayResult.offline => l10n.offlineClientNeedsConnection,
      ClientPlayResult.notPlayable => l10n.clientNotPlayable(title),
    };
    if (message != null) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
        );
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(topWeekProvider);
    ref.invalidate(trendingProvider);
    ref.invalidate(feedProvider);
    ref.invalidate(spotifyLikedProvider);
    ref.invalidate(searchResultsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final filter = ref.watch(sourceFilterProvider);
    final spotify = filter == SourceFilter.spotify;
    final query = ref.watch(searchQueryProvider).trim();
    final offline = ref.watch(clientOfflineProvider);
    final starsOn = ref.watch(starsEnabledProvider);
    final trendingOn = ref.watch(trendingRepositoryProvider) != null;
    final playingId = ref.watch(
      playbackProvider.select((s) => OnlineStreamHook.videoIdOf(s.currentSong)),
    );
    final playingPath = ref.watch(
      playbackProvider.select((s) => s.currentSong?.path),
    );
    final moods = _moods(l10n);
    final top = MediaQuery.paddingOf(context).top;

    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(20, top + 12, 12, 0),
          child: _ClientTitleBar(
            onAccount: () => _push(const SpotifyConnectPage()),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: ClientSourceSwitch(
            labels: [l10n.clientSourceYtm, l10n.sourceSpotify],
            icons: const [LucideIcons.circlePlay, LucideIcons.music2],
            selected: spotify ? 1 : 0,
            onSelected: (i) {
              AppHaptics.selection();
              ref
                  .read(sourceFilterProvider.notifier)
                  .set(i == 1 ? SourceFilter.spotify : SourceFilter.youtube);
            },
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: _SearchField(
            controller: _search,
            focusNode: _searchFocus,
            hint: l10n.clientSearchHint,
            onChanged: _onQuery,
            onClear: () {
              _search.clear();
              _onQuery('');
            },
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            itemCount: moods.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) => ClientChip(
              key: ValueKey('client_mood_$i'),
              label: moods[i].$1,
              selected: _mood == i,
              onTap: () => _onMood(i, moods[i].$2),
            ),
          ),
        ),
      ),
      if (offline)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ClientInlineMessage(
              icon: LucideIcons.wifiOff,
              text: l10n.offlineClientNeedsConnection,
            ),
          ),
        ),
    ];

    if (query.isNotEmpty) {
      slivers.addAll(
        _resultsSlivers(
          l10n,
          _mood != null ? moods[_mood!].$1 : query,
          playingId,
        ),
      );
    } else {
      if (spotify) slivers.addAll(_spotifySlivers(l10n, playingId));
      if (starsOn) {
        slivers.addAll(_topWeekSlivers(l10n, playingId, playingPath));
      }
      if (trendingOn) slivers.addAll(_trendingSlivers(l10n));
      if (!spotify) slivers.addAll(_forYouSlivers(l10n, playingId));
    }
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 200)));

    return Material(
      type: MaterialType.transparency,
      child: AppRefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: NovaScrollPhysics(),
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: slivers,
        ),
      ),
    );
  }

  // ---- Search / mood results ----------------------------------------------

  List<Widget> _resultsSlivers(
    AppLocalizations l10n,
    String label,
    String? playingId,
  ) {
    final async = ref.watch(searchResultsProvider);
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        title: l10n.clientResultsFor(label),
        icon: LucideIcons.search,
      ),
    );
    if (async.hasValue) {
      final tracks = async.value!.tracks;
      if (tracks.isEmpty && !async.isLoading) {
        return [
          header,
          SliverToBoxAdapter(
            child: ClientInlineMessage(
              icon: LucideIcons.searchX,
              text: l10n.onlineNoResults,
            ),
          ),
        ];
      }
      if (tracks.isNotEmpty) {
        return [header, _trackList(tracks, playingId, 'search')];
      }
    }
    if (async.hasError) {
      return [
        header,
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: l10n.onlineLoadFailed,
            action: l10n.retry,
            onAction: () => ref.invalidate(searchResultsProvider),
          ),
        ),
      ];
    }
    return [header, const SliverToBoxAdapter(child: ClientRowsSkeleton())];
  }

  SliverList _trackList(
    List<ClientTrack> tracks,
    String? playingId,
    String scope,
  ) {
    return SliverList.builder(
      itemCount: tracks.length,
      itemBuilder: (context, i) {
        final t = tracks[i];
        final key = '$scope:${t.key}';
        final star = starTrackForClientTrack(t);
        return ClientTrackRow(
          key: ValueKey(key),
          title: t.title,
          subtitle: t.artistLine,
          artworkUrl: t.artworkUrl,
          loading: _loadingKey == key,
          playing: t.ytVideoId != null && t.ytVideoId == playingId,
          trailing: star == null
              ? null
              : WeeklyStarButton(track: star, size: 19, dimension: 40),
          onTap: () => _play(
            key,
            t.title,
            () => ref.read(clientPlaybackProvider).playTracks(tracks, i),
          ),
        );
      },
    );
  }

  // ---- Spotify ------------------------------------------------------------

  List<Widget> _spotifySlivers(AppLocalizations l10n, String? playingId) {
    final connected = ref.watch(
      spotifyConnectProvider.select((s) => s.connected),
    );
    if (!connected) {
      return [
        SliverToBoxAdapter(
          child: _SpotifyConnectCard(
            onConnect: () => _push(const SpotifyConnectPage()),
          ),
        ),
      ];
    }
    final async = ref.watch(spotifyLikedProvider);
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        title: l10n.clientSpotifyLiked,
        icon: LucideIcons.heart,
      ),
    );
    if (async.hasValue) {
      return [header, _trackList(async.value!, playingId, 'liked')];
    }
    if (async.hasError) {
      return [
        header,
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: l10n.onlineLoadFailed,
            action: l10n.retry,
            onAction: () => ref.invalidate(spotifyLikedProvider),
          ),
        ),
      ];
    }
    return [header, const SliverToBoxAdapter(child: ClientRowsSkeleton())];
  }

  // ---- Top of the week ----------------------------------------------------

  List<Widget> _topWeekSlivers(
    AppLocalizations l10n,
    String? playingId,
    String? playingPath,
  ) {
    final async = ref.watch(topWeekProvider);
    // Keeps the lc: -> local file index warm while the section shows.
    ref.watch(localStarIndexProvider);
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        key: const ValueKey('client_top_week_header'),
        title: l10n.topWeekTitle,
        subtitle: l10n.topWeekResets,
        icon: Icons.auto_awesome,
        iconColor: kWeeklyStarColor,
        action: l10n.clientSeeAll,
        onAction: () => _push(const TopWeekScreen()),
      ),
    );
    final week = async.value;
    if (week != null) {
      if (week.items.isEmpty) {
        return [
          header,
          SliverToBoxAdapter(
            child: ClientInlineMessage(
              icon: Icons.auto_awesome_outlined,
              text: l10n.topWeekEmptyDesc,
            ),
          ),
        ];
      }
      final items = week.items.take(kClientTopWeekPreview).toList();
      final locals = <String, Song?>{
        for (final i in items)
          if (i.trackId.startsWith('lc:'))
            i.trackId: localSongForStarIdW(ref, i.trackId),
      };
      List<ClientQueueEntry> entries() => [
        for (final i in items)
          locals[i.trackId] != null
              ? ClientQueueEntry.local(locals[i.trackId]!)
              : ClientQueueEntry.online(trackForTopWeek(i)),
      ];
      return [
        header,
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            final local = locals[item.trackId];
            final key = 'top:${item.trackId}';
            final ytId = item.trackId.startsWith('yt:')
                ? item.trackId.substring(3)
                : null;
            return ClientTrackRow(
              key: ValueKey(key),
              rank: item.rank,
              title: item.title,
              subtitle: item.artist.isEmpty
                  ? l10n.topWeekStarsCount(item.stars)
                  : '${item.artist} · ${l10n.topWeekStarsCount(item.stars)}',
              artworkUrl: item.artwork,
              artworkPath: local?.artPath,
              badge: local != null ? l10n.clientOnYourPhone : null,
              loading: _loadingKey == key,
              playing:
                  (ytId != null && ytId == playingId) ||
                  (local != null && local.path == playingPath),
              trailing: WeeklyStarButton(
                track: item.toStarTrack(),
                size: 19,
                dimension: 40,
              ),
              onTap: () => _play(
                key,
                item.title,
                () => ref.read(clientPlaybackProvider).play(entries(), index),
              ),
            );
          },
        ),
      ];
    }
    if (async.hasError) {
      return [
        header,
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: l10n.topWeekError,
            action: l10n.retry,
            onAction: () => ref.invalidate(topWeekProvider),
          ),
        ),
      ];
    }
    return [
      header,
      const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 3)),
    ];
  }

  // ---- Trending (Worker) --------------------------------------------------

  List<Widget> _trendingSlivers(AppLocalizations l10n) {
    final region = ref.watch(trendingRegionProvider);
    final async = ref.watch(trendingProvider);
    final regions = [
      (TrendingRegion.iran, l10n.clientTrendingIran),
      (TrendingRegion.global, l10n.clientTrendingGlobal),
      (TrendingRegion.remix, l10n.clientTrendingRemix),
    ];
    final header = SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClientSectionHeader(
            title: l10n.clientTrendingTitle,
            icon: LucideIcons.trendingUp,
          ),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: regions.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) => ClientChip(
                label: regions[i].$2,
                selected: regions[i].$1 == region,
                onTap: () {
                  AppHaptics.selection();
                  ref.read(trendingRegionProvider.notifier).set(regions[i].$1);
                },
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
    final list = async.value;
    if (list != null && !async.isLoading) {
      final items = list.items.take(10).toList();
      return [
        header,
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, i) {
            final item = items[i];
            final key = 'trend:${region.name}:${item.rank}';
            return ClientTrackRow(
              key: ValueKey(key),
              rank: item.rank,
              title: item.title,
              subtitle: item.artist,
              artworkUrl: item.artwork,
              loading: _loadingKey == key,
              onTap: () => _play(
                key,
                item.title,
                () => ref.read(clientPlaybackProvider).play([
                  for (final t in items)
                    ClientQueueEntry.online(trackForTrending(t)),
                ], i),
              ),
            );
          },
        ),
      ];
    }
    if (async.hasError) {
      final e = async.error;
      return [
        header,
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: e is TrendingException && e.notReady
                ? l10n.clientTrendingNotReady
                : l10n.onlineLoadFailed,
            action: l10n.retry,
            onAction: () => ref.invalidate(trendingProvider),
          ),
        ),
      ];
    }
    return [
      header,
      const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 3)),
    ];
  }

  // ---- YouTube Music picks ------------------------------------------------

  List<Widget> _forYouSlivers(AppLocalizations l10n, String? playingId) {
    final async = ref.watch(feedProvider);
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        title: l10n.onlineForYou,
        icon: LucideIcons.sparkles,
      ),
    );
    if (async.hasValue) {
      final tracks = <ClientTrack>[
        for (final section in async.value!)
          for (final item in section.items)
            if (item is ClientTrack && item.isPlayable) item,
      ].take(12).toList();
      if (tracks.isEmpty) {
        return [
          header,
          SliverToBoxAdapter(
            child: ClientInlineMessage(
              icon: LucideIcons.search,
              text: l10n.clientForYouEmpty,
            ),
          ),
        ];
      }
      return [header, _trackList(tracks, playingId, 'feed')];
    }
    if (async.hasError) {
      return [
        header,
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: async.error is ClientOfflineException
                ? l10n.offlineClientNeedsConnection
                : l10n.onlineLoadFailed,
            action: l10n.retry,
            onAction: () => ref.invalidate(feedProvider),
          ),
        ),
      ];
    }
    return [header, const SliverToBoxAdapter(child: ClientRowsSkeleton())];
  }
}

class _ClientTitleBar extends ConsumerWidget {
  const _ClientTitleBar({required this.onAccount});
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final connected = ref.watch(
      spotifyConnectProvider.select((s) => s.connected),
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            l10n.clientTitle,
            style: AppFonts.jostStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('client_account_button'),
          tooltip: l10n.spotifyConnectTitle,
          onPressed: onAccount,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(LucideIcons.circleUserRound, color: Colors.white),
              if (connected)
                const PositionedDirectional(
                  end: -1,
                  bottom: -1,
                  child: CircleAvatar(
                    radius: 4.5,
                    backgroundColor: kClientGreen,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return TextField(
      key: const ValueKey('client_search_field'),
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppFonts.jostStyle(color: Colors.white, fontSize: 15),
      cursorColor: kClientGreen,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppFonts.jostStyle(color: Colors.white38, fontSize: 15),
        prefixIcon: const Icon(
          LucideIcons.search,
          color: Colors.white54,
          size: 20,
        ),
        suffixIcon: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  onPressed: onClear,
                  icon: const Icon(
                    LucideIcons.x,
                    color: Colors.white54,
                    size: 18,
                  ),
                ),
        ),
        filled: true,
        fillColor: kClientSurface,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(26),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(26),
          borderSide: const BorderSide(color: kClientGreen, width: 1.2),
        ),
      ),
    );
  }
}

class _SpotifyConnectCard extends StatelessWidget {
  const _SpotifyConnectCard({required this.onConnect});
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [kClientGreen.withValues(alpha: 0.28), kClientSurface],
        ),
        border: Border.all(color: kClientGreen.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 18,
                backgroundColor: kClientGreen,
                child: Icon(LucideIcons.music2, color: Colors.black, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.spotifyConnectTitle,
                  style: AppFonts.jostStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            l10n.clientSpotifyConnectDesc,
            style: AppFonts.jostStyle(color: Colors.white70, fontSize: 13.5),
          ),
          const SizedBox(height: 14),
          FilledButton(
            key: const ValueKey('client_spotify_connect'),
            onPressed: onConnect,
            style: FilledButton.styleFrom(
              backgroundColor: kClientGreen,
              foregroundColor: Colors.black,
              shape: const StadiumBorder(),
            ),
            child: Text(
              l10n.authSignInSpotify,
              style: AppFonts.jostStyle(
                color: Colors.black,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
