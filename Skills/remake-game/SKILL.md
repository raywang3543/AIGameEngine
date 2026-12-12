---
name: remake-game
description: 按原作的 gameId 从 Templates/product 恢复完整游戏工程到仓库根目录的 project/。
---

# 重做游戏

使用用户给出的原作 `gameId`。游戏库「重做」按钮生成的提示词中也有这个 ID。在仓库根目录运行：

```sh
python3 Skills/remake-game/scripts/remake_game.py <gameId>
```

脚本按 `Templates/product/index.json` 中的 `gameId → 游戏目录名` 映射复制整个归档，保留原目录结构。复制成功后，用副本替换根目录的 `project/`。如果旧 `project/` 是符号链接，只移除链接本身。

脚本成功退出后，报告原作 ID、归档路径和工作工程路径。将工作副本和本次改版要求交给 [plan-game](../plan-game/SKILL.md)。在交付重做规划前，按[重做游戏时更新效果图](../plan-game/references/art-references.md#重做游戏时更新效果图)生成新版参考、替换引用并清理停用图。

脚本失败时，报告具体错误。遇到 ID 未登记或源码缺失时，指出缺少的记录或目录。
