// Adapted from the generic makeShop geometry in Sakura Crossing's
// lib/world/shops.dart. Dimensions are expressed in this demo's street axes.
import 'dart:math' as math;

import 'package:vector_math/vector_math.dart';

import 'street_mesh.dart';

const shopRecess = 0.9;
const shopOpeningHeight = 2.55;
const shopFloor = 0.16;
const shopLowerStorey = 2.84;

/// Uses the original awning generator's half-metre spacing and a 0.14 m scallop.
void addAwningScallops(
  StreetMesh mesh,
  double x,
  double side,
  double z,
  double width,
  Vector4 cloth,
) {
  final count = (width / 0.5).round();
  const segments = 6;
  const radius = 0.14;
  for (var i = 0; i <= count; i++) {
    final along = z - width / 2 + 0.15 + i * (width - 0.30) / count;
    final center = Vector3(x, 2.2, along);
    Vector3 onArc(int j) {
      final angle = j * math.pi / segments;
      return center +
          Vector3(
            0,
            -radius * math.sin(angle),
            radius * math.cos(angle) * side,
          );
    }

    for (var j = 0; j < segments; j++) {
      mesh.triangle(center, onArc(j + 1), onArc(j), cloth);
    }
  }
}

void addShopfront(
  StreetMesh mesh, {
  required double front,
  required double side,
  required double z,
  required double width,
  required Vector4 wall,
  required double shutter,
  required int shelfColor,
}) {
  final openW = width - 1.0;
  final pierW = (width - openW) / 2;
  final trim = paint(0x8B8496);
  final tile = paint(0xE9EDF0);
  final metal = paint(0xB8BCC6);
  final dark = paint(0x655C72);

  void part(
    double offset,
    double y,
    double along,
    double depth,
    double h,
    double w,
    Vector4 color,
  ) {
    mesh.box(
      front + offset * side,
      shopFloor + y,
      z + along,
      depth,
      h,
      w,
      color,
    );
  }

  // The solid volume ends behind the opening. Piers, a header, the soffit
  // and a tiled floor finish the opening before glazing is added.
  for (final s in [-1, 1]) {
    final along = s * (width - pierW) / 2;
    part(shopRecess / 2, 0, along, shopRecess, shopLowerStorey, pierW, wall);
    part(-0.02, 0, along, 0.06, 0.62, pierW + 0.04, tile);
  }
  part(
    shopRecess / 2,
    shopOpeningHeight,
    0,
    shopRecess,
    shopLowerStorey - shopOpeningHeight,
    openW,
    wall,
  );
  part(shopRecess / 2, 2.45, 0, shopRecess, 0.10, openW, trim);
  part(shopRecess / 2 - 0.05, 0, 0, shopRecess + 0.1, 0.10, openW, tile);
  part(shopRecess - 0.065, 0.10, 0, 0.12, 2.32, openW - 0.10, dark);

  // These shop interiors use new shelf layouts with the same recessed
  // placement as makeShop's painted interior panel.
  final shelf = paint(0xAA8372);
  final jars = [paint(shelfColor), paint(0xE5C4A6), paint(0xA5B5A0)];
  for (var row = 0; row < 3; row++) {
    final y = 0.47 + row * 0.49;
    final length = openW * 0.68;
    part(shopRecess - 0.22, y, -openW * 0.09, 0.27, 0.055, length, shelf);
    for (var col = 0; col < 6; col++) {
      final along = -length * 0.5 + (col + 0.4) * length / 6 - openW * 0.09;
      part(
        shopRecess - 0.30,
        y + 0.056,
        along,
        0.13,
        0.11 + (row + col) % 3 * 0.039,
        0.10,
        jars[(row + col) % 3],
      );
    }
  }

  final nm = math.max(2, (openW / 1.3).round());
  for (var i = 0; i <= nm; i++) {
    part(0.07, 0.175, -openW / 2 + (openW / nm) * i, 0.1, 2.35, 0.08, metal);
  }
  part(0.07, 2.45, 0, 0.14, 0.10, openW + 0.1, metal);
  part(0.07, 0.13, 0, 0.16, 0.14, openW + 0.1, metal);
  mesh.glaze(
    front + side * 0.067,
    z,
    side,
    shopFloor + 0.20,
    shopFloor + 2.48,
    openW,
  );

  if (shutter > 0) {
    final shutterHeight = shopOpeningHeight * shutter;
    final bottom = shopOpeningHeight - shutterHeight;
    final slats = (shutterHeight / 0.088).ceil();
    for (var i = 0; i < slats; i++) {
      final color = i.isEven ? paint(0x847F92) : paint(0x777286);
      part(
        0.033,
        bottom + i * shutterHeight / slats,
        0,
        0.055,
        shutterHeight / slats - 0.008,
        openW - 0.1,
        color,
      );
    }
    part(0.015, bottom, 0, 0.115, 0.10, openW, trim);
    part(0.015, 2.54, 0, 0.20, 0.22, openW + 0.14, trim);
  }
}
