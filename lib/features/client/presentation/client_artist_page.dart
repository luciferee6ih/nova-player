// A YouTube Music artist page: header art, Play / Radio, top songs, then
// the artist's shelves (albums, singles, videos, similar artists). An
// artist without a browse id is searched instead (client_home_tab.dart).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/glass/glass_components.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

import '../data/models/client_models.dart';
import '../playback/client_playback.dart';
import '../providers/client_pages_providers.dart';
import '../providers/client_providers.dart';
import 'client_play_feedback.dart';
import 'client_playlist_page.dart';
import 'client_shelves.dart';
import 'client_widgets.dart';

class ClientArtistPage extends ConsumerStatefulWidget {
  const ClientArtistPage({super.key, required this.artist});

  /// The artist as a shelf / search result showed it (name, art, id).
  final ClientArtist artist;

  @override
  ConsumerState<ClientArtistPage> createState() => _ClientArtistPageState();
}

class _ClientArtistPageState extends ConsumerState<ClientArtistPage> {
  /// Row / button whose first stream is being resolved (spinner on it).
  String? _loadingKey;

  Future<void> _start(
    String key,
    String title,
    Future<ClientPlayResult> Function() start,
  ) async {
    if (_loadingKey == key) return;
    AppHaptics.light();
    setState(() => _loadingKey = key);
    await runClientPlay(context, title, start);
    if (mounted && _loadingKey == key) setState(() => _loadingKey = null);
  }

