// An online playlist (Spotify or YouTube Music) with Play all / Shuffle.
// Tracks play through the app's own queue (client_playback.dart): only the
// first is resolved up front, the rest are resolved (and Spotify rows
// matched to YouTube) right before they play.

import 'package:flutter/material.dart';
import 'package:nova_player/core/glass/glass_components.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:nova_player/core/services/audio/online_stream_hook.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/stars/presentation/weekly_star_button.dart';
import 'package:nova_player/features/stars/providers/stars_providers.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/widgets/common/optimized_image.dart';

import '../data/models/client_models.dart';
import '../playback/client_playback.dart';
import '../providers/client_pages_providers.dart';
import '../providers/client_providers.dart';
import 'client_play_feedback.dart';
import 'client_widgets.dart';

class ClientPlaylistPage extends ConsumerStatefulWidget {
  const ClientPlaylistPage({super.key, required this.playlist});

  final ClientPlaylist playlist;

  @override
  ConsumerState<ClientPlaylistPage> createState() => _ClientPlaylistPageState();
}

class _ClientPlaylistPageState extends ConsumerState<ClientPlaylistPage> {
  /// Key of the row / button whose first stream is being resolved.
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

  AsyncValue<List<ClientTrack>> _tracks() {
    final p = widget.playlist;
    if (p.tracks.isNotEmpty) return AsyncData(p.tracks);
    final key = clientPlaylistKeyOf(p);
    if (key == null) return const AsyncData([]);
    return ref.watch(clientPlaylistTracksProvider(key));
  }

