import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'watermark_templates.dart';

class _WmStyle {
  const _WmStyle({
    required this.name,
    required this.template,
    required this.cols,
    required this.rows,
    required this.marginRight,
    required this.marginBottom,
    required this.baseRatio,
  });

  final String name;
  final Float64List template;
  final int cols;
  final int rows;
  final int marginRight;
  final int marginBottom;
  final double baseRatio;
}

class _WmTemplates {
  _WmTemplates._(this.styles, this.l1Raw);

  final List<_WmStyle> styles;
  final Float64List l1Raw;

  static final _WmTemplates instance = _load();

  static _WmTemplates _load() {
    final rawBytes = base64Decode(watermarkL1RawBase64);
    final data = ByteData.sublistView(rawBytes);
    final l1Raw = Float64List(207 * 30);
    for (var i = 0; i < l1Raw.length; i++) {
      l1Raw[i] = data.getUint16(i * 2, Endian.big) / 65535.0;
    }
    final l1Normalized = Float64List(l1Raw.length);
    for (var i = 0; i < l1Raw.length; i++) {
      final v = l1Raw[i] / watermarkL1MaxAlpha;
      l1Normalized[i] = v > 1.0 ? 1.0 : v;
    }
    final l2Bytes = base64Decode(watermarkL2Base64);
    final l2 = Float64List(l2Bytes.length);
    for (var i = 0; i < l2Bytes.length; i++) {
      l2[i] = l2Bytes[i] / 255.0;
    }
    final sBytes = base64Decode(watermarkSBase64);
    final s = Float64List(sBytes.length);
    for (var i = 0; i < sBytes.length; i++) {
      s[i] = sBytes[i] / 255.0;
    }
    return _WmTemplates._([
      _WmStyle(
        name: 'L1',
        template: l1Normalized,
        cols: 207,
        rows: 30,
        marginRight: 8,
        marginBottom: 8,
        baseRatio: 207 / 636,
      ),
      _WmStyle(
        name: 'L2',
        template: l2,
        cols: 197,
        rows: 27,
        marginRight: 10,
        marginBottom: 8,
        baseRatio: 197 / 640,
      ),
      _WmStyle(
        name: 'S',
        template: s,
        cols: 145,
        rows: 17,
        marginRight: 7,
        marginBottom: 7,
        baseRatio: 145 / 636,
      ),
    ], l1Raw);
  }
}

class _WmCandidate {
  const _WmCandidate(this.style, this.ncc, this.x, this.y, this.w, this.h);

  final _WmStyle style;
  final double ncc;
  final int x;
  final int y;
  final int w;
  final int h;
}

/// Removes the translucent/white “大神” watermark stamped on DS guide images.
/// Returns [input] untouched when no watermark is detected or processing fails.
Uint8List removeGuideWatermark(Uint8List input) {
  try {
    return _remove(input);
  } catch (_) {
    return input;
  }
}

