import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';

import '../vision/calibration.dart';
import '../vision/vision_config.dart';
import 'capture.dart';

/// Facts about a recording session, stored as `meta.json` in the export.
class SessionMeta {
  /// Creates the facts.
  const SessionMeta({
    required this.sessionId,
    required this.createdAt,
    required this.appVersion,
    required this.deviceModel,
    required this.imageWidth,
    required this.imageHeight,
    required this.calibration,
    required this.visionConfig,
    this.hFovDegrees = 65,
    this.displayQuarterTurns = 0,
  });

  /// Restores the facts from [toJson].
  factory SessionMeta.fromJson(Map<String, Object?> json) => SessionMeta(
    sessionId: json['sessionId']! as String,
    createdAt: DateTime.parse(json['createdAt']! as String),
    appVersion: json['appVersion']! as String,
    deviceModel: json['deviceModel']! as String,
    imageWidth: (json['imageWidth']! as num).toInt(),
    imageHeight: (json['imageHeight']! as num).toInt(),
    hFovDegrees: (json['hFovDegrees'] as num?)?.toDouble() ?? 65,
    displayQuarterTurns: (json['displayQuarterTurns'] as num?)?.toInt() ?? 0,
    calibration: Calibration.fromJson(
      json['calibration']! as Map<String, Object?>,
    ),
    visionConfig: VisionConfig.fromJson(
      json['visionConfig']! as Map<String, Object?>,
    ),
  );

  /// E.g. `s-2026-12-21-01`.
  final String sessionId;

  /// Start of the session (UTC).
  final DateTime createdAt;

  /// App version that recorded it.
  final String appVersion;

  /// Phone model.
  final String deviceModel;

  /// Camera frame width (sensor orientation).
  final int imageWidth;

  /// Camera frame height (sensor orientation).
  final int imageHeight;

  /// Assumed horizontal field of view of the camera.
  final double hFovDegrees;

  /// Quarter turns that show the frames upright on the phone.
  final int displayQuarterTurns;

  /// Calibration used while recording.
  final Calibration calibration;

  /// Vision settings used while recording.
  final VisionConfig visionConfig;

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'sessionId': sessionId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'appVersion': appVersion,
    'deviceModel': deviceModel,
    'imageWidth': imageWidth,
    'imageHeight': imageHeight,
    'hFovDegrees': hFovDegrees,
    'displayQuarterTurns': displayQuarterTurns,
    'calibration': calibration.toJson(),
    'visionConfig': visionConfig.toJson(),
  };
}

/// A recording session: its facts and all captures.
class RecordingSession {
  /// Creates a session.
  RecordingSession(this.meta, [List<Capture>? captures])
    : captures = captures ?? [];

  /// Restores a session from [toJson].
  factory RecordingSession.fromJson(Map<String, Object?> json) =>
      RecordingSession(
        SessionMeta.fromJson(json['meta']! as Map<String, Object?>),
        [
          for (final c in json['captures']! as List<Object?>)
            Capture.fromJson(c! as Map<String, Object?>),
        ],
      );

  /// Session facts.
  final SessionMeta meta;

  /// Captures in recording order.
  final List<Capture> captures;

  /// Number for the next capture.
  int get nextId => captures.isEmpty ? 1 : captures.last.id + 1;

  /// Captures that have a label.
  int get labeledCount => captures.where((c) => c.label != null).length;