  void _retry() {
    final key = clientPlaylistKeyOf(widget.playlist);
    if (key != null) ref.invalidate(clientPlaylistTracksProvider(key));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final p = widget.playlist;
    final spotify = p.source == ClientSource.spotify;
    final async = _tracks();
    final tracks = async.value ?? const <ClientTrack>[];
    final playingId = ref.watch(
      playbackProvider.select((s) => OnlineStreamHook.videoIdOf(s.currentSong)),
    );
    final top = MediaQuery.paddingOf(context).top;
    final count = tracks.isNotEmpty ? tracks.length : p.trackCount;
    final byline = [
      if (p.owner != null && p.owner!.trim().isNotEmpty) p.owner!.trim(),
      if (count != null && count > 0) l10n.songsCount(count),
    ].join(' · ');

    final Widget? message = switch (async) {
      AsyncError(:final error) => ClientInlineMessage(
        icon: error is ClientPlaylistRestricted
            ? LucideIcons.lock
            : LucideIcons.cloudOff,
        text: error is ClientPlaylistRestricted
            ? l10n.clientPlaylistRestricted
            : error is ClientOfflineException
            ? l10n.offlineClientNeedsConnection
            : l10n.onlineLoadFailed,
        action: error is ClientPlaylistRestricted ? null : l10n.retry,
        onAction: error is ClientPlaylistRestricted ? null : _retry,
      ),
      AsyncData(:final value) when value.isEmpty => ClientInlineMessage(
        icon: spotify ? LucideIcons.lock : LucideIcons.listMusic,
        // Spotify answers an empty list for a playlist it will not share;
        // only a playlist it says is empty is shown as empty.
        text: spotify && (p.trackCount ?? 1) > 0
            ? l10n.clientPlaylistRestricted
            : l10n.clientPlaylistEmpty,
      ),
      _ => null,
    };
    final bool canPlay = tracks.isNotEmpty && _loadingKey == null;

    return Scaffold(
      backgroundColor: Colors.black,
      body: CustomScrollView(
        physics: const NovaScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(8, top + 4, 8, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4, top: 2),
                  // The glyph follows the text direction (points right in
                  // Persian).
                  child: GlassIconButton(
                    key: const ValueKey('client_playlist_back'),
                    tooltip: l10n.back,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icons.arrow_back_ios_new_rounded,
                    iconSize: 19,
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _PlaylistHeader(playlist: p, byline: byline),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('client_playlist_play_all'),
                      onPressed: canPlay
                          ? () => _start(
                              'play_all',
                              tracks.first.title,
                              () => ref
                                  .read(clientPlaybackProvider)
                                  .playTracks(tracks, 0),
                            )
                          : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: kClientGreen,
                        foregroundColor: Colors.black,
                        disabledBackgroundColor: kClientGreen.withValues(
                          alpha: 0.25,
                        ),
                        minimumSize: const Size.fromHeight(48),
                        shape: const StadiumBorder(),
                      ),
                      icon: _loadingKey == 'play_all'
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.black,
                              ),
                            )
                          : const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        l10n.playAll,
                        style: AppFonts.jostStyle(
                          color: Colors.black,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('client_playlist_shuffle'),
                      onPressed: canPlay
                          ? () => _start(
                              'shuffle',
                              p.title,
                              () => ref
                                  .read(clientPlaybackProvider)
                                  .shuffleTracks(tracks),
                            )
                          : null,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kClientGreen,
                        side: BorderSide(
                          color: kClientGreen.withValues(
                            alpha: canPlay ? 0.8 : 0.25,
                          ),
                        ),
                        minimumSize: const Size.fromHeight(48),
                        shape: const StadiumBorder(),
                      ),
                      icon: _loadingKey == 'shuffle'
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: kClientGreen,
                              ),
                            )
                          : const Icon(LucideIcons.shuffle, size: 18),
                      label: Text(
                        l10n.clientShuffle,
                        style: AppFonts.jostStyle(
                          color: kClientGreen,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (message != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: message,
              ),
            )
          else if (async.isLoading && tracks.isEmpty)
            const SliverToBoxAdapter(child: ClientRowsSkeleton(count: 6))
          else
            SliverList.builder(
              itemCount: tracks.length,
              itemBuilder: (context, i) {
                final t = tracks[i];
                final key = 'pl:$i:${t.key}';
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
                  onTap: () => _start(
                    key,
                    t.title,
                    () =>
                        ref.read(clientPlaybackProvider).playTracks(tracks, i),
                  ),
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }
}

class _PlaylistHeader extends StatelessWidget {
  const _PlaylistHeader({required this.playlist, required this.byline});

  final ClientPlaylist playlist;
  final String byline;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    const double art = 196;
    final source = switch (playlist.source) {
      ClientSource.spotify => l10n.sourceSpotify,
      ClientSource.mrtehran => l10n.clientSourceMrtehran,
      _ => l10n.clientSourceYtm,
    };
    return Column(
      children: [
        SizedBox.square(
          dimension: art,
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(UiUtils.artCorner(14)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x80000000),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: playlist.artworkUrl == null
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: kClientSurface,
                        borderRadius: BorderRadius.circular(
                          UiUtils.artCorner(14),
                        ),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.queue_music_rounded,
                          color: kClientGreen,
                          size: 64,
                        ),
                      ),
                    )
                  : OptimizedImage(
                      imageUrl: playlist.artworkUrl,
                      width: art,
                      height: art,
                      cacheWidth: (art * dpr).round(),
                      cacheHeight: (art * dpr).round(),
                      borderRadius: BorderRadius.circular(
                        UiUtils.artCorner(14),
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            playlist.title,
            key: const ValueKey('client_playlist_title'),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jostStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            byline.isEmpty ? source : '$source · $byline',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.jostStyle(color: Colors.white60, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

/// A YouTube Music mood / genre page: its playlists (and any songs).
class ClientMoodPage extends ConsumerStatefulWidget {
  const ClientMoodPage({super.key, required this.mood});

  final ClientMood mood;

  @override
  ConsumerState<ClientMoodPage> createState() => _ClientMoodPageState();
}

class _ClientMoodPageState extends ConsumerState<ClientMoodPage> {
  String? _loadingKey;

  Future<void> _play(String key, List<ClientTrack> tracks, int index) async {
    if (_loadingKey == key) return;
    AppHaptics.light();
    setState(() => _loadingKey = key);
    await runClientPlay(
      context,
      tracks[index].title,
      () => ref.read(clientPlaybackProvider).playTracks(tracks, index),
    );
    if (mounted && _loadingKey == key) setState(() => _loadingKey = null);
  }

  void _open(ClientPlaylist p) {
    AppHaptics.light();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ClientPlaylistPage(playlist: p)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final async = ref.watch(clientMoodSectionsProvider(widget.mood));
    final top = MediaQuery.paddingOf(context).top;
    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(8, top + 4, 16, 0),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: GlassIconButton(
                  key: const ValueKey('client_mood_back'),
                  tooltip: l10n.back,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icons.arrow_back_ios_new_rounded,
                  iconSize: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.mood.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.jostStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
    final sections = async.value;
    if (sections != null) {
      var shown = 0;
      for (final (si, section) in sections.indexed) {
        final playlists = section.items.whereType<ClientPlaylist>().toList();
        final tracks = section.items
            .whereType<ClientTrack>()
            .where((t) => t.isPlayable)
            .toList();
        if (playlists.isEmpty && tracks.isEmpty) continue;
        shown++;
        slivers.add(
          SliverToBoxAdapter(
            child: ClientSectionHeader(
              title: section.title,
              icon: playlists.isNotEmpty
                  ? LucideIcons.listMusic
                  : LucideIcons.music,
            ),
          ),
        );
        if (playlists.isNotEmpty) {
          slivers.add(
            SliverToBoxAdapter(
              child: ClientPlaylistShelf(
                keyPrefix: 'mood_playlist_$si',
                playlists: playlists,
                onOpen: _open,
              ),
            ),
          );
        }
        if (tracks.isNotEmpty) {
          slivers.add(
            SliverList.builder(
              itemCount: tracks.length,
              itemBuilder: (context, i) {
                final key = 'mood:$si:${tracks[i].key}';
                return ClientTrackRow(
                  key: ValueKey(key),
                  title: tracks[i].title,
                  subtitle: tracks[i].artistLine,
                  artworkUrl: tracks[i].artworkUrl,
                  loading: _loadingKey == key,
                  onTap: () => _play(key, tracks, i),
                );
              },
            ),
          );
        }
      }
      if (shown == 0) {
        slivers.add(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ClientInlineMessage(
                icon: LucideIcons.listMusic,
                text: l10n.onlineNoResults,
              ),
            ),
          ),
        );
      }
    } else if (async.hasError) {
      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: ClientInlineMessage(
              icon: LucideIcons.cloudOff,
              text: async.error is ClientOfflineException
                  ? l10n.offlineClientNeedsConnection
                  : l10n.onlineLoadFailed,
              action: l10n.retry,
              onAction: () =>
                  ref.invalidate(clientMoodSectionsProvider(widget.mood)),
            ),
          ),
        ),
      );
    } else {
      slivers.add(const SliverToBoxAdapter(child: ClientRowsSkeleton()));
    }
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 120)));
    return Scaffold(
      backgroundColor: Colors.black,
      body: CustomScrollView(
        physics: const NovaScrollPhysics(),
        slivers: slivers,
      ),
    );
  }
}
