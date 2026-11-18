import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_client.dart';
import '../core/photo_cache.dart';
import '../core/theme.dart';
import '../providers/providers.dart';

/// Loads a protected copra photo with the login token.
///
/// `Image.network` cannot send an Authorization header on Flutter web (the browser renders
/// the <img> itself), and the API no longer exposes public image URLs. This widget downloads
/// the bytes through the shared Dio client and renders them with [Image.memory].
class SecurePhoto extends ConsumerStatefulWidget {
  const SecurePhoto(
    this.url, {
    super.key,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.semanticLabel = 'Copra sample photo',
  });

  final String url;
  final double? height;
  final double? width;
  final BoxFit fit;
  final String semanticLabel;

  @override
  ConsumerState<SecurePhoto> createState() => _SecurePhotoState();
}

class _SecurePhotoState extends ConsumerState<SecurePhoto> {
  Uint8List? _bytes;
  String? _error;
  int? _status;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant SecurePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _bytes = null;
      _error = null;
      _status = null;
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    final cached = PhotoCache.get(widget.url);
    if (cached != null) {
      if (mounted) setState(() => _bytes = cached);
      _loading = false;
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final res = await ref
          .read(apiClientProvider)
          .dio
          .get<List<int>>(widget.url, options: Options(responseType: ResponseType.bytes));
      final data = Uint8List.fromList(res.data ?? const <int>[]);
      if (data.isEmpty) throw ApiException('This photo is empty.');
      PhotoCache.put(widget.url, data);
      if (mounted) {
        setState(() {
          _bytes = data;
          _error = null;
          _loading = false;
        });
      }
    } catch (e) {
      final error = ApiException.from(e);
      if (mounted) {
        setState(() {
          _error = error.message;
          _status = error.statusCode;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return Semantics(
        image: true,
        label: widget.semanticLabel,
        child: Image.memory(
          _bytes!,
          height: widget.height,
          width: widget.width,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => _placeholder(Icons.broken_image_outlined, 'Photo could not be shown'),
        ),
      );
    }
    if (_loading) {
      return SizedBox(
        height: widget.height,
        width: widget.width,
        child: const ColoredBox(
          color: KopraPalette.leafTint,
          child: Center(
            child: SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      );
    }
    final locked = _status == 404 || _status == 403;
    return _placeholder(
      locked ? Icons.lock_outline : Icons.broken_image_outlined,
      locked ? 'Photo is private' : (_error ?? 'Photo unavailable'),
      showRetry: !locked,
    );
  }

  Widget _placeholder(IconData icon, String message, {bool showRetry = false}) {
    return SizedBox(
      height: widget.height,
      width: widget.width,
      child: ColoredBox(
        color: KopraPalette.leafTint,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: KopraPalette.muted, size: 24),
              if ((widget.height ?? 0) >= 90) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: KopraPalette.muted),
                  ),
                ),
              ],
              if (showRetry)
                TextButton(
                  onPressed: _load,
                  child: const Text('Retry', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
