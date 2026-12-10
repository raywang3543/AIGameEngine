// Adapted from Sakura Crossing's lib/engine/rig.dart for a flat street.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

Future<void> applySakuraLighting(Scene scene) async {
  scene
    ..directionalLight = DirectionalLight(
      // Aim the key along the lane so the front row of shops shades the
      // sidewalk and the edges of the road without covering the center.
      direction: Vector3(16, -78, 53).normalized(),
      color: _linear(0xFFF1D8),
      intensity: 2.25,
      castsShadow: true,
      shadowCascadeCount: 1,
      shadowMaxDistance: 45,
      shadowMapResolution: 2048,
      shadowSoftness: 0,
      shadowDepthBias: 0.08,
      shadowNormalBias: 0.035,
      shadowFilter: DirectionalShadowFilter.fixedPcf,
      shadowCasterFaces: ShadowCasterFaces.back,
    )
    ..toneMapping = ToneMappingMode.linear
    ..antiAliasingMode = AntiAliasingMode.fxaa
    ..environmentIntensity = 1.12;
  scene
    ..add(
      _directional(
        'Cool fill',
        Vector3(-48, -26, -44),
        _linear(0xA9BDF5),
        1.08,
      ),
    )
    ..add(
      _directional('Bounce', Vector3(-10, 18, 40), _linear(0xD8CBE8), 0.34),
    );
  scene.fog
    ..enabled = true
    ..mode = FogMode.linear
    ..color = _linear(0xE6ECF7)
    ..start = 44
    ..end = 205;
  scene.environment = await _buildHemisphereEnvironment();
}

Node _directional(
  String name,
  Vector3 direction,
  Vector3 color,
  double intensity,
) {
  return Node(name: name)..addComponent(
    DirectionalLightComponent.aimed(
      DirectionalLight(color: color, intensity: intensity),
      direction,
    ),
  );
}

/// The original hemisphere light represented as a degree-one SH field.
Future<EnvironmentMap> _buildHemisphereEnvironment() async {
  const width = 64, height = 32;
  final sky = _linear(0xDCECFF);
  final ground = _linear(0xB6A6C6);
  final average = (ground + sky) * 0.5;
  final difference = (sky - ground) * 0.5;
  final bytes = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    final up = math.cos((y + 0.5) / height * math.pi);
    final color = average + difference * up;
    for (var x = 0; x < width; x++) {
      final offset = (y * width + x) * 4;
      bytes[offset] = _byte(color.x);
      bytes[offset + 1] = _byte(color.y);
      bytes[offset + 2] = _byte(color.z);
      bytes[offset + 3] = 255;
    }
  }
  final image = await _imageFromPixels(bytes, width, height);
  final sh = List.generate(9, (_) => Vector3.zero())
    ..[0] = average / 0.282095
    ..[1] = difference / 0.488603;
  try {
    return await EnvironmentMap.fromUIImages(
      radianceImage: image,
      diffuseSphericalHarmonics: sh,
    );
  } finally {
    image.dispose();
  }
}

Future<ui.Image> _imageFromPixels(Uint8List rgba, int w, int h) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  try {
    final codec = await descriptor.instantiateCodec();
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}

Vector3 _linear(int hex) => Vector3(
  _srgbToLinear(((hex >> 16) & 0xff) / 255),
  _srgbToLinear(((hex >> 8) & 0xff) / 255),
  _srgbToLinear((hex & 0xff) / 255),
);

double _srgbToLinear(double v) =>
    v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

int _byte(double v) {
  final srgb = v <= 0.0031308
      ? v * 12.92
      : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
  return (srgb * 255).round().clamp(0, 255);
}
