import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

import 'petals.dart';
import 'rendering/lighting.dart';
import 'rendering/post.dart';
import 'shopfront.dart';
import 'signs.dart';
import 'street_mesh.dart';

class ShoppingStreet {
  ShoppingStreet._(this.scene, this.post, this._petals);

  final Scene scene;
  final SakuraPost post;
  final Petals _petals;

  static Future<ShoppingStreet> load() async {
    await Scene.initializeStaticResources();
    const materials = 'lib/sakuraCrossing/materials';
    final cel = await loadFmatMaterial('$materials/toon_opaque.fmat');
    final blossoms = await loadFmatMaterial('$materials/toon_opaque.fmat');
    // Original 3-band and high-key ramps from lib/core/toon.dart.
    cel.parameters
      ..setVec4('params', Vector4(1, 1, 0, 1))
      ..setVec4('band_values', Vector4(92 / 255, 178 / 255, 1, 1));
    blossoms.parameters
      ..setVec4('params', Vector4(1, 1, 0, 0))
      ..setVec4('base_color', Vector4(1.34, 1.31, 1.23, 1))
      ..setVec4('emissive_color', Vector4(0.045, 0.018, 0.022, 1))
      ..setVec4('shadow_tint', paint(0xE2C3D2))
      ..setVec4('band_meta', Vector4(2, 1, 0, 0))
      ..setVec4('band_values', Vector4(180 / 255, 1, 1, 1));
    final sky = await loadFmatSky('$materials/sakura_sky.fmat');
    final post = await SakuraPost.load();
    final mesh = StreetMesh();
    final signs = StreetSigns(const [
      (name: '麦の庭', detail: 'BAKERY', color: 0x2D655F),
      (name: '青葉茶房', detail: 'TEA & SWEETS', color: 0x964936),
      (name: '紙ひこうき', detail: 'STATIONERY', color: 0x405572),
      (name: '小春青果', detail: 'FRUIT & VEGETABLES', color: 0x476731),
      (name: '野ばら書店', detail: 'BOOKS', color: 0x865747),
      (name: '花だより通り', detail: 'HANADAYORI LANE', color: 0x355A50),
    ]);

    _ground(mesh);
    _shop(
      mesh,
      signs,
      -1,
      3.4,
      4.9,
      4.6,
      4.65,
      0xAAD0BD,
      0x48676F,
      0x4C8C84,
      0,
    );
    _shop(mesh, signs, 1, 3.8, 5.5, 4.1, 5.20, 0xE8BD9B, 0x614C52, 0xBC624D, 1);
    _shop(
      mesh,
      signs,
      -1,
      9.1,
      5.4,
      4.4,
      5.65,
      0xDED4BD,
      0x5F5866,
      0x757DA2,
      2,
    );
    _shop(mesh, signs, 1, 9.3, 4.6, 5.0, 4.38, 0xE8D5AC, 0x626B56, 0x768B57, 3);
    _shop(
      mesh,
      signs,
      1,
      16.3,
      5.2,
      4.5,
      5.38,
      0xD8AAA5,
      0x604E56,
      0xA27664,
      4,
    );
    _shop(
      mesh,
      signs,
      -1,
      17.5,
      5.6,
      4.7,
      5.05,
      0xE6C7AC,
      0x5E6F7B,
      0x708985,
      null,
    );
    _shop(
      mesh,
      signs,
      -1,
      24.3,
      4.9,
      5.6,
      4.35,
      0xCBCACA,
      0x626976,
      0x778987,
      null,
    );
    _shop(
      mesh,
      signs,
      1,
      23.0,
      5.4,
      4.7,
      4.6,
      0xD5D0BA,
      0x656570,
      0x899D8C,
      null,
    );

    _storeProps(mesh);
    _laneFurniture(mesh, signs);
    _cherry(mesh, -3.25, 0.25, 1.04, 15);
    _cherry(mesh, 3.47, 12.72, 0.91, 44);
    _cherry(mesh, -3.45, 13.7, 1.02, 27);
    _cherry(mesh, 3.12, 27.1, 0.90, 89);
    _cherry(mesh, -4.5, 31.8, 1.13, 112);
    final surroundings = StreetMesh();
    _streetEnds(surroundings);

    final signNode = await signs.build();
    final petals = Petals();
    final scene = Scene()
      ..skybox = Skybox(sky)
      ..debugCheckCoplanarOverlaps = false;
    await applySakuraLighting(scene);
    post.attach(scene);
    scene
      ..add(
        Node(name: 'Street and shops', mesh: Mesh(mesh.build(), cel))
          ..shadowStatic = true,
      )
      ..add(
        Node(
          name: 'Cherry blossoms and paper lanterns',
          mesh: Mesh(mesh.buildBlossoms(), blossoms),
        )..shadowStatic = true,
      )
      ..add(
        Node(
          name: 'Recessed shop glazing',
          mesh: Mesh(
            mesh.buildGlass(),
            UnlitMaterial()..alphaMode = AlphaMode.blend,
          ),
        )..shadowCastingMode = ShadowCastingMode.off,
      )
      ..add(
        Node(
          name: 'Street ends and distant hills',
          mesh: Mesh(surroundings.build(), cel),
        )..shadowCastingMode = ShadowCastingMode.off,
      )
      ..add(signNode)
      ..add(petals.node);
    return ShoppingStreet._(scene, post, petals);
  }

