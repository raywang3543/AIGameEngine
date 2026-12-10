import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'block.dart';
import 'mesher.dart';

/// Opacity of the translucent water layer (multiplies the water tile's alpha).
const double _kWaterAlpha = 0.6;

/// Turns a layered [ChunkMesh] into a flutter_scene [Node] ready to add to a
/// [Scene]. This is the main-isolate bridge: geometry/GPU resources must be
/// created here, never inside a worker isolate.
///
/// Each non-empty render layer becomes its own [MeshPrimitive] with a material
/// tuned for it: opaque cubes, alpha-cut-out leaves (so the leaf silhouette
/// shows through), and alpha-blended water (drawn in the depth-sorted
/// translucent pass so the seabed shows through). All layers share the atlas
/// maps; when [atlas] has no base color the chunk falls back to per-vertex
/// block albedo (vertexColorWeight = 1). [origin] offsets the chunk in world
/// space.
Node buildChunkNode(
  ChunkMesh mesh, {
  vm.Vector3? origin,
  TextureAtlas? atlas,
  Material? waterMaterial,
}) {
  final primitives = <MeshPrimitive>[];
  void addLayer(ChunkMeshData? data, RenderLayer layer) {
    if (data == null) return;
    final b = data.bounds;
    final geometry = MeshGeometry.fromArrays(
      positions: data.positions,
      normals: data.normals,
      texCoords: data.texCoords,
      colors: data.colors,
      indices: data.indices,
      // Worker-computed AABB; skips the engine's construction-time scan.
      bounds: vm.Aabb3.minMax(
        vm.Vector3(b[0], b[1], b[2]),
        vm.Vector3(b[3], b[4], b[5]),
      ),
    );
    // The water (translucent layer) can use one app-wide custom material
    // instance, so per-frame animation and settings are a single write that
    // every chunk sees.
    final material = (layer == RenderLayer.translucent && waterMaterial != null)
        ? waterMaterial
        : _chunkMaterial(atlas, layer);
    primitives.add(MeshPrimitive(geometry, material));
  }

  addLayer(mesh.opaque, RenderLayer.opaque);
  addLayer(mesh.cutout, RenderLayer.cutout);
  addLayer(mesh.translucent, RenderLayer.translucent);

  return Node(
    name: 'chunk',
    mesh: Mesh.primitives(primitives: primitives),
    localTransform: vm.Matrix4.translation(origin ?? vm.Vector3.zero()),
    // Chunks never move and only change by being replaced (remesh swaps the
    // node), so their shadows can live in the engine's cached shadow tiles.
  )..shadowStatic = true;
}

/// Builds the [PhysicallyBasedMaterial] for one render [layer]. The base setup
/// is shared (atlas maps or a vertex-color fallback); the layer only changes how
/// alpha is interpreted.
PhysicallyBasedMaterial _chunkMaterial(TextureAtlas? atlas, RenderLayer layer) {
  final textured = atlas?.baseColor != null;
  // With a metallic-roughness atlas the per-tile roughness/metalness come from
  // the texture (factors stay at 1); without it, fall back to a uniform matte.
  final hasMr = atlas?.metallicRoughness != null;
  final material = PhysicallyBasedMaterial()
    ..metallicFactor = hasMr ? 1.0 : 0.0
    ..roughnessFactor = 1.0
    ..vertexColorWeight = textured ? 0.0 : 1.0
    ..baseColorTexture = atlas?.baseColor
    ..metallicRoughnessTexture = atlas?.metallicRoughness
    ..normalTexture = atlas?.normal
    // The normal atlas is band-limited when packed (see tools/pack_block_atlas),
    // so the perturbation carries only large-scale relief and can run at close
    // to full strength without shimmering the diffuse lighting.
    ..normalScale = 0.8;

  switch (layer) {
    case RenderLayer.opaque:
      break;
    case RenderLayer.cutout:
      // Alpha-test the leaf silhouette. Double-sided so the canopy interior
      // shows through the gaps instead of a one-sided shell.
      material
        ..alphaMode = AlphaMode.mask
        ..alphaCutoff = 0.4
        ..doubleSided = true;
    case RenderLayer.translucent:
      // Water: blend in the depth-sorted translucent pass. The factor's alpha
      // makes the surface see-through; the atlas still drives its color/gloss.
      material
        ..alphaMode = AlphaMode.blend
        ..baseColorFactor = vm.Vector4(1.0, 1.0, 1.0, _kWaterAlpha);
  }
  return material;
}
