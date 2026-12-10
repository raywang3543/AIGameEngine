import 'dart:typed_data';

import 'package:flutter_scene/gpu.dart' as gpu;
import 'package:flutter_scene/scene.dart' as fs;

/// The 3D-to-2D pipeline (port of core/post.js): the ink pass draws line
/// work from the second difference of linear depth, the grade pass applies
/// the anime split-tone. Both run before tone mapping; FXAA and the transfer
/// function belong to the engine resolve.
class SakuraPost {
  late final SakuraCompositePass _pass;

  bool get inkEnabled => _pass.inkEnabled;
  bool get gradeEnabled => _pass.gradeEnabled;

  void setInkEnabled(bool enabled) {
    _pass
      ..inkEnabled = enabled
      ..enabled = enabled || _pass.gradeEnabled;
  }

  void setGradeEnabled(bool enabled) {
    _pass
      ..gradeEnabled = enabled
      ..enabled = enabled || _pass.inkEnabled;
  }

  static Future<SakuraPost> load() async {
    // Resolved by bundle name so the hook's generated-tree bundle is found on
    // any Flutter channel (the previous hard-coded DataAssets key only exists
    // when Dart data assets are enabled).
    final lib = await gpu.loadShaderLibraryAsync(
      await gpu.resolveShaderBundleKey('sakura'),
    );
    final post = SakuraPost();
    post._pass = SakuraCompositePass(lib!['InkFragment']!);
    return post;
  }

  void attach(fs.Scene scene) {
    scene.addRenderPass(_pass);
  }
}

class SakuraCompositePass extends fs.CustomRenderPass {
  SakuraCompositePass(this._shader);
  final gpu.Shader _shader;

  bool inkEnabled = true;
  bool gradeEnabled = true;

  double thickness = 1.35;
  double sens = 0.0042;
  double concave = 0.026;
  double concaveAmount = 0.42;
  double fadeStart = 40.0;
  double fadeEnd = 98.0;
  double strength = 1.0;
  double skyDepth = 420.0;

  /// Linear-space ink color (PAL.ink converted at rig setup).
  double inkR = 0.040915197, inkG = 0.031896033, inkB = 0.078187422;

  @override
  String get name => 'sakura_ink_grade';

  @override
  fs.RenderStage get stage => fs.RenderStage.beforeToneMapping;

  @override
  Set<fs.RenderInput> get inputs =>
      inkEnabled ? const {fs.RenderInput.depth} : const <fs.RenderInput>{};

  @override
  void execute(fs.RenderPassContext context) {
    final ink = Float32List(12)
      ..[0] = thickness
      ..[1] = sens
      ..[2] = concave
      ..[3] = concaveAmount
      ..[4] = fadeStart
      ..[5] = fadeEnd
      ..[6] = inkEnabled ? strength : 0
      ..[7] = skyDepth
      ..[8] = inkR
      ..[9] = inkG
      ..[10] = inkB
      ..[11] = 1.0;
    final grade = Float32List(12)
      ..[0] = gradeEnabled ? shadowR : 1
      ..[1] = gradeEnabled ? shadowG : 1
      ..[2] = gradeEnabled ? shadowB : 1
      ..[3] = 1.0
      ..[4] = gradeEnabled ? lightR : 1
      ..[5] = gradeEnabled ? lightG : 1
      ..[6] = gradeEnabled ? lightB : 1
      ..[7] = 1.0
      ..[8] = gradeEnabled ? saturation : 1
      ..[9] = gradeEnabled ? lift : 0
      ..[10] = gradeEnabled ? vignette : 0
      ..[11] = gradeEnabled ? warmth : 0;
    context.applyShader(
      _shader,
      textures: {
        'input_depth': context.sceneDepthLinear ?? context.sceneColorHdr,
      },
      uniforms: {
        'InkInfo': ByteData.sublistView(ink),
        'GradeInfo': ByteData.sublistView(grade),
      },
      frameInfo: true,
    );
  }

  // Linear-space tints (defaults are the source's 0xada8d0 / 0xfff7e8).
  double shadowR = 0.417885071, shadowG = 0.391572478, shadowB = 0.630757136;
  double lightR = 1.0, lightG = 0.930110858, lightB = 0.806952258;
  double saturation = 1.12;
  double lift = 0.032;
  double vignette = 0.15;
  double warmth = 0.05;
}