  void update(Duration elapsed) {
    _petals.update(elapsed.inMicroseconds / Duration.microsecondsPerSecond);
  }
}

void _ground(StreetMesh mesh) {
  mesh.box(0, -0.43, 14, 150, 0.40, 132, paint(0x9FAA8C));
  final road = paint(0xCBCBC0);
  mesh.box(0, -0.045, 13, 5.64, 0.085, 44, road);
  mesh.box(0, -0.045, 32.4, 31, 0.085, 5.2, road);
  final random = math.Random(7);
  final drain = paint(0x585A64);
  final slot = paint(0x393C4B);
  for (var i = 0; i < 47; i++) {
    final z = i * 0.71 - 4;
    mesh.box(0, 0.045, z, 0.19, 0.018, 0.59, drain);
    for (var j = -1; j <= 1; j++) {
      mesh.box(0, 0.064, z + j * 0.14, 0.116, 0.003, 0.032, slot);
    }
  }

  final concrete = [
    for (final color in [0xC9BFAB, 0xC2BBAE, 0xD0C5B3]) paint(color),
  ];
  for (final side in [-1.0, 1.0]) {
    mesh.box(side * 3.24, 0, 13, 1.26, 0.12, 42, paint(0xABA492));
    for (var i = 0; i < 52; i++) {
      final z = i * 0.79 - 7.4;
      mesh.box(side * 3.24, 0.12, z, 1.21, 0.036, 0.773, concrete[i % 3]);
    }
    mesh.box(side * 2.635, 0.039, 12.2, 0.067, 0.008, 38, paint(0xDBD8C8));
  }

  final petalColors = [
    for (final color in [0xEBAAB7, 0xFFD7DD, 0xD28FA3])
      paint(color, blossom: true),
  ];
  for (var i = 0; i < 150; i++) {
    final side = i.isEven ? -1 : 1;
    final x = side * (1.0 + 1.58 * random.nextDouble());
    final z = -2 + 28 * random.nextDouble();
    final spread = 0.017 + random.nextDouble() * 0.042;
    mesh.triangle(
      Vector3(x - spread, 0.054, z),
      Vector3(x, 0.054, z + spread),
      Vector3(x + spread, 0.054, z - spread * 0.30),
      petalColors[i % 3],
    );
  }
}

