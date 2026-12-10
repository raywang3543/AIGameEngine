import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'cloud_field.dart';

/// A drifting sheet of blocky translucent clouds high above the world.
///
/// The sheet is a square window of cloud cells around the player, meshed as thin
/// culled boxes (a 2D cousin of the voxel mesher) and lit by the sky, so clouds
/// pick up its color. It is world-anchored: the [CloudField] is sampled by world
/// cell, so the player flies underneath it while it slowly drifts on the wind.
/// The window recenters on the player in whole-cell steps (with hysteresis so it
/// does not rebuild every cell crossing). The sheet is uniformly opaque; the
/// scene's distance fog fades the far edge into the horizon.
class CloudLayer {
  CloudLayer({required this.scene, required int seed})
    : _field = CloudField(seed: seed);

  final Scene scene;
  final CloudField _field;

  // Tunables (pushed from the sky settings; sensible defaults for a calm sky).
  bool enabled = true;
  double altitude = 96.0;
  double coverage = 0.5;
  double cellSize = 12.0;
  double thickness = 4.0;
  double opacity = 0.75;

  /// Wind velocity in world units per second (the sheet drifts along this).
  double windX = 0.5;
  double windZ = 0.12;

  /// Half-size of the meshed window, in cells (the sheet spans 2*radius+1).
  int radiusCells = 32;

  /// How far (in cells) the player may drift from the window center before it
  /// recenters and rebuilds.
  static const int _recenterMargin = 8;

  final PhysicallyBasedMaterial _material = PhysicallyBasedMaterial()
    ..metallicFactor = 0.0
    ..roughnessFactor = 1.0
    // White vertex color so the albedo stays white and the sky lighting tints
    // it; the whole sheet is uniformly opaque and the scene's distance fog fades
    // far clouds into the horizon.
    ..vertexColorWeight = 1.0
    ..alphaMode = AlphaMode.blend;

  Node? _node;
  double _elapsed = 0.0;
  int? _centerX;
  int? _centerZ;
  int? _windCellX;
  int? _windCellZ;
  bool _dirty = true;

  /// Advances the drift and, when needed, rebuilds and repositions the sheet.
  /// Call once per frame with the player position.
  void update(double deltaSeconds, vm.Vector3 playerPos) {
    if (!enabled) {
      _detach();
      return;
    }
    if (_node == null) _dirty = true; // first frame, or re-enabled after a hide
    _elapsed += deltaSeconds;

    // Total wind displacement, split into whole-cell shifts (baked into the
    // sampled pattern, so a rebuild is needed when they change) and a smooth
    // sub-cell remainder (applied as a node translation).
    final windDistX = windX * _elapsed;
    final windDistZ = windZ * _elapsed;
    final windCellX = (windDistX / cellSize).floor();
    final windCellZ = (windDistZ / cellSize).floor();
    final fracX = windDistX - windCellX * cellSize;
    final fracZ = windDistZ - windCellZ * cellSize;

    final playerCellX = (playerPos.x / cellSize).floor();
    final playerCellZ = (playerPos.z / cellSize).floor();
    if (_centerX == null ||
        (playerCellX - _centerX!).abs() > _recenterMargin ||
        (playerCellZ - _centerZ!).abs() > _recenterMargin) {
      _centerX = playerCellX;
      _centerZ = playerCellZ;
      _dirty = true;
    }
    if (windCellX != _windCellX || windCellZ != _windCellZ) {
      _windCellX = windCellX;
      _windCellZ = windCellZ;
      _dirty = true;
    }
    if (_dirty) {
      _rebuild();
      _dirty = false;
    }

    // A cloud for pattern cell p renders at world p*cellSize + windDist, which
    // is continuous across whole-cell rebuilds (see the derivation in the mesh:
    // box world x = worldCellIndex*cellSize + frac).
    final originX = (_centerX! - radiusCells) * cellSize + fracX;
    final originZ = (_centerZ! - radiusCells) * cellSize + fracZ;
    _node?.localTransform = vm.Matrix4.translation(
      vm.Vector3(originX, altitude, originZ),
    );
    _material.baseColorFactor = vm.Vector4(1.0, 1.0, 1.0, opacity);
  }

  /// Pushes the tunables from the sky settings. Only geometry-affecting changes
  /// (coverage, cell size, thickness) force a rebuild; altitude, opacity, and
  /// wind are applied smoothly each frame in [update].
  void applySettings({
    required bool enabled,
    required double altitude,
    required double coverage,
    required double opacity,
    required double cellSize,
    required double thickness,
    required double windX,
    required double windZ,
  }) {
    if (coverage != this.coverage ||
        cellSize != this.cellSize ||
        thickness != this.thickness) {
      _dirty = true;
    }
    this.enabled = enabled;
    this.altitude = altitude;
    this.coverage = coverage;
    this.opacity = opacity;
    this.cellSize = cellSize;
    this.thickness = thickness;
    this.windX = windX;
    this.windZ = windZ;
  }

