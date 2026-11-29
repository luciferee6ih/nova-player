// YouTube Music (InnerTube WEB_REMIX) response parsers.
//
// Ported to Dart from BitChord's InnertubeParser
// (https://github.com/kushagrasinghx/BitChord, GPL-3.0, same licence as
// NOVA Player). Credit to the BitChord authors for working out the renderer
// shapes; any bugs in this port are ours.
//
// Every function here is pure (JSON in, models out) and never throws on an
// unexpected shape: a missing field drops the row, not the page. That keeps
// the parsers testable against captured fixtures and lets them run inside
// `Isolate.run`.

import '../data/models/client_models.dart';

// ---- Tiny null-safe JSON navigation ----------------------------------------

Map<String, dynamic>? _o(Object? node, String key) {
  if (node is Map) {
    final v = node[key];
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return v.cast<String, dynamic>();
  }
  return null;
}

List<dynamic>? _a(Object? node, String key) {
  if (node is Map) {
    final v = node[key];
    if (v is List) return v;
  }
  return null;
}

String? _s(Object? node, String key) {
  if (node is Map) {
    final v = node[key];
    if (v is String) return v;
    if (v is num || v is bool) return v.toString();
  }
  return null;
}

/// Joins a `{runs: [{text}]}` object into one string ('' when absent).
String _runs(Object? node) {
  final runs = _a(node, 'runs');
  if (runs == null) return _s(node, 'simpleText') ?? '';
  return runs.map((r) => _s(r, 'text') ?? '').join();
}

/// Largest thumbnail (YouTube lists them smallest first).
String? _best(List<dynamic>? thumbs) {
  if (thumbs == null || thumbs.isEmpty) return null;
  return _s(thumbs.last, 'url');
}

bool _isNotSquare(List<dynamic>? thumbs) {
  if (thumbs == null || thumbs.isEmpty) return false;
  final last = thumbs.last;
  final w = double.tryParse(_s(last, 'width') ?? '');
  final h = double.tryParse(_s(last, 'height') ?? '');
  if (w == null || h == null || w <= 0 || h <= 0) return false;
  final r = w / h;
  return r < 0.85 || r > 1.15;
}

/// Depth-first collection of every object stored under [name], in document
/// order.
List<Map<String, dynamic>> collectRenderers(Object? root, String name) {
  final out = <Map<String, dynamic>>[];
  void walk(Object? node) {
    if (node is Map) {
      final hit = node[name];
      if (hit is Map<String, dynamic>) {
        out.add(hit);
      } else if (hit is Map) {
        out.add(hit.cast<String, dynamic>());
      }
      for (final v in node.values) {
        walk(v);
      }
    } else if (node is List) {
      for (final v in node) {
        walk(v);
      }
    }
  }

  walk(root);
  return out;
}

bool _hasExplicitBadge(Object? node) {
  if (node is String) return node == 'MUSIC_EXPLICIT_BADGE';
  if (node is List) return node.any(_hasExplicitBadge);
  if (node is Map) return node.values.any(_hasExplicitBadge);
  return false;
}

String? _findString(Object? node, String key) {
  if (node is Map) {
    final v = node[key];
    if (v is String) return v;
    for (final c in node.values) {
      final r = _findString(c, key);
      if (r != null) return r;
    }
  } else if (node is List) {
    for (final c in node) {
      final r = _findString(c, key);
      if (r != null) return r;
    }
  }
  return null;
}

String _pageTypeOf(Map<String, dynamic>? browseEndpoint) =>
    _s(
      _o(
        _o(browseEndpoint, 'browseEndpointContextSupportedConfigs'),
        'browseEndpointContextMusicConfig',
      ),
      'pageType',
    ) ??
    '';

final _duration = RegExp(r'^\d+(:\d{2}){1,2}$');
final _year = RegExp(r'^\d{4}$');
final _tally = RegExp(
  r'^[\d.,]+\s*[KMB]?\s+(plays|views|likes|songs|tracks|subscribers|'
  r'hours?|minutes?|seconds?)\b.*',
  caseSensitive: false,
);
final _videoWord = RegExp(r'\bvideos?\b', caseSensitive: false);
const _typeWords = {
  'song',
  'video',
  'album',
  'single',
  'ep',
  'artist',
  'playlist',
  'podcast',
  'episode',
  'profile',
};
const _releaseWords = {'album', 'single', 'ep'};
const _headerRenderers = [
  'musicResponsiveHeaderRenderer',
  'musicDetailHeaderRenderer',
  'musicImmersiveHeaderRenderer',
  'musicVisualHeaderRenderer',
];

/// Search params for filtered searches (from BitChord's SearchFilter).
abstract final class YtmSearchParams {
  static const songs = 'EgWKAQIIAWoKEAkQChAFEAMQBA==';
  static const videos = 'EgWKAQIQAWoKEAkQChAFEAMQBA==';
  static const albums = 'EgWKAQIYAWoKEAkQChAFEAMQBA==';
  static const artists = 'EgWKAQIgAWoKEAkQChAFEAMQBA==';
  static const playlists = 'EgWKAQIoAWoKEAkQChAFEAMQBA==';
}