void _shop(
  StreetMesh mesh,
  StreetSigns signs,
  double side,
  double z,
  double width,
  double depth,
  double height,
  int wallColor,
  int roofColor,
  int clothColor,
  int? label,
) {
  final front = 3.83 * side;
  final back = front + side * depth;
  final center = (front + back) * 0.5;
  final wall = paint(wallColor);
  final roof = paint(roofColor);
  final wood = paint(0x645454);
  final frame = paint(0xDEC9AA);
  final dark = paint(0x35434B);
  final glass = paint(side < 0 ? 0x6C9A98 : 0x7F8D85);

  void facade(
    double offset,
    double y,
    double along,
    double thickness,
    double h,
    double w,
    Vector4 color,
  ) {
    mesh.box(front + offset * side, y, z + along, thickness, h, w, color);
  }

  mesh.box(
    center + side * shopRecess * 0.5,
    shopFloor,
    z,
    depth - shopRecess,
    shopLowerStorey,
    width,
    wall,
  );
  final secondFloor = shopFloor + shopLowerStorey;
  mesh.box(
    center + side * 0.085,
    secondFloor,
    z,
    depth - 0.17,
    height - secondFloor,
    width,
    wall,
  );
  mesh.box(center, height - 0.11, z, depth + 0.32, 0.12, width + 0.26, wood);
  final x0 = math.min(front, back) - 0.21;
  final x1 = math.max(front, back) + 0.21;
  final z0 = z - width / 2 - 0.22;
  final z1 = z + width / 2 + 0.22;
  final peak = height + 0.63;
  mesh.quad(
    Vector3(x0, height, z0),
    Vector3(x0, height, z1),
    Vector3(center, peak, z1),
    Vector3(center, peak, z0),
    roof,
  );
  mesh.quad(
    Vector3(center, peak, z0),
    Vector3(center, peak, z1),
    Vector3(x1, height, z1),
    Vector3(x1, height, z0),
    roof,
  );
  mesh.triangle(
    Vector3(x0, height, z0),
    Vector3(center, peak, z0),
    Vector3(x1, height, z0),
    wall,
  );
  mesh.triangle(
    Vector3(x1, height, z1),
    Vector3(center, peak, z1),
    Vector3(x0, height, z1),
    wall,
  );
  mesh.box(center, peak - 0.025, z, 0.17, 0.10, width + 0.49, roof);

  addShopfront(
    mesh,
    front: front,
    side: side,
    z: z,
    width: width,
    wall: wall,
    shutter: label == 2 ? 0.42 : (label == null ? 0.77 : 0),
    shelfColor: clothColor,
  );

  for (final fraction in [-0.25, 0.25]) {
    final windowW = width * 0.29;
    final windowY = height - 1.46;
    final windowZ = width * fraction;
    const setback = 0.17;
    facade(setback - 0.03, windowY, windowZ, 0.12, 1.02, windowW, frame);
    facade(
      setback - 0.098,
      windowY + 0.08,
      windowZ,
      0.024,
      0.86,
      windowW - 0.12,
      dark,
    );
    facade(
      setback - 0.116,
      windowY + 0.12,
      windowZ,
      0.02,
      0.44,
      windowW - 0.23,
      glass,
    );
    facade(setback - 0.125, windowY + 0.07, windowZ, 0.032, 0.89, 0.033, frame);
    facade(
      setback - 0.165,
      windowY - 0.025,
      windowZ,
      0.23,
      0.065,
      windowW + 0.09,
      wood,
    );
  }

  final awningWidth = width - 0.49;
  final cloth = paint(clothColor);
  final pale = paint(0xEFE0BF);
  for (var i = 0; i < 9; i++) {
    final a = z - awningWidth * 0.5 + awningWidth * i / 9;
    final b = a + awningWidth / 9;
    final edge = front - side * 0.91;
    final color = i.isEven ? cloth : pale;
    final points = [
      Vector3(front, 2.52, a),
      Vector3(front, 2.52, b),
      Vector3(edge, 2.31, b),
      Vector3(edge, 2.31, a),
    ];
    if (side < 0) {
      mesh.quad(points[0], points[1], points[2], points[3], color);
      mesh.quad(
        points[3] - Vector3(0, 0.035, 0),
        points[2] - Vector3(0, 0.035, 0),
        points[1] - Vector3(0, 0.035, 0),
        points[0] - Vector3(0, 0.035, 0),
        color,
      );
    } else {
      mesh.quad(points[3], points[2], points[1], points[0], color);
      mesh.quad(
        points[0] - Vector3(0, 0.035, 0),
        points[1] - Vector3(0, 0.035, 0),
        points[2] - Vector3(0, 0.035, 0),
        points[3] - Vector3(0, 0.035, 0),
        color,
      );
    }
    mesh.box(edge, 2.19, (a + b) / 2, 0.052, 0.13, b - a, color);
  }
  addAwningScallops(mesh, front - side * 0.94, side, z, awningWidth, cloth);

  if (label == 2 || label == 4) {
    final railWidth = width - 0.65;
    facade(-0.16, height - 1.7, 0, 0.62, 0.10, railWidth, wood);
    facade(-0.46, height - 0.90, 0, 0.06, 0.065, railWidth, dark);
    final bars = (railWidth / 0.26).round();
    for (var i = 0; i <= bars; i++) {
      facade(
        -0.47,
        height - 1.63,
        -railWidth / 2 + railWidth * i / bars,
        0.045,
        0.76,
        0.047,
        dark,
      );
    }
  }

  if (label != null) {
    final signWidth = width * 0.64;
    facade(-0.08, 2.68, 0, 0.18, 0.52, signWidth + 0.17, wood);
    final x = front - side * 0.174;
    final left = z + side * signWidth / 2;
    final right = z - side * signWidth / 2;
    signs.sign(
      label,
      Vector3(x, 3.14, left),
      Vector3(x, 3.14, right),
      Vector3(x, 2.73, right),
      Vector3(x, 2.73, left),
    );
  }
}

