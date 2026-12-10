import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// Lighting exported from VegetationStudio alongside a scene GLB.
final class VegetationSceneLighting {
  VegetationSceneLighting._({
    required this.backgroundColor,
    required ToneMappingMode toneMapping,
    required double exposure,
    required DirectionalLightComponent Function() keyLight,
    required DirectionalLightComponent Function() fillLight,
    required List<Vector3> diffuse,
  }) : _toneMapping = toneMapping,
       _exposure = exposure,
       _keyLight = keyLight,
       _fillLight = fillLight,
       _diffuse = diffuse;

  /// Reads the version 1 Three.js `.lighting.json` companion file.
  ///
  /// Throws [FormatException] for malformed data or an unsupported format.
  factory VegetationSceneLighting.fromJson(String source) {
    final json = _LightingJson(jsonDecode(source), 'lighting');
    if (json.integer('version') != 1) {
      throw const FormatException('Only lighting JSON version 1 is supported');
    }
    final renderer = json.object('renderer');
    if (renderer.values['outputColorSpace'] != 'srgb') {
      throw const FormatException('renderer.outputColorSpace must be srgb');
    }
    final toneMappingId = renderer.integer('toneMapping');
    final toneMapping = switch (toneMappingId) {
      0 || 1 => ToneMappingMode.linear,
      2 => ToneMappingMode.reinhard,
      4 => ToneMappingMode.aces,
      6 => ToneMappingMode.agx,
      7 => ToneMappingMode.pbrNeutral,
      _ => throw FormatException(
        'Unsupported renderer.toneMapping: $toneMappingId',
      ),
    };
    final exposure = renderer.number('toneMappingExposure', min: 0);
    final shadows = renderer.object('shadowMap');
    final shadowsEnabled = shadows.boolean('enabled');
    final lights = json.object('lights');
    final key = lights.object('key');
    final fill = lights.object('fill');
    final shadow = key.object('shadow');
    final shadowIntensity = shadow.number('intensity', min: 0);
    final keyCastsShadow =
        key.boolean('castShadow') && shadowsEnabled && shadowIntensity > 0;
    final fillCastsShadow =
        fill.boolean('castShadow') && shadowsEnabled && !keyCastsShadow;

    final mapSize = shadow.numbers('mapSize', 2);
    if (mapSize.any((size) => size < 1 || size != size.truncateToDouble())) {
      throw const FormatException(
        'lights.key.shadow.mapSize must contain two positive integers',
      );
    }
    final camera = shadow.object('camera');
    final width = camera.number('right') - camera.number('left');
    final zoom = camera.number('zoom', min: 0);
    final far = camera.number('far');
    final depth = far - camera.number('near', min: 0);
    if (width <= 0 || zoom == 0 || depth <= 0) {
      throw const FormatException(
        'Invalid lights.key.shadow.camera bounds or zoom',
      );
    }
    final resolution = mapSize.first.toInt();
    // Three.js uses normalized depth and a radius in texels. Flutter Scene
    // subtracts its depth bias and measures both offsets in world units.
    final depthBias = -shadow.number('bias') * depth;
    final normalBias = shadow.number('normalBias');
    final radius = shadow.number('radius', min: 0);
    final softness = shadows.integer('type') == 0
        ? 0.0
        : radius * width / zoom / resolution;

    final keyDirection = _travelDirection(key);
    final fillDirection = _travelDirection(fill);
    final keyColor = _linearRgb(key.color('color'));
    final fillColor = _linearRgb(fill.color('color'));
    final keyIntensity = key.number('intensity', min: 0);
    final fillIntensity = fill.number('intensity', min: 0);

    return VegetationSceneLighting._(
      backgroundColor: json.values['background'] == null
          ? null
          : json.color('background'),
      toneMapping: toneMapping,
      exposure: toneMappingId == 0 ? 1 : exposure,
      keyLight: () => DirectionalLightComponent.aimed(
        DirectionalLight(
          color: keyColor.clone(),
          intensity: keyIntensity,
          priority: 1,
          castsShadow: keyCastsShadow,
          shadowCascadeCount: 1,
          shadowMapResolution: resolution,
          shadowMaxDistance: far,
          shadowDepthBias: depthBias,
          shadowNormalBias: normalBias,
          shadowSoftness: softness,
        ),
        keyDirection,
      ),
      fillLight: () => DirectionalLightComponent.aimed(
        DirectionalLight(
          color: fillColor.clone(),
          intensity: fillIntensity,
          priority: fillCastsShadow ? 2 : 0,
          castsShadow: fillCastsShadow,
        ),
        fillDirection,
      ),
      diffuse: _hemisphereDiffuse(lights.object('hemisphere')),
    );
  }

