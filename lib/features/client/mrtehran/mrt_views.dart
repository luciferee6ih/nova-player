// MrTehran screens of the Client: home shelves, search results and the
// artist page. Albums and playlists open in the shared playlist page
// (ClientPlaylistPage, via ClientPlaylist.mrtId). Tracks play through the
// normal queue with MrTehran's own audio URL.

import 'package:flutter/material.dart';
import 'package:nova_player/core/glass/glass_components.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/duration_format.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

import '../data/models/client_models.dart';
import '../playback/client_playback.dart';
import '../presentation/client_play_feedback.dart';
import '../presentation/client_playlist_page.dart';
import '../presentation/client_shelves.dart';
import '../presentation/client_widgets.dart';
import 'mrt_models.dart';
import 'mrt_providers.dart';

String mrtShelfTitle(AppLocalizations l10n, String id) => switch (id) {
  'slider' => l10n.mrtShelfSlider,
  'newTracks' => l10n.mrtShelfNewTracks,
  'weeklyTopSongs' => l10n.mrtShelfWeeklyTopSongs,
  'monthlyTopSongs' => l10n.mrtShelfMonthlyTopSongs,
  'djMixes' => l10n.mrtShelfDjMixes,
  'topPlaylists' => l10n.mrtShelfTopPlaylists,
  'updatedPlaylists' => l10n.mrtShelfUpdatedPlaylists,
  _ => l10n.clientSourceMrtehran,
};

IconData _shelfIcon(String id) => switch (id) {
  'slider' => LucideIcons.sparkles,
  'newTracks' => LucideIcons.disc3,
  'weeklyTopSongs' || 'monthlyTopSongs' => LucideIcons.trendingUp,
  'djMixes' => LucideIcons.audioLines,
  _ => LucideIcons.listMusic,
};

void _push(BuildContext context, Widget page) {
  AppHaptics.light();
  Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(builder: (_) => page));
}

void openMrtList(BuildContext context, ClientPlaylist list) =>
    _push(context, ClientPlaylistPage(playlist: list));

void openMrtArtist(BuildContext context, MrtArtist artist) =>
    _push(context, MrtArtistScreen(artist: artist));

/// Path of the song playing now, to mark the matching MrTehran row.
String? _playingPath(WidgetRef ref) =>
    ref.watch(playbackProvider.select((s) => s.currentSong?.path));

/// Shared "tap a row -> play the list from it" state.
mixin _MrtPlayState<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  String? loadingKey;

  Future<void> playList(String key, List<MrtTrack> list, int index) async {
    if (loadingKey == key) return;
    AppHaptics.light();
    setState(() => loadingKey = key);
    final tracks = [for (final t in list) t.toClientTrack()];
    await runClientPlay(
      context,
      list[index].title,
      () => ref.read(clientPlaybackProvider).playTracks(tracks, index),
    );
    if (mounted && loadingKey == key) setState(() => loadingKey = null);
  }

  Widget trackRow(
    BuildContext context,
    String keyPrefix,
    List<MrtTrack> list,
    int i, {
    int? rank,
  }) {
    final t = list[i];
    final key = '$keyPrefix:${t.id}';
    return ClientTrackRow(
      key: ValueKey('mrt_row_$key'),
      rank: rank,
      title: t.title,
      subtitle: t.artist,
      artworkUrl: t.thumbnail ?? t.artwork,
      loading: loadingKey == key,
      playing: _playingPath(ref) == t.audio,
      trailing: t.duration > Duration.zero
          ? Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Text(
                UiUtils.clock(context, t.duration),
                style: AppFonts.jostStyle(color: Colors.white54, fontSize: 12),
              ),
            )
          : null,
      onTap: () => playList(key, list, i),
    );
  }
}

// ---- Home ---------------------------------------------------------------------

/// The MrTehran home shelves (one sliver group).
class MrtHomeShelves extends ConsumerStatefulWidget {
  const MrtHomeShelves({super.key, required this.home});
  final MrtHome home;

