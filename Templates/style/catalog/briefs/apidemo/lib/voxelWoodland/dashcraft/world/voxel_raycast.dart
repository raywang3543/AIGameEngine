import 'package:vector_math/vector_math.dart' as vm;

import 'world.dart';

/// The first solid voxel a ray meets, plus the face it entered through.
class VoxelHit {
  const VoxelHit(this.x, this.y, this.z, this.nx, this.ny, this.nz);

  /// World coordinate of the solid voxel that was hit (the block to break).
  final int x, y, z;

  /// Unit face normal of the entered face, pointing back toward the ray. The
  /// adjacent empty cell to place into is `(x + nx, y + ny, z + nz)`. Zero on
  /// all axes when the ray started inside a solid block.
  final int nx, ny, nz;
}

/// Amanatides and Woo grid traversal: walks the integer voxel grid along the
/// ray from [origin] in [direction] and returns the first solid voxel within
/// [maxDistance] world units, or null if none. Exact and fast for a uniform
/// grid (no triangle tests), which is why block picking uses this instead of
/// the scene's mesh raycast.
VoxelHit? raycastVoxel(
  World world,
  vm.Vector3 origin,
  vm.Vector3 direction,
  double maxDistance,
) {
  final dir = direction.normalized();
  var ix = origin.x.floor();
  var iy = origin.y.floor();
  var iz = origin.z.floor();

  // Starting inside a block: hit it with no meaningful entry face.
  if (world.isSolidWorld(ix, iy, iz)) return VoxelHit(ix, iy, iz, 0, 0, 0);

  final stepX = dir.x > 0 ? 1 : (dir.x < 0 ? -1 : 0);
  final stepY = dir.y > 0 ? 1 : (dir.y < 0 ? -1 : 0);
  final stepZ = dir.z > 0 ? 1 : (dir.z < 0 ? -1 : 0);

  // World distance between successive boundary crossings on each axis. The ray
  // is unit length, so these are also the per-axis ray parameters.
  final tDeltaX = dir.x != 0 ? (1.0 / dir.x).abs() : double.infinity;
  final tDeltaY = dir.y != 0 ? (1.0 / dir.y).abs() : double.infinity;
  final tDeltaZ = dir.z != 0 ? (1.0 / dir.z).abs() : double.infinity;

  // Distance to the first boundary on each axis.
  double firstT(int i, int step, double o, double tDelta) {
    if (step > 0) return (i + 1 - o) * tDelta;
    if (step < 0) return (o - i) * tDelta;
    return double.infinity;
  }

  var tMaxX = firstT(ix, stepX, origin.x, tDeltaX);
  var tMaxY = firstT(iy, stepY, origin.y, tDeltaY);
  var tMaxZ = firstT(iz, stepZ, origin.z, tDeltaZ);

  while (true) {
    int nx, ny, nz;
    double t;
    if (tMaxX <= tMaxY && tMaxX <= tMaxZ) {
      ix += stepX;
      t = tMaxX;
      tMaxX += tDeltaX;
      nx = -stepX;
      ny = 0;
      nz = 0;
    } else if (tMaxY <= tMaxZ) {
      iy += stepY;
      t = tMaxY;
      tMaxY += tDeltaY;
      nx = 0;
      ny = -stepY;
      nz = 0;
    } else {
      iz += stepZ;
      t = tMaxZ;
      tMaxZ += tDeltaZ;
      nx = 0;
      ny = 0;
      nz = -stepZ;
    }
    if (t > maxDistance) return null;
    if (world.isSolidWorld(ix, iy, iz)) {
      return VoxelHit(ix, iy, iz, nx, ny, nz);
    }
  }
}