void _storeProps(StreetMesh mesh) {
  final wood = paint(0x8C6852);
  final edge = paint(0xBE966C);
  final soil = paint(0x5D5649);
  final foliage = [
    for (final shade in [0x758659, 0x9DAC70, 0xB6BC75]) paint(shade),
  ];
  final fruit = [
    for (final shade in [0xD37945, 0xE8AD56, 0xC7674F]) paint(shade),
  ];

  for (final (x, z) in [
    (-3.28, 6.10),
    (-3.31, 20.6),
    (3.3, 6.78),
    (3.34, 19.5),
  ]) {
    mesh.box(x, 0.16, z, 0.47, 0.30, 0.60, wood);
    mesh.box(x, 0.45, z, 0.49, 0.048, 0.63, edge);
    mesh.box(x, 0.5, z, 0.39, 0.02, 0.48, soil);
    mesh.ellipsoid(
      Vector3(x, 0.65, z),
      Vector3(0.26, 0.22, 0.32),
      foliage,
      sides: 8,
    );
  }
  for (var crate = 0; crate < 3; crate++) {
    final z = 7.9 + crate * 0.55;
    mesh.box(3.22, 0.16, z, 0.42, 0.36, 0.50, wood);
    for (var slat = 0; slat < 3; slat++) {
      mesh.box(3.0, 0.20 + slat * 0.1, z, 0.025, 0.05, 0.49, edge);
    }
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 3; col++) {
        mesh.ellipsoid(
          Vector3(3.13 + row * 0.14, 0.54, z - 0.16 + col * 0.15),
          Vector3.all(0.069),
          fruit,
          sides: 6,
          bands: 3,
        );
      }
    }
  }

  const x = -3.32;
  const z = 10.70;
  mesh.box(x, 0.16, z, 0.56, 1.62, 0.91, paint(0xA74751));
  mesh.box(x + 0.29, 0.88, z, 0.025, 0.79, 0.78, paint(0xEFE4CE));
  mesh.box(x + 0.307, 0.98, z, 0.019, 0.53, 0.65, paint(0x4F6870));
  final cans = [
    for (final shade in [0xE6BD66, 0xDF8D98, 0x70AF93, 0xF5E5C4]) paint(shade),
  ];
  for (var row = 0; row < 3; row++) {
    for (var col = 0; col < 7; col++) {
      mesh.box(
        x + 0.321,
        1.01 + row * 0.152,
        z - 0.27 + 0.09 * col,
        0.021,
        0.105,
        0.059,
        cans[(row + col) % cans.length],
      );
    }
  }
  mesh.box(x + 0.30, 0.38, z, 0.028, 0.14, 0.42, paint(0x432F3A));
}

