import '../board/dart_field.dart';

/// How a player starts scoring in a leg.
enum InMode {
  /// Every dart counts from the first one.
  straightIn,

  /// Scoring starts with the first double (or bull).
  doubleIn,
}

/// Which dart may finish a leg.
enum OutMode {
  /// Any field that brings the score to exactly 0.
  singleOut,

  /// A double or the bull (standard).
  doubleOut,

  /// A double, the bull or a triple.
  masterOut,
}

/// Rules that decide whether a field may finish a leg under [OutMode].
extension OutModeRules on OutMode {
  /// Whether [field] is a valid last dart.
  bool canFinishWith(DartField field) => switch (this) {
    OutMode.singleOut => field.points > 0,
    OutMode.doubleOut => field.isDouble,
    OutMode.masterOut => field.isDouble || field.isTriple,
  };

  /// Whether a rest of exactly 1 is a bust (no field can finish it).
  bool get oneIsBust => this != OutMode.singleOut;

  /// All rests that can be finished with a single dart.
  Set<int> get oneDartFinishes => {
    for (final f in DartField.allScoring)
      if (canFinishWith(f)) f.points,
  };
}

/// Settings of an X01 match (301, 501, 701 …).
class X01Settings {
  /// Creates match settings.
  X01Settings({
    required List<String> players,
    this.startScore = 501,
    this.inMode = InMode.straightIn,
    this.outMode = OutMode.doubleOut,
    this.legsToWinSet = 3,
    this.setsToWinMatch = 1,
  }) : players = List.unmodifiable(players) {
    if (players.isEmpty || players.length > 8) {
      throw ArgumentError.value(players.length, 'players', 'must be 1–8');
    }
    if (startScore < 2 || startScore > 1001) {
      throw ArgumentError.value(startScore, 'startScore', 'must be 2–1001');
    }
    if (legsToWinSet < 1 || setsToWinMatch < 1) {
      throw ArgumentError('legsToWinSet and setsToWinMatch must be ≥ 1');
    }
  }

  /// Restores settings from [toJson].
  factory X01Settings.fromJson(Map<String, Object?> json) => X01Settings(
    players: [for (final p in json['players']! as List<Object?>) p! as String],
    startScore: json['startScore']! as int,
    inMode: InMode.values.byName(json['inMode']! as String),
    outMode: OutMode.values.byName(json['outMode']! as String),
    legsToWinSet: json['legsToWinSet']! as int,
    setsToWinMatch: json['setsToWinMatch']! as int,
  );

  /// Player names in throwing order of the first leg.
  final List<String> players;

  /// Score every player starts each leg with.
  final int startScore;

  /// Start rule.
  final InMode inMode;

  /// Finish rule.
  final OutMode outMode;

  /// Legs needed to win a set ("first to N"). Without sets this is the
  /// number of legs needed to win the match.
  final int legsToWinSet;

  /// Sets needed to win the match; 1 means the match is played in legs only.
  final int setsToWinMatch;

  /// Whether the match is played in sets.
  bool get usesSets => setsToWinMatch > 1;

  /// JSON representation.
  Map<String, Object?> toJson() => {
    'players': players,
    'startScore': startScore,
    'inMode': inMode.name,
    'outMode': outMode.name,
    'legsToWinSet': legsToWinSet,
    'setsToWinMatch': setsToWinMatch,
  };
}