  @override
  ConsumerState<MrtHomeShelves> createState() => _MrtHomeShelvesState();
}

class _MrtHomeShelvesState extends ConsumerState<MrtHomeShelves>
    with _MrtPlayState {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final slivers = <Widget>[];
    for (final s in widget.home.shelves) {
      slivers.add(
        SliverToBoxAdapter(
          child: ClientSectionHeader(
            key: ValueKey('mrt_shelf_${s.id}'),
            title: mrtShelfTitle(l10n, s.id),
            icon: _shelfIcon(s.id),
          ),
        ),
      );
      if (s.kind == MrtShelfKind.playlists) {
        slivers.add(
          SliverToBoxAdapter(
            child: ClientCardShelf(
              keyPrefix: 'mrt_pl_${s.id}',
              cards: [
                for (final p in s.playlists)
                  ClientCardData(title: p.name, artworkUrl: p.thumbnail),
              ],
              onTap: (i) =>
                  openMrtList(context, s.playlists[i].toClientPlaylist()),
            ),
          ),
        );
      } else if (s.id == 'slider' || s.id == 'djMixes') {
        // Big artwork cards for the featured row and the mixes.
        slivers.add(
          SliverToBoxAdapter(
            child: ClientCardShelf(
              keyPrefix: 'mrt_card_${s.id}',
              cardWidth: s.id == 'slider' ? 168 : 128,
              loadingIndex: () {
                final i = s.tracks.indexWhere(
                  (t) => loadingKey == '${s.id}:${t.id}',
                );
                return i < 0 ? null : i;
              }(),
              cards: [
                for (final t in s.tracks)
                  ClientCardData(
                    title: t.title,
                    subtitle: t.artist,
                    artworkUrl: t.artwork ?? t.thumbnail,
                  ),
              ],
              onTap: (i) => playList('${s.id}:${s.tracks[i].id}', s.tracks, i),
            ),
          ),
        );
      } else {
        final top = s.id.contains('Top');
        slivers.add(
          SliverToBoxAdapter(
            child: ClientQuickGrid(
              key: ValueKey('mrt_grid_${s.id}'),
              itemCount: s.tracks.length.clamp(0, 20),
              itemBuilder: (context, i) => trackRow(
                context,
                s.id,
                s.tracks,
                i,
                rank: top ? i + 1 : null,
              ),
            ),
          ),
        );
      }
    }
    return SliverMainAxisGroup(slivers: slivers);
  }
}

// ---- Search -------------------------------------------------------------------

class MrtSearchResultsView extends ConsumerStatefulWidget {
  const MrtSearchResultsView({super.key, required this.results});
  final MrtSearchResults results;

  @override
  ConsumerState<MrtSearchResultsView> createState() =>
      _MrtSearchResultsViewState();
}

