// Scene setup adapted from Dashcraft (5733a1bd6bd3), MIT. See DASHCRAFT_LICENSE.md.
import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'dashcraft/game/auto_exposure.dart';
import 'dashcraft/game/sky_settings.dart';
import 'dashcraft/sky/cloud_layer.dart';
import 'dashcraft/world/voxel_raycast.dart';
import 'dashcraft/world/world.dart';

class WoodlandAtmosphere {
  WoodlandAtmosphere(this.scene, this.world, int seed, this._water)
    : _clouds = CloudLayer(scene: scene, seed: seed) {
    _sunLight = SunLight(_skySource);
    scene
      ..skybox = Skybox(_skySource)
      ..skyEnvironment = SkyEnvironment(
        _skySource,
        refresh: SkyEnvironmentRefresh.manual,
        faceResolution: 256,
        equirectWidth: 1024,
      )
      ..sunLight = _sunLight;
    scene.screenSpaceReflections
      ..enabled = true
      ..thickness = 3.0;
    _applySkyLive();
    _applyWaterSettings();
  }

  final Scene scene;
  final World world;
  final PreprocessedMaterial _water;
  final CloudLayer _clouds;
  final _skySettings = SkySettings();
  final _skySource = PhysicalSkySource();
  final _autoExposure = AutoExposureController();
  late final SunLight _sunLight;
  double _dofFocus = 12.0;
  double _waterTime = 0.0;

  void update(double dt, vm.Vector3 feet, vm.Vector3 eye, vm.Vector3 forward) {
    _clouds.update(dt, feet);
    _waterTime += dt;
    _water.parameters.setFloat('time', _waterTime);
    _updateAutoExposure(dt, eye, forward);
    _updateDofFocus(dt, eye, forward);
  }

  /// Eases the depth-of-field focus plane toward its target, the block under
  /// the crosshair when autofocus is on (sky falls back to the far target),
  /// or the manual distance otherwise. Runs every tick.
  void _updateDofFocus(double dt, vm.Vector3 eye, vm.Vector3 forward) {
    final s = _skySettings;
    if (!s.dofEnabled) return;
    var target = s.dofFocusDistance;
    if (s.dofAutoFocus) {
      final hit = raycastVoxel(world, eye, forward, 120.0);
      target = hit == null
          ? 120.0
          : (vm.Vector3(hit.x + 0.5, hit.y + 0.5, hit.z + 0.5) - eye).length;
    }
    _dofFocus +=
        (target - _dofFocus) * (1.0 - math.exp(-dt * s.dofAutoFocusSpeed));
    scene.depthOfField.focusDistance = _dofFocus;
  }

  /// Advances the eye-adaptation exposure and applies it to the scene. Runs
  /// every tick. Disabling auto exposure zeroes the strength, so the factor
  /// eases back to 1 instead of snapping.
  void _updateAutoExposure(double dt, vm.Vector3 eye, vm.Vector3 forward) {
    final s = _skySettings;
    _autoExposure
      ..strength = s.autoExposureEnabled ? s.autoExposureStrength : 0.0
      ..speed = s.autoExposureSpeed
      ..minFactor = s.autoExposureMin
      ..maxFactor = s.autoExposureMax;
    final factor = _autoExposure.update(
      dt,
      world,
      eye,
      forward,
      s.sunDirection,
    );
    scene.exposure = s.exposure * factor;
    // Let the adapted exposure modulate the god rays around their baseline
    // (factor^influence; 0 pins them to the baseline).
    final influence = s.godRaysExposureInfluence;
    scene.godRays.intensity = influence == 0.0
        ? s.godRaysIntensity
        : s.godRaysIntensity * math.pow(factor, influence).toDouble();
  }