  /// Loads a bundled `.lighting.json` asset, with an optional custom bundle.
  static Future<VegetationSceneLighting> loadAsset(
    String assetPath, {
    AssetBundle? bundle,
  }) async => VegetationSceneLighting.fromJson(
    await (bundle ?? rootBundle).loadString(assetPath),
  );

  /// The sRGB backdrop color to place behind a transparent scene view.
  final Color? backgroundColor;

  final ToneMappingMode _toneMapping;
  final double _exposure;
  final DirectionalLightComponent Function() _keyLight;
  final DirectionalLightComponent Function() _fillLight;
  final List<Vector3> _diffuse;
  static final _installedLights = Expando<Node>();

  /// Applies the lighting after [Scene.initializeStaticResources] completes.
  ///
  /// A later call replaces the previously imported lights for this scene.
  /// Use [backgroundColor] to paint the backdrop in the enclosing widget.
  void applyTo(Scene scene) {
    if (scene.isDisposed) {
      throw StateError('Cannot apply lighting to a disposed scene');
    }
    final environment = EnvironmentMap.fromGpuTextures(
      prefilteredRadiance: Material.getBlackPlaceholderTexture(),
      diffuseSphericalHarmonics: _diffuse.map((term) => term.clone()).toList(),
    );
    final lights = Node(name: 'VegetationStudio lighting')
      ..addComponent(_keyLight())
      ..addComponent(_fillLight());
    scene.add(lights);
    final previous = _installedLights[scene];
    previous?.parent?.remove(previous);
    _installedLights[scene] = lights;

    scene
      ..environment = environment
      ..environmentIntensity = 1
      ..environmentTransform = Matrix3.identity()
      ..skybox = null
      ..exposure = _exposure
      ..toneMapping = _toneMapping;
    scene.autoExposure.enabled = false;
  }
}

Vector3 _travelDirection(_LightingJson light) {
  // The Flutter Scene GLB import root mirrors Z. These lights sit outside
  // that root, so convert their world-space direction once here.
  final direction = light.vector('target') - light.vector('position');
  if (direction.length2 == 0 || !direction.length2.isFinite) {
    throw FormatException('${light.path}.target must define a light direction');
  }
  return (direction..z = -direction.z).normalized();
}

List<Vector3> _hemisphereDiffuse(_LightingJson hemisphere) {
  final axis = hemisphere.vector('position');
  axis.z = -axis.z;
  axis.normalize();
  final sky = _linearRgb(hemisphere.color('color'));
  final ground = _linearRgb(hemisphere.color('groundColor'));
  final scale = hemisphere.number('intensity', min: 0) / (2 * math.pi);

  // Three.js mixes ground and sky by (1 + dot(normal, axis)) / 2.
  // Flutter Scene's diffuse SH already includes the Lambertian 1/pi term.
  const constantBasis = 0.282095;
  const linearBasis = 0.488603;
  final gradient = (sky - ground) * (scale / linearBasis);
  return [
    (sky + ground) * (scale / constantBasis),
    gradient * axis.y,
    gradient * axis.z,
    gradient * axis.x,
    for (var i = 4; i < kDiffuseShCoefficientCount; i++) Vector3.zero(),
  ];
}

Vector3 _linearRgb(Color color) {
  double linear(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  return Vector3(linear(color.r), linear(color.g), linear(color.b));
}

final class _LightingJson {
  _LightingJson(Object? value, this.path)
    : values = value is Map<String, dynamic>
          ? value
          : throw FormatException('$path must be a JSON object');

  final Map<String, dynamic> values;
  final String path;

  _LightingJson object(String field) =>
      _LightingJson(values[field], '$path.$field');

  double number(String field, {double min = double.negativeInfinity}) {
    final Object? value = values[field];
    if (value is! num || !value.isFinite || value < min) {
      throw FormatException('$path.$field must be a finite number >= $min');
    }
    return value.toDouble();
  }

  int integer(String field) {
    final Object? value = values[field];
    if (value is! int) throw FormatException('$path.$field must be an integer');
    return value;
  }

  bool boolean(String field) {
    final Object? value = values[field];
    if (value is! bool) throw FormatException('$path.$field must be a boolean');
    return value;
  }

  List<double> numbers(String field, int length) {
    final Object? value = values[field];
    if (value is! List ||
        value.length != length ||
        value.any((v) => v is! num || !v.isFinite)) {
      throw FormatException('$path.$field must contain $length finite numbers');
    }
    return [for (final v in value.cast<num>()) v.toDouble()];
  }

  Vector3 vector(String field) {
    final [x, y, z] = numbers(field, 3);
    return Vector3(x, y, z);
  }

  Color color(String field) {
    final Object? value = values[field];
    if (value is! String || !RegExp(r'^#[\da-fA-F]{6}$').hasMatch(value)) {
      throw FormatException('$path.$field must be an sRGB #RRGGBB color');
    }
    return Color(0xff000000 | int.parse(value.substring(1), radix: 16));
  }
}