  void _push(Widget page) {
    AppHaptics.light();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  void _openItem(ClientItem item, List<ClientItem> shelf) {
    switch (item) {
      case ClientTrack t:
        final tracks = shelf
            .whereType<ClientTrack>()
            .where((x) => x.isPlayable)
            .toList();
        final i = tracks.indexOf(t);
        if (i < 0) return;
        _start(
          'card:${t.key}',
          t.title,
          () => ref.read(clientPlaybackProvider).playTracks(tracks, i),
        );
      case ClientPlaylist p:
        _push(ClientPlaylistPage(playlist: p));
      case ClientAlbum a:
        final asPlaylist = clientPlaylistForAlbum(a);
        if (asPlaylist != null) _push(ClientPlaylistPage(playlist: asPlaylist));
      case ClientArtist a:
        if (a.ytBrowseId != null && a.ytBrowseId != widget.artist.ytBrowseId) {
          _push(ClientArtistPage(artist: a));
        }
      case ClientMood m:
        _push(ClientMoodPage(mood: m));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final id = widget.artist.ytBrowseId ?? '';
    final async = ref.watch(clientArtistProvider(id));
    final page = async.value;
    final artist = page ?? widget.artist;
    final top = MediaQuery.paddingOf(context).top;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final playingId = ref.watch(
      playbackProvider.select((s) => OnlineStreamHook.videoIdOf(s.currentSong)),
    );
    final songs = (page?.topTracks ?? const <ClientTrack>[])
        .where((t) => t.isPlayable)
        .toList();

    final body = <Widget>[];
    if (async.hasError && page == null) {
      body.add(
        SliverToBoxAdapter(
          key: const ValueKey('client_artist_error'),
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: ClientInlineMessage(
              icon: LucideIcons.cloudOff,
              text: async.error is ClientOfflineException
                  ? l10n.offlineClientNeedsConnection
                  : l10n.onlineLoadFailed,
              action: l10n.retry,
              onAction: () => ref.invalidate(clientArtistProvider(id)),
            ),
          ),
        ),
      );
    } else if (page == null) {
      body.add(const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 6)));
    } else {
      if (songs.isNotEmpty) {
        body
          ..add(
            SliverToBoxAdapter(
              child: ClientSectionHeader(
                key: const ValueKey('client_artist_top'),
                title: l10n.topSongs,
                icon: LucideIcons.trendingUp,
              ),
            ),
          )
          ..add(
            SliverList.builder(
              itemCount: songs.length.clamp(0, 10),
              itemBuilder: (context, i) {
                final t = songs[i];
                final key = 'top:${t.key}';
                return ClientTrackRow(
                  key: ValueKey('client_artist_row_$i'),
                  title: t.title,
                  subtitle: (t.album ?? '').isNotEmpty
                      ? t.album!
                      : t.artistLine,
                  artworkUrl: t.artworkUrl,
                  rank: i + 1,
                  loading: _loadingKey == key,
                  playing: playingId != null && playingId == t.ytVideoId,
                  onTap: () => _start(
                    key,
                    t.title,
                    () => ref.read(clientPlaybackProvider).playTracks(songs, i),
                  ),
                );
              },
            ),
          );
      }
      var shelves = 0;
      for (final (si, section) in page.sections.indexed) {
        final items = section.items
            .where((it) => it is! ClientTrack || it.isPlayable)
            .toList();
        if (items.isEmpty) continue;
        shelves++;
        final loading = items.indexWhere(
          (it) => it is ClientTrack && _loadingKey == 'card:${it.key}',
        );
        body
          ..add(
            SliverToBoxAdapter(
              child: ClientSectionHeader(title: section.title),
            ),
          )
          ..add(
            SliverToBoxAdapter(
              child: ClientCardShelf(
                keyPrefix: 'client_artist_shelf_$si',
                cardWidth: items.every((it) => it is ClientArtist) ? 104 : 128,
                loadingIndex: loading < 0 ? null : loading,
                cards: [for (final it in items) _cardFor(it)],
                onTap: (i) => _openItem(items[i], items),
              ),
            ),
          );
      }
      if (songs.isEmpty && shelves == 0) {
        body.add(
          SliverToBoxAdapter(
            key: const ValueKey('client_artist_empty'),
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ClientInlineMessage(
                icon: LucideIcons.music,
                text: l10n.clientArtistEmpty,
              ),
            ),
          ),
        );
      }
    }

    final bool busy = _loadingKey == 'play' || _loadingKey == 'radio';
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
                  child: artist.artworkUrl == null
                      ? const ColoredBox(color: kClientSurface)
                      : OptimizedImage(
                          imageUrl: artist.artworkUrl!,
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
                        colors: [
                          Color(0x66000000),
                          Color(0x00000000),
                          Colors.black,
                        ],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: top + 6,
                  start: 12,
                  child: GlassIconButton(
                    key: const ValueKey('client_artist_back'),
                    icon: Icons.arrow_back_ios_new_rounded,
                    iconSize: 19,
                    tooltip: l10n.back,
                    onPressed: () => Navigator.of(context).maybePop(),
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
                      if ((artist.subtitle ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          artist.subtitle!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.jostStyle(
                            color: Colors.white60,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Row(
                children: [
                  Expanded(
                    child: GlassButton(
                      key: const ValueKey('client_artist_play'),
                      label: l10n.playAll,
                      icon: Icons.play_arrow_rounded,
                      prominent: true,
                      expand: true,
                      onPressed: songs.isEmpty || busy
                          ? null
                          : () => _start(
                              'play',
                              artist.name,
                              () => ref
                                  .read(clientPlaybackProvider)
                                  .playTracks(songs, 0),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GlassButton(
                      key: const ValueKey('client_artist_radio'),
                      label: l10n.clientRadioStart,
                      icon: LucideIcons.radio,
                      expand: true,
                      onPressed: songs.isEmpty || busy
                          ? null
                          : () => _start(
                              'radio',
                              artist.name,
                              () => ref
                                  .read(clientPlaybackProvider)
                                  .startRadio(songs.first),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ...body,
          const SliverToBoxAdapter(child: SizedBox(height: 160)),
        ],
      ),
    );
  }

  ClientCardData _cardFor(ClientItem item) => switch (item) {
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
      subtitle: a.subtitle ?? a.year,
      artworkUrl: a.artworkUrl,
      icon: LucideIcons.disc3,
    ),
    ClientArtist a => ClientCardData(
      title: a.name,
      subtitle: a.subtitle,
      artworkUrl: a.artworkUrl,
      icon: LucideIcons.user,
      round: true,
    ),
    ClientMood m => ClientCardData(title: m.title, icon: LucideIcons.compass),
  };
}
