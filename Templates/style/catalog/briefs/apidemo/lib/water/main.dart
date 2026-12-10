import 'package:flutter/material.dart';
import 'package:flutter_scene/scene.dart' show SceneView;

import 'water_scene.dart';

void main() => runApp(
  const MaterialApp(
    title: 'Water Demo',
    debugShowCheckedModeBanner: false,
    home: WaterDemo(),
  ),
);

class WaterDemo extends StatefulWidget {
  const WaterDemo({super.key});

  @override
  State<WaterDemo> createState() => _WaterDemoState();
}

class _WaterDemoState extends State<WaterDemo> {
  WaterScene? _water;
  late final Future<WaterScene> _loading = _load();
  bool _daylight = false;

  Future<WaterScene> _load() async {
    final water = await WaterScene.load();
    if (mounted) {
      _water = water;
    } else {
      water.scene.dispose();
    }
    return water;
  }

  @override
  void dispose() {
    _water?.scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080F22),
      body: FutureBuilder<WaterScene>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load the lake.\n${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            );
          }
          final water = snapshot.data;
          if (water == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              SceneView(
                water.scene,
                camera: water.camera,
                onTick: (elapsed, _) => water.update(elapsed),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: SafeArea(
                  minimum: const EdgeInsets.all(12),
                  child: Material(
                    color: const Color(0xEF18233A),
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14, right: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _daylight
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            _daylight ? '白天' : '夜晚',
                            style: const TextStyle(color: Colors.white),
                          ),
                          Semantics(
                            label: '白天模式',
                            child: Switch(
                              value: _daylight,
                              inactiveThumbColor: const Color(0xFFA6B8D0),
                              inactiveTrackColor: const Color(0xFF39485F),
                              onChanged: (daylight) {
                                water.setDaylight(daylight);
                                setState(() => _daylight = daylight);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
