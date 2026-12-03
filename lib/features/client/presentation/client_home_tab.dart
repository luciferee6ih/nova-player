// The v2 "Client" section: online music next to the offline library. Its
// pages follow the second (Client) bar, see client_navbar.dart:
//
//  * Home: source switch (YouTube Music / Spotify), search and mood chips;
//    search / mood results, Top of the week (weekly stars), trending from
//    the NOVA Worker, YouTube Music picks or the user's Spotify liked songs.
//  * Explore: mood / genre tiles, YouTube Music's moods (their playlists)
//    and the trending tabs.
//  * Radio: a radio from what's playing, from a searched song, or a mood
//    station.
//  * Library: Spotify playlists and liked songs (or the connect card) and
//    the songs starred on this phone.
//  * Search: YouTube Music / Spotify search, songs and playlists.
//
// Worker sections hide when NOVA_API_BASE is empty. Every row plays through
// the app's own queue (client_playback.dart).

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:nova_player/core/glass/glass_components.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/core/providers/navigation_provider.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/features/library/domain/models/models.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/stars/data/star_models.dart';
import 'package:nova_player/features/stars/presentation/top_week_screen.dart';
import 'package:nova_player/features/stars/presentation/weekly_star_button.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/ui/navigation/nav_appearance_provider.dart';
import 'package:nova_player/ui/widgets/common/app_refresh_indicator.dart';

import '../data/models/client_models.dart';
import '../playback/client_playback.dart';
import '../providers/client_nav_provider.dart';
import '../providers/client_pages_providers.dart';
import '../providers/client_providers.dart';
import '../providers/spotify_connect_providers.dart';
import '../trending/trending_providers.dart';
import '../trending/trending_repository.dart';
import 'client_play_feedback.dart';
import 'client_artist_page.dart';
import 'client_playlist_page.dart';
import '../mrtehran/mrt_providers.dart';
import '../mrtehran/mrt_repository.dart';
import '../mrtehran/mrt_views.dart';
import 'client_shelves.dart';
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

/// The genre tiles of Explore: label and the YouTube Music query.
List<(String, String)> _genres(AppLocalizations l10n) => [
  (l10n.clientGenrePersianPop, 'persian pop'),
  (l10n.clientGenrePop, 'pop hits'),
  (l10n.clientGenreHipHop, 'hip hop hits'),
  (l10n.clientGenreRock, 'rock classics'),
  (l10n.clientGenreElectronic, 'electronic dance music'),
  (l10n.clientGenreLofi, 'lofi beats'),
  (l10n.clientGenreJazz, 'jazz classics'),
  (l10n.clientGenreClassical, 'classical music'),
];

/// Stripe colors of the Explore tiles (cycled).
const List<Color> _tileColors = [
  Color(0xFF1ED760),
  Color(0xFF8D67AB),
  Color(0xFFE8115B),
  Color(0xFF1E3264),
  Color(0xFFBA5D07),
  Color(0xFF148A08),
  Color(0xFF509BF5),
  Color(0xFFAF2896),
];

/// Starred-on-this-phone rows shown before "See all".
const int kClientStarredPreview = 30;

class ClientHomeTab extends ConsumerStatefulWidget {
  const ClientHomeTab({super.key});

  @override
  ConsumerState<ClientHomeTab> createState() => _ClientHomeTabState();
}

class _ClientHomeTabState extends ConsumerState<ClientHomeTab> {
  /// One query for Home and Search (they show the same results).
  final TextEditingController _search = TextEditingController();
  // A focus node per field: during the page crossfade both can be mounted.
  final FocusNode _homeSearchFocus = FocusNode();
  final FocusNode _searchTabFocus = FocusNode();
  final TextEditingController _radioSeed = TextEditingController();
  final FocusNode _radioSeedFocus = FocusNode();
  int? _mood;

  /// Results header label when a mood / genre tile started the search.
  String? _resultLabel;

  /// Key of the row whose stream is being resolved (spinner on it).
  String? _loadingKey;

  @override
  void initState() {
    super.initState();
    // Keep the fields in step with queries set elsewhere (state survives
    // while the section is hidden; providers may have been reset).
    _search.text = ref.read(searchQueryProvider);
    _radioSeed.text = ref.read(radioSeedQueryProvider);
  }

  @override
  void dispose() {
    _search.dispose();
    _homeSearchFocus.dispose();
    _searchTabFocus.dispose();
    _radioSeed.dispose();
    _radioSeedFocus.dispose();
    super.dispose();
  }

  void _onQuery(String q) {
    setState(() {
      _mood = null;
      _resultLabel = null;
    });
    ref.read(searchQueryProvider.notifier).set(q);
  }

  void _clearQuery() {
    _search.clear();
    _onQuery('');
  }

  void _onMood(int index, String query) {
    AppHaptics.selection();
    final same = _mood == index;
    _search.clear();
    setState(() {
      _mood = same ? null : index;
      _resultLabel = null;
    });
    ref.read(searchQueryProvider.notifier).set(same ? '' : query);
  }

  /// An Explore tile: searches YouTube Music for [query] and opens Search
  /// with the results under [label].
  void _searchFor(String label, String query) {
    AppHaptics.selection();
    _search.clear();
    setState(() {
      _mood = null;
      _resultLabel = label;
    });
    ref.read(searchQueryProvider.notifier).set(query);
    ref.read(clientTabProvider.notifier).set(ClientTab.search);
  }

