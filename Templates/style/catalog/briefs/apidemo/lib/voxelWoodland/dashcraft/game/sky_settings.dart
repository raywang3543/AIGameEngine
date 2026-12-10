import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Mutable holder for every tunable sky/sun/shadow/exposure parameter, backing
/// the in-app tuning menu. The defaults are the hand-dialed shipped look, so the
/// menu opens on those values and edits adjust from there.
class SkySettings {
  // Scene-level brightness.
  double exposure = 0.8063;
  double environmentIntensity = 1.4784;
  ToneMappingMode toneMapping = ToneMappingMode.pbrNeutral;

  // Automatic exposure (eye adaptation): a smoothed multiplier on [exposure]
  // metered from what the camera sees (see AutoExposureController).
  bool autoExposureEnabled = true;
  double autoExposureStrength = 4.0;

  /// Adaptation speed in blends per second (higher is faster).
  double autoExposureSpeed = 0.5567;
  double autoExposureMin = 0.638;
  double autoExposureMax = 2.1673;

  /// How the auto-exposure factor modulates the god rays around
  /// [godRaysIntensity]: intensity scales by factor^influence, so 0 leaves
  /// them at the baseline, positive brightens rays as exposure adapts up
  /// (dark scenes), negative dims them instead.
  double godRaysExposureInfluence = 2.2303;

  // Depth of field (scene.depthOfField). Autofocus eases the focus plane to
  // the block under the crosshair (falling back to the manual distance when
  // looking at sky).
  bool dofEnabled = true;
  bool dofAutoFocus = true;

  /// Autofocus easing speed in blends per second (higher racks faster).
  double dofAutoFocusSpeed = 2.8779;
  double dofFocusDistance = 7.6339;
  double dofFStop = 1.2749;
  double dofBlurScale = 5.5644;
  double dofMaxForegroundBlur = 26.4512;
  double dofMaxBackgroundBlur = 32.0;
  double dofBladeCount = 6;
  double dofBladeRotation = 0.0;
  double dofBladeCurvature = 0.0;
  DepthOfFieldQuality dofQuality = DepthOfFieldQuality.high;

  // Ambient occlusion (scene.ambientOcclusion). On by default here: it darkens
  // the IBL ambient in creases and contact points, which reads well on blocky
  // voxel terrain. Other values are the engine defaults.
  bool aoEnabled = true;
  double aoRadius = 1.35;
  double aoIntensity = 0.788;
  double aoBias = 0.161;
  int aoSampleCount = 15;
  bool aoHalfResolution = true;
  SpecularAmbientOcclusionMode aoSpecularMode =
      SpecularAmbientOcclusionMode.none;

  // Sun direction, as elevation above the horizon and azimuth around +Y. Kept
  // off the horizon so front/both shadow casters avoid grazing-angle acne.
  double sunElevation = 0.3576;
  double sunAzimuth = -0.5262;

  // Physical atmosphere (PhysicalSkySource).
  double energy = 1.2023;
  double sunAngularRadius = 0.0516;
  double rayleighCoefficient = 3.8922;
  vm.Vector3 rayleighColor = vm.Vector3(0.26, 0.41, 0.58);
  double mieCoefficient = 0.0171;
  double mieEccentricity = 0.3498;
  vm.Vector3 mieColor = vm.Vector3(0.578, 0.730, 0.810);
  double turbidity = 13.4322;
  // Ground bounce color for the lower hemisphere of the sky IBL. A cool
  // sky-tinted tone, dialed in with the rest of the atmosphere for this look.
  vm.Vector3 groundColor = vm.Vector3(0.340, 0.594, 0.796);

  // Blocky drifting clouds (CloudLayer). A translucent voxel sheet high above
  // the world, lit by the sky and slowly carried by the wind.
  bool cloudsEnabled = true;
  double cloudAltitude = 96.0;
  double cloudCoverage = 0.5;
  double cloudOpacity = 0.75;
  double cloudCellSize = 12.0;
  double cloudThickness = 4.0;
  double cloudWindX = 0.5;
  double cloudWindZ = 0.12;

