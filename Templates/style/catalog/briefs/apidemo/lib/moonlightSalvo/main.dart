import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart' show SceneView;

import 'night_scene.dart';

void main() => runApp(
  const MaterialApp(
    title: '月下焰火',
    debugShowCheckedModeBanner: false,
    home: _NightDemo(),
  ),
);

class _NightDemo extends StatefulWidget {
  const _NightDemo();

  @override
  State<_NightDemo> createState() => _NightDemoState();
}

class _NightDemoState extends State<_NightDemo> {
  late final Future<NightScene> _loading = _load();
  NightScene? _night;
  bool _playing = true;

  Future<NightScene> _load() async {
    final night = await NightScene.load();
    if (mounted) {
      _night = night;
    } else {
      night.scene.dispose();
    }
    return night;
  }

  @override
  void dispose() {
    _night?.scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF030713),
      body: Center(
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: FutureBuilder<NightScene>(
            future: _loading,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    '夜景加载失败\n${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                );
              }
              final night = snapshot.data;
              if (night == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  SceneView(
                    night.scene,
                    camera: night.camera,
                    onTick: (_, dt) {
                      if (_playing) night.advance(dt);
                    },
                  ),
                  Positioned(
                    bottom: 14,
                    right: 14,
                    child: IconButton(
                      tooltip: _playing ? '暂停循环' : '继续播放',
                      onPressed: () => setState(() => _playing = !_playing),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xA323334C),
                        foregroundColor: const Color(0xFFE4EFFA),
                      ),
                      icon: Icon(
                        _playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
