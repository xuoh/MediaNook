import 'dart:collection';

/// Generic in-memory LRU cache supporting both entry count and byte-weight caps.
class LruCache<K, V> {
  LruCache({
    this.maxEntries = 32,
    this.maxWeight,
    int Function(V value)? weightOf,
    this.onEvict,
  }) : _weightOf = weightOf ?? ((_) => 1);

  final int maxEntries;
  final int? maxWeight;
  final int Function(V value) _weightOf;
  final void Function(K key, V value)? onEvict;

  final LinkedHashMap<K, V> _map = LinkedHashMap<K, V>();
  int _currentWeight = 0;

  int get length => _map.length;
  int get currentWeight => _currentWeight;

  V? get(K key) {
    final value = _map.remove(key);
    if (value != null) {
      _map[key] = value;
    }
    return value;
  }

  bool containsKey(K key) => _map.containsKey(key);

  void put(K key, V value) {
    final existing = _map.remove(key);
    if (existing != null) {
      _currentWeight -= _weightOf(existing);
    }
    _map[key] = value;
    _currentWeight += _weightOf(value);
    _evictIfNeeded();
  }

  V? remove(K key) {
    final removed = _map.remove(key);
    if (removed != null) {
      _currentWeight -= _weightOf(removed);
      onEvict?.call(key, removed);
    }
    return removed;
  }

  void clear() {
    if (onEvict != null) {
      for (final entry in _map.entries) {
        onEvict!(entry.key, entry.value);
      }
    }
    _map.clear();
    _currentWeight = 0;
  }

  void _evictIfNeeded() {
    while (_map.isNotEmpty &&
        (_map.length > maxEntries ||
            (maxWeight != null && _currentWeight > maxWeight! && _map.length > 1))) {
      final oldestKey = _map.keys.first;
      final oldestValue = _map.remove(oldestKey) as V;
      _currentWeight -= _weightOf(oldestValue);
      onEvict?.call(oldestKey, oldestValue);
    }
  }
}
