// MrTehran through the NOVA Worker (/v1/mrt/*). The app never talks to
// MrTehran's API itself and never holds its key: the Worker adds it.
//
// Headers: X-Nova-Key (app key) and X-Nova-Device (this phone's UUID).
// Answers are kept in a small LRU cache; identical requests in flight are
// shared.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../repositories/lru_cache.dart';
import 'mrt_models.dart';

/// Why a MrTehran request failed.
enum MrtFailure {
  /// The Worker has no MrTehran key yet (503).
  notConfigured,

  /// The Worker does not offer this route yet (501).
  notAvailable,

  /// Too many requests from this phone (429).
  rateLimited,

  /// MrTehran itself failed (502).
  upstream,

  /// Wrong app key (401).
  unauthorized,

  /// Bad id / page / query (400) or not found (404).
  badRequest,

  /// No connection, timeout.
  network,

  /// Unreadable answer.
  badResponse,
}

class MrtException implements Exception {
  const MrtException(this.failure, {this.statusCode});
  final MrtFailure failure;
  final int? statusCode;

  static MrtFailure failureFor(int status) => switch (status) {
    503 => MrtFailure.notConfigured,
    501 => MrtFailure.notAvailable,
    429 => MrtFailure.rateLimited,
    502 || 504 => MrtFailure.upstream,
    401 || 403 => MrtFailure.unauthorized,
    400 || 404 => MrtFailure.badRequest,
    _ => MrtFailure.upstream,
  };

  @override
  String toString() => 'MrtException(${failure.name}, $statusCode)';
}

final RegExp _idRe = RegExp(r'^[0-9A-Za-z_-]{1,40}$');

class MrtRepository {
  MrtRepository({
    required String baseUrl,
    required this.appKey,
    required this.deviceId,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 12),
    int cacheSize = 64,
  }) : _base = baseUrl.trim().replaceAll(RegExp(r'/+$'), ''),
       _http = httpClient ?? http.Client(),
       _cache = LruCache<String, Object?>(cacheSize);

  final String _base;
  final String appKey;
  final Future<String> Function() deviceId;
  final http.Client _http;
  final Duration timeout;
  final LruCache<String, Object?> _cache;
  final Map<String, Future<Object?>> _inFlight = {};

  bool get isEnabled => _base.isNotEmpty && appKey.isNotEmpty;

  Future<MrtHome> home() async => MrtHome.parse(await _get('home'));

  Future<MrtSearchResults> search(String query) async {
    final q = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (q.isEmpty) return const MrtSearchResults();
    final cut = q.length > 100 ? q.substring(0, 100) : q;
    return MrtSearchResults.parse(await _get('search', {'q': cut}));
  }

  Future<MrtArtistPage> artist(String id) async {
    _checkId(id);
    final page = MrtArtistPage.tryParse(await _get('artist/$id'), id);
    if (page == null) throw const MrtException(MrtFailure.badResponse);
    return page;
  }

  Future<MrtTrackPage> artistLatest(String id, {int page = 1}) =>
      _page('artist/$id/latest', id, page);
  Future<MrtTrackPage> artistTop(String id, {int page = 1}) =>
      _page('artist/$id/top', id, page);
  Future<MrtTrackPage> album(String id, {int page = 1}) =>
      _page('album/$id', id, page);
  Future<MrtTrackPage> playlist(String id, {int page = 1}) =>
      _page('playlist/$id', id, page);

  /// Every track of an album / playlist / artist list, up to [maxPages].
  Future<List<MrtTrack>> allTracks(
    Future<MrtTrackPage> Function(int page) load, {
    int maxPages = 8,
  }) async {
    final out = <MrtTrack>[];
    final seen = <String>{};
    for (var p = 1; p <= maxPages; p++) {
      final page = await load(p);
      for (final t in page.tracks) {
        if (seen.add(t.id)) out.add(t);
      }
      if (page.end || page.tracks.isEmpty) break;
    }
    return out;
  }

  Future<MrtTrackPage> _page(String path, String id, int page) async {
    _checkId(id);
    if (page < 1 || page > 200) {
      throw const MrtException(MrtFailure.badRequest);
    }
    return MrtTrackPage.parse(await _get(path, {'page': '$page'}));
  }

  void _checkId(String id) {
    if (!_idRe.hasMatch(id)) throw const MrtException(MrtFailure.badRequest);
  }

  Future<Object?> _get(String path, [Map<String, String>? query]) {
    if (!isEnabled) {
      return Future.error(const MrtException(MrtFailure.notConfigured));
    }
    final uri = Uri.parse(
      '$_base/v1/mrt/$path',
    ).replace(queryParameters: query);
    final key = uri.toString();
    if (_cache.containsKey(key)) return Future.value(_cache.get(key));
    final running = _inFlight[key];
    if (running != null) return running;
    final f = _fetch(uri).then((v) {
      _cache.put(key, v);
      return v;
    });
    _inFlight[key] = f;
    return f.whenComplete(() => _inFlight.remove(key));
  }

  Future<Object?> _fetch(Uri uri) async {
    final http.Response res;
    try {
      res = await _http
          .get(
            uri,
            headers: {
              'X-Nova-Key': appKey,
              'X-Nova-Device': await deviceId(),
              'Accept': 'application/json',
            },
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const MrtException(MrtFailure.network);
    } catch (_) {
      throw const MrtException(MrtFailure.network);
    }
    if (res.statusCode != 200) {
      throw MrtException(
        MrtException.failureFor(res.statusCode),
        statusCode: res.statusCode,
      );
    }
    try {
      return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const MrtException(MrtFailure.badResponse);
    }
  }

  void close() => _http.close();
}
