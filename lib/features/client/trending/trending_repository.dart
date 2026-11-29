// Worker /v1/trending: daily trending-songs metadata (no audio). Each entry
// is matched to a YouTube Music stream when it is played.
//
//   GET /v1/trending?region=global|iran|remix&limit=1..100   (X-Nova-Key)

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum TrendingRegion { iran, global, remix }

@immutable
class TrendingItem {
  const TrendingItem({
    required this.rank,
    required this.title,
    required this.artist,
    this.artwork,
    this.source,
  });

  final int rank;
  final String title;
  final String artist;
  final String? artwork;
  final String? source;

  static TrendingItem? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title'];
    if (title is! String || title.trim().isEmpty) return null;
    final art = raw['artwork'];
    return TrendingItem(
      rank: (raw['rank'] as num?)?.toInt() ?? 0,
      title: title.trim(),
      artist: raw['artist'] is String ? (raw['artist'] as String).trim() : '',
      artwork: art is String && art.startsWith('https://') ? art : null,
      source: raw['source'] is String ? raw['source'] as String : null,
    );
  }
}

@immutable
class TrendingList {
  const TrendingList({
    required this.region,
    required this.items,
    this.generatedAt,
  });

  final TrendingRegion region;
  final List<TrendingItem> items;
  final DateTime? generatedAt;

  static TrendingList parse(String body, TrendingRegion region) {
    final decoded = jsonDecode(body);
    final items = <TrendingItem>[];
    DateTime? at;
    if (decoded is Map) {
      final raw = decoded['items'];
      if (raw is List) {
        for (final r in raw) {
          final item = TrendingItem.tryParse(r);
          if (item != null) items.add(item);
        }
      }
      at = DateTime.tryParse('${decoded['generatedAt']}')?.toUtc();
    }
    items.sort((a, b) => a.rank.compareTo(b.rank));
    return TrendingList(
      region: region,
      items: List.unmodifiable(items),
      generatedAt: at,
    );
  }
}

class TrendingException implements Exception {
  const TrendingException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  /// 503 before the Worker's first collector run.
  bool get notReady => statusCode == 503;

  @override
  String toString() => 'TrendingException($statusCode: $message)';
}

class TrendingRepository {
  TrendingRepository({
    required String baseUrl,
    required this.appKey,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 10),
  }) : _base = baseUrl.trim().replaceAll(RegExp(r'/+$'), ''),
       _http = httpClient ?? http.Client();

  final String _base;
  final String appKey;
  final http.Client _http;
  final Duration timeout;

  /// Bodies above this size are decoded off the UI isolate.
  static const int isolateThreshold = 24 * 1024;

  Future<TrendingList> fetch(TrendingRegion region, {int limit = 30}) async {
    final uri = Uri.parse('$_base/v1/trending').replace(
      queryParameters: {
        'region': region.name,
        'limit': '${limit.clamp(1, 100)}',
      },
    );
    final http.Response res;
    try {
      res = await _http
          .get(
            uri,
            headers: {'X-Nova-Key': appKey, 'Accept': 'application/json'},
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const TrendingException('timeout');
    } catch (e) {
      throw TrendingException('$e');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw TrendingException(
        'HTTP ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    final body = utf8.decode(res.bodyBytes);
    if (body.length < isolateThreshold) return TrendingList.parse(body, region);
    return Isolate.run(() => TrendingList.parse(body, region));
  }

  void close() => _http.close();
}
