import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mhxy_helper/core/guide_image_repository.dart';
import 'package:mhxy_helper/core/watermark_remover.dart';
import 'package:mhxy_helper/core/watermark_templates.dart';

Uint8List _solidPng(int width, int height, int r, int g, int b) {
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      image.setPixelRgb(x, y, r, g, b);
    }
  }
  return img.encodePng(image);
}

void main() {
  group('removeGuideWatermark', () {
    test('returns invalid or tiny inputs untouched', () {
      final invalid = Uint8List.fromList([1, 2, 3, 4]);
      expect(identical(removeGuideWatermark(invalid), invalid), isTrue);

      final small = _solidPng(200, 60, 40, 80, 120);
      expect(identical(removeGuideWatermark(small), small), isTrue);
    });

    test('leaves images without watermark unchanged', () {
      final clean = _solidPng(420, 180, 40, 80, 120);
      expect(identical(removeGuideWatermark(clean), clean), isTrue);
    });

    test('reverses exact 636-width L1 watermark overlay', () {
      const width = 636;
      const height = 300;
      const bgR = 30;
      const bgG = 60;
      const bgB = 90;
      const tw = 207;
      const th = 30;
      const x0 = width - 8 - tw;
      const y0 = height - 8 - th;

      final raw = base64Decode(watermarkL1RawBase64);
      final data = ByteData.sublistView(raw);
      final image = img.Image(width: width, height: height);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          image.setPixelRgb(x, y, bgR, bgG, bgB);
        }
      }
      var maxAlpha = 0.0;
      var maxAlphaX = x0;
      var maxAlphaY = y0;
      for (var yy = 0; yy < th; yy++) {
        for (var xx = 0; xx < tw; xx++) {
          final a = data.getUint16((yy * tw + xx) * 2, Endian.big) / 65535.0;
          if (a > maxAlpha) {
            maxAlpha = a;
            maxAlphaX = x0 + xx;
            maxAlphaY = y0 + yy;
          }
          final r = (bgR * (1 - a) + 255 * a).round();
          final g = (bgG * (1 - a) + 255 * a).round();
          final b = (bgB * (1 - a) + 255 * a).round();
          image.setPixelRgb(x0 + xx, y0 + yy, r, g, b);
        }
      }
      expect(maxAlpha, greaterThan(0.7));
      final input = img.encodePng(image);
      final inputPixel = image.getPixel(maxAlphaX, maxAlphaY);
      expect(inputPixel.r, greaterThan(bgR + 80));

      final output = removeGuideWatermark(input);
      expect(identical(output, input), isFalse);
      final decoded = img.decodeImage(output)!;
      expect(decoded.width, width);
      expect(decoded.height, height);

      var maxDiff = 0;
      for (var yy = 0; yy < th; yy++) {
        for (var xx = 0; xx < tw; xx++) {
          final a = data.getUint16((yy * tw + xx) * 2, Endian.big) / 65535.0;
          if (a <= 0.001) continue;
          final pixel = decoded.getPixel(x0 + xx, y0 + yy);
          maxDiff = [
            maxDiff,
            (pixel.r.toInt() - bgR).abs(),
            (pixel.g.toInt() - bgG).abs(),
            (pixel.b.toInt() - bgB).abs(),
          ].reduce((a, b) => a > b ? a : b);
        }
      }
      expect(maxDiff, lessThanOrEqualTo(4));

      final restored = decoded.getPixel(maxAlphaX, maxAlphaY);
      expect((restored.r.toInt() - bgR).abs(), lessThanOrEqualTo(4));
      expect((restored.g.toInt() - bgG).abs(), lessThanOrEqualTo(4));
      expect((restored.b.toInt() - bgB).abs(), lessThanOrEqualTo(4));
    });

    test('inpaints scaled/small watermark on uniform background', () {
      const width = 640;
      const height = 300;
      const bgR = 40;
      const bgG = 100;
      const bgB = 60;
      const tw = 197;
      const th = 27;
      const x0 = width - 10 - tw;
      const y0 = height - 8 - th;

      final alphaBytes = base64Decode(watermarkL2Base64);
      expect(alphaBytes.length, tw * th);
      final image = img.Image(width: width, height: height);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          image.setPixelRgb(x, y, bgR, bgG, bgB);
        }
      }
      for (var yy = 0; yy < th; yy++) {
        for (var xx = 0; xx < tw; xx++) {
          final a = (alphaBytes[yy * tw + xx] / 255.0) * 0.6;
          final r = (bgR * (1 - a) + 255 * a).round();
          final g = (bgG * (1 - a) + 255 * a).round();
          final b = (bgB * (1 - a) + 255 * a).round();
          image.setPixelRgb(x0 + xx, y0 + yy, r, g, b);
        }
      }
      final input = img.encodePng(image);

      final output = removeGuideWatermark(input);
      expect(identical(output, input), isFalse);
      final decoded = img.decodeImage(output)!;
      expect(decoded.width, width);
      expect(decoded.height, height);

      var maxDiff = 0;
      for (var yy = 0; yy < th; yy++) {
        for (var xx = 0; xx < tw; xx++) {
          final a = alphaBytes[yy * tw + xx] / 255.0;
          if (a <= 0.1) continue;
          final pixel = decoded.getPixel(x0 + xx, y0 + yy);
          maxDiff = [
            maxDiff,
            (pixel.r.toInt() - bgR).abs(),
            (pixel.g.toInt() - bgG).abs(),
            (pixel.b.toInt() - bgB).abs(),
          ].reduce((a, b) => a > b ? a : b);
        }
      }
      expect(maxDiff, lessThanOrEqualTo(12));
    });
  });

  group('GuideImageRepository', () {
    test('dedupes in-flight loads, caches results and reuses processed bytes', () async {
      final gate = Completer<Uint8List>();
      var fetchCalls = 0;
      var processCalls = 0;
      final repo = GuideImageRepository(
        fetcher: (url) {
          fetchCalls++;
          return gate.future;
        },
        processor: (bytes) async {
          processCalls++;
          return Uint8List.fromList([...bytes, 9]);
        },
      );

      final firstFuture = repo.load('https://img/a.png');
      final secondFuture = repo.load('https://img/a.png');
      expect(fetchCalls, 1);
      expect(processCalls, 0);

      gate.complete(Uint8List.fromList([1, 2, 3]));
      final first = await firstFuture;
      final second = await secondFuture;
      expect(identical(first, second), isTrue);
      expect(first, [1, 2, 3, 9]);
      expect(fetchCalls, 1);
      expect(processCalls, 1);

      final cached = await repo.load('https://img/a.png');
      expect(identical(cached, first), isTrue);
      expect(fetchCalls, 1);
      expect(processCalls, 1);
    });

    test('falls back to original bytes when processing fails', () async {
      var fetchCalls = 0;
      final original = Uint8List.fromList([7, 8, 9]);
      final repo = GuideImageRepository(
        fetcher: (url) async {
          fetchCalls++;
          return original;
        },
        processor: (bytes) async => throw StateError('processor failed'),
      );

      final first = await repo.load('https://img/b.png');
      expect(identical(first, original), isTrue);
      final second = await repo.load('https://img/b.png');
      expect(identical(second, original), isTrue);
      expect(fetchCalls, 1);
    });

    test('does not cache fetch failures and retries', () async {
      var fetchCalls = 0;
      final repo = GuideImageRepository(
        fetcher: (url) async {
          fetchCalls++;
          if (fetchCalls == 1) throw const FormatException('网络失败');
          return Uint8List.fromList([4, 5]);
        },
        processor: (bytes) async => bytes,
      );

      await expectLater(repo.load('https://img/c.png'), throwsFormatException);
      final result = await repo.load('https://img/c.png');
      expect(result, [4, 5]);
      expect(fetchCalls, 2);
    });

    test('evicts least recently used entries beyond maxEntries', () async {
      final requested = <String>[];
      final repo = GuideImageRepository(
        maxEntries: 2,
        fetcher: (url) async {
          requested.add(url);
          return Uint8List.fromList([url.length]);
        },
        processor: (bytes) async => bytes,
      );

      await repo.load('aa');
      await repo.load('bbb');
      await repo.load('aa');
      await repo.load('cccc');
      expect(requested, ['aa', 'bbb', 'cccc']);

      await repo.load('aa');
      expect(requested, ['aa', 'bbb', 'cccc']);
      await repo.load('bbb');
      expect(requested, ['aa', 'bbb', 'cccc', 'bbb']);
    });
  });
}