void _laneFurniture(StreetMesh mesh, StreetSigns signs) {
  final pole = paint(0x5C5B61);
  final wire = paint(0x58565D);
  final paper = [
    for (final shade in [0xCA6D4F, 0xEC9768, 0xFFD3A2])
      paint(shade, blossom: true),
  ];
  for (final z in [6.8, 19.0]) {
    for (final side in [-1.0, 1.0]) {
      mesh.box(side * 2.95, 0.16, z, 0.23, 0.30, 0.23, paint(0x8E8B84));
      mesh.tube(
        Vector3(side * 2.95, 0.21, z),
        Vector3(side * 2.95, 4.54, z),
        0.074,
        0.047,
        pole,
      );
    }
    Vector3 cable(double x) => Vector3(x, 4.13 + 0.047 * x * x, z);
    for (var i = 0; i < 10; i++) {
      final x = -2.95 + i * 0.59;
      mesh.tube(cable(x), cable(x + 0.59), 0.012, 0.012, wire);
    }
    for (var i = -2; i <= 2; i++) {
      if (i == 0 && z < 10) continue;
      final x = i * 0.96;
      final anchor = cable(x);
      mesh.tube(anchor, anchor - Vector3(0, 0.16, 0), 0.011, 0.011, wire);
      mesh.ellipsoid(
        anchor - Vector3(0, 0.29, 0),
        Vector3(0.12, 0.168, 0.12),
        paper,
        sides: 10,
        bands: 5,
      );
      mesh.box(x, anchor.y - 0.47, z, 0.13, 0.02, 0.12, wire);
    }
  }
  mesh.box(0, 3.78, 6.79, 1.92, 0.44, 0.095, paint(0x5B4B48));
  mesh.tube(
    Vector3(-0.79, 4.17, 6.8),
    Vector3(-0.79, 4.19, 6.8),
    0.021,
    0.021,
    wire,
  );
  mesh.tube(
    Vector3(0.79, 4.17, 6.8),
    Vector3(0.79, 4.19, 6.8),
    0.021,
    0.021,
    wire,
  );
  signs.sign(
    5,
    Vector3(-0.92, 4.18, 6.705),
    Vector3(0.92, 4.18, 6.705),
    Vector3(0.92, 3.82, 6.705),
    Vector3(-0.92, 3.82, 6.705),
  );
  signs.sign(
    5,
    Vector3(0.92, 4.18, 6.875),
    Vector3(-0.92, 4.18, 6.875),
    Vector3(-0.92, 3.82, 6.875),
    Vector3(0.92, 3.82, 6.875),
  );

  for (final (x, z) in [(-4.0, -1.0), (3.54, 13.3), (-3.58, 25.8)]) {
    mesh.tube(Vector3(x, 0.16, z), Vector3(x, 6.15, z), 0.105, 0.074, pole);
    mesh.box(x, 5.71, z, 0.91, 0.077, 0.095, pole);
    final next = Vector3(-x, 5.78, z + 13);
    final origin = Vector3(x + 0.36, 5.78, z);
    final middle = (origin + next) * 0.5 - Vector3(0, 0.34, 0);
    mesh.tube(origin, middle, 0.011, 0.011, wire);
    mesh.tube(middle, next, 0.011, 0.011, wire);
  }
}

