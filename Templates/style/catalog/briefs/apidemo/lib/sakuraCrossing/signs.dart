import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// One runtime-drawn texture for all the shop and lane lettering.
class StreetSigns {
  StreetSigns(this._labels);

  final List<({String name, String detail, int color})> _labels;
  final _mesh = GeometryBuilder(deduplicate: false);
  static const _columns = 4;
  static const _cellWidth = 320;
  static const _cellHeight = 112;
  static const _gutter = 4.0;
  int get _rows => (_labels.length + _columns - 1) ~/ _columns;

  void sign(
    int label,
    Vector3 topLeft,
    Vector3 topRight,
    Vector3 bottomRight,
    Vector3 bottomLeft,
  ) {
    final col = label % _columns;
    final row = label ~/ _columns;
    final u0 = (col * _cellWidth + _gutter) / (_columns * _cellWidth);
    final u1 = ((col + 1) * _cellWidth - _gutter) / (_columns * _cellWidth);
    final v0 = (row * _cellHeight + _gutter) / (_rows * _cellHeight);
    final v1 = ((row + 1) * _cellHeight - _gutter) / (_rows * _cellHeight);
    final a = _mesh.texCoord(Vector2(u0, v0)).addVertex(topLeft);
    final b = _mesh.texCoord(Vector2(u1, v0)).addVertex(topRight);
    final c = _mesh.texCoord(Vector2(u1, v1)).addVertex(bottomRight);
    final d = _mesh.texCoord(Vector2(u0, v1)).addVertex(bottomLeft);
    _mesh
      ..addTriangle(a, b, c)
      ..addTriangle(a, c, d);
  }

  Future<Node> build() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final warmWhite = ui.Paint()..color = const ui.Color(0xFFF7E9CB);
    final background = ui.Paint();
    canvas.drawColor(const ui.Color(0xFF28443E), ui.BlendMode.src);
    for (var i = 0; i < _labels.length; i++) {
      final label = _labels[i];
      final x = (i % _columns * _cellWidth).toDouble();
      final y = (i ~/ _columns * _cellHeight).toDouble();
      background.color = ui.Color(label.color | 0xFF000000);
      canvas.drawRect(
        ui.Rect.fromLTWH(x, y, _cellWidth.toDouble(), _cellHeight.toDouble()),
        background,
      );
      for (final edge in [y + 10, y + _cellHeight - 12]) {
        canvas.drawRect(
          ui.Rect.fromLTWH(x + 13, edge, _cellWidth - 26, 2),
          warmWhite,
        );
      }
      _centered(canvas, label.name, x, y + 17, 43, ui.FontWeight.w700);
      _centered(canvas, label.detail, x, y + 72, 13, ui.FontWeight.w600);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      _columns * _cellWidth,
      _rows * _cellHeight,
    );
    picture.dispose();
    final texture = await Texture2D.fromImage(image, opaque: true);
    image.dispose();
    return Node(
      name: 'Painted shop signs',
      mesh: Mesh(
        _mesh.build(retainCpuData: false),
        UnlitMaterial(colorTexture: texture),
      ),
    )..shadowCastingMode = ShadowCastingMode.off;
  }

  void _centered(
    ui.Canvas canvas,
    String value,
    double x,
    double y,
    double size,
    ui.FontWeight weight,
  ) {
    final text = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: const ui.Color(0xFFFFEDCB),
          fontSize: size,
          fontWeight: weight,
          letterSpacing: 2,
          locale: const ui.Locale('ja'),
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    text.paint(canvas, ui.Offset(x + (_cellWidth - text.width) / 2, y));
    text.dispose();
  }
}
