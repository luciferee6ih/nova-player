// Anonymous per-install id sent as X-Nova-Device. Random, generated once,
// kept in LocalJsonStore. It is not tied to the user or the hardware; a
// reinstall (or clearing app data) gets a new one.

import 'dart:math';

import 'package:nova_player/core/services/storage/local_json_store.dart';

typedef JsonReadFn = Future<dynamic> Function(String key);
typedef JsonWriteFn = Future<void> Function(String key, dynamic value);

final RegExp kUuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// RFC 4122 version 4 UUID from a CSPRNG, lowercase.
String generateUuidV4([Random? random]) {
  final rnd = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // version 4
  b[8] = (b[8] & 0x3f) | 0x80; // variant 10xx
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

class DeviceIdStore {
  DeviceIdStore({JsonReadFn? read, JsonWriteFn? write, Random? random})
    : _read = read ?? LocalJsonStore.read,
      _write = write ?? LocalJsonStore.write,
      _random = random;

  static const storeKey = 'nova_device_v1';

  final JsonReadFn _read;
  final JsonWriteFn _write;
  final Random? _random;
  Future<String>? _id;

  /// The persisted id, created and saved on first use. Concurrent callers
  /// share one future, so two first requests never mint two ids.
  Future<String> get() => _id ??= _loadOrCreate();

  Future<String> _loadOrCreate() async {
    final raw = await _read(storeKey);
    final existing = raw is Map ? raw['id'] : null;
    if (existing is String && kUuidPattern.hasMatch(existing)) return existing;
    final id = generateUuidV4(_random);
    await _write(storeKey, {'id': id});
    return id;
  }
}
