import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'dungeon_guide_transport.dart';
import 'watermark_remover.dart';

typedef GuideImageFetcher = Future<Uint8List> Function(String url);
typedef GuideImageProcessor = Future<Uint8List> Function(Uint8List bytes);

Future<Uint8List> processGuideImageInBackground(Uint8List bytes) {
  return compute(removeGuideWatermark, bytes);
}

class GuideImageRepository {
  GuideImageRepository({
    GuideImageFetcher? fetcher,
    GuideImageProcessor? processor,
    this.maxEntries = 48,
  })  : fetcher = fetcher ?? fetchDsImage,
        processor = processor ?? processGuideImageInBackground;

  final GuideImageFetcher fetcher;
  final GuideImageProcessor processor;
  final int maxEntries;
  final LinkedHashMap<String, Uint8List> _cache = LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List>> _inflight = <String, Future<Uint8List>>{};

  Future<Uint8List> load(String url) {
    final cached = _cache.remove(url);
    if (cached != null) {
      _cache[url] = cached;
      return Future<Uint8List>.value(cached);
    }
    final pending = _inflight[url];
    if (pending != null) return pending;
    final request = _fetchAndProcess(url);
    _inflight[url] = request;
    request.whenComplete(() {
      if (identical(_inflight[url], request)) _inflight.remove(url);
    }).ignore();
    return request;
  }

  Future<Uint8List> _fetchAndProcess(String url) async {
    final original = await fetcher(url);
    Uint8List result = original;
    try {
      result = await processor(original);
    } catch (_) {
      result = original;
    }
    _store(url, result);
    return result;
  }

  void _store(String url, Uint8List bytes) {
    _cache.remove(url);
    _cache[url] = bytes;
    while (_cache.length > maxEntries) {
      _cache.remove(_cache.keys.first);
    }
  }
}
