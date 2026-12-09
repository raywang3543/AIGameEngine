# GameConfig

独立 Flutter 配置包，包名 `game_config`。游戏直接使用手写 JSON，通过 workspace 接入 `project/game/`，引擎不依赖此包。

- `assets/configs/`：直接创建、编辑的 JSON 配置文件，可包含子目录；模板默认没有业务配置。
- `lib/src/game_config.dart`：从 Flutter 资源清单发现 JSON、并发加载、只读快照与失败恢复。
- `test/`：资源加载、类型检查、并发、嵌套只读与重载失败恢复测试。

```dart
import 'package:game_config/game_config.dart';

WidgetsFlutterBinding.ensureInitialized();
final config = GameConfig();
await config.load();
// game.json 为对象时：
// final game = config.object('game');
// final speed = (game['speed'] as num).toDouble();
// levels.json 为对象数组时：
// final levels = config.records('levels');
```

文件根必须为对象或数组，配置名为相对路径去掉 `.json`。`config.data` 读取完整快照，`config[name]` 读取任意配置。游戏通过自己的 Dart 代码验证业务字段、范围、ID 和关联；不生成业务类型。

直接编辑本工程的 JSON 后，从仓库根执行 `python3 Skills/implement-game/scripts/prepare_config.py --project project`，校验内容并同步 pubspec 的 CONFIG ASSETS 资源区，然后 `flutter pub get` 并重新运行游戏。JSON 不会被工具覆盖。修改模板只影响以后创建的工程。

`reload()` 全部成功后替换只读快照，失败保留上一份；它读取当前运行包的 JSON，不监听磁盘或更新已发布资源。支持 `GameConfig(loader: ..., files: ...)` 自定义来源或 `bundle:` 自定义资源包。
