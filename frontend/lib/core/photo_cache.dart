import 'dart:typed_data';

/// In-memory cache for protected photos.
///
/// Keeping a few photos avoids re-downloading them while the user scrolls. It is cleared on
/// logout so a photo never stays visible for the next person using the same device.
abstract final class PhotoCache {
  static const _maxItems = 60;
  static final Map<String, Uint8List> _items = <String, Uint8List>{};

  static Uint8List? get(String url) => _items[url];

  static void put(String url, Uint8List bytes) {
    if (_items.length >= _maxItems) _items.remove(_items.keys.first);
    _items[url] = bytes;
  }

  static void clear() => _items.clear();
}