  void _detach() {
    final node = _node;
    if (node != null) {
      scene.remove(node);
      _node = null;
    }
  }

  void _rebuild() {
    final geometry = _buildGeometry();
    _detach();
    if (geometry == null) return;
    _node = Node(name: 'clouds', mesh: Mesh(geometry, _material));
    scene.add(_node!);
  }

  /// Meshes the current window into thin culled boxes, or null when the window
  /// holds no clouds. Vertices are in sheet-local space (the node transform
  /// places the sheet in the world). The sheet is uniformly opaque; the scene's
  /// distance fog fades the far edge into the horizon.
  Geometry? _buildGeometry() {
    final positions = <double>[];
    final normals = <double>[];
    final colors = <double>[];
    final indices = <int>[];

    final cx = _centerX!;
    final cz = _centerZ!;
    final windCellX = _windCellX!;
    final windCellZ = _windCellZ!;
    final half = thickness * 0.5;

    bool cloudAt(int worldI, int worldJ) =>
        _field.isCloud(worldI - windCellX, worldJ - windCellZ, coverage);

    for (var dj = -radiusCells; dj <= radiusCells; dj++) {
      for (var di = -radiusCells; di <= radiusCells; di++) {
        final worldI = cx + di;
        final worldJ = cz + dj;
        if (!cloudAt(worldI, worldJ)) continue;

        final x0 = (di + radiusCells) * cellSize;
        final z0 = (dj + radiusCells) * cellSize;
        _emitBox(
          positions,
          normals,
          colors,
          indices,
          x0: x0,
          z0: z0,
          yTop: half,
          yBottom: -half,
          openNegX: !cloudAt(worldI - 1, worldJ),
          openPosX: !cloudAt(worldI + 1, worldJ),
          openNegZ: !cloudAt(worldI, worldJ - 1),
          openPosZ: !cloudAt(worldI, worldJ + 1),
        );
      }
    }

    if (indices.isEmpty) return null;
    final vertexCount = positions.length ~/ 3;
    return MeshGeometry.fromArrays(
      positions: Float32List.fromList(positions),
      normals: Float32List.fromList(normals),
      // No texture; solid white lit clouds. Zeroed UVs keep the vertex layout.
      texCoords: Float32List(vertexCount * 2),
      colors: Float32List.fromList(colors),
      indices: indices,
    );
  }

  /// Emits one cloud cell as a box: always a top (+Y) and bottom (-Y) quad, plus
  /// the four side quads whose neighbor cell is empty (interior sides are
  /// culled, exactly like the voxel mesher).
  void _emitBox(
    List<double> positions,
    List<double> normals,
    List<double> colors,
    List<int> indices, {
    required double x0,
    required double z0,
    required double yTop,
    required double yBottom,
    required bool openNegX,
    required bool openPosX,
    required bool openNegZ,
    required bool openPosZ,
  }) {
    final x1 = x0 + cellSize;
    final z1 = z0 + cellSize;

    void quad(
      vm.Vector3 a,
      vm.Vector3 b,
      vm.Vector3 c,
      vm.Vector3 d,
      vm.Vector3 n,
    ) {
      final start = positions.length ~/ 3;
      for (final v in [a, b, c, d]) {
        positions
          ..add(v.x)
          ..add(v.y)
          ..add(v.z);
        normals
          ..add(n.x)
          ..add(n.y)
          ..add(n.z);
        colors
          ..add(1.0)
          ..add(1.0)
          ..add(1.0)
          ..add(1.0);
      }
      // Wound counter-clockwise, (a, d, b) + (d, c, b), to match the
      // engine's front-face convention.
      indices
        ..add(start)
        ..add(start + 3)
        ..add(start + 1);
      indices
        ..add(start + 3)
        ..add(start + 2)
        ..add(start + 1);
    }

    final p000 = vm.Vector3(x0, yBottom, z0);
    final p100 = vm.Vector3(x1, yBottom, z0);
    final p110 = vm.Vector3(x1, yTop, z0);
    final p010 = vm.Vector3(x0, yTop, z0);
    final p001 = vm.Vector3(x0, yBottom, z1);
    final p101 = vm.Vector3(x1, yBottom, z1);
    final p111 = vm.Vector3(x1, yTop, z1);
    final p011 = vm.Vector3(x0, yTop, z1);

    quad(p010, p110, p111, p011, vm.Vector3(0, 1, 0)); // +Y top
    quad(p001, p101, p100, p000, vm.Vector3(0, -1, 0)); // -Y bottom
    if (openNegZ) quad(p000, p100, p110, p010, vm.Vector3(0, 0, -1));
    if (openPosZ) quad(p101, p001, p011, p111, vm.Vector3(0, 0, 1));
    if (openNegX) quad(p001, p000, p010, p011, vm.Vector3(-1, 0, 0));
    if (openPosX) quad(p100, p101, p111, p110, vm.Vector3(1, 0, 0));
  }
}
