/// Integer chunk coordinate in the 3D chunk grid (each step is one chunk, not
/// one block). World layout is 3D 16^3 sections per the design plan.
class ChunkPos {
  const ChunkPos(this.x, this.y, this.z);

  final int x;
  final int y;
  final int z;

  ChunkPos offset(int dx, int dy, int dz) => ChunkPos(x + dx, y + dy, z + dz);

  @override
  bool operator ==(Object other) =>
      other is ChunkPos && other.x == x && other.y == y && other.z == z;

  @override
  int get hashCode => Object.hash(x, y, z);

  @override
  String toString() => 'ChunkPos($x, $y, $z)';
}
