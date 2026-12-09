import 'dart:typed_data';
import 'dart:ui';

/// Applies the game's sampling default where Flame draws atlas textures.
final class AtlasSamplingCanvas implements Canvas {
  AtlasSamplingCanvas(this._canvas, this._filterQuality);

  final Canvas _canvas;
  final FilterQuality _filterQuality;

  Paint _atlasPaint(Paint paint) {
    // Paint uses `none` for both its initial value and nearest neighbor.
    if (paint.filterQuality != FilterQuality.none) return paint;
    return Paint.from(paint)..filterQuality = _filterQuality;
  }

  @override
  void drawImageRect(Image image, Rect src, Rect dst, Paint paint) {
    final isWholeImage =
        src.left == 0 &&
        src.top == 0 &&
        src.right == image.width &&
        src.bottom == image.height;
    _canvas.drawImageRect(
      image,
      src,
      dst,
      isWholeImage ? paint : _atlasPaint(paint),
    );
  }

  @override
  void drawAtlas(
    Image atlas,
    List<RSTransform> transforms,
    List<Rect> rects,
    List<Color>? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) => _canvas.drawAtlas(
    atlas,
    transforms,
    rects,
    colors,
    blendMode,
    cullRect,
    _atlasPaint(paint),
  );

  @override
  void drawRawAtlas(
    Image atlas,
    Float32List rstTransforms,
    Float32List rects,
    Int32List? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) => _canvas.drawRawAtlas(
    atlas,
    rstTransforms,
    rects,
    colors,
    blendMode,
    cullRect,
    _atlasPaint(paint),
  );

  @override
  void save() => _canvas.save();

  @override
  void saveLayer(Rect? bounds, Paint paint) => _canvas.saveLayer(bounds, paint);

  @override
  void restore() => _canvas.restore();

  @override
  void restoreToCount(int count) => _canvas.restoreToCount(count);

  @override
  int getSaveCount() => _canvas.getSaveCount();

  @override
  void translate(double dx, double dy) => _canvas.translate(dx, dy);

  @override
  void scale(double sx, [double? sy]) => _canvas.scale(sx, sy);

  @override
  void rotate(double radians) => _canvas.rotate(radians);

  @override
  void skew(double sx, double sy) => _canvas.skew(sx, sy);

  @override
  void transform(Float64List matrix4) => _canvas.transform(matrix4);

  @override
  Float64List getTransform() => _canvas.getTransform();

  @override
  void clipRect(
    Rect rect, {
    ClipOp clipOp = ClipOp.intersect,
    bool doAntiAlias = true,
  }) => _canvas.clipRect(rect, clipOp: clipOp, doAntiAlias: doAntiAlias);

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) =>
      _canvas.clipRRect(rrect, doAntiAlias: doAntiAlias);

  @override
  void clipRSuperellipse(
    RSuperellipse rsuperellipse, {
    bool doAntiAlias = true,
  }) => _canvas.clipRSuperellipse(rsuperellipse, doAntiAlias: doAntiAlias);

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) =>
      _canvas.clipPath(path, doAntiAlias: doAntiAlias);

  @override
  Rect getLocalClipBounds() => _canvas.getLocalClipBounds();

  @override
  Rect getDestinationClipBounds() => _canvas.getDestinationClipBounds();

  @override
  void drawColor(Color color, BlendMode blendMode) =>
      _canvas.drawColor(color, blendMode);

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) =>
      _canvas.drawLine(p1, p2, paint);

  @override
  void drawPaint(Paint paint) => _canvas.drawPaint(paint);

  @override
  void drawRect(Rect rect, Paint paint) => _canvas.drawRect(rect, paint);

  @override
  void drawRRect(RRect rrect, Paint paint) => _canvas.drawRRect(rrect, paint);

  @override
  void drawDRRect(RRect outer, RRect inner, Paint paint) =>
      _canvas.drawDRRect(outer, inner, paint);

  @override
  void drawRSuperellipse(RSuperellipse rsuperellipse, Paint paint) =>
      _canvas.drawRSuperellipse(rsuperellipse, paint);

  @override
  void drawOval(Rect rect, Paint paint) => _canvas.drawOval(rect, paint);

  @override
  void drawCircle(Offset c, double radius, Paint paint) =>
      _canvas.drawCircle(c, radius, paint);

  @override
  void drawArc(
    Rect rect,
    double startAngle,
    double sweepAngle,
    bool useCenter,
    Paint paint,
  ) => _canvas.drawArc(rect, startAngle, sweepAngle, useCenter, paint);

  @override
  void drawPath(Path path, Paint paint) => _canvas.drawPath(path, paint);

  @override
  void drawImage(Image image, Offset offset, Paint paint) =>
      _canvas.drawImage(image, offset, paint);

  @override
  void drawImageNine(Image image, Rect center, Rect dst, Paint paint) =>
      _canvas.drawImageNine(image, center, dst, paint);

  @override
  void drawPicture(Picture picture) => _canvas.drawPicture(picture);

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) =>
      _canvas.drawParagraph(paragraph, offset);

  @override
  void drawPoints(PointMode pointMode, List<Offset> points, Paint paint) =>
      _canvas.drawPoints(pointMode, points, paint);

  @override
  void drawRawPoints(PointMode pointMode, Float32List points, Paint paint) =>
      _canvas.drawRawPoints(pointMode, points, paint);

  @override
  void drawVertices(Vertices vertices, BlendMode blendMode, Paint paint) =>
      _canvas.drawVertices(vertices, blendMode, paint);

  @override
  void drawShadow(
    Path path,
    Color color,
    double elevation,
    bool transparentOccluder,
  ) => _canvas.drawShadow(path, color, elevation, transparentOccluder);
}