  /// Applies the shipped sky and post-processing settings.
  void _applySkyLive() {
    final s = _skySettings;
    _skySource
      ..sunDirection = s.sunDirection
      ..sunAngularRadius = s.sunAngularRadius
      ..rayleighCoefficient = s.rayleighCoefficient
      ..rayleighColor = s.rayleighColor
      ..mieCoefficient = s.mieCoefficient
      ..mieEccentricity = s.mieEccentricity
      ..mieColor = s.mieColor
      ..turbidity = s.turbidity
      ..groundColor = s.groundColor
      ..energy = s.energy;
    _sunLight
      ..castsShadow = s.castsShadow
      ..intensityScale = s.sunIntensityScale
      ..shadowSoftness = s.shadowSoftness
      ..shadowMaxDistance = s.shadowMaxDistance
      ..shadowCascadeCount = s.shadowCascadeCount
      ..shadowMapResolution = s.shadowMapResolution
      ..shadowDepthBias = s.shadowDepthBias
      ..shadowNormalBias = s.shadowNormalBias
      ..shadowFadeRange = s.shadowFadeRange
      ..shadowCascadeSplitLambda = s.shadowCascadeSplitLambda
      ..shadowAmbientStrength = s.shadowAmbientStrength
      ..shadowCasterFaces = s.shadowCasterFaces;
    scene
      ..exposure = s.exposure * _autoExposure.factor
      ..environmentIntensity = s.environmentIntensity
      ..toneMapping = s.toneMapping;
    scene.ambientOcclusion
      ..enabled = s.aoEnabled
      ..radius = s.aoRadius
      ..intensity = s.aoIntensity
      ..bias = s.aoBias
      ..sampleCount = s.aoSampleCount
      ..halfResolution = s.aoHalfResolution
      ..specularMode = s.aoSpecularMode;
    _clouds.applySettings(
      enabled: s.cloudsEnabled,
      altitude: s.cloudAltitude,
      coverage: s.cloudCoverage,
      opacity: s.cloudOpacity,
      cellSize: s.cloudCellSize,
      thickness: s.cloudThickness,
      windX: s.cloudWindX,
      windZ: s.cloudWindZ,
    );
    scene.fog
      ..enabled = s.fogEnabled
      ..mode = s.fogMode
      ..color = s.fogColor
      ..density = s.fogDensity
      ..start = s.fogStart
      ..end = s.fogEnd
      ..maxOpacity = s.fogMaxOpacity
      ..cutoffDistance = s.fogCutoffDistance
      ..height = s.fogHeight
      ..heightFalloff = s.fogHeightFalloff
      ..sunInScatter = s.fogSunInScatter
      ..sunInScatterExponent = s.fogSunInScatterExponent
      ..skyColorInfluence = s.fogSkyColorInfluence;
    scene.depthOfField
      ..enabled = s.dofEnabled
      ..fStop = s.dofFStop
      ..blurScale = s.dofBlurScale
      ..maxForegroundBlur = s.dofMaxForegroundBlur
      ..maxBackgroundBlur = s.dofMaxBackgroundBlur
      ..bladeCount = s.dofBladeCount.round()
      ..bladeRotation = s.dofBladeRotation
      ..bladeCurvature = s.dofBladeCurvature
      ..quality = s.dofQuality;
    scene.godRays
      ..enabled = s.godRaysEnabled
      ..intensity = s.godRaysIntensity
      ..density = s.godRaysDensity
      ..anisotropy = s.godRaysAnisotropy
      ..stepCount = s.godRaysStepCount.round()
      ..maxDistance = s.godRaysMaxDistance
      ..jitter = s.godRaysJitter;
    final post = scene.postProcess;
    post.colorGrading
      ..enabled = s.gradingEnabled
      ..brightness = s.gradingBrightness
      ..contrast = s.gradingContrast
      ..saturation = s.gradingSaturation
      ..temperature = s.gradingTemperature
      ..tint = s.gradingTint
      ..lift = s.gradingLift
      ..gamma = s.gradingGamma
      ..gain = s.gradingGain;
    post.bloom
      ..enabled = s.bloomEnabled
      ..threshold = s.bloomThreshold
      ..intensity = s.bloomIntensity
      ..scatter = s.bloomScatter;
    post.vignette
      ..enabled = s.vignetteEnabled
      ..intensity = s.vignetteIntensity
      ..radius = s.vignetteRadius
      ..smoothness = s.vignetteSmoothness;
    post.filmGrain
      ..enabled = s.grainEnabled
      ..intensity = s.grainIntensity;
    post.chromaticAberration
      ..enabled = s.chromaticEnabled
      ..intensity = s.chromaticIntensity;
  }

  void _applyWaterSettings() {
    final s = _skySettings;
    _water.parameters
      ..setFloat('wave_amplitude', s.waterWaveAmplitude)
      ..setFloat('wave_length', s.waterWaveLength)
      ..setFloat('wave_speed', s.waterWaveSpeed)
      ..setFloat('detail_scale', s.waterDetailScale)
      ..setFloat('detail_strength', s.waterDetailStrength)
      ..setVec3('absorption_color', s.waterAbsorptionColor)
      ..setFloat('absorption_density', s.waterAbsorptionDensity)
      ..setFloat('refraction_strength', s.waterRefractionStrength)
      ..setVec3('foam_color', s.waterFoamColor)
      ..setFloat('foam_width', s.waterFoamWidth)
      ..setFloat('crest_foam', s.waterCrestFoam)
      ..setFloat('roughness', s.waterRoughness)
      ..setFloat('reflection_intensity', s.waterReflectionIntensity)
      ..setFloat('ssr_intensity', s.waterSsrIntensity)
      ..setFloat('ssr_steps', s.waterSsrSteps)
      ..setFloat('ssr_max_distance', s.waterSsrMaxDistance)
      ..setFloat('ssr_thickness', s.waterSsrThickness);
  }
}
