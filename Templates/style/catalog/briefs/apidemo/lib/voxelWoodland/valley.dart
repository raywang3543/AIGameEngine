import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'terrain.dart';

class WoodlandValley {
  WoodlandValley._(this.scene, this.terrain, this._water, this._trunks);

  final Scene scene;
  final ValleyTerrain terrain;
  final PreprocessedMaterial _water;
  final List<({double x, double z, double radius})> _trunks;

  static Future<WoodlandValley> load() async {
    await Scene.initializeStaticResources();
    const path = 'lib/voxelWoodland';
    final sky = await loadFmatSky('$path/sky.fmat');
    final [ground, water] = await Future.wait([
      loadFmatMaterial('$path/voxel.fmat'),
      loadFmatMaterial('$path/river.fmat'),
    ]);
    final atlas = await Texture2D.fromAsset(
      'assets/voxelWoodland/block_atlas.png',
      sampling: const TextureSampling(maxMipmapLevels: 6),
    );
    ground.parameters.setTexture(
      'detail_atlas',
      atlas.gpuTexture,
      sampler: atlas.sampledSampler,
    );
    final scene = Scene();
    try {
      scene
        ..skybox = Skybox(sky)
        ..skyEnvironment = SkyEnvironment(sky, faceResolution: 48)
        ..environmentIntensity = 0.78
        ..antiAliasingMode = AntiAliasingMode.fxaa
        ..exposure = 1.02
        ..directionalLight = DirectionalLight(
          direction: Vector3(-0.48, -0.50, 0.59).normalized(),
          color: Vector3(1.0, 0.81, 0.63),
          intensity: 3.35,
          castsShadow: true,
          shadowCascadeCount: 2,
          shadowMaxDistance: 58,
          shadowMapResolution: 2048,
          shadowDepthBias: 0.07,
          shadowNormalBias: 0.024,
          shadowSoftness: 1.1,
        );
      scene.fog
        ..enabled = true
        ..mode = FogMode.linear
        ..color = _linear(0xCEDCCE)
        ..start = 18
        ..end = 94;
      scene.ambientOcclusion
        ..enabled = true
        ..radius = 0.70
        ..intensity = 0.92
        ..detail = 0.75
        ..sampleCount = 12;
      final builder = _ValleyBuilder(ValleyTerrain());
      builder.addTo(scene, ground, water);
      return WoodlandValley._(scene, builder.terrain, water, builder.trunks);
    } catch (_) {
      scene.dispose();
      rethrow;
    }
  }

  bool canStep(double x, double z, double toX, double toZ) {
    if (!terrain.contains(toX, toZ, margin: 2.5)) return false;
    final floor = terrain.heightAt(x, z);
    final target = terrain.heightAt(toX, toZ);
    final rise = target - floor;
    if (target < waterLevel || rise > terrace * 1.76 || rise < -terrace * 2.5) {
      return false;
    }
    for (final trunk in _trunks) {
      final dx = toX - trunk.x, dz = toZ - trunk.z;
      final radius = trunk.radius + 0.27;
      if (dx * dx + dz * dz < radius * radius) return false;
    }
    return true;
  }

  void update(Duration elapsed) {
    _water.parameters.setFloat('time', elapsed.inMicroseconds / 1000000);
  }
}

const _carpet = [0x637046, 0x727847, 0x89834D, 0x586946, 0x766E43];
const _trail = [0xA48960, 0xAC936C, 0x9A8159, 0xB09B76];
const _silt = [0x9F9279, 0x847E64, 0xACA180, 0x87846E];
const _stone = [0x726C64, 0x797972, 0x8B8270, 0x656963];
const _soil = [0x6A5640, 0x77624C, 0x5D5145, 0x82684C];
const _grass = [0x8D9150, 0xA6A45A, 0x636C3C, 0xA68954];
const _amber = [0xCD8A25, 0xDDA53A, 0xE3B346, 0xB96F24, 0xBD862F];
const _rust = [0xB65332, 0xC65D34, 0xD57936, 0xA64D2F, 0xCB6F2F];
const _evergreen = [0x3A6454, 0x496D57, 0x5E805E, 0x447260, 0x375F53];