class _MrtSearchResultsViewState extends ConsumerState<MrtSearchResultsView>
    with _MrtPlayState {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final r = widget.results;
    if (r.isEmpty) {
      return SliverToBoxAdapter(
        child: ClientInlineMessage(
          icon: LucideIcons.searchX,
          text: l10n.mrtSearchEmpty,
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        if (r.artists.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: ClientSectionHeader(
              key: const ValueKey('mrt_search_artists'),
              title: l10n.artists,
              icon: LucideIcons.micVocal,
            ),
          ),
          SliverToBoxAdapter(
            child: ClientCardShelf(
              keyPrefix: 'mrt_artist',
              cardWidth: 104,
              cards: [
                for (final a in r.artists)
                  ClientCardData(
                    title: a.name,
                    artworkUrl: a.wallpaper,
                    icon: LucideIcons.user,
                    round: true,
                  ),
              ],
              onTap: (i) => openMrtArtist(context, r.artists[i]),
            ),
          ),
        ],
        if (r.tracks.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: ClientSectionHeader(
              key: const ValueKey('mrt_search_songs'),
              title: l10n.songs,
              icon: LucideIcons.music,
            ),
          ),
          SliverList.builder(
            itemCount: r.tracks.length,
            itemBuilder: (context, i) =>
                trackRow(context, 'search', r.tracks, i),
          ),
        ],
        if (r.albums.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: ClientSectionHeader(title: l10n.albums, icon: LucideIcons.disc3),
          ),
          SliverToBoxAdapter(
            child: ClientCardShelf(
              keyPrefix: 'mrt_album',
              cards: [
                for (final a in r.albums)
                  ClientCardData(
                    title: a.title,
                    subtitle: a.artist,
                    artworkUrl: a.artwork,
                    icon: LucideIcons.disc3,
                  ),
              ],
              onTap: (i) => openMrtList(context, r.albums[i].toClientPlaylist()),
            ),
          ),
        ],
        if (r.playlists.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: ClientSectionHeader(
              title: l10n.playlists,
              icon: LucideIcons.listMusic,
            ),
          ),
          SliverToBoxAdapter(
            child: ClientCardShelf(
              keyPrefix: 'mrt_search_pl',
              cards: [
                for (final p in r.playlists)
                  ClientCardData(title: p.name, artworkUrl: p.thumbnail),
              ],
              onTap: (i) =>
                  openMrtList(context, r.playlists[i].toClientPlaylist()),
            ),
          ),
        ],
      ],
    );
  }
}

// ---- Artist ---------------------------------------------------------------------

class MrtArtistScreen extends ConsumerStatefulWidget {
  const MrtArtistScreen({super.key, required this.artist});
  final MrtArtist artist;

  @override
  ConsumerState<MrtArtistScreen> createState() => _MrtArtistScreenState();
}

