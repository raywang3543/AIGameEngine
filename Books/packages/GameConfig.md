# GameConfig 游戏配置插件

GameConfig 从 Flutter 资源包加载手写 JSON，为 2D 和 3D 游戏提供一份可重复读取的只读配置快照。包名为 `game_config`。游戏可以用它读取通用参数、关卡表、角色表等数据，字段类型、数值范围和表间引用由游戏校验。[包内说明](../../Templates/project/packages/GameConfig/README.md) · [配置工具说明](../../Skills/implement-game/references/config.md)

## 详细功能

- **发现打包的配置。** 默认从 Flutter `AssetManifest` 枚举 `packages/game_config/assets/configs/` 下的 `.json`，使用相对路径去扩展名作为配置名。例如 `levels/first.json` 对应 `levels/first`。名称各段仅允许英文字母、数字、下划线和连字符，重复检查忽略大小写。
- **一次加载，整体生效。** 校验所有名称后并发读取，单个文件的根须为对象或数组。快照及所有嵌套对象和数组均只读。所有文件读取、解析和校验成功后，才替换当前快照。重载失败时，已有快照仍可读取。
- **支持自定义来源。** 默认使用 `rootBundle`。可传入其他 `AssetBundle`，也可注入文件列表函数与 JSON 值加载函数。自定义加载器返回已解码的对象或数组，嵌套值遵循 JSON 类型，数字必须有限。
- **生成资源声明。** 配置文件放在生成工程的 `packages/GameConfig/assets/configs/`。仓库工具 `python3 Skills/implement-game/scripts/prepare_config.py --project <Flutter 工程路径>` 检查 JSON，并更新包清单内的 `CONFIG ASSETS` 区。脚本还检查重复 JSON 键。更新配置后需重新构建或运行应用，使新文件进入资源包。`reload()` 重新读取当前资源包中的配置。[加载源码](../../Templates/project/packages/GameConfig/lib/src/game_config.dart) · [打包脚本](../../Skills/implement-game/scripts/prepare_config.py)

## 公开 API

导入 `package:game_config/game_config.dart`。

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `ConfigFileLister` | `Future<List<String>> Function()` | 提供全部配置名，返回值使用去掉扩展名的相对路径。 |
| `ConfigJsonLoader` | `Future<Object?> Function(String name)` | 根据配置名返回已解码的 JSON 根值。 |
| `GameConfig` | `GameConfig({ConfigJsonLoader? loader, ConfigFileLister? files, AssetBundle? bundle})` | 创建配置容器。未覆盖的读取或枚举入口使用 `bundle`，省略 bundle 时用 `rootBundle`。 |
| `GameConfig` | `Future<void> load()`、`Future<void> reload()` | `load()` 在已有快照时直接完成。首次加载和并发重载复用正在进行的读取。需要刷新时显式调用 `reload()`。 |
| `GameConfig` | `bool isLoaded`、`Map<String, Object?> data` | 查询是否完成过成功加载，或取整份快照。首次成功前读 `data` 会抛出 `StateError`。 |
| `GameConfig` | `Object? operator [](String name)` | 取对应配置的根对象或数组。配置名缺失时抛出 `StateError`。 |
| `GameConfig` | `Map<String, Object?> object(String name)` | 读取对象配置。根值类型不符时抛出 `FormatException`。 |
| `GameConfig` | `List<Map<String, Object?>> records(String name)` | 读取对象数组。根值须为数组，且每一项都须为对象。类型不符时报 `FormatException`。 |

## 接入示例

在 Flutter 应用初始化后读取已打包的 `game.json` 和 `levels/index.json`。

```dart
import 'package:flutter/widgets.dart';
import 'package:game_config/game_config.dart';

Future<void> readGameConfig() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = GameConfig();
  await config.load();

  final game = config.object('game');
  final levels = config.records('levels/index');
  debugPrint('${game['title']} · ${levels.length} 个关卡');
}
```

## 目录结构图

```text
Templates/project/packages/GameConfig/
├── README.md
├── analysis_options.yaml
├── assets/
│   └── configs/
│       └── .gitkeep
├── lib/
│   ├── game_config.dart
│   └── src/
│       └── game_config.dart
└── pubspec.yaml
```
