// Spotify Authorization Code flow with PKCE (RFC 7636). No client secret is
// used or stored anywhere: the Client ID is the user's own (entered on the
// Connect Spotify screen) or the build default (see ClientConfig), and the
// verifier lives only for one sign-in attempt.

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// A PKCE verifier/challenge pair.
class PkcePair {
  const PkcePair(this.verifier, this.challenge);
  final String verifier;
  final String challenge;
}

abstract final class Pkce {
  static const _alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';

  /// A random verifier of [length] (43–128) unreserved characters.
  static String generateVerifier({int length = 64, Random? random}) {
    if (length < 43 || length > 128) {
      throw ArgumentError.value(length, 'length', 'must be 43..128');
    }
    final rnd = random ?? Random.secure();
    return String.fromCharCodes(
      List.generate(
        length,
        (_) => _alphabet.codeUnitAt(rnd.nextInt(_alphabet.length)),
      ),
    );
  }

  /// S256 challenge: base64url(sha256(verifier)) without padding.
  static String challengeFor(String verifier) => base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');

  static PkcePair generate({Random? random}) {
    final v = generateVerifier(random: random);
    return PkcePair(v, challengeFor(v));
  }

  /// Opaque `state` value to guard the redirect against CSRF.
  static String generateState({Random? random}) =>
      generateVerifier(length: 43, random: random);
}

/// Access + refresh token as returned by accounts.spotify.com.
class SpotifyToken {
  const SpotifyToken({
    required this.accessToken,
    required this.expiresAt,
    this.refreshToken,
    this.scope,
  });

  final String accessToken;
  final DateTime expiresAt;
  final String? refreshToken;
  final String? scope;

  bool isExpired({
    DateTime? now,
    Duration margin = const Duration(seconds: 60),
  }) => !(now ?? DateTime.now()).add(margin).isBefore(expiresAt);

  factory SpotifyToken.fromTokenResponse(
    Map<String, dynamic> json, {
    DateTime? now,
    String? previousRefreshToken,
  }) {
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    return SpotifyToken(
      accessToken: json['access_token'] as String,
      expiresAt: (now ?? DateTime.now()).add(Duration(seconds: expiresIn)),
      // Spotify may omit refresh_token on refresh; keep the old one then.
      refreshToken: json['refresh_token'] as String? ?? previousRefreshToken,
      scope: json['scope'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'expires_at': expiresAt.toUtc().toIso8601String(),
    'refresh_token': refreshToken,
    'scope': scope,
  };

  factory SpotifyToken.fromJson(Map<String, dynamic> json) => SpotifyToken(
    accessToken: json['access_token'] as String,
    expiresAt: DateTime.parse(json['expires_at'] as String).toLocal(),
    refreshToken: json['refresh_token'] as String?,
    scope: json['scope'] as String?,
  );
}

/// Where Spotify tokens are kept.
///
/// NOVA has no secure-storage dependency yet, so only [InMemoryTokenStore]
/// exists: the user signs in again after every app restart (the Client ID
/// itself is remembered). A persistent
/// implementation (e.g. flutter_secure_storage / Android Keystore) should
/// replace it before release; tokens must not go into plain preferences.
abstract interface class SpotifyTokenStore {
  Future<SpotifyToken?> read();
  Future<void> write(SpotifyToken token);
  Future<void> clear();
}

class InMemoryTokenStore implements SpotifyTokenStore {
  SpotifyToken? _token;
  @override
  Future<SpotifyToken?> read() async => _token;
  @override
  Future<void> write(SpotifyToken token) async => _token = token;
  @override
  Future<void> clear() async => _token = null;
}

class SpotifyAuthException implements Exception {
  SpotifyAuthException(this.message, [this.statusCode]);
  final String message;
  final int? statusCode;
  @override
  String toString() => 'SpotifyAuthException($statusCode: $message)';
}

/// Builds the authorize URL and talks to the token endpoint.
class SpotifyAuth {
  SpotifyAuth({
    required this.clientId,
    required this.redirectUri,
    required this.scopes,
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final String clientId;
  final String redirectUri;
  final List<String> scopes;
  final http.Client _http;

  static final _authorize = Uri.parse('https://accounts.spotify.com/authorize');
  static final _tokenUrl = Uri.parse('https://accounts.spotify.com/api/token');

  bool get isConfigured => clientId.isNotEmpty;

  /// The URL to open in a browser / custom tab. Keep [pkce] and [state]
  /// until the redirect comes back.
  Uri authorizeUrl({required PkcePair pkce, required String state}) {
    if (!isConfigured) {
      throw SpotifyAuthException('Spotify Client ID is not set');
    }
    return _authorize.replace(
      queryParameters: {
        'client_id': clientId,
        'response_type': 'code',
        'redirect_uri': redirectUri,
        'code_challenge_method': 'S256',
        'code_challenge': pkce.challenge,
        'state': state,
        'scope': scopes.join(' '),
      },
    );
  }

  /// Reads `code` from the redirect, checking `state` and `error`.
  String codeFromRedirect(Uri redirect, {required String expectedState}) {
    final q = redirect.queryParameters;
    if (q['error'] != null) throw SpotifyAuthException(q['error']!);
    if (q['state'] != expectedState) {
      throw SpotifyAuthException('state mismatch');
    }
    final code = q['code'];
    if (code == null || code.isEmpty) {
      throw SpotifyAuthException('no code in redirect');
    }
    return code;
  }

  Future<SpotifyToken> exchangeCode({
    required String code,
    required String verifier,
  }) => _token({
    'grant_type': 'authorization_code',
    'code': code,
    'redirect_uri': redirectUri,
    'client_id': clientId,
    'code_verifier': verifier,
  });

  Future<SpotifyToken> refresh(SpotifyToken token) {
    final rt = token.refreshToken;
    if (rt == null) throw SpotifyAuthException('no refresh token');
    return _token({
      'grant_type': 'refresh_token',
      'refresh_token': rt,
      'client_id': clientId,
    }, previousRefreshToken: rt);
  }

  void close() => _http.close();

  Future<SpotifyToken> _token(
    Map<String, String> form, {
    String? previousRefreshToken,
  }) async {
    final res = await _http.post(
      _tokenUrl,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: form,
    );
    if (res.statusCode != 200) {
      throw SpotifyAuthException(res.body, res.statusCode);
    }
    return SpotifyToken.fromTokenResponse(
      jsonDecode(res.body) as Map<String, dynamic>,
      previousRefreshToken: previousRefreshToken,
    );
  }
}