  void _openPlaylist(ClientPlaylist playlist) =>
      _push(ClientPlaylistPage(playlist: playlist));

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
    // A newer tap takes over: ClientPlayback drops the older request, so
    // the spinner moves to the row tapped last.
    if (_loadingKey == key) return;
    AppHaptics.light();
    setState(() => _loadingKey = key);
    await runClientPlay(context, title, start);
    if (mounted && _loadingKey == key) setState(() => _loadingKey = null);
  }

  Future<void> _refresh() async {
    switch (ref.read(clientTabProvider)) {
      case ClientTab.home:
        ref.invalidate(mrtHomeProvider);
        ref.invalidate(topWeekProvider);
        ref.invalidate(trendingProvider);
        ref.invalidate(trendingByRegionProvider);
        ref.invalidate(spotifyPlaylistsProvider);
        ref.invalidate(feedProvider);
        ref.invalidate(spotifyLikedProvider);
        ref.invalidate(searchResultsProvider);
      case ClientTab.explore:
        ref.invalidate(moodsProvider);
        ref.invalidate(trendingByRegionProvider);
        ref.invalidate(clientExploreProvider);
      case ClientTab.radio:
        ref.invalidate(radioSeedResultsProvider);
      case ClientTab.library:
        ref.invalidate(spotifyPlaylistsProvider);
        ref.invalidate(spotifyLikedProvider);
        ref.invalidate(clientLocalStarredProvider);
      case ClientTab.search:
        ref.invalidate(searchResultsProvider);
    }
  }

  String _tabTitle(AppLocalizations l10n, ClientTab tab) => switch (tab) {
    ClientTab.home => l10n.clientTitle,
    ClientTab.explore => l10n.clientNavExplore,
    ClientTab.radio => l10n.clientNavRadio,
    ClientTab.library => l10n.navLibrary,
    ClientTab.search => l10n.search,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tab = ref.watch(clientTabProvider);
    final playingId = ref.watch(
      playbackProvider.select((s) => OnlineStreamHook.videoIdOf(s.currentSong)),
    );
    final playingPath = ref.watch(
      playbackProvider.select((s) => s.currentSong?.path),
    );
    // Only the visible page is built.
    final slivers = <Widget>[
      _titleSliver(_tabTitle(l10n, tab)),
      ...switch (tab) {
        ClientTab.home => _homePage(l10n, playingId, playingPath),
        ClientTab.explore => _explorePage(l10n),
        ClientTab.radio => _radioPage(l10n),
        ClientTab.library => _libraryPage(l10n, playingId, playingPath),
        ClientTab.search => _searchPage(l10n, playingId),
      },
      const SliverToBoxAdapter(child: SizedBox(height: 200)),
    ];

    return Material(
      type: MaterialType.transparency,
      child: AnimatedSwitcher(
        duration: Motion.reducedOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        child: KeyedSubtree(
          key: ValueKey('client_page_${tab.name}'),
          child: AppRefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              // Each page keeps its own scroll position.
              key: PageStorageKey('client_scroll_${tab.name}'),
              physics: const AlwaysScrollableScrollPhysics(
                parent: NovaScrollPhysics(),
              ),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: slivers,
            ),
          ),
        ),
      ),
    );
  }

  /// The Client top bar: pinned while the page scrolls under it, glass
  /// (one blur) when the bars are glass and effects are not reduced, else
  /// a near-black solid.
  Widget _titleSliver(String title) {
    final top = MediaQuery.paddingOf(context).top;
    final glass = ref.watch(
      navAppearanceProvider.select((a) => (a.glassEnabled, a.blurSigma)),
    );
    final reduce = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
    );
    return SliverPersistentHeader(
      pinned: true,
      delegate: _ClientHeaderDelegate(
        top: top,
        glass: glass.$1 && !reduce,
        sigma: glass.$2,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(20, top + 6, 8, 0),
          child: _ClientTitleBar(
            title: title,
            onAccount: () => _push(const SpotifyConnectPage()),
            onSearch: () {
              AppHaptics.selection();
              ref.read(clientTabProvider.notifier).set(ClientTab.search);
              // Focus the field once the Search page is built.
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _searchTabFocus.requestFocus();
              });
            },
          ),
        ),
      ),
    );
  }

  /// MrTehran is offered (the Worker is set) and selected.
  bool _mrtActive() =>
      ref.watch(mrtRepositoryProvider) != null &&
      ref.watch(mrtSelectedProvider);

  Widget _sourceSwitchSliver(AppLocalizations l10n) {
    final spotify = ref.watch(sourceFilterProvider) == SourceFilter.spotify;
    final mrtOn = ref.watch(mrtRepositoryProvider) != null;
    final mrt = _mrtActive();
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: ClientSourceSwitch(
          labels: [
            if (mrtOn) l10n.clientSourceMrtehran,
            l10n.clientSourceYtm,
            l10n.sourceSpotify,
          ],
          icons: [
            if (mrtOn) LucideIcons.radioTower,
            LucideIcons.circlePlay,
            LucideIcons.music2,
          ],
          selected: mrt ? 0 : (spotify ? 1 : 0) + (mrtOn ? 1 : 0),
          onSelected: (i) {
            AppHaptics.selection();
            final pickMrt = mrtOn && i == 0;
            final pickSpotify = i == (mrtOn ? 2 : 1);
            ref.read(mrtSelectedProvider.notifier).set(pickMrt);
            // MrTehran falls back to YouTube Music.
            ref
                .read(sourceFilterProvider.notifier)
                .set(pickSpotify ? SourceFilter.spotify : SourceFilter.youtube);
          },
        ),
      ),
    );
  }

  Widget _mrtFallbackNote(AppLocalizations l10n) => SliverToBoxAdapter(
    key: const ValueKey('mrt_fallback_note'),
    child: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ClientInlineMessage(
        icon: LucideIcons.info,
        text: l10n.mrtFallbackNote(l10n.clientSourceYtm),
      ),
    ),
  );

  /// Search results from MrTehran; YouTube Music's when MrTehran fails.
  List<Widget> _mrtResultsSlivers(
    AppLocalizations l10n,
    String query,
    String label,
    String? playingId,
  ) {
    final async = ref.watch(mrtSearchProvider(query));
    if (async.hasError) {
      return [
        _mrtFallbackNote(l10n),
        ..._resultsSlivers(l10n, label, playingId),
      ];
    }
    final r = async.value;
    if (r == null) {
      return [const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 6))];
    }
    return [MrtSearchResultsView(results: r)];
  }

  Widget _searchFieldSliver(AppLocalizations l10n, FocusNode focus) =>
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: _SearchField(
            controller: _search,
            focusNode: focus,
            hint: l10n.clientSearchHint,
            onChanged: _onQuery,
            onClear: _clearQuery,
          ),
        ),
      );

  List<Widget> _offlineSlivers(AppLocalizations l10n) => [
    if (ref.watch(clientOfflineProvider))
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

  String _resultsLabel(AppLocalizations l10n, String query) {
    if (_mood != null) return _moods(l10n)[_mood!].$1;
    return _resultLabel ?? query;
  }

  // ---- Home ---------------------------------------------------------------

  /// The mood chips: "All" (no mood) first, then the moods.
  Widget _moodChipsSliver(AppLocalizations l10n) {
    final moods = _moods(l10n);
    return SliverToBoxAdapter(
      child: SizedBox(
        height: 52,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          itemCount: moods.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) => i == 0
              ? ClientChip(
                  key: const ValueKey('client_mood_all'),
                  label: l10n.clientMoodAll,
                  selected: _mood == null,
                  onTap: () {
                    if (_mood == null) return;
                    _onMood(_mood!, moods[_mood!].$2);
                  },
                )
              : ClientChip(
                  key: ValueKey('client_mood_${i - 1}'),
                  label: moods[i - 1].$1,
                  selected: _mood == i - 1,
                  onTap: () => _onMood(i - 1, moods[i - 1].$2),
                ),
        ),
      ),
    );
  }

  List<Widget> _homePage(
    AppLocalizations l10n,
    String? playingId,
    String? playingPath,
  ) {
    final spotify = ref.watch(sourceFilterProvider) == SourceFilter.spotify;
    final query = ref.watch(searchQueryProvider).trim();
    final starsOn = ref.watch(starsEnabledProvider);
    final trendingOn = ref.watch(trendingRepositoryProvider) != null;

    final slivers = <Widget>[
      _sourceSwitchSliver(l10n),
      _searchFieldSliver(l10n, _homeSearchFocus),
      _moodChipsSliver(l10n),
      ..._offlineSlivers(l10n),
    ];

    final mrt = _mrtActive();
    if (query.isNotEmpty) {
      slivers.addAll(
        mrt
            ? _mrtResultsSlivers(
                l10n,
                query,
                _resultsLabel(l10n, query),
                playingId,
              )
            : _resultsSlivers(l10n, _resultsLabel(l10n, query), playingId),
      );
      return slivers;
    }
    if (mrt) {
      // MrTehran: its own shelves, then today's trends (Iran first) and the
      // weekly stars. YouTube Music's home when MrTehran cannot answer.
      final home = ref.watch(mrtHomeProvider);
      final shelves = home.value?.shelves ?? const [];
      if (home.isLoading && !home.hasValue) {
        slivers.add(
          const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 6)),
        );
        return slivers;
      }
      if (!home.hasError && shelves.isNotEmpty) {
        slivers.add(MrtHomeShelves(home: home.value!));
        if (trendingOn) slivers.addAll(_trendingTodaySlivers(l10n, playingId));
        if (starsOn) {
          slivers.addAll(_topWeekSlivers(l10n, playingId, playingPath));
        }
        slivers.addAll(_moodCardSlivers(l10n));
        return slivers;
      }
      slivers.add(_mrtFallbackNote(l10n));
    }
    if (spotify) {
      // Spotify: the user's own playlists and liked songs first.
      final connected = ref.watch(
        spotifyConnectProvider.select((s) => s.connected),
      );
      if (connected) slivers.addAll(_spotifyPlaylistSlivers(l10n));
      slivers.addAll(_spotifySlivers(l10n, playingId, grid: true));
      if (trendingOn) {
        slivers.addAll(_trendingTodaySlivers(l10n, playingId));
        slivers.addAll(_remixShelfSlivers(l10n));
      }
      if (starsOn) {
        slivers.addAll(_topWeekSlivers(l10n, playingId, playingPath));
      }
      slivers.addAll(_moodCardSlivers(l10n));
      return slivers;
    }
    // YouTube Music: quick picks, today's trends, Telegram remixes, the
    // weekly stars, moods, then the rest of YouTube Music's home shelves.
    final feed = ref.watch(feedProvider);
    slivers.addAll(_quickPicksSlivers(l10n, feed, playingId));
    if (trendingOn) {
      slivers.addAll(_trendingTodaySlivers(l10n, playingId));
      slivers.addAll(_remixShelfSlivers(l10n));
    }
    if (starsOn) {
      slivers.addAll(_topWeekSlivers(l10n, playingId, playingPath));
    }
    slivers.addAll(_moodCardSlivers(l10n));
    slivers.addAll(
      _feedShelfSlivers(l10n, feed, playingId, skipQuickPicks: true),
    );
    return slivers;
  }

  /// Index of the YouTube Music home shelf used as "Quick picks": the first
  /// one made of songs.
  static int _quickPicksIndex(
    List<ClientSection> sections,
  ) => sections.indexWhere(
    (s) =>
        s.items.whereType<ClientTrack>().where((t) => t.isPlayable).length >= 4,
  );

  List<Widget> _quickPicksSlivers(
    AppLocalizations l10n,
    AsyncValue<List<ClientSection>> feed,
    String? playingId,
  ) {
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        key: const ValueKey('client_quick_picks_header'),
        title: l10n.clientQuickPicks,
        icon: LucideIcons.sparkles,
      ),
    );
    final sections = feed.value;
    if (sections != null) {
      final i = _quickPicksIndex(sections);
      final tracks = i < 0
          ? <ClientTrack>[
              for (final section in sections)
                for (final item in section.items)
                  if (item is ClientTrack && item.isPlayable) item,
            ].take(16).toList()
          : sections[i].items
                .whereType<ClientTrack>()
                .where((t) => t.isPlayable)
                .take(20)
                .toList();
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
      return [header, _trackGridSliver(tracks, playingId, 'quick')];
    }
    if (feed.hasError) {
      return [
        header,
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: feed.error is ClientOfflineException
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

  /// Songs as a paged grid (4 rows per column), playing as one queue.
  Widget _trackGridSliver(
    List<ClientTrack> tracks,
    String? playingId,
    String scope, {
    List<int>? ranks,
  }) {
    return SliverToBoxAdapter(
      child: ClientQuickGrid(
        key: ValueKey('client_grid_$scope'),
        itemCount: tracks.length,
        itemBuilder: (context, i) {
          final t = tracks[i];
          final key = '$scope:${t.key}:$i';
          return ClientTrackRow(
            key: ValueKey(key),
            rank: ranks?[i],
            title: t.title,
            subtitle: t.artistLine,
            artworkUrl: t.artworkUrl,
            loading: _loadingKey == key,
            playing: t.ytVideoId != null && t.ytVideoId == playingId,
            onTap: () => _play(
              key,
              t.title,
              () => ref.read(clientPlaybackProvider).playTracks(tracks, i),
            ),
          );
        },
      ),
    );
  }

  /// YouTube Music home (or explore) shelves: songs as a paged grid,
  /// playlists / albums / mixes as rows of cards, artists as round cards.
  List<Widget> _feedShelfSlivers(
    AppLocalizations l10n,
    AsyncValue<List<ClientSection>> feed,
    String? playingId, {
    bool skipQuickPicks = false,
    String scope = 'feed',
  }) {
    final sections = feed.value;
    if (sections == null) {
      if (feed.isLoading && !skipQuickPicks) {
        return const [
          SliverToBoxAdapter(child: SizedBox(height: 22)),
          SliverToBoxAdapter(child: ClientCardShelfSkeleton()),
        ];
      }
      // Home reports a feed error under Quick picks; Explore has no other
      // place to say its shelves failed.
      if (feed.hasError && scope == 'explore') {
        return [
          SliverToBoxAdapter(
            key: const ValueKey('client_explore_error'),
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ClientInlineMessage(
                icon: LucideIcons.cloudOff,
                text: feed.error is ClientOfflineException
                    ? l10n.offlineClientNeedsConnection
                    : l10n.onlineLoadFailed,
                action: l10n.retry,
                onAction: () => ref.invalidate(clientExploreProvider),
              ),
            ),
          ),
        ];
      }
      return const [];
    }
    final skip = skipQuickPicks ? _quickPicksIndex(sections) : -1;
    final out = <Widget>[];
    for (final (si, section) in sections.indexed) {
      if (si == skip || section.items.isEmpty) continue;
      final header = SliverToBoxAdapter(
        child: ClientSectionHeader(
          key: ValueKey('client_${scope}_shelf_$si'),
          title: section.title,
          subtitle: section.subtitle,
        ),
      );
      final songs = section.items
          .whereType<ClientTrack>()
          .where((t) => t.isPlayable)
          .toList();
      if (songs.length >= section.items.length * 0.7 && songs.length >= 4) {
        out
          ..add(header)
          ..add(_trackGridSliver(songs, playingId, '${scope}_$si'));
        continue;
      }
      final items = [
        for (final item in section.items)
          if (item is! ClientTrack || item.isPlayable) item,
      ];
      if (items.isEmpty) continue;
      out
        ..add(header)
        ..add(
          SliverToBoxAdapter(
            child: ClientCardShelf(
              keyPrefix: 'client_${scope}_${si}_card',
              cards: [for (final item in items) _cardFor(l10n, item)],
              loadingIndex: () {
                final i = items.indexWhere(
                  (it) => it is ClientTrack && _loadingKey == 'card:${it.key}',
                );
                return i < 0 ? null : i;
              }(),
              onTap: (i) => _openItem(items[i], items),
            ),
          ),
        );
    }
    return out;
  }

  ClientCardData _cardFor(AppLocalizations l10n, ClientItem item) =>
      switch (item) {
        ClientTrack t => ClientCardData(
          title: t.title,
          subtitle: t.artistLine,
          artworkUrl: t.artworkUrl,
          icon: LucideIcons.music,
        ),
        ClientPlaylist p => ClientCardData(
          title: p.title,
          subtitle: p.owner ?? p.subtitle,
          artworkUrl: p.artworkUrl,
        ),
        ClientAlbum a => ClientCardData(
          title: a.title,
          subtitle:
              a.subtitle ??
              [a.artistLine, ?a.year].where((x) => x.isNotEmpty).join(' · '),
          artworkUrl: a.artworkUrl,
          icon: LucideIcons.disc3,
        ),
        ClientArtist a => ClientCardData(
          title: a.name,
          subtitle: a.subtitle,
          artworkUrl: a.artworkUrl,
          icon: LucideIcons.micVocal,
          round: true,
        ),
        ClientMood m => ClientCardData(
          title: m.title,
          subtitle: m.group,
          icon: LucideIcons.compass,
        ),
      };

  /// Opens or plays a shelf card.
  void _openItem(ClientItem item, List<ClientItem> shelf) {
    switch (item) {
      case ClientTrack t:
        final tracks = shelf.whereType<ClientTrack>().toList();
        _play(
          'card:${t.key}',
          t.title,
          () => ref
              .read(clientPlaybackProvider)
              .playTracks(tracks, tracks.indexOf(t)),
        );
      case ClientPlaylist p:
        _openPlaylist(p);
      case ClientAlbum a:
        final asPlaylist = clientPlaylistForAlbum(a);
        if (asPlaylist != null) _openPlaylist(asPlaylist);
      case ClientArtist a:
        // Its YouTube Music page when it has one; else a search for it.
        if ((a.ytBrowseId ?? '').isNotEmpty) {
          _push(ClientArtistPage(artist: a));
        } else {
          _searchFor(a.name, a.name);
        }
      case ClientMood m:
        _push(ClientMoodPage(mood: m));
    }
  }

  /// "Trending today" from the NOVA Worker (Iran / Global tabs), as a
  /// ranked grid. Telegram and YouTube titles are cleaned for display
  /// and for the YouTube Music match.
  List<Widget> _trendingTodaySlivers(AppLocalizations l10n, String? playingId) {
    var region = ref.watch(trendingRegionProvider);
    if (region == TrendingRegion.remix) region = TrendingRegion.iran;
    final async = ref.watch(trendingByRegionProvider(region));
    final regions = [
      (TrendingRegion.iran, l10n.clientTrendingIran),
      (TrendingRegion.global, l10n.clientTrendingGlobal),
    ];
    final header = SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClientSectionHeader(
            key: const ValueKey('client_trending_today_header'),
            title: l10n.clientTrendingToday,
            subtitle: l10n.clientTrendingTodayDesc,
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
                key: ValueKey('client_trending_region_${regions[i].$1.name}'),
                label: regions[i].$2,
                selected: regions[i].$1 == region,
                onTap: () {
                  AppHaptics.selection();
                  ref.read(trendingRegionProvider.notifier).set(regions[i].$1);
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
    final list = async.value;
    if (list != null) {
      if (list.items.isEmpty) {
        return [
          header,
          SliverToBoxAdapter(
            child: ClientInlineMessage(
              icon: LucideIcons.trendingUp,
              text: l10n.clientTrendingNotReady,
            ),
          ),
        ];
      }
      final items = list.items.take(20).toList();
      final displays = [for (final t in items) TrendingDisplay.of(t)];
      return [
        header,
        SliverToBoxAdapter(
          child: ClientQuickGrid(
            key: ValueKey('client_trending_grid_${region.name}'),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              final d = displays[i];
              final key = 'trend:${region.name}:${item.rank}';
              return ClientTrackRow(
                key: ValueKey(key),
                rank: item.rank,
                title: d.title,
                subtitle: d.artist.isEmpty
                    ? (d.isRemix
                          ? l10n.clientRemixLabel
                          : l10n.clientTelegramLabel)
                    : d.artist,
                artworkUrl: item.artwork,
                loading: _loadingKey == key,
                onTap: () => _play(
                  key,
                  d.title,
                  () => ref
                      .read(clientPlaybackProvider)
                      .play(
                        [
                          for (final t in items)
                            ClientQueueEntry.online(trackForTrending(t)),
                        ],
                        i,
                        preferMrtehran:
                            kMrTehranEnabled && region == TrendingRegion.iran,
                      ),
                ),
              );
            },
          ),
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
            onAction: () => ref.invalidate(trendingByRegionProvider(region)),
          ),
        ),
      ];
    }
    return [
      header,
      const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 4)),
    ];
  }

  /// "Telegram remixes": the Worker's remix list as a row of cards.
  List<Widget> _remixShelfSlivers(AppLocalizations l10n) {
    final async = ref.watch(trendingByRegionProvider(TrendingRegion.remix));
    final list = async.value;
    // Quietly absent until the Worker has a remix list.
    if (list == null || list.items.isEmpty) {
      if (async.isLoading) {
        return [
          SliverToBoxAdapter(
            child: ClientSectionHeader(
              title: l10n.clientTelegramRemixes,
              icon: LucideIcons.audioLines,
            ),
          ),
          const SliverToBoxAdapter(child: ClientCardShelfSkeleton()),
        ];
      }
      return const [];
    }
    final items = list.items.take(20).toList();
    final displays = [for (final t in items) TrendingDisplay.of(t)];
    final loading = items.indexWhere((t) => _loadingKey == 'remix:${t.rank}');
    return [
      SliverToBoxAdapter(
        child: ClientSectionHeader(
          key: const ValueKey('client_remixes_header'),
          title: l10n.clientTelegramRemixes,
          subtitle: l10n.clientTelegramRemixesDesc,
          icon: LucideIcons.audioLines,
        ),
      ),
      SliverToBoxAdapter(
        child: ClientCardShelf(
          keyPrefix: 'client_remix_card',
          loadingIndex: loading < 0 ? null : loading,
          cards: [
            for (final (i, t) in items.indexed)
              ClientCardData(
                title: displays[i].title,
                subtitle: [
                  displays[i].artist,
                  ?displays[i].remixBy,
                ].where((x) => x.isNotEmpty).join(' · '),
                artworkUrl: t.artwork,
                rank: t.rank,
                icon: LucideIcons.audioLines,
              ),
          ],
          onTap: (i) => _play(
            'remix:${items[i].rank}',
            displays[i].title,
            () => ref.read(clientPlaybackProvider).play([
              for (final t in items)
                ClientQueueEntry.online(trackForTrending(t)),
            ], i),
          ),
        ),
      ),
    ];
  }

  /// "Find your mood": big colored cards; one opens that mood's songs and
  /// playlists in Search.
  List<Widget> _moodCardSlivers(AppLocalizations l10n) {
    final moods = _moods(l10n);
    const looks = <(Color, IconData)>[
      (Color(0xFF2FA4E7), LucideIcons.waves),
      (Color(0xFF1DB954), LucideIcons.zap),
      (Color(0xFFE8115B), LucideIcons.dumbbell),
      (Color(0xFF8D67AB), LucideIcons.brain),
      (Color(0xFF1E3264), LucideIcons.moon),
      (Color(0xFF2D46B9), LucideIcons.cloudRain),
    ];
    return [
      SliverToBoxAdapter(
        child: ClientSectionHeader(
          key: const ValueKey('client_find_mood_header'),
          title: l10n.clientFindYourMood,
          action: l10n.clientSeeAll,
          onAction: () {
            AppHaptics.selection();
            ref.read(clientTabProvider.notifier).set(ClientTab.explore);
          },
        ),
      ),
      SliverToBoxAdapter(
        child: ClientMoodShelf(
          moods: [
            for (final (i, m) in moods.indexed)
              ClientMoodCardData(
                label: m.$1,
                color: looks[i % looks.length].$1,
                icon: looks[i % looks.length].$2,
              ),
          ],
          onTap: (i) => _searchFor(moods[i].$1, moods[i].$2),
        ),
      ),
    ];
  }

  // ---- Explore ------------------------------------------------------------

  List<Widget> _explorePage(AppLocalizations l10n) {
    final tiles = [..._moods(l10n), ..._genres(l10n)];
    return [
      ..._offlineSlivers(l10n),
      SliverToBoxAdapter(
        child: ClientSectionHeader(
          title: l10n.clientExploreQuick,
          icon: LucideIcons.compass,
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 56,
          ),
          itemCount: tiles.length,
          itemBuilder: (context, i) => ClientTile(
            key: ValueKey('client_explore_tile_$i'),
            label: tiles[i].$1,
            color: _tileColors[i % _tileColors.length],
            onTap: () => _searchFor(tiles[i].$1, tiles[i].$2),
          ),
        ),
      ),
      ..._ytmMoodSlivers(l10n),
      if (ref.watch(trendingRepositoryProvider) != null) ...[
        ..._trendingTodaySlivers(l10n, null),
        ..._remixShelfSlivers(l10n),
      ],
      ..._feedShelfSlivers(
        l10n,
        ref.watch(clientExploreProvider),
        null,
        scope: 'explore',
      ),
    ];
  }

  /// YouTube Music's own moods & genres; a tile opens its playlists.
  List<Widget> _ytmMoodSlivers(AppLocalizations l10n) {
    final async = ref.watch(moodsProvider);
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        title: l10n.clientExploreYtmMoods,
        icon: LucideIcons.listMusic,
      ),
    );
    final moods = async.value;
    if (moods != null) {
      if (moods.isEmpty) {
        return [
          header,
          SliverToBoxAdapter(
            child: ClientInlineMessage(
              icon: LucideIcons.listMusic,
              text: l10n.clientExploreMoodsEmpty,
            ),
          ),
        ];
      }
      return [
        header,
        SliverToBoxAdapter(
          child: SizedBox(
            height: 122,
            child: GridView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 156,
              ),
              itemCount: moods.length,
              itemBuilder: (context, i) => ClientTile(
                key: ValueKey('client_ytm_mood_$i'),
                label: moods[i].title,
                color: moods[i].colorArgb != null
                    ? Color(moods[i].colorArgb!)
                    : _tileColors[i % _tileColors.length],
                icon: LucideIcons.chevronRight,
                onTap: () => _push(ClientMoodPage(mood: moods[i])),
              ),
            ),
          ),
        ),
      ];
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
            onAction: () => ref.invalidate(moodsProvider),
          ),
        ),
      ];
    }
    return [
      header,
      const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 2)),
    ];
  }

  // ---- Radio --------------------------------------------------------------

  List<Widget> _radioPage(AppLocalizations l10n) {
    final current = ref.watch(playbackProvider.select((s) => s.currentSong));
    final moods = _moods(l10n);
    final seedQuery = ref.watch(radioSeedQueryProvider).trim();
    final slivers = <Widget>[
      ..._offlineSlivers(l10n),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 20, 0),
          child: Text(
            l10n.clientRadioDesc,
            style: AppFonts.jostStyle(color: Colors.white60, fontSize: 13.5),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: _RadioNowCard(
          song: current,
          loading: _loadingKey == 'radio_now',
          onStart: current == null
              ? null
              : () {
                  final id = OnlineStreamHook.videoIdOf(current);
                  final seed = id != null
                      ? ClientTrack(
                          title: current.title,
                          artists: current.artist == null
                              ? const []
                              : [ClientArtistRef(current.artist!)],
                          ytVideoId: id,
                          source: ClientSource.ytm,
                        )
                      : unmatchedTrack(
                          title: current.title,
                          artist: current.artist ?? '',
                        );
                  _play(
                    'radio_now',
                    current.title,
                    () => ref.read(clientPlaybackProvider).startRadio(seed),
                  );
                },
        ),
      ),
      SliverToBoxAdapter(
        child: ClientSectionHeader(
          title: l10n.clientRadioStations,
          icon: LucideIcons.radio,
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, m) in moods.indexed)
                ClientChip(
                  key: ValueKey('client_radio_station_$i'),
                  label: m.$1,
                  icon: _loadingKey == 'station:$i'
                      ? LucideIcons.loaderCircle
                      : LucideIcons.radio,
                  selected: _loadingKey == 'station:$i',
                  onTap: () => _play(
                    'station:$i',
                    m.$1,
                    () =>
                        ref.read(clientPlaybackProvider).startMoodStation(m.$2),
                  ),
                ),
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: ClientSectionHeader(
          title: l10n.clientRadioSeedTitle,
          icon: LucideIcons.search,
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _SearchField(
            fieldKey: const ValueKey('client_radio_seed_field'),
            controller: _radioSeed,
            focusNode: _radioSeedFocus,
            hint: l10n.clientRadioSeedHint,
            onChanged: (q) => ref.read(radioSeedQueryProvider.notifier).set(q),
            onClear: () {
              _radioSeed.clear();
              ref.read(radioSeedQueryProvider.notifier).set('');
            },
          ),
        ),
      ),
    ];
    if (seedQuery.isEmpty) return slivers;
    final async = ref.watch(radioSeedResultsProvider);
    final tracks = async.value;
    if (tracks != null && !async.isLoading) {
      if (tracks.isEmpty) {
        slivers.add(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ClientInlineMessage(
                icon: LucideIcons.searchX,
                text: l10n.onlineNoResults,
              ),
            ),
          ),
        );
      } else {
        slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 8)));
        slivers.add(
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, i) {
              final t = tracks[i];
              final key = 'seed:${t.key}';
              return ClientTrackRow(
                key: ValueKey(key),
                title: t.title,
                subtitle: t.artistLine,
                artworkUrl: t.artworkUrl,
                loading: _loadingKey == key,
                trailing: const Padding(
                  padding: EdgeInsetsDirectional.only(end: 10),
                  child: Icon(LucideIcons.radio, color: kClientGreen, size: 20),
                ),
                onTap: () => _play(
                  key,
                  t.title,
                  () => ref.read(clientPlaybackProvider).startRadio(t),
                ),
              );
            },
          ),
        );
      }
    } else if (async.hasError) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ClientInlineMessage(
              icon: LucideIcons.cloudOff,
              text: async.error is ClientOfflineException
                  ? l10n.offlineClientNeedsConnection
                  : l10n.onlineLoadFailed,
              action: l10n.retry,
              onAction: () => ref.invalidate(radioSeedResultsProvider),
            ),
          ),
        ),
      );
    } else {
      slivers.add(const SliverToBoxAdapter(child: ClientRowsSkeleton()));
    }
    return slivers;
  }

  // ---- Library ------------------------------------------------------------

  List<Widget> _libraryPage(
    AppLocalizations l10n,
    String? playingId,
    String? playingPath,
  ) {
    final connected = ref.watch(
      spotifyConnectProvider.select((s) => s.connected),
    );
    // Signed out, this is the connect card; signed in, the liked songs.
    final spotify = _spotifySlivers(l10n, playingId);
    return [
      if (connected) ..._spotifyPlaylistSlivers(l10n) else ...spotify,
      ..._starredSlivers(l10n, playingPath),
      if (connected) ...spotify,
    ];
  }

  List<Widget> _spotifyPlaylistSlivers(AppLocalizations l10n) {
    final async = ref.watch(spotifyPlaylistsProvider);
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        key: const ValueKey('client_spotify_playlists_header'),
        title: l10n.clientSpotifyPlaylists,
        subtitle: l10n.clientSpotifyPlaylistsNote,
        icon: LucideIcons.listMusic,
      ),
    );
    final playlists = async.value;
    if (playlists != null) {
      return [
        header,
        SliverToBoxAdapter(
          child: playlists.isEmpty
              ? ClientInlineMessage(
                  icon: LucideIcons.listMusic,
                  text: l10n.clientSpotifyPlaylistsEmpty,
                )
              : ClientPlaylistShelf(
                  keyPrefix: 'client_spotify_playlist',
                  playlists: playlists,
                  onOpen: _openPlaylist,
                ),
        ),
      ];
    }
    if (async.hasError) {
      return [
        header,
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: l10n.onlineLoadFailed,
            action: l10n.retry,
            onAction: () => ref.invalidate(spotifyPlaylistsProvider),
          ),
        ),
      ];
    }
    return [
      header,
      const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 2)),
    ];
  }

  /// Songs starred (favorited) in the offline library; they play locally.
  List<Widget> _starredSlivers(AppLocalizations l10n, String? playingPath) {
    final async = ref.watch(clientLocalStarredProvider);
    final songs = async.value;
    final header = SliverToBoxAdapter(
      child: ClientSectionHeader(
        key: const ValueKey('client_starred_header'),
        title: l10n.clientLibraryStarred,
        icon: Icons.star_rounded,
        action: songs != null && songs.length > kClientStarredPreview
            ? l10n.clientSeeAll
            : null,
        onAction: () =>
            ref.read(appNavigationProvider.notifier).setItem(NavItem.favorites),
      ),
    );
    if (songs != null) {
      if (songs.isEmpty) {
        return [
          header,
          SliverToBoxAdapter(
            child: ClientInlineMessage(
              icon: Icons.star_outline_rounded,
              text: l10n.clientLibraryStarredEmpty,
            ),
          ),
        ];
      }
      final shown = songs.take(kClientStarredPreview).toList();
      return [
        header,
        SliverList.builder(
          itemCount: shown.length,
          itemBuilder: (context, i) {
            final song = shown[i];
            final key = 'starred:${song.path}';
            return ClientTrackRow(
              key: ValueKey(key),
              title: song.title,
              subtitle: song.artist ?? '',
              artworkPath: song.artPath,
              badge: l10n.clientOnYourPhone,
              playing: song.path == playingPath,
              loading: _loadingKey == key,
              onTap: () => _play(
                key,
                song.title,
                () => ref.read(clientPlaybackProvider).play([
                  for (final s in shown) ClientQueueEntry.local(s),
                ], i),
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
            icon: Icons.star_outline_rounded,
            text: l10n.clientLibraryStarredEmpty,
          ),
        ),
      ];
    }
    return [
      header,
      const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 2)),
    ];
  }

  // ---- Search -------------------------------------------------------------

  List<Widget> _searchPage(AppLocalizations l10n, String? playingId) {
    final query = ref.watch(searchQueryProvider).trim();
    return [
      _sourceSwitchSliver(l10n),
      _searchFieldSliver(l10n, _searchTabFocus),
      ..._offlineSlivers(l10n),
      if (query.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: ClientInlineMessage(
              icon: LucideIcons.search,
              text: l10n.clientSearchPrompt,
            ),
          ),
        )
      else if (_mrtActive())
        ..._mrtResultsSlivers(
          l10n,
          query,
          _resultsLabel(l10n, query),
          playingId,
        )
      else
        ..._resultsSlivers(l10n, _resultsLabel(l10n, query), playingId),
    ];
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
      if (tracks.isEmpty &&
          async.value!.playlists.isEmpty &&
          !async.isLoading) {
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
      final playlists = async.value!.playlists;
      final albums = async.value!.albums;
      final artists = async.value!.artists;
      if (tracks.isNotEmpty || playlists.isNotEmpty) {
        SliverToBoxAdapter sub(String title, IconData icon, Key key) =>
            SliverToBoxAdapter(
              child: ClientSectionHeader(key: key, title: title, icon: icon),
            );
        return [
          header,
          if (tracks.isNotEmpty) ...[
            sub(
              l10n.clientResultsSongs,
              LucideIcons.music,
              const ValueKey('client_results_songs'),
            ),
            _trackList(tracks, playingId, 'search'),
          ],
          if (playlists.isNotEmpty) ...[
            sub(
              l10n.clientResultsPlaylists,
              LucideIcons.listMusic,
              const ValueKey('client_results_playlists'),
            ),
            SliverToBoxAdapter(
              child: ClientPlaylistShelf(
                keyPrefix: 'client_search_playlist',
                playlists: playlists,
                onOpen: _openPlaylist,
              ),
            ),
          ],
          if (albums.isNotEmpty) ...[
            sub(
              l10n.clientResultsAlbums,
              LucideIcons.disc3,
              const ValueKey('client_results_albums'),
            ),
            SliverToBoxAdapter(
              child: ClientCardShelf(
                keyPrefix: 'client_search_album',
                cards: [for (final a in albums) _cardFor(l10n, a)],
                onTap: (i) => _openItem(albums[i], albums),
              ),
            ),
          ],
          if (artists.isNotEmpty) ...[
            sub(
              l10n.clientResultsArtists,
              LucideIcons.micVocal,
              const ValueKey('client_results_artists'),
            ),
            SliverToBoxAdapter(
              child: ClientCardShelf(
                keyPrefix: 'client_search_artist',
                cardWidth: 104,
                cards: [for (final a in artists) _cardFor(l10n, a)],
                onTap: (i) => _openItem(artists[i], artists),
              ),
            ),
          ],
        ];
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

  List<Widget> _spotifySlivers(
    AppLocalizations l10n,
    String? playingId, {
    bool grid = false,
  }) {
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
      final liked = async.value!;
      if (liked.isEmpty) {
        return [
          header,
          SliverToBoxAdapter(
            child: ClientInlineMessage(
              icon: LucideIcons.heart,
              text: l10n.clientSpotifyLikedEmpty,
            ),
          ),
        ];
      }
      return [
        header,
        grid
            ? _trackGridSliver(liked.take(40).toList(), playingId, 'liked')
            : _trackList(liked, playingId, 'liked'),
      ];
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
}

/// Client top bar: the page title, Search and the account (profile)
/// button with a green dot while Spotify is connected.
class _ClientHeaderDelegate extends SliverPersistentHeaderDelegate {
  _ClientHeaderDelegate({
    required this.top,
    required this.glass,
    required this.sigma,
    required this.child,
  });

  final double top;
  final bool glass;
  final double sigma;
  final Widget child;

  static const double barHeight = 60;

  @override
  double get maxExtent => top + barHeight;

  @override
  double get minExtent => top + barHeight;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    // The fill only shows once content scrolls under the bar.
    final bool under = overlaps || shrinkOffset > 0;
    final Widget body = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      color: under
          ? Colors.black.withValues(alpha: glass ? 0.45 : 0.94)
          : Colors.transparent,
      child: child,
    );
    // The header must fill its extent exactly (a shorter child would make
    // the sliver's paint extent smaller than its layout extent).
    return SizedBox.expand(
      child: RepaintBoundary(
        child: glass && under
            ? ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                  child: body,
                ),
              )
            : body,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _ClientHeaderDelegate old) =>
      old.top != top ||
      old.glass != glass ||
      old.sigma != sigma ||
      old.child != child;
}