class _ValleyBuilder {
  _ValleyBuilder(this.terrain);

  static const _batchSize = 24;
  final ValleyTerrain terrain;
  final trunks = <({double x, double z, double radius})>[];
  final _water = _MeshBatch();
  final _growth = <(int, int), _MeshBatch>{};
  final _colors = <int, Vector4>{};

  Vector4 _tint(int rgb) => _colors.putIfAbsent(rgb, () {
    final value = _linear(rgb);
    return Vector4(value.x, value.y, value.z, 1);
  });

  Vector4 _pick(List<int> palette, int x, int z, int salt) =>
      _tint(palette[(cellRandom(x, z, salt) * palette.length).floor()]);

  _MeshBatch _growthAt(double x, double z) => _growth.putIfAbsent((
    (x - minX) ~/ _batchSize,
    (z - minZ) ~/ _batchSize,
  ), _MeshBatch.new);

  void addTo(Scene scene, Material opaque, Material water) {
    for (var z0 = minZ; z0 < maxZ; z0 += _batchSize) {
      for (var x0 = minX; x0 < maxX; x0 += _batchSize) {
        final land = _MeshBatch();
        for (var z = z0; z < math.min(maxZ, z0 + _batchSize); z++) {
          for (var x = x0; x < math.min(maxX, x0 + _batchSize); x++) {
            _column(land, x, z);
          }
        }
        scene.add(land.node('Terraces $x0 $z0', opaque));
      }
    }

    _scatter();
    for (final entry in _growth.entries) {
      scene.add(
        entry.value.node('Trees and ground cover ${entry.key}', opaque),
      );
    }
    scene.add(
      _water.node('Creek reflection', water)
        ..position = Vector3(0, waterLevel, 0)
        ..shadowCastingMode = ShadowCastingMode.off
        ..addComponent(PlanarReflectorComponent(resolutionScale: 0.5)),
    );
  }

  void _column(_MeshBatch land, int ix, int iz) {
    final x = ix.toDouble(), z = iz.toDouble();
    final y = terrain.cellHeight(ix, iz);
    final bank = terrain.bankDistance(x + 0.5, z + 0.5);
    final onTrail =
        x < terrain.riverX(z) &&
        (x + 0.5 - terrain.trailX(z + 0.5)).abs() <
            1.15 + cellRandom(ix, iz, 181) * 0.75;
    final rock = y > 5.1 + 3.5 * valueNoise(x * 0.19, z * 0.19, 60);
    final color = _pick(
      bank < 0.8 ? _silt : (onTrail ? _trail : (rock ? _stone : _carpet)),
      ix,
      iz,
      76,
    );
    land.top(x, y, z, 1, color);
    if (y < waterLevel) {
      final depth = (-y / 2.4).clamp(0.0, 1.0);
      _water.top(x, 0, z, 1, Vector4(depth, 0, 0, 1));
    }
    final side = _pick(y < 0.85 || rock ? _stone : _soil, ix, iz, 137);
    for (final (face, dx, dz) in _edgeFaces) {
      final low = terrain.cellHeight(ix + dx, iz + dz);
      if (low >= y) continue;
      final rim = y - math.min(y - low, 0.16);
      land.boxFace(face, x, rim, z, x + 1, y, z + 1, color * 0.79);
      if (low < rim) {
        land.boxFace(face, x, low, z, x + 1, rim, z + 1, side);
      }
    }
  }

