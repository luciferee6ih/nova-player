import 'dart:async';
import 'dart:io';

import '../data/models/client_models.dart';

/// Network reachability as the online Client sees it.
///
/// NOVA has no connectivity plugin (connectivity_plus is not in pubspec),
/// so this is an interface with a dependency-free default: it periodically
/// does a DNS lookup of music.youtube.com. That tells online from offline
/// but not Wi-Fi from mobile, so [NetworkKind.wifi] is reported whenever a
/// lookup succeeds. Swap in a plugin-backed implementation to get real
/// Wi-Fi/mobile detection for per-network audio quality.
abstract interface class ConnectivityService {
  /// Current state, then every change.
  Stream<NetworkKind> watch();
  Future<NetworkKind> check();
  void dispose();
}

class LookupConnectivityService implements ConnectivityService {
  LookupConnectivityService({
    this.host = 'music.youtube.com',
    this.interval = const Duration(seconds: 20),
    this.timeout = const Duration(seconds: 4),
  });

  final String host;
  final Duration interval;
  final Duration timeout;

  final _controller = StreamController<NetworkKind>.broadcast();
  Timer? _timer;
  NetworkKind? _last;

  @override
  Future<NetworkKind> check() async {
    NetworkKind kind;
    try {
      final r = await InternetAddress.lookup(host).timeout(timeout);
      kind = r.isNotEmpty ? NetworkKind.wifi : NetworkKind.none;
    } catch (_) {
      kind = NetworkKind.none;
    }
    if (kind != _last) {
      _last = kind;
      if (!_controller.isClosed) _controller.add(kind);
    }
    return kind;
  }

  @override
  Stream<NetworkKind> watch() {
    _timer ??= Timer.periodic(interval, (_) => check());
    // Emit the current state to each new listener.
    return Stream<NetworkKind>.multi((sink) {
      final last = _last;
      if (last != null) sink.add(last);
      final sub = _controller.stream.listen(sink.add);
      if (last == null) check();
      sink.onCancel = sub.cancel;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}

/// Fixed state, for tests and previews.
class StaticConnectivityService implements ConnectivityService {
  StaticConnectivityService(this.kind);
  NetworkKind kind;
  @override
  Future<NetworkKind> check() async => kind;
  @override
  Stream<NetworkKind> watch() => Stream.value(kind);
  @override
  void dispose() {}
}