// ---- Credits ----------------------------------------------------------------

class _Credits {
  _Credits();
  final List<ClientArtistRef> artists = [];
  String? albumId;
  String? albumName;
}

_Credits _creditsOf(Iterable<dynamic> runs) {
  final c = _Credits();
  for (final run in runs) {
    final browse = _o(_o(run, 'navigationEndpoint'), 'browseEndpoint');
    final id = _s(browse, 'browseId');
    if (id == null) continue;
    final type = _pageTypeOf(browse);
    final name = (_s(run, 'text') ?? '').trim();
    if (type.contains('ARTIST') || type.contains('USER_CHANNEL')) {
      if (name.isNotEmpty && !c.artists.any((a) => a.ytBrowseId == id)) {
        c.artists.add(ClientArtistRef(name, ytBrowseId: id));
      }
    } else if (type.contains('ALBUM') && c.albumId == null) {
      c.albumId = id;
      c.albumName = name;
    }
  }
  return c;
}

/// Splits a subtitle run list on "•" and returns the names in the first group
/// that contains a linked artist, keeping unlinked co-artists too.
List<ClientArtistRef> _artistsFromRuns(List<dynamic> runs) {
  final groups = <List<dynamic>>[[]];
  for (final r in runs) {
    if ((_s(r, 'text') ?? '').trim() == '•') {
      groups.add([]);
    } else {
      groups.last.add(r);
    }
  }
  for (final g in groups) {
    final hasArtist = g.any((r) {
      final t = _pageTypeOf(_o(_o(r, 'navigationEndpoint'), 'browseEndpoint'));
      return t.contains('ARTIST');
    });
    if (!hasArtist) continue;
    final out = <ClientArtistRef>[];
    for (final r in g) {
      final text = (_s(r, 'text') ?? '').trim();
      if (text.isEmpty || text == ',' || text == '&' || text == '،') continue;
      if (RegExp(r'^[,&،]$|^and$|^و$').hasMatch(text)) continue;
      final browse = _o(_o(r, 'navigationEndpoint'), 'browseEndpoint');
      final id = _s(browse, 'browseId');
      if (out.any((a) => a.name == text)) continue;
      out.add(ClientArtistRef(text, ytBrowseId: id));
    }
    if (out.isNotEmpty) return out;
  }
  return const [];
}