Uint8List _remove(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) return input;
  final width = decoded.width;
  final height = decoded.height;
  if (width < 300 || height < 80) return input;

  final image = decoded.convert(format: img.Format.uint8, numChannels: 4);
  final w = image.width;
  final h = image.height;
  final rgba = Uint8List.fromList(image.getBytes(order: img.ChannelOrder.rgba));
  if (rgba.length != w * h * 4) return input;

  final templates = _WmTemplates.instance;
  final lum = Float64List(w * h);
  for (var i = 0, p = 0; i < lum.length; i++, p += 4) {
    lum[i] = (299 * rgba[p] + 587 * rgba[p + 1] + 114 * rgba[p + 2]) / 1000.0;
  }
  final blurred = _boxBlur(lum, w, h, 8);
  for (var i = 0; i < lum.length; i++) {
    lum[i] -= blurred[i];
  }
  final highpass = lum;

  final candidates = <_WmCandidate>[];
  for (final style in templates.styles) {
    final candidate = _findCandidate(style, highpass, w, h);
    if (candidate != null) candidates.add(candidate);
  }
  if (candidates.isEmpty) return input;

  var best = candidates.first;
  for (final candidate in candidates.skip(1)) {
    if (candidate.ncc > best.ncc) best = candidate;
  }

  if ((w == 635 || w == 636) && best.style.name == 'L1' && best.ncc >= 0.2) {
    _reverseL1(rgba, w, h, templates.l1Raw);
    return _encodePng(rgba, w, h);
  }

  final roiWidth = math.min(w, (w * 0.36).ceil());
  final roiHeight = math.min(h, math.max(34, (w * 0.068).ceil()));
  final roiX = w - roiWidth;
  final roiY = h - roiHeight;
  final mask = Uint8List(w * h);
  final indices = <int>[];

  final uniform = _segmentUniform(
    rgba,
    w,
    h,
    roiX,
    roiY,
    roiWidth,
    roiHeight,
    mask,
    indices,
  );

  if (!uniform) {
    mask.fillRange(0, mask.length, 0);
    indices.clear();
    for (final candidate in candidates) {
      final resized = _resizeTemplate(
        candidate.style.template,
        candidate.style.cols,
        candidate.style.rows,
        candidate.w,
        candidate.h,
      );
      for (var yy = 0; yy < candidate.h; yy++) {
        final dstRow = (candidate.y + yy) * w + candidate.x;
        final srcRow = yy * candidate.w;
        for (var xx = 0; xx < candidate.w; xx++) {
          if (resized[srcRow + xx] > 0.12) {
            final index = dstRow + xx;
            if (mask[index] == 0) {
              mask[index] = 1;
              indices.add(index);
            }
          }
        }
      }
    }
  }

  final roiArea = roiWidth * roiHeight;
  if (indices.isEmpty || indices.length > roiArea * 0.6) return input;

  final dilated = Uint8List(w * h);
  final dilatedIndices = <int>[];
  var minX = w, minY = h, maxX = -1, maxY = -1;
  const dilateRadius = 2;
  const dilateRadiusSq = dilateRadius * dilateRadius + 0.5;
  for (final index in indices) {
    final cy = index ~/ w;
    final cx = index - cy * w;
    for (var dy = -dilateRadius; dy <= dilateRadius; dy++) {
      final ny = cy + dy;
      if (ny < 0 || ny >= h) continue;
      for (var dx = -dilateRadius; dx <= dilateRadius; dx++) {
        if (dx * dx + dy * dy > dilateRadiusSq) continue;
        final nx = cx + dx;
        if (nx < 0 || nx >= w) continue;
        final ni = ny * w + nx;
        if (dilated[ni] != 0) continue;
        dilated[ni] = 1;
        dilatedIndices.add(ni);
        if (nx < minX) minX = nx;
        if (nx > maxX) maxX = nx;
        if (ny < minY) minY = ny;
        if (ny > maxY) maxY = ny;
      }
    }
  }
  if (dilatedIndices.isEmpty) return input;

  _inpaint(
    rgba,
    w,
    h,
    dilated,
    dilatedIndices,
    minX,
    minY,
    maxX,
    maxY,
  );
  return _encodePng(rgba, w, h);
}

Float64List _boxBlur(Float64List src, int w, int h, int r) {
  final k = 2 * r + 1;
  final tmp = Float64List(w * h);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    var sum = (r + 1) * src[row];
    final rightInit = math.min(r, w - 1);
    for (var x = 1; x <= rightInit; x++) {
      sum += src[row + x];
    }
    tmp[row] = sum / k;
    for (var x = 1; x < w; x++) {
      final addX = math.min(w - 1, x + r);
      final subX = math.max(0, x - r - 1);
      sum += src[row + addX] - src[row + subX];
      tmp[row + x] = sum / k;
    }
  }
  final out = Float64List(w * h);
  for (var x = 0; x < w; x++) {
    var sum = (r + 1) * tmp[x];
    final bottomInit = math.min(r, h - 1);
    for (var y = 1; y <= bottomInit; y++) {
      sum += tmp[y * w + x];
    }
    out[x] = sum / k;
    for (var y = 1; y < h; y++) {
      final addY = math.min(h - 1, y + r);
      final subY = math.max(0, y - r - 1);
      sum += tmp[addY * w + x] - tmp[subY * w + x];
      out[y * w + x] = sum / k;
    }
  }
  return out;
}

