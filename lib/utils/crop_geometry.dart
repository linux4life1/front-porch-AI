// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This file is part of Front Porch AI.
//
// Front Porch AI is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Front Porch AI is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with Front Porch AI. If not, see <https://www.gnu.org/licenses/>.

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color, Offset, Rect, Size;

import 'package:image/image.dart' as img;

Rect containFitRect(Size imageSize, Rect viewport) {
  final scale = math.min(viewport.width / imageSize.width, viewport.height / imageSize.height);
  final w = imageSize.width * scale;
  final h = imageSize.height * scale;
  return Rect.fromLTWH(viewport.left + (viewport.width - w) / 2, viewport.top + (viewport.height - h) / 2, w, h);
}

enum CropHandle { topLeft, topRight, bottomLeft, bottomRight, top, bottom, left, right, move }

CropHandle? hitTestCropHandle(Offset p, Rect cropVp, double grabRadius) {
  bool near(Offset corner) => (p - corner).distance <= grabRadius;
  if (near(cropVp.topLeft)) return CropHandle.topLeft;
  if (near(cropVp.topRight)) return CropHandle.topRight;
  if (near(cropVp.bottomLeft)) return CropHandle.bottomLeft;
  if (near(cropVp.bottomRight)) return CropHandle.bottomRight;

  final withinX = p.dx >= cropVp.left - grabRadius && p.dx <= cropVp.right + grabRadius;
  final withinY = p.dy >= cropVp.top - grabRadius && p.dy <= cropVp.bottom + grabRadius;
  if (withinX && (p.dy - cropVp.top).abs() <= grabRadius) {
    return CropHandle.top;
  }
  if (withinX && (p.dy - cropVp.bottom).abs() <= grabRadius) {
    return CropHandle.bottom;
  }
  if (withinY && (p.dx - cropVp.left).abs() <= grabRadius) {
    return CropHandle.left;
  }
  if (withinY && (p.dx - cropVp.right).abs() <= grabRadius) {
    return CropHandle.right;
  }
  return cropVp.contains(p) ? CropHandle.move : null;
}

Rect applyCropDrag(
  Rect rect,
  CropHandle handle,
  Offset delta, {
  required Rect world,
  required double minSize,
  double? aspect,
}) {
  if (handle == CropHandle.move) {
    final dx = delta.dx.clamp(world.left - rect.left, world.right - rect.right);
    final dy = delta.dy.clamp(world.top - rect.top, world.bottom - rect.bottom);
    return rect.shift(Offset(dx, dy));
  }
  if (aspect != null) {
    return _applyAspectCornerDrag(rect, handle, delta, world: world, minSize: minSize, aspect: aspect);
  }

  final movesLeft = handle == CropHandle.topLeft || handle == CropHandle.left || handle == CropHandle.bottomLeft;
  final movesRight = handle == CropHandle.topRight || handle == CropHandle.right || handle == CropHandle.bottomRight;
  final movesTop = handle == CropHandle.topLeft || handle == CropHandle.top || handle == CropHandle.topRight;
  final movesBottom =
      handle == CropHandle.bottomLeft || handle == CropHandle.bottom || handle == CropHandle.bottomRight;

  final min = math.min(minSize, math.min(world.width, world.height));
  double edge(double current, double next, double lo, double hi) => hi < lo ? current : next.clamp(lo, hi);

  var l = rect.left, t = rect.top, r = rect.right, b = rect.bottom;
  if (movesLeft) l = edge(l, l + delta.dx, world.left, r - min);
  if (movesRight) r = edge(r, r + delta.dx, l + min, world.right);
  if (movesTop) t = edge(t, t + delta.dy, world.top, b - min);
  if (movesBottom) b = edge(b, b + delta.dy, t + min, world.bottom);
  return Rect.fromLTRB(l, t, r, b);
}

