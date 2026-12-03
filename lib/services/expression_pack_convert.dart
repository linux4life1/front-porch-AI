// Copyright (C) 2026 Front Porch AI
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'expression_pack_base_check.dart';
import 'expression_pack_jpeg_check.dart';

const Duration kPackConvertTimeout = Duration(seconds: 8);

const int kMaxConvertBytes = 48 * 1024 * 1024;

const int kConvertedLongSide = 1536;

enum PackPictureKind { png, jpeg, webp, other }

PackPictureKind packPictureKind(Uint8List raw) {
  if (raw.length > 8 &&
      raw[0] == 137 &&
      raw[1] == 80 &&
      raw[2] == 78 &&
      raw[3] == 71 &&
      raw[4] == 13 &&
      raw[5] == 10 &&
      raw[6] == 26 &&
      raw[7] == 10) {
    return PackPictureKind.png;
  }
  if (raw.length > 3 && raw[0] == 0xFF && raw[1] == 0xD8 && raw[2] == 0xFF) {
    return PackPictureKind.jpeg;
  }
  if (raw.length > 12 && String.fromCharCodes(raw, 0, 4) == 'RIFF' && String.fromCharCodes(raw, 8, 12) == 'WEBP') {
    return PackPictureKind.webp;
  }
  return PackPictureKind.other;
}

const _notPicture = PackBaseRefusal('That file could not be read as a picture. Please use a PNG picture.');
const _animated = PackBaseRefusal('That picture is animated. Please use a PNG, JPEG or still WebP picture.');
const _tookTooLong = PackBaseRefusal('That picture took too long to convert. Please use a PNG picture.');

class PackConversion {
  const PackConversion.png(Uint8List this.png) : refusal = null;
  const PackConversion.refused(PackBaseRefusal this.refusal) : png = null;

  final Uint8List? png;
  final PackBaseRefusal? refusal;
}

PackConversion convertPackBaseNow(Uint8List raw) {
  try {
    final kind = packPictureKind(raw);
    if (kind == PackPictureKind.jpeg) {
      final checked = checkJpeg(raw);
      return _finish(img.JpegDecoder().decode(checked.bytes));
    }
    if (kind == PackPictureKind.webp) return _webp(raw);
    return const PackConversion.refused(_notPicture);
  } on PackPictureRefused catch (e) {
    return PackConversion.refused(e.refusal);
  } catch (e) {
    debugPrint('[ExpressionPack] picture could not be converted: $e');
    return const PackConversion.refused(_notPicture);
  }
}

PackConversion _webp(Uint8List raw) {
  final decoder = img.WebPDecoder()..maxPixels = 0;
  final info = decoder.startDecode(raw);
  if (info == null) return const PackConversion.refused(_notPicture);
  if (info.hasAnimation || info.format == img.WebPFormat.animated) {
    return const PackConversion.refused(_animated);
  }
  if (info.format != img.WebPFormat.lossy && info.format != img.WebPFormat.lossless) {
    return const PackConversion.refused(_notPicture);
  }
  _budget(info.width, info.height);
  return _finish(decoder.decodeFrame(0));
}

void _budget(int width, int height) {
  if (width <= 0 || height <= 0) {
    throw const PackPictureRefused(_notPicture);
  }
  if (width * height > kMaxPackBasePixels) {
    throw PackPictureRefused(packBaseTooLarge(width, height));
  }
}

PackConversion _finish(img.Image? decoded) {
  if (decoded == null) return const PackConversion.refused(_notPicture);
  _budget(decoded.width, decoded.height);
  final long = decoded.width > decoded.height ? decoded.width : decoded.height;
  final image = long <= kConvertedLongSide
      ? decoded
      : img.copyResize(
          decoded,
          width: decoded.width >= decoded.height ? kConvertedLongSide : null,
          height: decoded.height > decoded.width ? kConvertedLongSide : null,
          interpolation: img.Interpolation.average,
        );
  return PackConversion.png(img.encodePng(image, level: 1));
}

class PackConvertJob {
  const PackConvertJob(this.raw, this.reply);

  final Uint8List raw;
  final SendPort reply;
}

typedef PackConvertEntry = void Function(PackConvertJob job);

void packConvertEntry(PackConvertJob job) {
  final done = convertPackBaseNow(job.raw);
  job.reply.send([done.png, done.refusal?.message, done.refusal?.tooLarge ?? false]);
}

PackConversion _answer(Object? message) {
  if (message is List && message.length == 3) {
    final png = message[0];
    if (png is Uint8List) return PackConversion.png(png);
    return PackConversion.refused(
      PackBaseRefusal(message[1] as String? ?? _notPicture.message, tooLarge: message[2] == true),
    );
  }
  return const PackConversion.refused(_notPicture);
}

Future<PackConversion> convertPackBase(
  Uint8List raw, {
  Duration timeout = kPackConvertTimeout,
  @visibleForTesting PackConvertEntry entry = packConvertEntry,
  @visibleForTesting void Function(Isolate isolate)? onSpawn,
  @visibleForTesting void Function()? onExit,
}) {
  final previous = _turn;
  final done = Zone.root.run(() => Completer<void>());
  _turn = done.future;
  return previous.then((_) => _convert(raw, timeout, entry, onSpawn, onExit)).whenComplete(done.complete);
}

Future<void> _turn = Future<void>.value();

const Duration _exitWait = Duration(seconds: 2);

Future<PackConversion> _convert(
  Uint8List raw,
  Duration timeout,
  PackConvertEntry entry,
  void Function(Isolate isolate)? onSpawn,
  void Function()? onExit,
) async {
  if (raw.length > kMaxConvertBytes) {
    return const PackConversion.refused(
      PackBaseRefusal('That file is too large to convert. Please use a PNG picture.', tooLarge: true),
    );
  }
  final reply = ReceivePort();
  final failed = ReceivePort();
  final exited = ReceivePort();
  final answer = Completer<PackConversion>();
  final gone = Completer<void>();
  void settle(PackConversion c) {
    if (!answer.isCompleted) answer.complete(c);
  }

  reply.listen((m) => settle(_answer(m)));
  failed.listen((_) => settle(const PackConversion.refused(_notPicture)));
  exited.listen((_) {
    onExit?.call();
    if (!gone.isCompleted) gone.complete();
    settle(const PackConversion.refused(_notPicture));
  });
  Isolate? isolate;
  try {
    isolate = await Isolate.spawn(
      entry,
      PackConvertJob(raw, reply.sendPort),
      errorsAreFatal: true,
      onError: failed.sendPort,
      onExit: exited.sendPort,
    );
    onSpawn?.call(isolate);
    return await answer.future.timeout(timeout, onTimeout: () => const PackConversion.refused(_tookTooLong));
  } catch (e) {
    debugPrint('[ExpressionPack] picture conversion failed: $e');
    return const PackConversion.refused(_notPicture);
  } finally {
    if (isolate != null) {
      isolate.kill(priority: Isolate.immediate);
      await gone.future.timeout(
        _exitWait,
        onTimeout: () => debugPrint('[ExpressionPack] a conversion isolate did not exit in time'),
      );
    }
    reply.close();
    failed.close();
    exited.close();
  }
}