class _MrtArtistScreenState extends ConsumerState<MrtArtistScreen>
    with _MrtPlayState {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final async = ref.watch(mrtArtistProvider(widget.artist.id));
    final page = async.value;
    final artist = page?.artist.name.isNotEmpty == true
        ? page!.artist
        : widget.artist;
    final top = MediaQuery.paddingOf(context).top;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final digits = UiUtils.digitsOf(context);

    final body = <Widget>[];
    if (async.hasError) {
      body.add(
        SliverToBoxAdapter(
          child: ClientInlineMessage(
            icon: LucideIcons.cloudOff,
            text: l10n.onlineLoadFailed,
            action: l10n.retry,
            onAction: () =>
                ref.invalidate(mrtArtistProvider(widget.artist.id)),
          ),
        ),
      );
    } else if (page == null) {
      body.add(const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 6)));
    } else {
      if (page.topSongs.isNotEmpty) {
        body
          ..add(
            SliverToBoxAdapter(
              child: ClientSectionHeader(
                key: const ValueKey('mrt_artist_top'),
                title: l10n.mrtArtistTopSongs,
                icon: LucideIcons.trendingUp,
              ),
            ),
          )
          ..add(
            SliverList.builder(
              itemCount: page.topSongs.length.clamp(0, 10),
              itemBuilder: (context, i) =>
                  trackRow(context, 'top', page.topSongs, i, rank: i + 1),
            ),
          );
      }
      if (page.albums.isNotEmpty) {
        body
          ..add(
            SliverToBoxAdapter(
              child: ClientSectionHeader(
                title: l10n.albums,
                icon: LucideIcons.disc3,
              ),
            ),
          )
          ..add(
            SliverToBoxAdapter(
              child: ClientCardShelf(
                keyPrefix: 'mrt_artist_album',
                cards: [
                  for (final a in page.albums)
                    ClientCardData(
                      title: a.title,
                      subtitle: a.artist,
                      artworkUrl: a.artwork,
                      icon: LucideIcons.disc3,
                    ),
                ],
                onTap: (i) =>
                    openMrtList(context, page.albums[i].toClientPlaylist()),
              ),
            ),
          );
      }
      if (page.singles.isNotEmpty) {
        body
          ..add(
            SliverToBoxAdapter(
              child: ClientSectionHeader(
                title: l10n.mrtArtistSingles,
                icon: LucideIcons.music,
              ),
            ),
          )
          ..add(
            SliverList.builder(
              itemCount: page.singles.length.clamp(0, 10),
              itemBuilder: (context, i) =>
                  trackRow(context, 'single', page.singles, i),
            ),
          );
      }
      if (page.playlists.isNotEmpty) {
        body
          ..add(
            SliverToBoxAdapter(
              child: ClientSectionHeader(
                title: l10n.playlists,
                icon: LucideIcons.listMusic,
              ),
            ),
          )
          ..add(
            SliverToBoxAdapter(
              child: ClientCardShelf(
                keyPrefix: 'mrt_artist_pl',
                cards: [
                  for (final p in page.playlists)
                    ClientCardData(title: p.name, artworkUrl: p.thumbnail),
                ],
                onTap: (i) =>
                    openMrtList(context, page.playlists[i].toClientPlaylist()),
              ),
            ),
          );
      }
      if (page.similar.isNotEmpty) {
        body
          ..add(
            SliverToBoxAdapter(
              child: ClientSectionHeader(
                title: l10n.mrtArtistSimilar,
                icon: LucideIcons.users,
              ),
            ),
          )
          ..add(
            SliverToBoxAdapter(
              child: ClientCardShelf(
                keyPrefix: 'mrt_similar',
                cardWidth: 104,
                cards: [
                  for (final a in page.similar)
                    ClientCardData(
                      title: a.name,
                      artworkUrl: a.wallpaper,
                      icon: LucideIcons.user,
                      round: true,
                    ),
                ],
                onTap: (i) => openMrtArtist(context, page.similar[i]),
              ),
            ),
          );
      }
      if (page.topSongs.isEmpty &&
          page.albums.isEmpty &&
          page.singles.isEmpty &&
          page.playlists.isEmpty &&
          page.similar.isEmpty) {
        body.add(
          SliverToBoxAdapter(
            key: const ValueKey('mrt_artist_empty'),
            child: ClientInlineMessage(
              icon: LucideIcons.music,
              text: l10n.clientArtistEmpty,
            ),
          ),
        );
      }
    }

    final playable = page?.topSongs ?? const <MrtTrack>[];
    return Scaffold(
      backgroundColor: Colors.black,
      body: CustomScrollView(
        physics: const NovaScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 1.25,
                  child: artist.wallpaper == null
                      ? const ColoredBox(color: kClientSurface)
                      : OptimizedImage(
                          imageUrl: artist.wallpaper!,
                          fit: BoxFit.cover,
                          cacheWidth: (MediaQuery.sizeOf(context).width * dpr)
                              .round(),
                        ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x66000000), Color(0x00000000), Colors.black],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: top + 6,
                  start: 12,
                  child: GlassIconButton(
                    key: const ValueKey('mrt_artist_back'),
                    tooltip: l10n.back,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icons.arrow_back_ios_new_rounded,
                    iconSize: 19,
                  ),
                ),
                PositionedDirectional(
                  start: 20,
                  end: 20,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        artist.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.jostStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (artist.followers > 0)
                            l10n.mrtFollowers(
                              localizeNumber(artist.followers, digits),
                            ),
                          l10n.mrtSourceLabel,
                        ].join(' · '),
                        style: AppFonts.jostStyle(
                          color: Colors.white60,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: FilledButton.icon(
                key: const ValueKey('mrt_artist_play'),
                style: FilledButton.styleFrom(
                  backgroundColor: kClientGreen,
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(46),
                ),
                onPressed: playable.isEmpty || loadingKey != null
                    ? null
                    : () => playList('top:${playable.first.id}', playable, 0),
                icon: const Icon(LucideIcons.play, size: 18),
                label: Text(l10n.mrtArtistTopSongs),
              ),
            ),
          ),
          ...body,
          const SliverToBoxAdapter(child: SizedBox(height: 160)),
        ],
      ),
    );
  }
}