Float64List _resizeTemplate(
  Float64List src,
  int sw,
  int sh,
  int dw,
  int dh,
) {
  final out = Float64List(dw * dh);
  final scaleX = sw / dw;
  final scaleY = sh / dh;
  for (var y = 0; y < dh; y++) {
    var sy = (y + 0.5) * scaleY - 0.5;
    if (sy < 0) sy = 0;
    if (sy > sh - 1) sy = (sh - 1).toDouble();
    final y0 = sy.floor();
    final y1 = math.min(y0 + 1, sh - 1);
    final wy = sy - y0;
    final row0 = y0 * sw;
    final row1 = y1 * sw;
    final dstRow = y * dw;
    for (var x = 0; x < dw; x++) {
      var sx = (x + 0.5) * scaleX - 0.5;
      if (sx < 0) sx = 0;
      if (sx > sw - 1) sx = (sw - 1).toDouble();
      final x0 = sx.floor();
      final x1 = math.min(x0 + 1, sw - 1);
      final wx = sx - x0;
      final top = src[row0 + x0] * (1 - wx) + src[row0 + x1] * wx;
      final bottom = src[row1 + x0] * (1 - wx) + src[row1 + x1] * wx;
      out[dstRow + x] = top * (1 - wy) + bottom * wy;
    }
  }
  return out;
}

_WmCandidate? _findCandidate(
  _WmStyle style,
  Float64List highpass,
  int w,
  int h,
) {
  final baseW = math.max(8, (style.baseRatio * w).round());
  final baseH = math.max(4, (style.rows * baseW / style.cols).round());
  _WmCandidate? best;
  for (var si = 0; si <= 10; si++) {
    final scale = 0.88 + si * 0.025;
    final ww = math.max(8, (baseW * scale).round());
    final hh = math.max(4, (baseH * scale).round());
    final template = _resizeTemplate(
      style.template,
      style.cols,
      style.rows,
      ww,
      hh,
    );
    final n = ww * hh;
    var tSum = 0.0;
    for (var i = 0; i < n; i++) {
      tSum += template[i];
    }
    final tMean = tSum / n;
    final tz = Float64List(n);
    var tnSq = 0.0;
    for (var i = 0; i < n; i++) {
      final v = template[i] - tMean;
      tz[i] = v;
      tnSq += v * v;
    }
    final tn = math.sqrt(tnSq);
    if (tn < 1e-6) continue;

    final minDr = math.max(2, style.marginRight - 4);
    final minDb = math.max(2, style.marginBottom - 4);
    for (var dr = minDr; dr <= style.marginRight + 4; dr++) {
      final x0 = w - dr - ww;
      if (x0 < 0 || x0 + ww > w) continue;
      for (var db = minDb; db <= style.marginBottom + 4; db++) {
        final y0 = h - db - hh;
        if (y0 < 0 || y0 + hh > h) continue;
        var sum = 0.0;
        var sumSq = 0.0;
        var dot = 0.0;
        var ti = 0;
        var srcRow = y0 * w + x0;
        for (var yy = 0; yy < hh; yy++) {
          for (var xx = 0; xx < ww; xx++) {
            final value = highpass[srcRow + xx];
            sum += value;
            sumSq += value * value;
            dot += value * tz[ti++];
          }
          srcRow += w;
        }
        final pnSq = sumSq - sum * sum / n;
        if (pnSq < 1e-12) continue;
        final ncc = dot / (math.sqrt(pnSq) * tn);
        if (best == null || ncc > best.ncc) {
          best = _WmCandidate(style, ncc, x0, y0, ww, hh);
        }
      }
    }
  }
  if (best != null && best.ncc >= 0.13) return best;
  return null;
}

void _reverseL1(Uint8List rgba, int w, int h, Float64List rawAlpha) {
  const tw = 207;
  const th = 30;
  final x0 = w - 8 - tw;
  final y0 = h - 8 - th;
  if (x0 < 0 || y0 < 0) return;
  for (var yy = 0; yy < th; yy++) {
    final row = (y0 + yy) * w + x0;
    for (var xx = 0; xx < tw; xx++) {
      final a = rawAlpha[yy * tw + xx];
      if (a <= 0.0001) continue;
      final denom = 1 - a;
      final base = (row + xx) * 4;
      for (var c = 0; c < 3; c++) {
        final original = rgba[base + c].toDouble();
        var restored = (original - a * 255) / denom;
        if (restored < 0) restored = 0;
        if (restored > 255) restored = 255;
        rgba[base + c] = restored.round();
      }
    }
  }
}