/// Splits an unlinked artist string ("A, B & C") into refs.
List<ClientArtistRef> _splitArtistText(String text) => text
    .split(RegExp(r'\s*(?:,|&|،| x | X | feat\.? | ft\.? )\s*'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .map(ClientArtistRef.new)
    .toList();

// ---- Rows -------------------------------------------------------------------

/// One `musicResponsiveListItemRenderer` row as a track, or null when it is
/// not a playable track (album/artist/playlist rows are browse items).
ClientTrack? parseResponsiveTrack(
  Map<String, dynamic>? r, {
  List<ClientArtistRef> fallbackArtists = const [],
  String? fallbackAlbum,
  String? fallbackAlbumId,
  String? fallbackArtwork,
}) {
  if (r == null) return null;
  final videoId =
      _s(_o(r, 'playlistItemData'), 'videoId') ??
      _s(
        _o(
          _o(
            _o(
              _o(
                _o(_o(r, 'overlay'), 'musicItemThumbnailOverlayRenderer'),
                'content',
              ),
              'musicPlayButtonRenderer',
            ),
            'playNavigationEndpoint',
          ),
          'watchEndpoint',
        ),
        'videoId',
      );
  if (videoId == null) return null;

  final cols = _a(r, 'flexColumns') ?? const [];
  Map<String, dynamic>? col(int i) => i < cols.length
      ? _o(_o(cols[i], 'musicResponsiveListItemFlexColumnRenderer'), 'text')
      : null;
  final title = _runs(col(0));
  if (title.isEmpty) return null;

  final subtitleRuns = _a(col(1), 'runs') ?? const [];
  final subtitle = subtitleRuns.map((x) => _s(x, 'text') ?? '').join();
  final parts = subtitle
      .split(' • ')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();

  String? durationText = parts.isNotEmpty && _duration.hasMatch(parts.last)
      ? parts.last
      : null;
  if (durationText == null) {
    for (final fc in _a(r, 'fixedColumns') ?? const []) {
      final t = _runs(
        _o(_o(fc, 'musicResponsiveListItemFixedColumnRenderer'), 'text'),
      );
      if (_duration.hasMatch(t)) {
        durationText = t;
        break;
      }
    }
  }
  final rowType = parts
      .map((p) => p.toLowerCase())
      .where(_typeWords.contains)
      .firstOrNull;

  final allRuns = <dynamic>[
    for (var i = 0; i < cols.length; i++) ...?_a(col(i), 'runs'),
  ];
  final credits = _creditsOf(allRuns);
  var artists = _artistsFromRuns(subtitleRuns);
  if (artists.isEmpty) artists = List.of(credits.artists);
  if (artists.isEmpty) {
    final plain = parts.where(
      (p) =>
          !_duration.hasMatch(p) &&
          !_typeWords.contains(p.toLowerCase()) &&
          !_tally.hasMatch(p),
    );
    if (plain.isNotEmpty && rowType != null) {
      // "Song • Artist • Album • 3:20" with nothing linked.
      artists = _splitArtistText(plain.first);
    }
  }
  if (artists.isEmpty) artists = fallbackArtists;

  final thumbs = _a(
    _o(_o(_o(r, 'thumbnail'), 'musicThumbnailRenderer'), 'thumbnail'),
    'thumbnails',
  );
  final episode =
      rowType == 'episode' ||
      _findString(r, 'musicVideoType') == 'MUSIC_VIDEO_TYPE_PODCAST_EPISODE';

  return ClientTrack(
    title: title,
    artists: artists,
    album: credits.albumName ?? fallbackAlbum,
    albumId: credits.albumId ?? fallbackAlbumId,
    duration: parseClockDuration(durationText),
    artworkUrl: _best(thumbs) ?? fallbackArtwork,
    ytVideoId: videoId,
    isExplicit: _hasExplicitBadge(r),
    isVideo:
        !episode &&
        (rowType == 'video' ||
            _findString(r, 'musicVideoType') == 'MUSIC_VIDEO_TYPE_OMV' ||
            _findString(r, 'musicVideoType') == 'MUSIC_VIDEO_TYPE_UGC' ||
            _isNotSquare(thumbs)),
    source: ClientSource.ytm,
  );
}

/// A `musicResponsiveListItemRenderer` row that opens a page (album, artist,
/// playlist) rather than playing.
ClientItem? parseResponsiveBrowse(Map<String, dynamic>? r) {
  if (r == null) return null;
  final endpoint = _o(_o(r, 'navigationEndpoint'), 'browseEndpoint');
  final browseId = _s(endpoint, 'browseId');
  if (browseId == null) return null;
  final type = _pageTypeOf(endpoint);
  final cols = _a(r, 'flexColumns') ?? const [];
  Map<String, dynamic>? col(int i) => i < cols.length
      ? _o(_o(cols[i], 'musicResponsiveListItemFlexColumnRenderer'), 'text')
      : null;
  final title = _runs(col(0));
  if (title.isEmpty) return null;
  final subtitleRuns = _a(col(1), 'runs') ?? const [];
  final subtitle = _runs(col(1));
  if (_videoWord.hasMatch(title) || _videoWord.hasMatch(subtitle)) {
    if (!type.contains('ARTIST')) return null;
  }
  final art = _best(
    _a(
      _o(_o(_o(r, 'thumbnail'), 'musicThumbnailRenderer'), 'thumbnail'),
      'thumbnails',
    ),
  );
  final parts = subtitle.split(' • ').map((p) => p.trim()).toList();
  if (type.contains('ALBUM')) {
    var artists = _artistsFromRuns(subtitleRuns);
    if (artists.isEmpty && parts.length > 1) {
      artists = _splitArtistText(parts[1]);
    }
    return ClientAlbum(
      title: title,
      artists: artists,
      year: parts.where(_year.hasMatch).firstOrNull,
      artworkUrl: art,
      ytBrowseId: browseId,
      subtitle: subtitle,
      source: ClientSource.ytm,
    );
  }
  if (type.contains('ARTIST') || type.contains('USER_CHANNEL')) {
    return ClientArtist(
      name: title,
      artworkUrl: art,
      ytBrowseId: browseId,
      subtitle: subtitle,
      source: ClientSource.ytm,
    );
  }
  if (type.contains('PLAYLIST')) {
    return ClientPlaylist(
      title: title,
      subtitle: subtitle,
      owner: parts.length > 1 ? parts[1] : null,
      artworkUrl: art,
      ytBrowseId: browseId,
      source: ClientSource.ytm,
    );
  }
  return null;
}

/// A `musicTwoRowItemRenderer` card (home/artist carousels).
ClientItem? parseTwoRowItem(Map<String, dynamic>? r) {
  if (r == null) return null;
  final title = _runs(_o(r, 'title'));
  if (title.isEmpty) return null;
  final nav = _o(r, 'navigationEndpoint');
  final browse = _o(nav, 'browseEndpoint');
  var browseId = _s(browse, 'browseId');
  var videoId = _s(_o(nav, 'watchEndpoint'), 'videoId');
  if (browseId != null && browseId.startsWith('MPED')) {
    videoId ??= browseId.substring(4);
    browseId = null;
  }
  final thumbs = _a(
    _o(_o(_o(r, 'thumbnailRenderer'), 'musicThumbnailRenderer'), 'thumbnail'),
    'thumbnails',
  );
  final art = _best(thumbs);
  final subtitleRuns = _a(_o(r, 'subtitle'), 'runs') ?? const [];
  final subtitle = _runs(_o(r, 'subtitle'));
  final parts = subtitle
      .split(' • ')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();

  if (browseId == null && videoId != null) {
    var artists = _artistsFromRuns(subtitleRuns);
    if (artists.isEmpty) {
      final name = parts
          .where(
            (p) =>
                !_typeWords.contains(p.toLowerCase()) &&
                !_tally.hasMatch(p) &&
                !_duration.hasMatch(p),
          )
          .firstOrNull;
      if (name != null) artists = _splitArtistText(name);
    }
    final credits = _creditsOf(subtitleRuns);
    return ClientTrack(
      title: title,
      artists: artists,
      album: credits.albumName,
      albumId: credits.albumId,
      artworkUrl: art,
      ytVideoId: videoId,
      isExplicit: _hasExplicitBadge(r),
      isVideo:
          _isNotSquare(thumbs) ||
          (_s(r, 'aspectRatio')?.contains('16_9') ?? false),
      source: ClientSource.ytm,
    );
  }
  if (browseId == null) return null;
  final type = _pageTypeOf(browse);
  if (type.contains('ALBUM') || browseId.startsWith('MPRE')) {
    var artists = _artistsFromRuns(subtitleRuns);
    if (artists.isEmpty && parts.length > 1) {
      artists = _splitArtistText(parts[1]);
    }
    return ClientAlbum(
      title: title,
      artists: artists,
      year: parts.where(_year.hasMatch).firstOrNull,
      artworkUrl: art,
      ytBrowseId: browseId,
      subtitle: subtitle,
      source: ClientSource.ytm,
    );
  }
  if (type.contains('ARTIST') || browseId.startsWith('UC')) {
    return ClientArtist(
      name: title,
      artworkUrl: art,
      ytBrowseId: browseId,
      subtitle: subtitle,
      source: ClientSource.ytm,
    );
  }
  if (_videoWord.hasMatch(title) || _videoWord.hasMatch(subtitle)) {
    if (!browseId.startsWith('VL') && !browseId.startsWith('PL')) return null;
  }
  return ClientPlaylist(
    title: title,
    subtitle: subtitle,
    owner: parts.length > 1 ? parts.last : null,
    artworkUrl: art,
    ytBrowseId: browseId,
    source: ClientSource.ytm,
  );
}

// ---- Search -----------------------------------------------------------------

/// Parses a `search` response (filtered or "All") into grouped results.
/// Music-video rows are dropped unless [includeVideos].
ClientSearchResults parseSearch(
  Map<String, dynamic> response, {
  bool includeVideos = false,
}) {
  final tracks = <ClientTrack>[];
  final albums = <ClientAlbum>[];
  final artists = <ClientArtist>[];
  final playlists = <ClientPlaylist>[];
  final seen = <String>{};

  void addItem(ClientItem item) {
    switch (item) {
      case ClientTrack t:
        if (t.isVideo && !includeVideos) return;
        if (seen.add('v:${t.ytVideoId}')) tracks.add(t);
      case ClientAlbum al:
        if (seen.add('b:${al.ytBrowseId}')) albums.add(al);
      case ClientArtist ar:
        if (seen.add('b:${ar.ytBrowseId}')) artists.add(ar);
      case ClientPlaylist p:
        if (seen.add('b:${p.ytBrowseId}')) playlists.add(p);
      case ClientMood():
        break;
    }
  }

  // "All" tab: the promoted top result sits on a card shelf. When it is an
  // artist card, the rows inside it ("Song • 3:11") are credited by the card
  // rather than by themselves.
  final cardCredit =
      Map<Map<String, dynamic>, List<ClientArtistRef>>.identity();
  for (final card in collectRenderers(response, 'musicCardShelfRenderer')) {
    final item = _parseCardShelf(card);
    if (item != null) addItem(item);
    if (item is ClientArtist) {
      final credit = [ClientArtistRef(item.name, ytBrowseId: item.ytBrowseId)];
      for (final row in collectRenderers(
        card,
        'musicResponsiveListItemRenderer',
      )) {
        cardCredit[row] = credit;
      }
    }
  }
  for (final row in collectRenderers(
    response,
    'musicResponsiveListItemRenderer',
  )) {
    // Browse first: album rows also carry a "play album" videoId.
    final browse = parseResponsiveBrowse(row);
    if (browse != null) {
      addItem(browse);
      continue;
    }
    final t = parseResponsiveTrack(
      row,
      fallbackArtists: cardCredit[row] ?? const [],
    );
    if (t != null) addItem(t);
  }
  return ClientSearchResults(
    tracks: tracks,
    albums: albums,
    artists: artists,
    playlists: playlists,
  );
}

ClientItem? _parseCardShelf(Map<String, dynamic> card) {
  final title = _runs(_o(card, 'title'));
  if (title.isEmpty) return null;
  final titleRuns = _a(_o(card, 'title'), 'runs') ?? const [];
  final nav = titleRuns.isEmpty
      ? null
      : _o(titleRuns.first, 'navigationEndpoint');
  final art = _best(
    _a(
      _o(_o(_o(card, 'thumbnail'), 'musicThumbnailRenderer'), 'thumbnail'),
      'thumbnails',
    ),
  );
  final subtitleRuns = _a(_o(card, 'subtitle'), 'runs') ?? const [];
  final videoId = _s(_o(nav, 'watchEndpoint'), 'videoId');
  if (videoId != null) {
    final parts = _runs(_o(card, 'subtitle')).split(' • ').map((p) => p.trim());
    final type = _findString(nav, 'musicVideoType');
    return ClientTrack(
      title: title,
      artists: _artistsFromRuns(subtitleRuns),
      album: _creditsOf(subtitleRuns).albumName,
      albumId: _creditsOf(subtitleRuns).albumId,
      duration: parseClockDuration(parts.where(_duration.hasMatch).firstOrNull),
      artworkUrl: art,
      ytVideoId: videoId,
      isVideo: type != null && type != 'MUSIC_VIDEO_TYPE_ATV',
      source: ClientSource.ytm,
    );
  }
  final browse = _o(nav, 'browseEndpoint');
  final browseId = _s(browse, 'browseId');
  if (browseId == null) return null;
  final type = _pageTypeOf(browse);
  final subtitle = _runs(_o(card, 'subtitle'));
  if (type.contains('ARTIST')) {
    return ClientArtist(
      name: title,
      artworkUrl: art,
      ytBrowseId: browseId,
      subtitle: subtitle,
      source: ClientSource.ytm,
    );
  }
  if (type.contains('ALBUM')) {
    return ClientAlbum(
      title: title,
      artists: _artistsFromRuns(subtitleRuns),
      artworkUrl: art,
      ytBrowseId: browseId,
      subtitle: subtitle,
      source: ClientSource.ytm,
    );
  }
  if (type.contains('PLAYLIST')) {
    return ClientPlaylist(
      title: title,
      subtitle: subtitle,
      artworkUrl: art,
      ytBrowseId: browseId,
      source: ClientSource.ytm,
    );
  }
  return null;
}

/// Typeahead query strings from `music/get_search_suggestions`.
List<String> parseSearchSuggestions(Map<String, dynamic> response) {
  final out = <String>[];
  for (final r in collectRenderers(response, 'searchSuggestionRenderer')) {
    final q =
        _s(_o(_o(r, 'navigationEndpoint'), 'searchEndpoint'), 'query') ??
        _runs(_o(r, 'suggestion'));
    if (q.trim().isNotEmpty && !out.contains(q)) out.add(q);
  }
  return out;
}

/// Continuation token of a paged response, if any.
String? parseContinuationToken(Object? root) {
  for (final c in collectRenderers(root, 'continuationItemRenderer')) {
    final ep = _o(c, 'continuationEndpoint');
    final token =
        _s(_o(ep, 'continuationCommand'), 'token') ??
        (_a(_o(ep, 'commandExecutorCommand'), 'commands') ?? const [])
            .map((cmd) => _s(_o(cmd, 'continuationCommand'), 'token'))
            .whereType<String>()
            .firstOrNull;
    if (token != null) return token;
  }
  final next = collectRenderers(root, 'nextContinuationData').firstOrNull;
  return _s(next, 'continuation');
}

// ---- Home / shelves ---------------------------------------------------------

List<dynamic> _tabSections(Map<String, dynamic> response) {
  final tabs =
      _a(
        _o(_o(response, 'contents'), 'singleColumnBrowseResultsRenderer'),
        'tabs',
      ) ??
      const [];
  if (tabs.isEmpty) return const [];
  return _a(
        _o(_o(_o(tabs.first, 'tabRenderer'), 'content'), 'sectionListRenderer'),
        'contents',
      ) ??
      const [];
}

ClientSection? _carouselShelf(Map<String, dynamic> carousel) {
  final header = _o(
    _o(carousel, 'header'),
    'musicCarouselShelfBasicHeaderRenderer',
  );
  final title = _runs(_o(header, 'title'));
  final strap = _runs(_o(header, 'strapline'));
  final items = <ClientItem>[];
  for (final c in _a(carousel, 'contents') ?? const []) {
    final item =
        parseTwoRowItem(_o(c, 'musicTwoRowItemRenderer')) ??
        parseResponsiveBrowse(_o(c, 'musicResponsiveListItemRenderer')) ??
        parseResponsiveTrack(_o(c, 'musicResponsiveListItemRenderer'));
    if (item != null) items.add(item);
  }
  final kept = _videoWord.hasMatch(title)
      ? items.whereType<ClientTrack>().cast<ClientItem>().toList()
      : items;
  if (kept.isEmpty) return null;
  final titleRuns = _a(_o(header, 'title'), 'runs') ?? const [];
  Map<String, dynamic>? more;
  for (final r in titleRuns) {
    more ??= _o(_o(r, 'navigationEndpoint'), 'browseEndpoint');
  }
  more ??= _o(
    _o(
      _o(_o(header, 'moreContentButton'), 'buttonRenderer'),
      'navigationEndpoint',
    ),
    'browseEndpoint',
  );
  return ClientSection(
    title: title.isEmpty ? 'For you' : title,
    subtitle: strap.isEmpty ? null : strap,
    items: kept,
    moreBrowseId: _s(more, 'browseId'),
    moreParams: _s(more, 'params'),
  );
}

ClientSection? _plainShelf(Map<String, dynamic> shelf) {
  final title = _runs(_o(shelf, 'title'));
  final items = <ClientItem>[];
  for (final c in _a(shelf, 'contents') ?? const []) {
    final row = _o(c, 'musicResponsiveListItemRenderer');
    final item = parseResponsiveBrowse(row) ?? parseResponsiveTrack(row);
    if (item != null) items.add(item);
  }
  if (items.isEmpty) return null;
  return ClientSection(title: title.isEmpty ? 'For you' : title, items: items);
}

/// Home/explore/new-releases browse responses as shelves.
List<ClientSection> parseShelves(Map<String, dynamic> response) {
  var sections = _tabSections(response);
  final out = <ClientSection>[];
  if (sections.isEmpty) {
    // Continuation envelope: walk for shelves wherever they are.
    for (final c in collectRenderers(response, 'musicCarouselShelfRenderer')) {
      final s = _carouselShelf(c);
      if (s != null) out.add(s);
    }
    for (final p in collectRenderers(response, 'musicShelfRenderer')) {
      final s = _plainShelf(p);
      if (s != null) out.add(s);
    }
    return out;
  }
  for (final section in sections) {
    final carousel = _o(section, 'musicCarouselShelfRenderer');
    final plain = _o(section, 'musicShelfRenderer');
    final s = carousel != null
        ? _carouselShelf(carousel)
        : plain != null
        ? _plainShelf(plain)
        : null;
    if (s != null) out.add(s);
  }
  return out;
}

/// The Moods & genres grid. Drops the personalised "For you" shortcut grid
/// whose buttons repeat later sections (same rule as BitChord).
List<ClientMood> parseMoodsAndGenres(Map<String, dynamic> response) {
  final groups = <(String, List<ClientMood>)>[];
  for (final section in _tabSections(response)) {
    final grid = _o(section, 'gridRenderer');
    if (grid == null) continue;
    final title = _runs(
      _o(_o(_o(grid, 'header'), 'gridHeaderRenderer'), 'title'),
    );
    final items = <ClientMood>[];
    for (final it in _a(grid, 'items') ?? const []) {
      final b = _o(it, 'musicNavigationButtonRenderer');
      if (b == null) continue;
      final ep =
          _o(_o(b, 'clickCommand'), 'browseEndpoint') ??
          _o(_o(b, 'navigationEndpoint'), 'browseEndpoint');
      final id = _s(ep, 'browseId');
      final label = _runs(_o(b, 'buttonText'));
      if (id == null || label.isEmpty) continue;
      final stripe = int.tryParse(_s(_o(b, 'solid'), 'leftStripeColor') ?? '');
      items.add(
        ClientMood(
          title: label,
          browseId: id,
          params: _s(ep, 'params'),
          colorArgb: stripe == null ? null : stripe & 0xFFFFFFFF,
          group: title,
        ),
      );
    }
    if (title.isNotEmpty && items.isNotEmpty) groups.add((title, items));
  }
  final out = <ClientMood>[];
  for (var i = 0; i < groups.length; i++) {
    final later = {
      for (final g in groups.skip(i + 1))
        for (final m in g.$2) '${m.browseId}|${m.params}',
    };
    final shortcuts = groups[i].$2.any(
      (m) => later.contains('${m.browseId}|${m.params}'),
    );
    if (shortcuts || groups[i].$1.toLowerCase() == 'for you') continue;
    out.addAll(groups[i].$2);
  }
  return out;
}

// ---- Album / playlist / artist ---------------------------------------------

Map<String, dynamic>? _pageHeader(Object? root) {
  for (final name in _headerRenderers) {
    final h = collectRenderers(root, name).firstOrNull;
    if (h != null) return h;
  }
  return null;
}

/// Header strapline/subtitle runs (artist credit on release pages).
List<dynamic> _headerCreditRuns(Map<String, dynamic>? header) => [
  ...?_a(_o(header, 'straplineTextOne'), 'runs'),
  ...?_a(_o(header, 'subtitle'), 'runs'),
];

/// Album page (`browse` with an MPREb_ id).
ClientAlbum parseAlbumPage(Map<String, dynamic> response, {String? browseId}) {
  final header = _pageHeader(response);
  final title = _runs(_o(header, 'title'));
  final creditRuns = _headerCreditRuns(header);
  var artists = _artistsFromRuns(
    _a(_o(header, 'straplineTextOne'), 'runs') ?? const [],
  );
  if (artists.isEmpty) {
    artists = _artistsFromRuns(_a(_o(header, 'subtitle'), 'runs') ?? const []);
  }
  if (artists.isEmpty) artists = _creditsOf(creditRuns).artists;
  final subtitle = _runs(_o(header, 'subtitle'));
  final year = subtitle
      .split(' • ')
      .map((p) => p.trim())
      .where(_year.hasMatch)
      .firstOrNull;
  final art = _best(
    _a(
      _o(
        collectRenderers(header, 'musicThumbnailRenderer').firstOrNull,
        'thumbnail',
      ),
      'thumbnails',
    ),
  );
  final tracks = <ClientTrack>[];
  final seen = <String>{};
  for (final shelf in _albumShelves(response)) {
    for (final row in collectRenderers(
      shelf,
      'musicResponsiveListItemRenderer',
    )) {
      final t = parseResponsiveTrack(
        row,
        fallbackArtists: artists,
        fallbackAlbum: title,
        fallbackAlbumId: browseId,
        fallbackArtwork: art,
      );
      if (t == null || !seen.add(t.ytVideoId!)) continue;
      // Album rows have no thumbnail of their own; use the cover.
      tracks.add(
        t.copyWith(
          album: t.album ?? title,
          albumId: t.albumId ?? browseId,
          artworkUrl: t.artworkUrl ?? art,
        ),
      );
    }
  }
  return ClientAlbum(
    title: title,
    artists: artists,
    year: year,
    artworkUrl: art,
    ytBrowseId: browseId,
    ytPlaylistId: _albumPlaylistId(header),
    tracks: tracks,
    subtitle: subtitle,
    source: ClientSource.ytm,
  );
}

/// Track shelves of a release/playlist page: the main column only, so the
/// "more from this artist" carousels underneath are not read as tracks.
List<Object?> _albumShelves(Map<String, dynamic> response) {
  final twoCol = _o(_o(response, 'contents'), 'twoColumnBrowseResultsRenderer');
  if (twoCol != null) {
    final secondary = _o(twoCol, 'secondaryContents');
    final list =
        _a(_o(secondary, 'sectionListRenderer'), 'contents') ?? const [];
    return [
      for (final s in list)
        if (_o(s, 'musicShelfRenderer') != null ||
            _o(s, 'musicPlaylistShelfRenderer') != null)
          s,
    ];
  }
  // Older single-column layout / continuation envelope.
  return [
    ...collectRenderers(response, 'musicShelfRenderer'),
    ...collectRenderers(response, 'musicPlaylistShelfRenderer'),
    ...collectRenderers(response, 'musicPlaylistShelfContinuation'),
    ...collectRenderers(response, 'appendContinuationItemsAction'),
  ];
}

String? _albumPlaylistId(Map<String, dynamic>? header) {
  for (final w in collectRenderers(header, 'watchPlaylistEndpoint')) {
    final id = _s(w, 'playlistId');
    if (id != null) return id;
  }
  for (final w in collectRenderers(header, 'watchEndpoint')) {
    final id = _s(w, 'playlistId');
    if (id != null) return id;
  }
  return null;
}

/// Playlist page (`browse` with a VL… id) or its continuation.
ClientPlaylist parsePlaylistPage(
  Map<String, dynamic> response, {
  String? browseId,
}) {
  final header = _pageHeader(response);
  final title = _runs(_o(header, 'title'));
  final subtitle = [
    _runs(_o(header, 'straplineTextOne')),
    _runs(_o(header, 'subtitle')),
  ].where((s) => s.isNotEmpty).join(' • ');
  final secondSub = _runs(_o(header, 'secondSubtitle'));
  final count = int.tryParse(
    RegExp(
          r'([\d,]+)\s+(songs|tracks|videos)',
          caseSensitive: false,
        ).firstMatch(secondSub)?.group(1)?.replaceAll(',', '') ??
        '',
  );
  final art = _best(
    _a(
      _o(
        collectRenderers(header, 'musicThumbnailRenderer').firstOrNull,
        'thumbnail',
      ),
      'thumbnails',
    ),
  );
  final tracks = <ClientTrack>[];
  final seen = <String>{};
  for (final shelf in _albumShelves(response)) {
    for (final row in collectRenderers(
      shelf,
      'musicResponsiveListItemRenderer',
    )) {
      final t = parseResponsiveTrack(row);
      if (t != null && seen.add(t.ytVideoId!)) tracks.add(t);
    }
  }
  return ClientPlaylist(
    title: title,
    subtitle: subtitle.isEmpty ? null : subtitle,
    owner: _runs(_o(header, 'straplineTextOne')).isEmpty
        ? null
        : _runs(_o(header, 'straplineTextOne')),
    artworkUrl: art,
    ytBrowseId: browseId,
    trackCount: count,
    tracks: tracks,
    continuation: parseContinuationToken(response),
    source: ClientSource.ytm,
  );
}

/// Artist page (`browse` with a UC… id).
ClientArtist parseArtistPage(
  Map<String, dynamic> response, {
  String? browseId,
}) {
  final header = _o(response, 'header');
  final immersive =
      _o(header, 'musicImmersiveHeaderRenderer') ??
      _o(header, 'musicVisualHeaderRenderer') ??
      _pageHeader(response);
  final name = _runs(_o(immersive, 'title'));
  final art = _best(
    _a(
      _o(
        collectRenderers(immersive, 'musicThumbnailRenderer').firstOrNull,
        'thumbnail',
      ),
      'thumbnails',
    ),
  );
  final self = [ClientArtistRef(name, ytBrowseId: browseId)];
  final top = <ClientTrack>[];
  final sections = <ClientSection>[];
  for (final section in _tabSections(response)) {
    final shelf = _o(section, 'musicShelfRenderer');
    if (shelf != null) {
      for (final c in _a(shelf, 'contents') ?? const []) {
        final t = parseResponsiveTrack(
          _o(c, 'musicResponsiveListItemRenderer'),
          fallbackArtists: self,
        );
        if (t != null) top.add(t);
      }
      continue;
    }
    final carousel = _o(section, 'musicCarouselShelfRenderer');
    if (carousel != null) {
      final s = _carouselShelf(carousel);
      if (s != null) sections.add(s);
    }
  }
  String? watchPlaylist(String button) => _s(
    _o(
      _o(_o(_o(immersive, button), 'buttonRenderer'), 'navigationEndpoint'),
      'watchEndpoint',
    ),
    'playlistId',
  );
  return ClientArtist(
    name: name,
    artworkUrl: art,
    ytBrowseId: browseId,
    subtitle: _runs(
      _o(
        _o(_o(immersive, 'subscriptionButton'), 'subscribeButtonRenderer'),
        'subscriberCountText',
      ),
    ),
    topTracks: top,
    sections: sections,
    radioPlaylistId: watchPlaylist('startRadioButton'),
    shufflePlaylistId: watchPlaylist('playButton'),
    source: ClientSource.ytm,
  );
}

// ---- Radio / watch queue ---------------------------------------------------

/// Tracks of a `next` response (radio / watch playlist), in queue order.
/// With [preferAudio], a song/video pair is returned as its audio (ATV) half.
List<ClientTrack> parseWatchQueue(
  Map<String, dynamic> response, {
  bool preferAudio = true,
}) {
  final replacements = <String, Map<String, dynamic>>{};
  final dropped = <String>{};
  if (preferAudio) {
    for (final w in collectRenderers(
      response,
      'playlistPanelVideoWrapperRenderer',
    )) {
      final halves = <Map<String, dynamic>>[
        ?_o(_o(w, 'primaryRenderer'), 'playlistPanelVideoRenderer'),
        for (final c in _a(w, 'counterpart') ?? const [])
          ?_o(_o(c, 'counterpartRenderer'), 'playlistPanelVideoRenderer'),
      ];
      if (halves.isEmpty) continue;
      final primaryId = _s(halves.first, 'videoId');
      final audio = halves.where(_isAtv).firstOrNull;
      if (primaryId == null || audio == null) continue;
      replacements[primaryId] = audio;
      for (final h in halves) {
        if (!identical(h, halves.first)) {
          final id = _s(h, 'videoId');
          if (id != null) dropped.add(id);
        }
      }
    }
  }
  final out = <String, ClientTrack>{};
  for (final r in collectRenderers(response, 'playlistPanelVideoRenderer')) {
    final id = _s(r, 'videoId');
    if (id == null || dropped.contains(id)) continue;
    final t = _panelTrack(replacements[id] ?? r);
    if (t != null) out.putIfAbsent(t.ytVideoId!, () => t);
  }
  return out.values.toList();
}

bool _isAtv(Map<String, dynamic> r) =>
    _s(
      _o(
        _o(
          _o(_o(r, 'navigationEndpoint'), 'watchEndpoint'),
          'watchEndpointMusicSupportedConfigs',
        ),
        'watchEndpointMusicConfig',
      ),
      'musicVideoType',
    ) ==
    'MUSIC_VIDEO_TYPE_ATV';

ClientTrack? _panelTrack(Map<String, dynamic> r) {
  final id = _s(r, 'videoId');
  final title = _runs(_o(r, 'title'));
  if (id == null || title.isEmpty) return null;
  final byline = _a(_o(r, 'longBylineText'), 'runs') ?? const [];
  final texts = byline.map((x) => _s(x, 'text') ?? '').toList();
  final credits = _creditsOf(byline);
  var artists = _artistsFromRuns(byline);
  if (artists.isEmpty) {
    final lead = texts.takeWhile((t) => !t.contains('•')).join().trim();
    artists = lead.isEmpty ? const [] : _splitArtistText(lead);
  }
  return ClientTrack(
    title: title,
    artists: artists,
    album: credits.albumName,
    albumId: credits.albumId,
    duration: parseClockDuration(_runs(_o(r, 'lengthText'))),
    artworkUrl: _best(_a(_o(r, 'thumbnail'), 'thumbnails')),
    ytVideoId: id,
    isExplicit: _hasExplicitBadge(r),
    isVideo: !_isAtv(r) && texts.any((t) => t.toLowerCase().contains('views')),
    source: ClientSource.ytm,
  );
}

/// True when the page header says it is a release (album/single/EP).
bool isReleaseHeader(Map<String, dynamic> response) {
  final header = _pageHeader(response);
  final words = _headerCreditRuns(
    header,
  ).map((r) => (_s(r, 'text') ?? '').trim().toLowerCase()).toSet();
  return words.any(_releaseWords.contains);
}
