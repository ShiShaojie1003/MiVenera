import 'dart:collection';
import 'dart:typed_data';

/// Small bounded cache of the original encoded bytes of already-displayed
/// images, keyed by [ImageProvider] equality.
///
/// The native shared-view overlay needs encoded bytes (`BitmapFactory`) for
/// the cover flight. Re-reading the network or decoding the image again inside
/// the animation would violate the frame budget, so [BaseImageProvider] stores
/// the bytes it already loaded here. The cache is deliberately tiny: covers
/// are only a few hundred KB each, and entries are evicted LRU once the byte
/// budget is reached. It never triggers any network or disk work.
abstract final class ImageBytesCache {
  static const int maxEntries = 24;
  static const int maxEntryBytes = 4 * 1024 * 1024;
  static const int maxTotalBytes = 16 * 1024 * 1024;

  static final LinkedHashMap<Object, Uint8List> _entries =
      LinkedHashMap<Object, Uint8List>();
  static int _totalBytes = 0;
  static int _hits = 0;
  static int _misses = 0;

  static int get length => _entries.length;
  static int get totalBytes => _totalBytes;
  static int get hits => _hits;
  static int get misses => _misses;
  static double get hitRate {
    final total = _hits + _misses;
    return total == 0 ? 0 : _hits / total;
  }

  static void resetStats() {
    _hits = 0;
    _misses = 0;
  }

  static void put(Object key, Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxEntryBytes) return;
    final previous = _entries.remove(key);
    if (previous != null) _totalBytes -= previous.length;
    _entries[key] = bytes;
    _totalBytes += bytes.length;
    while (_entries.length > maxEntries || _totalBytes > maxTotalBytes) {
      final oldest = _entries.keys.first;
      final removed = _entries.remove(oldest);
      if (removed != null) _totalBytes -= removed.length;
    }
  }

  static Uint8List? lookup(Object? key) {
    if (key == null) {
      _misses++;
      return null;
    }
    final bytes = _entries.remove(key);
    if (bytes == null) {
      _misses++;
      return null;
    }
    _hits++;
    // Re-insert to mark as most-recently used.
    _entries[key] = bytes;
    return bytes;
  }

  static void clear() {
    _entries.clear();
    _totalBytes = 0;
  }
}
