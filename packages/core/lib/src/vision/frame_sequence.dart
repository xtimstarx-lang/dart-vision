import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'gray_frame.dart';

/// A source of grayscale frames: the phone camera in the app, a recorded
/// sequence in tests and in `bin/eval_sequences.dart`.
abstract interface class FrameSource {
  /// The frames, in capture order.
  Stream<GrayFrame> get frames;
}

/// Encodes a frame as binary PGM ("P5"), a minimal grayscale format that
/// many image viewers and Python (Pillow, OpenCV) can open.
Uint8List encodePgm(GrayFrame frame) {
  final f = frame.packed();
  final header = ascii.encode(
    'P5\n# t=${f.timestampMicros}\n${f.width} ${f.height}\n255\n',
  );
  return Uint8List(header.length + f.width * f.height)
    ..setRange(0, header.length, header)
    ..setRange(header.length, header.length + f.width * f.height, f.bytes);
}

/// Decodes a binary PGM ("P5", 8 bit). The timestamp comes from a
/// `# t=<micros>` comment if present, otherwise [timestampMicros].
GrayFrame decodePgm(Uint8List data, {int timestampMicros = 0}) {
  var pos = 0;
  var t = timestampMicros;

  void skipSpaceAndComments() {
    while (pos < data.length) {
      final c = data[pos];
      if (c == 0x23) {
        // '#': comment up to the end of the line.
        final start = pos + 1;
        while (pos < data.length && data[pos] != 0x0A) {
          pos++;
        }
        final comment = ascii.decode(data.sublist(start, pos)).trim();
        if (comment.startsWith('t=')) {
          t = int.tryParse(comment.substring(2)) ?? t;
        }
      } else if (c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09) {
        pos++;
      } else {
        return;
      }
    }
  }

  String token() {
    skipSpaceAndComments();
    final start = pos;
    while (pos < data.length && data[pos] > 0x20) {
      pos++;
    }
    if (start == pos) throw const FormatException('PGM header incomplete');
    return ascii.decode(data.sublist(start, pos));
  }

  if (token() != 'P5') throw const FormatException('Not a binary PGM (P5)');
  final width = int.parse(token());
  final height = int.parse(token());
  final maxValue = int.parse(token());
  if (maxValue != 255) {
    throw FormatException('Only 8-bit PGM is supported, max value $maxValue');
  }
  pos++; // exactly one whitespace byte before the pixel data
  if (data.length - pos < width * height) {
    throw const FormatException('PGM pixel data truncated');
  }
  return GrayFrame(
    width: width,
    height: height,
    bytes: Uint8List.sublistView(data, pos, pos + width * height),
    timestampMicros: t,
  );
}

/// Writes a recorded sequence: one PGM file per frame plus `sequence.json`
/// with the file names, timestamps and optional [metadata] (e.g. the
/// [VisionConfig] and device model).
class SequenceWriter {
  /// Writes into [directory] (created if needed).
  SequenceWriter(this.directory, {this.metadata = const {}});

  /// Target folder.
  final Directory directory;

  /// Free-form information stored in `sequence.json`.
  final Map<String, Object?> metadata;

  final List<Map<String, Object?>> _frames = [];

  /// Number of frames written so far.
  int get length => _frames.length;

  /// Writes one frame.
  Future<void> add(GrayFrame frame) async {
    await directory.create(recursive: true);
    final name = '${_frames.length.toString().padLeft(6, '0')}.pgm';
    await File('${directory.path}/$name').writeAsBytes(encodePgm(frame));
    _frames.add({'file': name, 't': frame.timestampMicros});
  }

  /// Writes `sequence.json`; call once after the last frame.
  Future<void> close() async {
    await directory.create(recursive: true);
    await File('${directory.path}/sequence.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'version': 1,
        'format': 'pgm',
        'metadata': metadata,
        'frames': _frames,
      }),
    );
  }
}

/// The files of a sequence (PGM frames and `sequence.json`, the same layout
/// as [SequenceWriter]) as bytes, for writers that do not use `dart:io`
/// directly (e.g. the app's recording store).
Map<String, Uint8List> sequenceFiles(
  List<GrayFrame> frames, {
  Map<String, Object?> metadata = const {},
}) {
  final files = <String, Uint8List>{};
  final index = <Map<String, Object?>>[];
  for (var i = 0; i < frames.length; i++) {
    final name = '${i.toString().padLeft(6, '0')}.pgm';
    files[name] = encodePgm(frames[i]);
    index.add({'file': name, 't': frames[i].timestampMicros});
  }
  files['sequence.json'] = utf8.encode(
    const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'format': 'pgm',
      'metadata': metadata,
      'frames': index,
    }),
  );
  return files;
}

/// Reads the frames of a sequence from its files (see [sequenceFiles]).
List<GrayFrame> framesFromSequenceFiles(Map<String, Uint8List> files) {
  final index =
      jsonDecode(utf8.decode(files['sequence.json']!)) as Map<String, Object?>;
  return [
    for (final e
        in (index['frames']! as List<Object?>).cast<Map<String, Object?>>())
      decodePgm(files[e['file']! as String]!)
          .withTimestamp((e['t']! as num).toInt()),
  ];
}

/// Plays back a sequence written by [SequenceWriter].
class SequenceFrameSource implements FrameSource {
  /// Reads from [directory]. With [realTime] the frames come at their
  /// original pace, otherwise as fast as possible.
  SequenceFrameSource(this.directory, {this.realTime = false});

  /// Folder with `sequence.json`.
  final Directory directory;

  /// Whether to wait between frames like the camera did.
  final bool realTime;

  /// The `metadata` object of `sequence.json`.
  Future<Map<String, Object?>> get metadata async =>
      ((await _index())['metadata'] as Map<String, Object?>?) ?? const {};

  Future<Map<String, Object?>> _index() async =>
      jsonDecode(await File('${directory.path}/sequence.json').readAsString())
          as Map<String, Object?>;

  @override
  Stream<GrayFrame> get frames async* {
    final index = await _index();
    final entries = (index['frames']! as List<Object?>)
        .cast<Map<String, Object?>>();
    int? previous;
    for (final e in entries) {
      final t = (e['t']! as num).toInt();
      if (realTime && previous != null && t > previous) {
        await Future<void>.delayed(Duration(microseconds: t - previous));
      }
      previous = t;
      final bytes = await File('${directory.path}/${e['file']! as String}')
          .readAsBytes();
      yield decodePgm(bytes).withTimestamp(t);
    }
  }
}