  void _scatter() {
    // Larger foreground silhouettes frame the bend. Local hash/spacing then
    // fill the rest of the valley with the same trees at every visit.
    _tree(-12, 1, 1.05, _rust);
    _tree(-9, -11, 1.12, _amber);
    _tree(12, 0, 0.93, _evergreen);
    _tree(18, -11, 1.18, _amber);
    for (var z = minZ + 4; z < maxZ - 3; z++) {
      for (var x = minX + 3; x < maxX - 3; x++) {
        final bank = terrain.bankDistance(x.toDouble(), z.toDouble());
        final trailDistance = (x - terrain.trailX(z.toDouble())).abs();
        final y = terrain.cellHeight(x, z);
        if (y <= waterLevel) continue;

        final sample = cellRandom(x, z, 121);
        final grove = valueNoise(x * 0.071, z * 0.071, 92);
        if (bank > 1.85 &&
            trailDistance > 2.4 &&
            sample > 0.970 - grove * 0.014 &&
            !_trunksNear(x.toDouble(), z.toDouble(), 3.8)) {
          final season = cellRandom(x, z, 141);
          _tree(
            x.toDouble(),
            z.toDouble(),
            0.68 + 0.48 * cellRandom(x, z, 171),
            season < 0.24 ? _evergreen : (season < 0.55 ? _rust : _amber),
          );
        } else if (trailDistance > 1.6 && bank > -0.1) {
          if (sample < 0.024 && !_trunksNear(x.toDouble(), z.toDouble(), 0.8)) {
            _rock(x + 0.3, y, z + 0.28, cellRandom(x, z, 175));
          } else if (sample > 0.81 && y < 9) {
            _tuft(x + 0.33, y, z + 0.36, bank < 1.5, x, z);
          }
        }
      }
    }
    _rock(-2.5, terrain.heightAt(-2.5, 5), 5, 0.82);
    _rock(-3.2, terrain.heightAt(-3.2, 4.7), 4.7, 0.55);
  }

  bool _trunksNear(double x, double z, double range) => trunks.any((trunk) {
    final dx = trunk.x - x, dz = trunk.z - z;
    return dx * dx + dz * dz < range * range;
  });

  void _tree(double x, double z, double size, List<int> palette) {
    final y = terrain.heightAt(x, z);
    if (y <= waterLevel) return;
    final unit = size * 0.74;
    final pine = identical(palette, _evergreen);
    final log = pine ? 4.3 : 3.35;
    final trunkWidth = unit * (pine ? 0.56 : 0.78);
    final localX = x.floor(), localZ = z.floor();
    final mesh = _growthAt(x, z);
    mesh.box(
      x - trunkWidth / 2,
      y - 0.09,
      z - trunkWidth / 2,
      trunkWidth,
      unit * (log + 1.85),
      trunkWidth,
      _tint(pine ? 0x6C5641 : 0x78583C),
    );
    trunks.add((x: x, z: z, radius: trunkWidth * 0.74));

    final cells = <(int, int, int)>{};
    final crownLayers = pine ? 7 : 6;
    for (var cy = 0; cy < crownLayers; cy++) {
      final spread = pine
          ? (cy < 2 ? 3.2 : (3.3 - cy * 0.43))
          : math.sqrt(math.max(0, 1 - math.pow((cy - 2.4) / 3.25, 2))) * 3.45;
      for (var dz = -4; dz <= 4; dz++) {
        for (var dx = -4; dx <= 4; dx++) {
          final sway = pine ? cy * 0.05 : cy * 0.14;
          final radius = math.sqrt(math.pow(dx - sway, 2) + dz * dz * 0.89);
          final fringe = cellRandom(
            localX * 13 + dx,
            localZ * 13 + dz,
            19 + cy,
          );
          if (radius < spread - 0.32 + fringe * 0.90) cells.add((dx, cy, dz));
        }
      }
    }
    for (final (dx, cy, dz) in cells) {
      final tint = _pick(palette, localX + dx * 13, localZ + dz * 11, 55 + cy);
      final vx = x + (dx - 0.5) * unit;
      final vy = y + (log + cy) * unit;
      final vz = z + (dz - 0.5) * unit;
      final shade = (pine ? 0.78 : 0.73) + cy * 0.045;
      for (final (face, ox, oy, oz) in _voxelFaces) {
        if (cells.contains((dx + ox, cy + oy, dz + oz))) continue;
        mesh.boxFace(
          face,
          vx,
          vy,
          vz,
          vx + unit,
          vy + unit,
          vz + unit,
          tint * (shade * (oy < 0 ? 0.69 : (oy > 0 ? 1.07 : 1.0))),
        );
      }
    }
  }