class _ClientTitleBar extends ConsumerWidget {
  const _ClientTitleBar({
    required this.title,
    required this.onAccount,
    required this.onSearch,
  });
  final String title;
  final VoidCallback onAccount;
  final VoidCallback onSearch;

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
            title,
            key: const ValueKey('client_page_title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jostStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        GlassIconButton(
          key: const ValueKey('client_search_button'),
          tooltip: l10n.search,
          onPressed: onSearch,
          icon: LucideIcons.search,
          iconSize: 20,
        ),
        const SizedBox(width: 8),
        Stack(
          clipBehavior: Clip.none,
          children: [
            GlassIconButton(
              key: const ValueKey('client_account_button'),
              tooltip: l10n.spotifyConnectTitle,
              onPressed: onAccount,
              icon: LucideIcons.circleUserRound,
              iconSize: 21,
            ),
            // Signed in to Spotify.
            if (connected)
              const PositionedDirectional(
                end: 2,
                bottom: 2,
                child: IgnorePointer(
                  child: CircleAvatar(radius: 5, backgroundColor: kClientGreen),
                ),
              ),
          ],
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    this.fieldKey = const ValueKey('client_search_field'),
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.onChanged,
    required this.onClear,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => GlassSearchField(
    fieldKey: fieldKey,
    controller: controller,
    focusNode: focusNode,
    hintText: hint,
    onChanged: onChanged,
    onClear: onClear,
  );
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

/// Radio page: start a radio from the song that is playing (online or
/// local; a local song is matched on YouTube Music first).
class _RadioNowCard extends StatelessWidget {
  const _RadioNowCard({
    required this.song,
    required this.loading,
    required this.onStart,
  });

  final Song? song;
  final bool loading;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final song = this.song;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [kClientGreen.withValues(alpha: 0.22), kClientSurface],
        ),
        border: Border.all(color: kClientGreen.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 22,
            backgroundColor: kClientGreen,
            child: Icon(LucideIcons.radio, color: Colors.black, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.clientRadioFromPlaying,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  song == null
                      ? l10n.clientRadioNothingPlaying
                      : [
                          song.title,
                          if (song.artist != null && song.artist!.isNotEmpty)
                            song.artist!,
                        ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            key: const ValueKey('client_radio_now'),
            onPressed: loading ? null : onStart,
            style: FilledButton.styleFrom(
              backgroundColor: kClientGreen,
              foregroundColor: Colors.black,
              disabledBackgroundColor: kClientGreen.withValues(alpha: 0.25),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            child: loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.black,
                    ),
                  )
                : Text(
                    l10n.clientRadioStart,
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
