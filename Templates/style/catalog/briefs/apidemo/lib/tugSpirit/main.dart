import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart' show SceneView;

import 'spirit_scene.dart';

void main() => runApp(
  const MaterialApp(
    title: '琥珀精灵',
    debugShowCheckedModeBanner: false,
    home: SpiritDemo(),
  ),
);

class SpiritDemo extends StatefulWidget {
  const SpiritDemo({super.key});

  @override
  State<SpiritDemo> createState() => _SpiritDemoState();
}

class _SpiritDemoState extends State<SpiritDemo> {
  late final Future<SpiritScene> _loading = _load();
  SpiritScene? _spirit;
  int? _pointer;
  Offset? _touch;

  Future<SpiritScene> _load() async {
    final spirit = await SpiritScene.load();
    if (mounted) {
      _spirit = spirit;
    } else {
      spirit.scene.dispose();
    }
    return spirit;
  }

  void _release(PointerEvent event, SpiritScene spirit) {
    if (_pointer != event.pointer) return;
    spirit.release();
    setState(() {
      _pointer = null;
      _touch = null;
    });
  }

  @override
  void dispose() {
    _spirit?.scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF161223),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '琥珀精灵',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFFFF0D6),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(-0.03, 0.13),
                        radius: 0.83,
                        colors: [
                          Color(0xFF4F2C40),
                          Color(0xFF20182E),
                          Color(0xFF191526),
                        ],
                      ),
                    ),
                    child: FutureBuilder<SpiritScene>(
                      future: _loading,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Text(
                              '精灵加载失败\n${snapshot.error}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Color(0xFFFFECD1)),
                            ),
                          );
                        }
                        final spirit = snapshot.data;
                        if (spirit == null) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return LayoutBuilder(
                          builder: (context, constraints) {
                            final size = constraints.biggest;
                            return MouseRegion(
                              cursor: _pointer == null
                                  ? SystemMouseCursors.basic
                                  : SystemMouseCursors.grabbing,
                              child: Listener(
                                behavior: HitTestBehavior.opaque,
                                onPointerDown: (event) {
                                  if (_pointer != null ||
                                      event.buttons & kPrimaryButton == 0) {
                                    return;
                                  }
                                  if (spirit.grab(event.localPosition, size)) {
                                    setState(() {
                                      _pointer = event.pointer;
                                      _touch = event.localPosition;
                                    });
                                  }
                                },
                                onPointerMove: (event) {
                                  if (_pointer != event.pointer) return;
                                  spirit.drag(event.localPosition, size);
                                  setState(() => _touch = event.localPosition);
                                },
                                onPointerUp: (event) => _release(event, spirit),
                                onPointerCancel: (event) =>
                                    _release(event, spirit),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    const CustomPaint(painter: _Orbit()),
                                    SceneView(
                                      spirit.scene,
                                      camera: spirit.camera,
                                      onTick: spirit.update,
                                    ),
                                    if (_touch case final touch?)
                                      IgnorePointer(
                                        child: CustomPaint(
                                          painter: _GrabMarker(touch),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.pan_tool_alt_outlined,
                    color: Color(0xFFF4BB85),
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '按住精灵向外拉，松手看它回弹',
                      style: TextStyle(fontSize: 14, color: Color(0xFFE6CCBC)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Orbit extends CustomPainter {
  const _Orbit();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.77);
    final span = size.shortestSide;
    final paint = Paint()..style = PaintingStyle.stroke;
    for (final scale in [1.0, 1.33, 1.64]) {
      paint.color = const Color(0xFFEF9979).withValues(alpha: 0.19 / scale);
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: span * 0.34 * scale,
          height: span * 0.066 * scale,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Orbit oldDelegate) => false;
}

class _GrabMarker extends CustomPainter {
  const _GrabMarker(this.position);

  final Offset position;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xBAFFE6BF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    canvas.drawCircle(position, 12, paint);
    canvas.drawCircle(position, 3, paint..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(_GrabMarker oldDelegate) =>
      oldDelegate.position != position;
}