void _cherry(StreetMesh mesh, double x, double z, double scale, int seed) {
  final random = math.Random(seed);
  final bark = paint(0x695059);
  final barkLit = paint(0x876666);
  final bloom = [
    for (final shade in [0xF0ABBF, 0xFBC6D8, 0xFBC6D8, 0xFEDDE2, 0xFFF0F4])
      paint(shade, blossom: true),
  ];
  final rim = [
    for (final shade in [0xFBC6D8, 0xFEDDE2, 0xFFF0F4, 0xFFF0F4])
      paint(shade, blossom: true),
  ];
  Vector3 point(double dx, double y, double dz) =>
      Vector3(x + dx * scale, y * scale + 0.15, z + dz * scale);
  mesh.box(x, 0.15, z, 0.72, 0.085, 0.75, paint(0x7D776D));
  final fork = point(-0.11, 1.75, 0.22);
  final crown = point(0.06, 3.0, 0.04);
  mesh.tube(point(0, 0, 0), fork, 0.20 * scale, 0.13 * scale, bark);
  mesh.tube(fork, crown, 0.13 * scale, 0.05 * scale, barkLit);
  for (var i = 0; i < 7; i++) {
    final angle = i * 2 * math.pi / 7 + random.nextDouble() * 0.48;
    final outward = 0.97 + random.nextDouble() * 0.71;
    final dx = math.cos(angle) * outward;
    final dz = math.sin(angle) * outward;
    final y = 3.40 + random.nextDouble() * 0.91;
    final joint = point(dx * 0.53, y - 1.03, dz * 0.49);
    final tip = point(dx, y, dz);
    mesh.tube(fork, joint, 0.086 * scale, 0.05 * scale, bark);
    mesh.tube(joint, tip, 0.050 * scale, 0.018 * scale, barkLit);
    mesh.ellipsoid(
      tip,
      Vector3(0.98, 0.63, 0.85) * scale,
      bloom,
      random: random,
    );
    for (var j = 0; j < 4; j++) {
      final puff =
          tip +
          Vector3(
                random.nextDouble() - 0.5,
                0.23 + random.nextDouble() * 0.35,
                random.nextDouble() - 0.5,
              ) *
              scale;
      final radius = (0.30 + random.nextDouble() * 0.23) * scale;
      mesh.ellipsoid(
        puff,
        Vector3(radius, radius * 0.72, radius * 0.93),
        rim,
        sides: 8,
        bands: 4,
        random: random,
      );
    }
  }
  mesh.ellipsoid(
    point(0, 4.38, 0),
    Vector3(1.15, 0.71, 1.08) * scale,
    rim,
    random: random,
  );
}

void _streetEnds(StreetMesh mesh) {
  final hedge = [
    for (final shade in [0x758676, 0x91A380, 0xACB892]) paint(shade),
  ];
  final ridge = paint(0x677981);
  final trim = paint(0xB09683);
  final plaster = paint(0xDBD4BB);
  final glass = paint(0x597A80);
  for (final (x, z, facing, height) in [
    (-2.6, 36.5, -1.0, 3.1),
    (2.9, 38.4, -1.0, 2.65),
    (-2.0, -11.0, 1.0, 2.9),
    (3.1, -13.5, 1.0, 3.6),
  ]) {
    mesh.box(x, 0, z, 4.0, height, 2.8, plaster);
    mesh.box(x, height, z, 4.33, 0.19, 3.08, ridge);
    mesh.box(x, height + 0.19, z, 3.62, 0.18, 2.55, ridge);
    mesh.box(x, height + 0.37, z, 2.35, 0.20, 1.6, ridge);
    mesh.box(x, 0.20, z + facing * 1.42, 3.78, 0.19, 0.095, trim);
    for (final dx in [-0.98, 0.98]) {
      mesh.box(x + dx, 0.93, z + facing * 1.42, 1.15, 0.88, 0.08, trim);
      mesh.box(x + dx, 1.01, z + facing * 1.47, 0.98, 0.72, 0.036, glass);
      mesh.box(x + dx, 0.99, z + facing * 1.50, 0.045, 0.75, 0.034, trim);
    }
  }
  for (final (x, z, height) in [
    (-6.5, 33.0, 1.7),
    (4.8, 32.8, 1.9),
    (7.2, 34.0, 1.3),
    (0.8, -10.2, 1.4),
    (-5.0, -9.8, 1.1),
    (6.3, -10.9, 2.4),
  ]) {
    mesh.ellipsoid(
      Vector3(x, height * 0.52, z),
      Vector3(1.4, height, 0.88),
      hedge,
    );
  }

  final colors = [
    for (final color in [0x80A69C, 0x8BAE9F, 0x98B5AB]) paint(color),
  ];
  final random = math.Random(122);
  for (final (x, z, radius, height) in [
    (-22.0, 64.0, 22.0, 12.8),
    (4.0, 69.0, 19.0, 10.6),
    (24.0, 66.0, 21.0, 13.5),
    (-16.0, -36.0, 16.0, 8.3),
    (6.0, -42.0, 18.0, 6.7),
    (22.0, -39.0, 15.0, 9.6),
  ]) {
    mesh.ellipsoid(
      Vector3(x, -1.9, z),
      Vector3(radius, height, 13),
      colors,
      sides: 16,
      bands: 6,
      random: random,
    );
  }
}