Rect _applyAspectCornerDrag(
  Rect rect,
  CropHandle handle,
  Offset delta, {
  required Rect world,
  required double minSize,
  required double aspect,
}) {
  final (Offset anchor, int dirX, int dirY) = switch (handle) {
    CropHandle.topLeft => (rect.bottomRight, -1, -1),
    CropHandle.topRight => (rect.bottomLeft, 1, -1),
    CropHandle.bottomLeft => (rect.topRight, -1, 1),
    CropHandle.bottomRight => (rect.topLeft, 1, 1),
    _ => (Offset.zero, 0, 0),
  };
  if (dirX == 0) return rect;

  final wFromX = rect.width + delta.dx * dirX;
  final wFromY = (rect.height + delta.dy * dirY) * aspect;
  var w = delta.dx.abs() >= delta.dy.abs() * aspect ? wFromX : wFromY;

  final roomX = dirX > 0 ? world.right - anchor.dx : anchor.dx - world.left;
  final roomY = dirY > 0 ? world.bottom - anchor.dy : anchor.dy - world.top;
  final wMax = math.min(roomX, roomY * aspect);
  final wMin = math.max(minSize, minSize * aspect);
  if (wMax < wMin) return rect; // no legal aspect rect from this anchor
  w = w.clamp(wMin, wMax);
  final h = w / aspect;

  return Rect.fromLTRB(
    dirX > 0 ? anchor.dx : anchor.dx - w,
    dirY > 0 ? anchor.dy : anchor.dy - h,
    dirX > 0 ? anchor.dx + w : anchor.dx,
    dirY > 0 ? anchor.dy + h : anchor.dy,
  );
}

Rect aspectFitRect(Rect current, double aspect, {required Rect world, required double minSize}) {
  var w = math.sqrt(math.max(1e-6, current.width * current.height * aspect));
  var h = w / aspect;
  if (w > world.width) {
    w = world.width;
    h = w / aspect;
  }
  if (h > world.height) {
    h = world.height;
    w = h * aspect;
  }
  final wMin = math.max(minSize, minSize * aspect);
  if (w < wMin && wMin <= world.width && wMin / aspect <= world.height) {
    w = wMin;
    h = w / aspect;
  }
  var r = Rect.fromCenter(center: current.center, width: w, height: h);
  final dx = r.left < world.left ? world.left - r.left : (r.right > world.right ? world.right - r.right : 0.0);
  final dy = r.top < world.top ? world.top - r.top : (r.bottom > world.bottom ? world.bottom - r.bottom : 0.0);
  return r.shift(Offset(dx, dy));
}

enum CropFill {
  dark(26, 26, 46, 255),
  white(255, 255, 255, 255),
  transparent(0, 0, 0, 0);

  const CropFill(this.r, this.g, this.b, this.a);
  final int r, g, b, a;

  Color get color => Color.fromARGB(a, r, g, b);
}

const int cropFillR = 26, cropFillG = 26, cropFillB = 46;

const double kMaxCropOutputSide = 8192;

Rect cropWorldRect(Size imageSize) {
  final w = math.min(imageSize.width * 3, math.max(imageSize.width, kMaxCropOutputSide));
  final h = math.min(imageSize.height * 3, math.max(imageSize.height, kMaxCropOutputSide));
  return Rect.fromCenter(center: Offset(imageSize.width / 2, imageSize.height / 2), width: w, height: h);
}

Uint8List cropCompositeSync(List<Object> args) {
  final bytes = args[0] as Uint8List;
  final left = args[1] as int;
  final top = args[2] as int;
  final width = args[3] as int;
  final height = args[4] as int;
  final fillR = args[5] as int;
  final fillG = args[6] as int;
  final fillB = args[7] as int;
  final fillA = args[8] as int;
  if (width < 1 || height < 1) {
    throw const FormatException('Crop area is empty');
  }

  img.Image? src;
  try {
    src = img.decodeImage(bytes);
  } catch (_) {
    src = null;
  }
  if (src == null) {
    throw const FormatException('Could not decode the image');
  }

  final out = img.Image(width: width, height: height, numChannels: 4);
  img.fill(out, color: img.ColorRgba8(fillR, fillG, fillB, fillA));

  final sx0 = math.max(0, left);
  final sy0 = math.max(0, top);
  final sx1 = math.min(src.width, left + width);
  final sy1 = math.min(src.height, top + height);
  if (sx1 > sx0 && sy1 > sy0) {
    img.compositeImage(
      out,
      src,
      srcX: sx0,
      srcY: sy0,
      srcW: sx1 - sx0,
      srcH: sy1 - sy0,
      dstX: sx0 - left,
      dstY: sy0 - top,
      dstW: sx1 - sx0,
      dstH: sy1 - sy0,
    );
  }
  return img.encodePng(out);
}
