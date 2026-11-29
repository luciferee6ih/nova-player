// HTTP client for the NOVA Worker's weekly stars.
//
// Bodies are tiny (top-week is at most 100 short rows, a few KB), so they
// are decoded inline; spawning an isolate would cost more than the parse.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'star_models.dart';

enum StarsErrorKind {
  /// 401: wrong or missing app key.
  unauthorized,

  /// 429 scope "device": this phone used its weekly stars.
  weeklyLimit,

  /// 429 scope "ip" (or unknown scope): too many requests, retry later.
  rateLimited,

  /// 400 / 413: the request was rejected (bad id, body too large...).
  badRequest,

  /// 5xx / 503: the Worker or its database is down.
  server,

  /// No connection, DNS failure, timeout.
  network,
}

class StarsException implements Exception {
  const StarsException(this.kind, {this.message, this.retryAfter, this.limit});

  final StarsErrorKind kind;
  final String? message;
  final Duration? retryAfter;

  /// The weekly limit, for [StarsErrorKind.weeklyLimit].
  final int? limit;

  @override
  String toString() =>
      'StarsException($kind${message == null ? '' : ': $message'})';
}

class StarsRepository {
  StarsRepository({
    required String baseUrl,
    required this.appKey,
    required this.deviceId,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 10),
  }) : _base = baseUrl.trim().replaceAll(RegExp(r'/+$'), ''),
       _http = httpClient ?? http.Client();

  final String _base;
  final String appKey;

  /// Resolves the persisted device UUID (generated once).
  final Future<String> Function() deviceId;
  final http.Client _http;
  final Duration timeout;

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$_base$path').replace(queryParameters: query);

  Future<Map<String, String>> _headers({
    bool device = false,
    bool json = false,
  }) async => {
    'X-Nova-Key': appKey,
    if (device) 'X-Nova-Device': await deviceId(),
    if (json) 'Content-Type': 'application/json; charset=utf-8',
    'Accept': 'application/json',
  };

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() call,
  ) async {
    final http.Response res;
    try {
      res = await call().timeout(timeout);
    } on TimeoutException {
      throw const StarsException(StarsErrorKind.network, message: 'timeout');
    } on http.ClientException catch (e) {
      throw StarsException(StarsErrorKind.network, message: e.message);
    } catch (e) {
      // SocketException / HandshakeException (dart:io) without importing io.
      throw StarsException(StarsErrorKind.network, message: '$e');
    }
    Map<String, dynamic> body = const {};
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) body = decoded;
    } catch (_) {}
    final code = res.statusCode;
    if (code >= 200 && code < 300) return body;
    final msg = body['error'] is String ? body['error'] as String : null;
    switch (code) {
      case 401:
      case 403:
        throw StarsException(StarsErrorKind.unauthorized, message: msg);
      case 429:
        final secs =
            (body['retryAfter'] as num?)?.toInt() ??
            int.tryParse(res.headers['retry-after'] ?? '');
        throw StarsException(
          body['scope'] == 'device'
              ? StarsErrorKind.weeklyLimit
              : StarsErrorKind.rateLimited,
          message: msg,
          retryAfter: secs == null ? null : Duration(seconds: secs),
          limit: (body['limit'] as num?)?.toInt(),
        );
      case 400:
      case 413:
        throw StarsException(StarsErrorKind.badRequest, message: msg);
      default:
        throw StarsException(
          StarsErrorKind.server,
          message: msg ?? 'HTTP $code',
        );
    }
  }

  static void _checkId(String id) {
    if (!kStarTrackIdPattern.hasMatch(id)) {
      throw StarsException(
        StarsErrorKind.badRequest,
        message: 'bad trackId $id',
      );
    }
  }

  Future<StarResult> star(StarTrack track) async {
    _checkId(track.trackId);
    final headers = await _headers(device: true, json: true);
    final body = await _send(
      () => _http.post(
        _uri('/v1/star'),
        headers: headers,
        body: jsonEncode(track.toJson()),
      ),
    );
    return StarResult.fromJson(body, fallback: true);
  }

  /// Sends the id both in the body and the query: some proxies drop DELETE
  /// bodies, and the Worker reads either.
  Future<StarResult> unstar(String trackId) async {
    _checkId(trackId);
    final headers = await _headers(device: true, json: true);
    final body = await _send(
      () => _http.delete(
        _uri('/v1/star', {'trackId': trackId}),
        headers: headers,
        body: jsonEncode({'trackId': trackId}),
      ),
    );
    return StarResult.fromJson(body, fallback: false);
  }

  /// Which of [trackIds] this device starred this week. Batches of 100.
  Future<Map<String, bool>> status(List<String> trackIds) async {
    final ids = trackIds.where(kStarTrackIdPattern.hasMatch).toSet().toList();
    final out = <String, bool>{};
    if (ids.isEmpty) return out;
    final headers = await _headers(device: true);
    for (var i = 0; i < ids.length; i += kStarStatusBatch) {
      final chunk = ids.sublist(i, (i + kStarStatusBatch).clamp(0, ids.length));
      final body = await _send(
        () => _http.get(
          _uri('/v1/star/status', {'trackIds': chunk.join(',')}),
          headers: headers,
        ),
      );
      out.addAll(StarStatus.fromJson(body, chunk).starred);
    }
    return out;
  }

  Future<TopWeek> topWeek({int limit = 50, bool previous = false}) async {
    final headers = await _headers();
    final body = await _send(
      () => _http.get(
        _uri('/v1/top-week', {
          'limit': '${limit.clamp(1, 100)}',
          'week': previous ? 'previous' : 'current',
        }),
        headers: headers,
      ),
    );
    return TopWeek.fromJson(body);
  }

  void close() => _http.close();
}
