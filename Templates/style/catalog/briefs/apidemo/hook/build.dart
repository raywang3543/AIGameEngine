import 'package:flutter_scene/build_hooks.dart';
import 'package:hooks/hooks.dart';

void main(List<String> args) {
  build(args, (input, output) async {
    await buildTargetShaderBundleJson(
      buildInput: input,
      buildOutput: output,
      manifestFileName: 'lib/sakuraCrossing/shaders/sakura.shaderbundle.json',
      glesLanguageVersion: 300,
    );
    await buildMaterials(
      buildInput: input,
      buildOutput: output,
      discoveryRoot: 'lib/',
    );
  });
}
