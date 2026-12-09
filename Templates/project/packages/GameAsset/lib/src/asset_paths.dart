/// The resource directories copied into every game.
enum AssetCategory {
  sharedImage('shared/images', isImage: true),
  audio('shared/audio'),
  font('shared/fonts'),
  sprite('2d/sprites', isImage: true),
  atlas('2d/atlases', isImage: true),
  animation2d('2d/animations'),
  shader2d('2d/shaders'),
  model3d('3d/models'),
  texture3d('3d/textures', isImage: true),
  material3d('3d/materials');

  const AssetCategory(this.directory, {this.isImage = false});

  final String directory;

  /// Whether this directory can contain image files.
  final bool isImage;
}

/// A resource declared in the GameAsset package.
final class AssetRef {
  AssetRef(this.category, this.relativePath) {
    _validateRelativePath(relativePath);
  }

  static const packageName = 'game_asset';
  final AssetCategory category;
  final String relativePath;

  String get packagePath => 'assets/${category.directory}/$relativePath';
  String get bundleKey => 'packages/$packageName/$packagePath';

  static final _scheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');
  static final _control = RegExp(r'[\x00-\x1f\x7f]');

  static void _validateRelativePath(String path) {
    if (path.contains(r'\') ||
        _scheme.hasMatch(path) ||
        _control.hasMatch(path) ||
        path
            .split('/')
            .any(
              (part) =>
                  part.trim().isEmpty ||
                  part == '.' ||
                  part == '..' ||
                  part == '.gitkeep',
            )) {
      throw ArgumentError.value(path, 'relativePath', 'Invalid asset path');
    }
  }
}
