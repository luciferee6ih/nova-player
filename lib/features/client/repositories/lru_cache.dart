import 'dart:collection';

/// Small in-memory least-recently-used cache.
///
/// Reads refresh an entry's recency; inserting past [capacity] evicts the
/// least recently used entry. Not thread-safe across isolates (it is only
/// ever used from the UI isolate).
class LruCache<K, V> {
  LruCache(this.capacity) : assert(capacity > 0);

  final int capacity;
  final LinkedHashMap<K, V> _map = LinkedHashMap<K, V>();

  int get length => _map.length;
  bool containsKey(K key) => _map.containsKey(key);
  Iterable<K> get keys => _map.keys;

  V? get(K key) {
    if (!_map.containsKey(key)) return null;
    final value = _map.remove(key) as V;
    _map[key] = value;
    return value;
  }

  void put(K key, V value) {
    _map.remove(key);
    _map[key] = value;
    while (_map.length > capacity) {
      _map.remove(_map.keys.first);
    }
  }

  V? remove(K key) => _map.remove(key);
  void clear() => _map.clear();
}