  /// The capture with [id].
  Capture? byId(int id) {
    for (final c in captures) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Replaces the capture with the same id.
  void replace(Capture c) {
    final i = captures.indexWhere((e) => e.id == c.id);
    if (i < 0) throw ArgumentError('No capture ${c.id}');
    captures[i] = c;
  }

  /// JSON representation (stored as `session.json`).
  Map<String, Object?> toJson() => {
    'version': 1,
    'meta': meta.toJson(),
    'captures': [for (final c in captures) c.toJson()],
  };

  /// One entry per dart for `throws.jsonl` (spec section M5).
  ///
  /// A labelled capture gives one line per new dart (`dartInCapture`
  /// counts them); an unlabelled capture gives one line without ground
  /// truth. Captures labelled as "darts pulled" or "nothing new" give no
  /// line, but reset `dartIndexInTurn` (after pulling) — it counts the darts
  /// since the last pull, starting at 1. `tipPx` is in pixels of the whole
  /// frame (sensor orientation); the pictures show the part `crop`
  /// (`[x, y, width, height]`).
  List<Map<String, Object?>> throwLines() {
    final lines = <Map<String, Object?>>[];
    var inTurn = 0;
    for (final c in captures) {
      final label = c.label;
      if (label != null && label.removal) {
        inTurn = 0;
        continue;
      }
      if (label != null && label.isEmpty) continue;
      Map<String, Object?> line(int k, LabeledDart? truth) {
        final p = k < c.predictions.length ? c.predictions[k] : null;
        return {
          'id': c.id,
          'dartInCapture': k,
          'sessionId': meta.sessionId,
          'timestamp': c.timestamp.toUtc().toIso8601String(),
          'dartIndexInTurn': ++inTurn,
          'trigger': c.trigger.name,
          'frameBefore': c.frameBefore,
          'frameAfter': c.frameAfter,
          'crop': c.crop.toJson(),
          if (c.sequence != null) 'sequence': c.sequence,
          'predicted': p?.toJson(),
          'groundTruth': truth == null
              ? null
              : {
                  'field': truth.field.label,
                  'tipPx': truth.tip == null
                      ? null
                      : [truth.tip!.x, truth.tip!.y],
                  'source': 'label',
                  'fieldCorrected': truth.fieldCorrected,
                  if (truth.tip != null)
                    'tipMm': () {
                      final b = meta.calibration.imageToBoard.toBoard(
                        truth.tip!,
                      );
                      return b == null ? null : [b.x, b.y];
                    }(),
                },
        };
      }

      if (label == null) {
        lines.add(line(0, null));
      } else {
        for (var k = 0; k < label.darts.length; k++) {
          lines.add(line(k, label.darts[k]));
        }
      }
    }
    return lines;
  }
}

/// Writes the export ZIP of a session stored in [sessionDir] (layout as on
/// the phone: `session.json`, `frames/`, `sequences/`) to [out]:
///
/// ```
/// meta.json      facts of the session (app, phone, image size, calibration, settings)
/// throws.jsonl   one line per dart (RecordingSession.throwLines)
/// session.json   all captures with labels, for re-import
/// frames/…       pictures before and after (JPEG)
/// sequences/…    optional gray sequences (PGM + sequence.json)
/// ```
Future<void> writeExportZip(
  RecordingSession session,
  Directory sessionDir,
  File out,
) async {
  final encoder = ZipFileEncoder()..create(out.path);
  String pretty(Object? o) => const JsonEncoder.withIndent('  ').convert(o);
  encoder
    ..addArchiveFile(
      ArchiveFile.string('meta.json', pretty(session.meta.toJson())),
    )
    ..addArchiveFile(
      ArchiveFile.string(
        'throws.jsonl',
        session.throwLines().map((l) => '${jsonEncode(l)}\n').join(),
      ),
    )
    ..addArchiveFile(
      ArchiveFile.string('session.json', pretty(session.toJson())),
    );
  for (final sub in ['frames', 'sequences']) {
    final dir = Directory('${sessionDir.path}/$sub');
    if (!dir.existsSync()) continue;
    final files = dir.listSync(recursive: true).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final rel = f.path.substring(sessionDir.path.length + 1);
      await encoder.addFile(f, rel.replaceAll(r'\', '/'));
    }
  }
  await encoder.close();
}

/// An export ZIP opened for reading (by `bin/eval_sequences.dart` and
/// tests; Python reads the same files in `ml/scripts`).
class ExportArchive {
  ExportArchive._(this._archive);

  /// Reads [zip].
  factory ExportArchive.read(File zip) =>
      ExportArchive._(ZipDecoder().decodeBytes(zip.readAsBytesSync()));

  final Archive _archive;

  /// The session facts.
  SessionMeta get meta => SessionMeta.fromJson(_json('meta.json'));

  /// The session with all captures.
  RecordingSession get session =>
      RecordingSession.fromJson(_json('session.json'));

  /// The lines of `throws.jsonl`.
  List<Map<String, Object?>> get throws => [
    for (final line in const LineSplitter().convert(
      utf8.decode(_bytes('throws.jsonl')),
    ))
      if (line.trim().isNotEmpty) jsonDecode(line) as Map<String, Object?>,
  ];

  /// Folders of the gray sequences, e.g. `sequences/000123`.
  List<String> get sequenceFolders {
    final folders = <String>{};
    for (final f in _archive.files) {
      if (f.isFile &&
          f.name.startsWith('sequences/') &&
          f.name.endsWith('/sequence.json')) {
        folders.add(
          f.name.substring(0, f.name.length - '/sequence.json'.length),
        );
      }
    }
    return folders.toList()..sort();
  }

  /// All files of [folder] by name.
  Map<String, Uint8List> filesIn(String folder) => {
    for (final f in _archive.files)
      if (f.isFile && f.name.startsWith('$folder/'))
        f.name.substring(folder.length + 1): f.content,
  };

  /// Bytes of the file [name], e.g. a picture.
  Uint8List file(String name) => _bytes(name);

  /// Like [file], but `null` if there is no such file.
  Uint8List? fileOrNull(String name) => _archive.find(name)?.content;

  Uint8List _bytes(String name) {
    final f = _archive.find(name);
    if (f == null) throw FormatException('Missing $name in the export');
    return f.content;
  }

  Map<String, Object?> _json(String name) =>
      jsonDecode(utf8.decode(_bytes(name))) as Map<String, Object?>;
}