bool _segmentUniform(
  Uint8List rgba,
  int w,
  int h,
  int roiX,
  int roiY,
  int roiWidth,
  int roiHeight,
  Uint8List mask,
  List<int> indices,
) {
  final counts = Int32List(22 * 22 * 22);
  for (var yy = 0; yy < roiHeight; yy++) {
    var p = ((roiY + yy) * w + roiX) * 4;
    for (var xx = 0; xx < roiWidth; xx++) {
      final qr = rgba[p] ~/ 12;
      final qg = rgba[p + 1] ~/ 12;
      final qb = rgba[p + 2] ~/ 12;
      counts[(qr * 22 + qg) * 22 + qb]++;
      p += 4;
    }
  }
  var modeIndex = 0;
  var modeCount = 0;
  for (var i = 0; i < counts.length; i++) {
    if (counts[i] > modeCount) {
      modeCount = counts[i];
      modeIndex = i;
    }
  }
  final modeQr = modeIndex ~/ (22 * 22);
  final modeQg = (modeIndex ~/ 22) % 22;
  final modeQb = modeIndex % 22;
  final roiPixels = roiWidth * roiHeight;
  final frac = modeCount / roiPixels;
  if (frac < 0.35) return false;

  final rs = <int>[];
  final gs = <int>[];
  final bs = <int>[];
  for (var yy = 0; yy < roiHeight; yy++) {
    var p = ((roiY + yy) * w + roiX) * 4;
    for (var xx = 0; xx < roiWidth; xx++) {
      final r = rgba[p];
      final g = rgba[p + 1];
      final b = rgba[p + 2];
      if (r ~/ 12 == modeQr && g ~/ 12 == modeQg && b ~/ 12 == modeQb) {
        rs.add(r);
        gs.add(g);
        bs.add(b);
      }
      p += 4;
    }
  }
  final bgR = _median(rs);
  final bgG = _median(gs);
  final bgB = _median(bs);
  final denomR = math.max(255 - bgR, 1.0);
  final denomG = math.max(255 - bgG, 1.0);
  final denomB = math.max(255 - bgB, 1.0);

  for (var yy = 0; yy < roiHeight; yy++) {
    final row = (roiY + yy) * w + roiX;
    var p = row * 4;
    for (var xx = 0; xx < roiWidth; xx++) {
      final lr = (rgba[p] - bgR) / denomR;
      final lg = (rgba[p + 1] - bgG) / denomG;
      final lb = (rgba[p + 2] - bgB) / denomB;
      var minLift = lr;
      if (lg < minLift) minLift = lg;
      if (lb < minLift) minLift = lb;
      if (minLift > 0.05) {
        final index = row + xx;
        if (mask[index] == 0) {
          mask[index] = 1;
          indices.add(index);
        }
      }
      p += 4;
    }
  }
  return true;
}

double _median(List<int> values) {
  if (values.isEmpty) return 0;
  values.sort();
  final mid = values.length ~/ 2;
  if (values.length.isOdd) return values[mid].toDouble();
  return (values[mid - 1] + values[mid]) / 2.0;
}

