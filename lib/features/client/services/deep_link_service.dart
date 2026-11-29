// Receives `novaplayer://...` redirects (the Spotify sign-in callback).
//
// NOVA has no deep-link package (app_links / uni_links), so this rides the
// app's own MethodChannel pattern: SpotifyAuthCallbackActivity (Android)
// catches the VIEW intent, hands the URI to MainActivity's channel and
// brings the existing NOVA task back to the front.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract interface class DeepLinkSource {
  /// A link that arrived before Dart was listening (cold start), consumed
  /// once.
  Future<Uri?> takeInitialLink();

  /// Links that arrive while the app is running.
  Stream<Uri> get links;
}

/// No deep links on this platform (desktop, tests).
class NoDeepLinkSource implements DeepLinkSource {
  const NoDeepLinkSource();
  @override
  Future<Uri?> takeInitialLink() async => null;
  @override
  Stream<Uri> get links => const Stream.empty();
}

class MethodChannelDeepLinkSource implements DeepLinkSource {
  MethodChannelDeepLinkSource({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_onCall);
  }

  static const channelName = 'com.theluciferee.novaplayer/deep_link';

  final MethodChannel _channel;
  final _links = StreamController<Uri>.broadcast();

  Future<dynamic> _onCall(MethodCall call) async {
    if (call.method == 'onLink') {
      final uri = Uri.tryParse('${call.arguments}');
      if (uri != null) _links.add(uri);
    }
    return null;
  }

  @override
  Future<Uri?> takeInitialLink() async {
    try {
      final raw = await _channel.invokeMethod<String>('takeInitialLink');
      return raw == null ? null : Uri.tryParse(raw);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('deep link: $e');
      return null;
    }
  }

  @override
  Stream<Uri> get links => _links.stream;

  void dispose() {
    _channel.setMethodCallHandler(null);
    _links.close();
  }
}

DeepLinkSource createDeepLinkSource() => !kIsWeb && Platform.isAndroid
    ? MethodChannelDeepLinkSource()
    : const NoDeepLinkSource();
