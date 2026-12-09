import 'package:flame/game.dart';
import 'package:flutter/widgets.dart';

import 'engine_game.dart';

class EngineHost extends StatefulWidget {
  const EngineHost({super.key, required this.createGame});
  final EngineGame Function() createGame;
  @override
  State<EngineHost> createState() => _EngineHostState();
}

class _EngineHostState extends State<EngineHost> with WidgetsBindingObserver {
  final _focus = FocusNode();
  late final EngineGame _game;
  late bool _foreground;
  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _game = widget.createGame();
    WidgetsBinding.instance.addObserver(this);
    _focus.addListener(_sync);
    _sync();
  }

  void _sync() =>
      _game.onHostActiveChanged(_foreground && _focus.hasPrimaryFocus);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _focusViewport(PointerEvent event) {
    if (mounted) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _focusViewport,
    onPointerUp: _focusViewport,
    child: GameWidget<EngineGame>.controlled(
      gameFactory: () => _game,
      focusNode: _focus,
      loadingBuilder: (_) => const ColoredBox(color: Color(0xFF101418)),
      errorBuilder: (_, error) =>
          Center(child: Text('Engine initialization failed: $error')),
    ),
  );
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.removeListener(_sync);
    _focus.dispose();
    super.dispose();
  }
}
