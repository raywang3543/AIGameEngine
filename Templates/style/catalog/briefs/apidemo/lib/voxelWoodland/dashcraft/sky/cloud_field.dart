/// A seamless, seed-deterministic cloud presence field over the infinite grid of
/// cloud cells. Two octaves of periodic value noise thresholded by a coverage
/// knob decide whether each cell holds a cloud, so the pattern tiles with no
/// visible seam and a cell's value is a pure function of its world coordinate
/// (the layer can recenter on the player without the clouds shifting).
class CloudField {
  CloudField({required this.seed, this.featureCells = 6, this.lattice = 12})
    : assert(featureCells > 1 && featureCells.isEven),
      assert(lattice > 1);

  final int seed;

  /// Cells spanned by one lattice cell of the coarse octave (the rough blob
  /// size). The fine octave uses half this.
  final int featureCells;

  /// Lattice points per tiling period in the coarse octave. The period, in
  /// cells, is [featureCells] * [lattice]; both octaves share it so their sum
  /// tiles seamlessly.
  final int lattice;

  int get periodCells => featureCells * lattice;

  /// Cloud density at cloud-cell (i, j), roughly in [0, 1]. Higher is denser.
  double density(int i, int j) {
    final coarse = _valueNoise(i / featureCells, j / featureCells, lattice);
    final fine = _valueNoise(
      i / (featureCells ~/ 2),
      j / (featureCells ~/ 2),
      lattice * 2,
    );
    return coarse * 0.65 + fine * 0.35;
  }

  /// Whether cell (i, j) holds a cloud at the given [coverage] (0 = clear sky,
  /// 1 = fully overcast). Coverage lowers the density threshold.
  bool isCloud(int i, int j, double coverage) =>
      density(i, j) > (1.0 - coverage);

  /// Bilinearly interpolated value noise whose integer lattice wraps every [l]
  /// points, so it is periodic (and therefore seamlessly tileable).
  double _valueNoise(double x, double y, int l) {
    final xi = _floor(x);
    final yi = _floor(y);
    final tx = _smooth(x - xi);
    final ty = _smooth(y - yi);
    final top = _lerp(_lattice(xi, yi, l), _lattice(xi + 1, yi, l), tx);
    final bottom = _lerp(
      _lattice(xi, yi + 1, l),
      _lattice(xi + 1, yi + 1, l),
      tx,
    );
    return _lerp(top, bottom, ty);
  }

  /// Random value in [0, 1) at a lattice point, wrapped to the [l]-point period
  /// so the field tiles.
  double _lattice(int lx, int ly, int l) {
    final wx = ((lx % l) + l) % l;
    final wy = ((ly % l) + l) % l;
    return _hash01(wx, wy);
  }

  /// Deterministic web-safe hash of a lattice point to [0, 1). All arithmetic is
  /// forced through `toSigned(32)` so native and web agree (same discipline as
  /// the terrain generator).
  double _hash01(int x, int y) {
    var h = (x * 374761393 + y * 668265263 + seed * 362437).toSigned(32);
    h = (h ^ (h >> 13)).toSigned(32);
    h = (h * 1274126177).toSigned(32);
    h = (h ^ (h >> 16)).toSigned(32);
    return (h & 0x7fffffff) / 0x80000000;
  }

  static int _floor(double v) => v >= 0 ? v.toInt() : v.toInt() - 1;
  static double _smooth(double t) => t * t * (3.0 - 2.0 * t);
  static double _lerp(double a, double b, double t) => a + (b - a) * t;
}
