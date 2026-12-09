# JSON 游戏配置与资源登记

2D / 3D 共用 `GameConfig` Flutter 包。先在 `project/configs/` 创建或修改 JSON，保留相对子目录并复制到 `project/packages/GameConfig/assets/configs/`。游戏读取和发布使用插件内的副本。工具仅需要 Python 3.10+，无需额外 Python 包。

## 配置约定

- 每个文件的根是对象或数组；使用标准 JSON，不支持注释、重复键、NaN、Infinity。
- 文件与目录名只使用英文字母、数字、下划线和连字符，扩展名必须为 `.json`。同一路径不能仅大小写不同。
- 支持子目录，例如 `levels/first.json` 的配置名为 `levels/first`。
- 游戏自行验证必填字段、数值范围、记录 ID 和表间关联，通用加载器不隐式转换类型或解析引用。

例如先创建 `project/configs/game.json`，再复制到 `project/packages/GameConfig/assets/configs/game.json`。

```json
{
  "title": "我的游戏",
  "player": {"speed": 4.5, "lives": 3}
}
```

## 检查与资源声明

在仓库根运行：

```bash
python3 Skills/implement-game/scripts/prepare_config.py
python3 Skills/implement-game/scripts/prepare_config.py --project /path/to/flutter-workspace
```

先校验所有 JSON，再原子更新 `packages/GameConfig/pubspec.yaml` 中 CONFIG ASSETS 标记区，确保子目录也被 Flutter 打包。不会改写 JSON，不生成配置清单或类型代码。校验失败保留原有资源声明。删除配置文件后再次执行可以清理不再需要的子目录声明。

新增、删除文件或修改 JSON 后，先将变更同步到插件，再执行此脚本。在工程根运行 `flutter pub get` 并重新启动应用。已有文件的内容修改也需要重新运行或构建游戏；`reload()` 只重新读取当前运行包里的资源，不会监听磁盘或自动更新已发布网站。

```dart
import 'package:game_config/game_config.dart';

WidgetsFlutterBinding.ensureInitialized();
final config = GameConfig();
await config.load();
final game = config.object('game');
final title = game['title'] as String;
// 对象数组：config.records('levels')
// 任意对象或数组：config['game']
// 所有配置：config.data
```

名称来自 Flutter 自身的资源清单，无需手工维护索引。快照及所有嵌套集合只读；并发 load/reload 合并请求，重载全部成功后替换快照，失败保留上一份。文件不存在或顶层类型与 object/records 不符会报错。`GameConfig(loader: ..., files: ...)` 可接入自定义来源；`bundle:` 可指定 Flutter AssetBundle。

## 验证

在仓库根运行配置工具的回归测试：

```bash
python3 -B -m unittest discover -s Skills/implement-game/tests -p 'test_config.py'
```
