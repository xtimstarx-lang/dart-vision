import 'package:dart_vision_core/dart_vision_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/settings_store.dart';
import '../../l10n/app_localizations.dart';
import '../../router.dart';
import 'game_controller.dart';

/// Choose mode, players, legs and sets, then start the match.
class GameSetupScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const GameSetupScreen({super.key});

  @override
  ConsumerState<GameSetupScreen> createState() => _GameSetupScreenState();
}

class _GameSetupScreenState extends ConsumerState<GameSetupScreen> {
  /// Selected preset; [_customValue] marks the free value.
  int _startScore = 501;
  static const _customValue = 0;
  final _customScore = TextEditingController(text: '170');
  InMode _inMode = InMode.straightIn;
  OutMode _outMode = OutMode.doubleOut;
  int _legs = 3;
  int _sets = 1;
  final List<TextEditingController> _names = [
    TextEditingController(),
    TextEditingController(),
  ];

  @override
  void dispose() {
    for (final c in _names) {
      c.dispose();
    }
    _customScore.dispose();
    super.dispose();
  }

  /// The chosen start score, or `null` if the free value is invalid.
  int? get _effectiveStartScore {
    if (_startScore != _customValue) return _startScore;
    final v = int.tryParse(_customScore.text.trim());
    return v != null && v >= 2 && v <= 1001 ? v : null;
  }

  void _start() {
    final startScore = _effectiveStartScore;
    if (startScore == null) return;
    final l10n = AppLocalizations.of(context);
    final players = [
      for (var i = 0; i < _names.length; i++)
        _names[i].text.trim().isEmpty
            ? l10n.setupDefaultPlayer(i + 1)
            : _names[i].text.trim(),
    ];
    ref
        .read(gameControllerProvider.notifier)
        .start(
          X01Settings(
            players: players,
            startScore: startScore,
            inMode: _inMode,
            outMode: _outMode,
            legsToWinSet: _legs,
            setsToWinMatch: _sets,
          ),
        );
    context.pushReplacement(Routes.game);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final cameraInput = ref.watch(
      settingsProvider.select((s) => s.cameraInput),
    );
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(text, style: theme.textTheme.titleMedium),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.setupTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                heading(l10n.setupStartScore),
                SegmentedButton<int>(
                  segments: [
                    const ButtonSegment(value: 301, label: Text('301')),
                    const ButtonSegment(value: 501, label: Text('501')),
                    const ButtonSegment(value: 701, label: Text('701')),
                    ButtonSegment(
                      value: _customValue,
                      label: Text(
                        l10n.setupCustomScore,
                        key: const Key('customScoreOption'),
                      ),
                    ),
                  ],
                  selected: {_startScore},
                  onSelectionChanged: (s) =>
                      setState(() => _startScore = s.first),
                ),
                if (_startScore == _customValue)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      key: const Key('customScore'),
                      controller: _customScore,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        labelText: l10n.setupCustomScoreLabel,
                        errorText: _effectiveStartScore == null
                            ? l10n.setupCustomScoreError
                            : null,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                heading(l10n.setupInput),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.photo_camera),
                      label: Text(
                        l10n.setupInputCamera,
                        key: const Key('withCamera'),
                      ),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.touch_app),
                      label: Text(
                        l10n.setupInputManual,
                        key: const Key('byHand'),
                      ),
                    ),
                  ],
                  selected: {cameraInput},
                  onSelectionChanged: (s) => ref
                      .read(settingsProvider.notifier)
                      .setCameraInput(s.first),
                ),
                if (cameraInput)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      l10n.setupInputCameraHint,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                heading(l10n.setupIn),
                SegmentedButton<InMode>(
                  segments: [
                    ButtonSegment(
                      value: InMode.straightIn,
                      label: Text(l10n.inStraight),
                    ),
                    ButtonSegment(
                      value: InMode.doubleIn,
                      label: Text(l10n.inDouble),
                    ),
                  ],
                  selected: {_inMode},
                  onSelectionChanged: (s) => setState(() => _inMode = s.first),
                ),
                heading(l10n.setupOut),
                SegmentedButton<OutMode>(
                  segments: [
                    ButtonSegment(
                      value: OutMode.singleOut,
                      label: Text(l10n.outSingle),
                    ),
                    ButtonSegment(
                      value: OutMode.doubleOut,
                      label: Text(l10n.outDouble),
                    ),
                    ButtonSegment(
                      value: OutMode.masterOut,
                      label: Text(l10n.outMaster),
                    ),
                  ],
                  selected: {_outMode},
                  onSelectionChanged: (s) => setState(() => _outMode = s.first),
                ),
                heading(l10n.setupPlayers),
                for (var i = 0; i < _names.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      key: Key('playerName$i'),
                      controller: _names[i],
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        labelText: l10n.setupPlayerHint(i + 1),
                        hintText: l10n.setupDefaultPlayer(i + 1),
                        suffixIcon: _names.length > 1
                            ? IconButton(
                                tooltip: l10n.setupRemovePlayer,
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(
                                  () => _names.removeAt(i).dispose(),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                if (_names.length < 8)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      icon: const Icon(Icons.person_add),
                      label: Text(l10n.setupAddPlayer),
                      onPressed: () =>
                          setState(() => _names.add(TextEditingController())),
                    ),
                  ),
                heading(l10n.setupLegs),
                _Stepper(
                  id: 'legs',
                  value: _legs,
                  min: 1,
                  max: 11,
                  onChanged: (v) => setState(() => _legs = v),
                ),
                heading(l10n.setupSets),
                _Stepper(
                  id: 'sets',
                  value: _sets,
                  min: 1,
                  max: 7,
                  onChanged: (v) => setState(() => _sets = v),
                ),
                Text(l10n.setupSetsHint, style: theme.textTheme.bodySmall),
                const SizedBox(height: 24),
                FilledButton.icon(
                  key: const Key('startGame'),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(l10n.setupStart),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _effectiveStartScore == null ? null : _start,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.id,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String id;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton.outlined(
          key: Key('${id}Minus'),
          icon: const Icon(Icons.remove),
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 56,
          child: Text(
            '$value',
            key: Key('${id}Value'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        IconButton.outlined(
          key: Key('${id}Plus'),
          icon: const Icon(Icons.add),
          onPressed: value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