void _inpaint(
  Uint8List rgba,
  int w,
  int h,
  Uint8List mask,
  List<int> maskIndices,
  int minX,
  int minY,
  int maxX,
  int maxY,
) {
  final x0 = math.max(0, minX - 1);
  final y0 = math.max(0, minY - 1);
  final x1 = math.min(w, maxX + 2);
  final y1 = math.min(h, maxY + 2);
  final sw = x1 - x0;
  final sh = y1 - y0;
  final n = sw * sh;

  var sumR = 0.0, sumG = 0.0, sumB = 0.0;
  var known = 0;
  for (var yy = 0; yy < sh; yy++) {
    final globalRow = (y0 + yy) * w + x0;
    for (var xx = 0; xx < sw; xx++) {
      if (mask[globalRow + xx] != 0) continue;
      final p = (globalRow + xx) * 4;
      sumR += rgba[p];
      sumG += rgba[p + 1];
      sumB += rgba[p + 2];
      known++;
    }
  }
  final initR = known > 0 ? sumR / known : 0.0;
  final initG = known > 0 ? sumG / known : 0.0;
  final initB = known > 0 ? sumB / known : 0.0;

  var curR = Float64List(n);
  var curG = Float64List(n);
  var curB = Float64List(n);
  final maskedPositions = <int>[];
  for (var yy = 0; yy < sh; yy++) {
    final globalRow = (y0 + yy) * w + x0;
    final subRow = yy * sw;
    for (var xx = 0; xx < sw; xx++) {
      final pos = subRow + xx;
      if (mask[globalRow + xx] != 0) {
        maskedPositions.add(pos);
        curR[pos] = initR;
        curG[pos] = initG;
        curB[pos] = initB;
      } else {
        final p = (globalRow + xx) * 4;
        curR[pos] = rgba[p].toDouble();
        curG[pos] = rgba[p + 1].toDouble();
        curB[pos] = rgba[p + 2].toDouble();
      }
    }
  }
  if (maskedPositions.isEmpty) return;

  final count = maskedPositions.length;
  final neighbors = Int32List(count * 8);
  for (var i = 0; i < count; i++) {
    final pos = maskedPositions[i];
    final row = pos ~/ sw;
    final col = pos - row * sw;
    final upRow = row > 0 ? row - 1 : 0;
    final downRow = row < sh - 1 ? row + 1 : sh - 1;
    final leftCol = col > 0 ? col - 1 : 0;
    final rightCol = col < sw - 1 ? col + 1 : sw - 1;
    final base = i * 8;
    neighbors[base] = upRow * sw + col;
    neighbors[base + 1] = downRow * sw + col;
    neighbors[base + 2] = row * sw + leftCol;
    neighbors[base + 3] = row * sw + rightCol;
    neighbors[base + 4] = upRow * sw + leftCol;
    neighbors[base + 5] = upRow * sw + rightCol;
    neighbors[base + 6] = downRow * sw + leftCol;
    neighbors[base + 7] = downRow * sw + rightCol;
  }

  var nextR = Float64List.fromList(curR);
  var nextG = Float64List.fromList(curG);
  var nextB = Float64List.fromList(curB);
  const iterations = 200;
  for (var iter = 0; iter < iterations; iter++) {
    for (var i = 0; i < count; i++) {
      final pos = maskedPositions[i];
      final base = i * 8;
      final u = neighbors[base];
      final d = neighbors[base + 1];
      final l = neighbors[base + 2];
      final r = neighbors[base + 3];
      final ul = neighbors[base + 4];
      final ur = neighbors[base + 5];
      final dl = neighbors[base + 6];
      final dr = neighbors[base + 7];
      nextR[pos] = (curR[u] +
              curR[d] +
              curR[l] +
              curR[r] +
              0.5 * (curR[ul] + curR[ur] + curR[dl] + curR[dr])) /
          6.0;
      nextG[pos] = (curG[u] +
              curG[d] +
              curG[l] +
              curG[r] +
              0.5 * (curG[ul] + curG[ur] + curG[dl] + curG[dr])) /
          6.0;
      nextB[pos] = (curB[u] +
              curB[d] +
              curB[l] +
              curB[r] +
              0.5 * (curB[ul] + curB[ur] + curB[dl] + curB[dr])) /
          6.0;
    }
    final tmpR = curR;
    curR = nextR;
    nextR = tmpR;
    final tmpG = curG;
    curG = nextG;
    nextG = tmpG;
    final tmpB = curB;
    curB = nextB;
    nextB = tmpB;
  }

  for (var i = 0; i < count; i++) {
    final pos = maskedPositions[i];
    final row = pos ~/ sw;
    final col = pos - row * sw;
    final global = ((y0 + row) * w + x0 + col) * 4;
    rgba[global] = _clampByte(curR[pos]);
    rgba[global + 1] = _clampByte(curG[pos]);
    rgba[global + 2] = _clampByte(curB[pos]);
  }
}

int _clampByte(double value) {
  if (value <= 0) return 0;
  if (value >= 255) return 255;
  return value.round();
}

Uint8List _encodePng(Uint8List rgba, int w, int h) {
  final image = img.Image.fromBytes(
    width: w,
    height: h,
    bytes: rgba.buffer,
    bytesOffset: rgba.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return img.encodePng(image);
}