  // Distance fog (scene.fog). Fades far geometry (terrain and clouds) toward the
  // fog color, which should match the horizon so the world dissolves into the
  // sky. Height fog and sun in-scatter are off by default (tune to taste).
  bool fogEnabled = true;
  FogMode fogMode = FogMode.exponential;
  vm.Vector3 fogColor = vm.Vector3(0.536, 0.700, 0.840);
  double fogDensity = 0.0011;
  double fogStart = 47.14;
  double fogEnd = 200.0;
  double fogMaxOpacity = 1.0;
  double fogCutoffDistance = 0.0;
  double fogHeight = 40.0;
  double fogHeightFalloff = 0.0;
  double fogSunInScatter = 0.0;
  double fogSunInScatterExponent = 8.0;
  // Blend the fog color toward the sky in the view direction so far geometry
  // dissolves into the horizon instead of a flat wall (aerial perspective).
  double fogSkyColorInfluence = 0.8;

  // Volumetric god rays (scene.godRays): shafts of sunlight through gaps in the
  // terrain, marched against the sun's shadow map. Per-pixel and full-res, so
  // it costs frame time (watch the FPS graph); tune stepCount down if needed.
  bool godRaysEnabled = true;
  double godRaysIntensity = 0.4061;
  double godRaysDensity = 0.6771;
  double godRaysAnisotropy = 0.5401;
  double godRaysStepCount = 4;
  double godRaysMaxDistance = 180.0;
  double godRaysJitter = 1.0;

  // Sun light + shadows (SunLight). The sun is shadow-only: intensityScale 0
  // emits no direct light, so all illumination is the sky IBL and the sun just
  // casts shadows that darken the ambient (shadowAmbientStrength).
  bool castsShadow = true;
  double sunIntensityScale = 0.0;
  double shadowSoftness = 0.08;
  double shadowMaxDistance = 195.0;
  int shadowCascadeCount = 4;
  int shadowMapResolution = 2048;
  double shadowDepthBias = 0.021;
  double shadowNormalBias = 0.021;
  double shadowFadeRange = 2.0;
  double shadowCascadeSplitLambda = 0.6;
  double shadowAmbientStrength = 0.7;
  ShadowCasterFaces shadowCasterFaces = ShadowCasterFaces.both;

  // Water surface (assets/materials/water.fmat). Waves, refraction of the
  // scene below, depth absorption, and shoreline/crest foam; every field maps
  // to a material parameter of the same name.
  double waterWaveAmplitude = 0.0073;
  double waterWaveLength = 4.9366;
  double waterWaveSpeed = 2.2594;
  double waterDetailScale = 0.1088;
  double waterDetailStrength = 0.3686;
  vm.Vector3 waterAbsorptionColor = vm.Vector3(0.046, 0.384, 0.583);
  double waterAbsorptionDensity = 1.0766;
  double waterRefractionStrength = 0.0738;
  vm.Vector3 waterFoamColor = vm.Vector3(0.92, 0.97, 1.0);
  double waterFoamWidth = 0.3233;
  double waterCrestFoam = 0.2843;
  double waterRoughness = 0.0;
  double waterReflectionIntensity = 0.184;
  double waterSsrIntensity = 2.0;
  double waterSsrSteps = 16.0;
  double waterSsrMaxDistance = 80.0;
  double waterSsrThickness = 0.8426;

  // Post-processing (scene.postProcess), applied in the resolve pass.
  // Color grading operates on the tone-mapped image; lift/gamma/gain are
  // per-channel shadow/midtone/highlight trims.
  bool gradingEnabled = true;
  double gradingBrightness = 1.3245;
  double gradingContrast = 1.2526;
  double gradingSaturation = 1.1383;
  double gradingTemperature = 0.3102;
  double gradingTint = -0.2570;
  vm.Vector3 gradingLift = vm.Vector3.zero();
  vm.Vector3 gradingGamma = vm.Vector3.all(1.0);
  vm.Vector3 gradingGain = vm.Vector3.all(1.0);
  bool bloomEnabled = true;
  double bloomThreshold = 4.0;
  double bloomIntensity = 0.339;
  double bloomScatter = 0.7;
  bool vignetteEnabled = true;
  double vignetteIntensity = 0.28;
  double vignetteRadius = 0.75;
  double vignetteSmoothness = 0.5;
  bool grainEnabled = false;
  double grainIntensity = 0.3;
  bool chromaticEnabled = false;
  double chromaticIntensity = 0.0;

  /// Direction toward the sun in world space.
  vm.Vector3 get sunDirection => vm.Vector3(
    math.cos(sunElevation) * math.sin(sunAzimuth),
    math.sin(sunElevation),
    math.cos(sunElevation) * math.cos(sunAzimuth),
  );
}