  void _rock(double x, double y, double z, double size) {
    if (y < waterLevel) return;
    final width = 0.38 + size * 0.85;
    final height = 0.20 + size * 0.42;
    final color = _pick(_stone, x.floor(), z.floor(), 59);
    final mesh = _growthAt(x, z);
    mesh.box(x, y - 0.035, z, width, height, width * 0.71, color);
    mesh.box(
      x + width * 0.27,
      y + height - 0.044,
      z + width * 0.17,
      width * 0.54,
      height * 0.43,
      width * 0.50,
      color * 1.12,
    );
  }

  void _tuft(double x, double y, double z, bool shore, int ix, int iz) {
    final tint = _pick(_grass, ix, iz, 13);
    final mesh = _growthAt(x, z);
    for (var i = 0; i < 4; i++) {
      final offset = i * 0.14;
      final h = 0.19 + cellRandom(ix, iz, i + 97) * (shore ? 0.54 : 0.27);
      final width = shore ? 0.068 : 0.080;
      final px = x + offset * 0.65;
      final pz = z + (i.isEven ? offset * 0.56 : -offset * 0.33);
      mesh.box(px, y, pz, width, h, width * 0.65, tint * (0.75 + i * 0.09));
      if (shore && i == 3 && h > 0.52) {
        mesh.box(
          px - width * 0.20,
          y + h * 0.84,
          pz - 0.008,
          width * 1.30,
          0.116,
          width * 0.91,
          _tint(0x886443),
        );
      }
    }
  }
}

const _edgeFaces = [(0, -1, 0), (1, 1, 0), (2, 0, -1), (3, 0, 1)];
const _voxelFaces = [
  (0, -1, 0, 0),
  (1, 1, 0, 0),
  (2, 0, 0, -1),
  (3, 0, 0, 1),
  (4, 0, 1, 0),
  (5, 0, -1, 0),
];

class _MeshBatch {
  final _builder = GeometryBuilder(deduplicate: false);

  Node node(String name, Material material) => Node(
    name: name,
    mesh: Mesh(_builder.build(retainCpuData: false), material),
  )..raycastable = false;

  void top(double x, double y, double z, double width, Vector4 color) =>
      boxFace(4, x, y, z, x + width, y, z + width, color);

  void box(
    double x,
    double y,
    double z,
    double width,
    double height,
    double depth,
    Vector4 color,
  ) {
    for (var face = 0; face < 5; face++) {
      boxFace(face, x, y, z, x + width, y + height, z + depth, color);
    }
  }

  void boxFace(
    int face,
    double x0,
    double y0,
    double z0,
    double x1,
    double y1,
    double z1,
    Vector4 color,
  ) {
    final points = switch (face) {
      0 => [(x0, y0, z1), (x0, y1, z1), (x0, y1, z0), (x0, y0, z0)],
      1 => [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)],
      2 => [(x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0)],
      3 => [(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
      4 => [(x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0)],
      _ => [(x0, y0, z1), (x0, y0, z0), (x1, y0, z0), (x1, y0, z1)],
    };
    final start = _builder.vertexCount;
    _builder.color(Vector4(color.x, color.y, color.z, 1));
    for (final (x, y, z) in points) {
      _builder.addVertex(Vector3(x, y, z));
    }
    _builder
      ..addTriangle(start, start + 1, start + 2)
      ..addTriangle(start, start + 2, start + 3);
  }
}

Vector3 _linear(int rgb) {
  double channel(int shift) {
    final v = ((rgb >> shift) & 255) / 255.0;
    return v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return Vector3(channel(16), channel(8), channel(0));
}
