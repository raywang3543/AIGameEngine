# PlinkFX 程序化游戏音效工作台

`ThirdParty/PlinkFX` 用代码配方合成游戏音效，提供 JavaScript 播放库、中文网页工作台、Electron 桌面版、CLI 和 MCP 服务。当前目录版本为 0.3.0，音效目录收录 21 类、274 个音效，包括 UI 点击、拾取、跳跃、脚步和环境循环。项目将内置音效按 CC0 发布，代码采用 MIT。[中文项目说明](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/README.zh-CN.md) · [本地桌面版说明](#启动方式)

## 项目功能与作用

- **程序化合成。** 音效由 `layers` 配方定义，可编辑波形、频率、包络、滤波和效果。JavaScript 游戏可通过 Web Audio 运行时合成并播放，也可先导出标准素材供 Flutter、Unity、Godot 等引擎使用。
- **在工作台试听和调音。** 网页和桌面提供分类搜索、波形、四个固定变体与随机变体。可调整音高、时长、明亮度、混响和位深，再导出当前参数及变体对应的 WAV 或 OGG Vorbis。
- **批量导出与质量检查。** CLI 可导出单个 WAV、整个音效库或音效精灵表，并可测量时长、LUFS、峰值、真峰值、频谱重心和直流偏移。检查工具能提示截尾、削波、响度偏离等问题。[工作台实现](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/gallery/main.ts) · [CLI 实现](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/src/cli.ts)

## 启动方式

从源码构建工作台使用 **Node.js 22.12+** 和 npm。以下命令从 AIGameEngine 仓库根目录执行。

| 入口 | 命令与访问方式 |
| --- | --- |
| 本地网页 | `bash ThirdParty/PlinkFX/start-service.sh`。默认监听 `127.0.0.1:7003`，打开 `http://127.0.0.1:7003/`。脚本可接收其他端口，MCP 返回的网页链接仍以 7003 为默认入口。 |
| Electron 桌面 | `bash ThirdParty/PlinkFX/start-client.sh`。macOS 优先打开已有的本机架构应用包，否则构建。脚本可接收一个带引号的 `plinkfx-workbench://editor/#sound=...` 链接。 |
| 网页开发 | 在 `ThirdParty/PlinkFX` 内执行 `npm ci`、`npm run gallery:dev`，开发服务器固定监听 `127.0.0.1:7004`。 |
| CLI 与 MCP | 在项目目录执行 `npm ci`、`npm run build`，生成 `dist/cli.js`。运行 `node dist/cli.js --help` 查看命令。 |

[网页启动脚本](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/start-service.sh) · [桌面启动脚本](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/start-client.sh) · [构建命令](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/package.json)

## 使用方法

1. 在中文工作台搜索或按类别选择音效，点击试听。选择固定或随机变体，再调音高和时长等参数，查看波形并试听调整结果。
2. 点击 **导出 WAV** 或 **导出 OGG**。工作台以 48 kHz 合成当前音效。要接入 AIGameEngine 的 GameAudio，可将导出的 WAV 放进工作工程的 `GameAsset/assets/shared/audio/`，登记为 Flutter 资产后用 `SoundCue` 播放。 [GameAudio 的接入接口](../../Templates/project/packages/GameAudio/README.md)
3. 需要脚本化时，使用本地 CLI 查询目录、读取配方并渲染。下例假设已运行 `npm run build`。

```bash
cd ThirdParty/PlinkFX
node dist/cli.js list pickup
node dist/cli.js show coin
node dist/cli.js render coin --variant 0 -o ./coin.wav
node dist/cli.js measure ./coin.wav --json
```

## MCP 支持与调用方法

### 接入 MCP 客户端

在 `ThirdParty/PlinkFX` 构建后，通过 stdio 运行 `node dist/cli.js mcp`。工作台仅在需要打开可编辑链接时使用，目录、配方、渲染和测量都由 CLI/MCP 进程处理。下面是支持 `mcpServers` 格式的客户端配置示例，将路径换成实际的绝对路径。

```json
{
  "mcpServers": {
    "plinkfx": {
      "command": "node",
      "args": ["/path/to/AIGameEngine/ThirdParty/PlinkFX/dist/cli.js", "mcp"]
    }
  }
}
```

### 工具及参数

| 工具名 | 主要参数 | 行为 |
| --- | --- | --- |
| `list_sounds` | 可选 `category`、`query`、`limit`（默认 50）。 | 按目录分类和英文名称或描述搜索，返回 ID、分类、描述、时长与响度。 |
| `show_sound` | 必填 `name`，如 `coin`。 | 返回目录音效的完整合成配方。可复制 `sound` 对象后调整使用。 |
| `render_sound` | 必填 `sound`。可选 `path`、`rate`（默认 48000）、`variant`（0–3）、`png`。 | 在服务端本机写入单声道 16 位 WAV，返回文件路径和测量值。`png: true` 另存同名波形和频谱图。不传路径时写到系统临时目录。 |
| `measure_sound` | `sound` 或 `wav` 二选一。合成时可选 `variant`、`rate`。 | 测量响度、峰值、时长、频谱重心、直流偏移。传 `wav` 时使用文件自身采样率。 |
| `check_sound` | `sound` 或 `wav` 二选一。可选 `category`、`target`、`rate`。 | 检查起止爆音、直流偏移、截尾、削波与响度等问题。合成配方以四个固定变体验收，通过情况见结果的 `ok`。 |
| `create_editor_link` | 必填 `sound`。可选 `title`、`knobs`、`variant`（0–9999）。 | 返回本地网页 `url` 及桌面 `desktopUrl`。配方、旋钮和变体编码到 `#sound=` 片段，打开即载入。 |

`sound` 可传目录 ID 或带 `layers` 的配方对象。对于自定义文件，应读取内容后把对象交给工具。`knobs` 支持 `pitch`（−12 至 12 半音）、`length`（0.5 至 2 倍）、`tone`（−1 至 1）、`space`（0 至 0.6）、`crush`（3 至 16 位）。相对输出路径以 MCP 服务进程的工作目录为基准。[工具定义](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/src/mcp.ts) · [链接与旋钮参数](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/src/workbench-link.ts)

### 调用示例

客户端连接后用 `tools/list` 发现工具。把金币音效提高 5 个半音并缩短为 0.75 倍时，发送下列调用。打开返回的网页或桌面链接可试听并导出。需要直接生成 WAV 时，用 `render_sound` 传目录 ID 或修改后的配方对象，旋钮设置是工作台链接的参数。

```json
{
  "jsonrpc": "2.0",
  "id": 2,
  "method": "tools/call",
  "params": {
    "name": "create_editor_link",
    "arguments": {
      "sound": "coin",
      "title": "轻快金币",
      "knobs": {"pitch": 5, "length": 0.75},
      "variant": 0
    }
  }
}
```

## 内置音效清单

共 274 个音效，21 个分类。ID 使用目录的 `id` 字段，名字和分类沿用工作台的中文显示，描述保留目录原文。[音效目录](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/library/catalog.gen.json) · [工作台中文名称](https://github.com/raywang3543/PlinkFX/blob/f7c0878137a8812c10f28d831683351d4368c649/gallery/zh-cn.ts)

| ID | 名字 | 分类 | 描述 |
| --- | --- | --- | --- |
| `click` | 点击 | 界面 | Neutral button click |
| `clickSoft` | 轻柔点击 | 界面 | Rounded, quiet click for lists and tabs |
| `clickHard` | 硬质点击 | 界面 | Firm mechanical click |
| `tap` | 轻触 | 界面 | Bubbly tap, good for mobile |
| `hover` | 悬停 | 界面 | Faint tick when the cursor enters a button |
| `toggleOn` | 开启开关 | 界面 | Switch on: two rising notes |
| `toggleOff` | 关闭开关 | 界面 | Switch off: two falling notes |
| `confirm` | 确认 | 界面 | Bright major arpeggio, 'OK' |
| `cancel` | 取消 | 界面 | Soft descending 'back' |
| `error` | 错误 | 界面 | Two low buzzes, 'not allowed' |
| `deny` | 拒绝 | 界面 | Short dull thunk for disabled buttons |
| `notify` | 通知 | 界面 | Two-tone bell notification |
| `pop` | 弹出 | 界面 | Upward pop, for things appearing |
| `popDown` | 收起 | 界面 | Downward pop, for things disappearing |
| `swipe` | 滑动 | 界面 | Quick airy swipe between pages |
| `type` | 键入 | 界面 | Keyboard tick for text that types itself |
| `tick` | 轻响 | 界面 | Tiny tick for sliders and scroll steps |
| `menuOpen` | 打开菜单 | 界面 | Menu or panel slides open |
| `menuClose` | 关闭菜单 | 界面 | Menu or panel closes |
| `select` | 选中 | 界面 | Retro menu cursor move |
| `selectSoft` | 柔和选中 | 界面 | Gentle cursor move for modern menus |
| `message` | 收到消息 | 界面 | Chat message arrives |
| `plink` | 清脆提示 | 界面 | The plinkfx signature: one drop of sound |
| `dragStart` | 开始拖动 | 界面 | Pick up a draggable item: soft lift |
| `drop` | 放下 | 界面 | Drop it into a slot: soft settle |
| `success` | 操作成功 | 界面 | Task done: clean rising check-mark chime |
| `maximize` | 最大化 | 界面 | Window or card expands: rising whoosh-blip |
| `minimize` | 最小化 | 界面 | Window or card collapses: falling whoosh-blip |
| `question` | 提问提示 | 界面 | Dialog asks something: curious upward lilt |
| `messageSend` | 发送消息 | 界面 | Message sent: quick upward swoosh |
| `trash` | 删除 | 界面 | Delete / move to trash: crumple and drop |
| `pageTurn` | 翻页 | 界面 | Turn a book or tutorial page |
| `coin` | 金币 | 拾取 | The classic two-note coin, with a little shimmer |
| `coinSoft` | 柔和金币 | 拾取 | Rounder coin for cosy games |
| `coinDouble` | 双金币 | 拾取 | Two coins in quick succession |
| `coinBag` | 金币袋 | 拾取 | A handful of coins, a small payout |
| `gem` | 宝石 | 拾取 | Glassy bell for gems and crystals |
| `pickup` | 拾取 | 拾取 | Generic item pickup, quick rising notes |
| `pickupSoft` | 柔和拾取 | 拾取 | Soft pop-and-chime pickup |
| `pickupItem` | 拾取道具 | 拾取 | Grab an item: a short slide up |
| `key` | 钥匙 | 拾取 | Key pickup: metal jingle and a chime |
| `heart` | 爱心 | 拾取 | Health pickup, warm and friendly |
| `ammo` | 弹药 | 拾取 | Ammo or clip pickup: metallic clack |
| `kaChing` | 收款 | 拾取 | Cash register for shops and purchases |
| `xpOrb` | 经验球 | 拾取 | Experience orb, small and bright |
| `star` | 星星 | 拾取 | Collect a star: sparkling run upward |
| `ring` | 戒指 | 拾取 | Fast ring pickup, two-note bright chime |
| `potionDrink` | 饮用药水 | 拾取 | Drink a potion: three glugs and a sigh of sparkle |
| `eat` | 进食 | 拾取 | Eat food: two crunchy bites |
| `lootRare` | 稀有战利品 | 拾取 | Rare loot drops: shimmering beam and a chord |
| `equip` | 装备道具 | 拾取 | Equip gear: leather and buckle |
| `jump` | 跳跃 | 跳跃 | Platformer jump: square sweep up |
| `jumpSoft` | 轻柔跳跃 | 跳跃 | Gentle hop for cute characters |
| `jumpHigh` | 高跳 | 跳跃 | Big jump with a longer rise |
| `jumpDouble` | 二段跳 | 跳跃 | Second jump in mid-air, higher and airier |
| `jumpCartoon` | 卡通跳跃 | 跳跃 | Boingy cartoon jump with wobble |
| `hop` | 小跳 | 跳跃 | Tiny hop for small creatures |
| `land` | 落地 | 跳跃 | Landing on solid ground |
| `landHeavy` | 重重落地 | 跳跃 | Heavy landing with a thud |
| `spring` | 弹簧 | 跳跃 | Spring or trampoline boing |
| `wallJump` | 蹬墙跳 | 跳跃 | Push off a wall: scuff then rise |
| `slide` | 滑行 | 跳跃 | Slide along the ground |
| `fallWhistle` | 下坠哨音 | 跳跃 | Cartoon falling whistle |
| `hit` | 击中 | 打击 | Solid all-round hit: click, body, thump |
| `hitLight` | 轻击 | 打击 | Light jab or tap |
| `hitHeavy` | 重击 | 打击 | Heavy blow with crunch and low end |
| `punch` | 拳击 | 打击 | Cartoon punch, meaty |
| `slap` | 拍击 | 打击 | Flat slap |
| `hurt` | 受伤 | 打击 | Player takes damage: buzzy drop |
| `enemyHit` | 敌人受击 | 打击 | Enemy flinches: short high blip and smack |
| `enemyDie` | 敌人倒下 | 打击 | Enemy defeated: falling crushed tone |
| `swordHit` | 剑击 | 打击 | Blade hits armour |
| `block` | 格挡 | 打击 | Shield block: dull metal clank |
| `crit` | 暴击 | 打击 | Critical hit: impact plus a bright ring |
| `squish` | 挤压 | 打击 | Wet squish for slimes |
| `bonk` | 闷响敲击 | 打击 | Cartoon bonk on the head |
| `stomp` | 踩踏 | 打击 | Stomp on an enemy: squashy thump that springs up |
| `arrowHit` | 箭矢命中 | 打击 | Arrow thunks into wood |
| `kick` | 踢击 | 打击 | Kick: low thump with a cloth snap |
| `stab` | 刺击 | 打击 | Blade stab into flesh: short wet thrust |
| `swordClash` | 刀剑相撞 | 打击 | Two blades clash and ring |
| `swordDraw` | 拔剑 | 打击 | Unsheathe a sword: metallic scrape that rings out |
| `bodyFall` | 身体倒地 | 打击 | Body hits the floor |
| `explosion` | 爆炸 | 爆炸 | Mid-size explosion: crack, rumble, tail |
| `explosionSmall` | 小型爆炸 | 爆炸 | Small pop of an explosion, grenades, barrels |
| `explosionBig` | 大型爆炸 | 爆炸 | Huge blast with a long rolling tail |
| `explosionRetro` | 复古爆炸 | 爆炸 | 8-bit explosion, crunchy noise falling |
| `explosionDistant` | 远处爆炸 | 爆炸 | Far-off boom, muffled |
| `firework` | 烟花 | 爆炸 | Firework pop with crackle |
| `implosion` | 内爆 | 爆炸 | Reverse-feel suck-in then thump |
| `debris` | 碎片散落 | 爆炸 | Rubble and debris settling |
| `shockwave` | 冲击波 | 爆炸 | Energy shockwave, sci-fi |
| `bombFuse` | 炸弹引线 | 爆炸 | Lit fuse fizzing |
| `powerup` | 获得强化 | 强化 | Classic power-up: fast arpeggio climbing two octaves |
| `powerupRetro` | 复古强化 | 强化 | Rising warble, 8-bit style |
| `levelUp` | 升级 | 强化 | Level up: chord, sparkle and hold |
| `extraLife` | 额外生命 | 强化 | 1-up style six-note phrase |
| `shieldOn` | 开启护盾 | 强化 | Energy shield raises |
| `shieldOff` | 关闭护盾 | 强化 | Shield drops or breaks down |
| `speedUp` | 加速 | 强化 | Speed boost: fast whirring rise |
| `heal` | 恢复生命 | 强化 | Healing: soft rising chime with shimmer |
| `chargeUp` | 蓄力 | 强化 | Charging a shot, rising tension |
| `powerDown` | 能量消退 | 强化 | Lose a power: arpeggio falling |
| `unlock` | 解锁 | 强化 | New ability unlocked |
| `invincible` | 进入无敌状态 | 强化 | Invincibility: looping bright arpeggio |
| `laser` | 激光 | 射击 | Classic laser: fast square sweep down |
| `laserSoft` | 柔和激光 | 射击 | Rounder laser for cute shooters |
| `laserHeavy` | 重型激光 | 射击 | Thick laser cannon |
| `blaster` | 能量枪 | 射击 | Sci-fi blaster bolt |
| `zap` | 电击 | 射击 | Electric zap |
| `pew` | 轻型光弹 | 射击 | Tiny pew for bullet-hell spam |
| `gunshot` | 枪响 | 射击 | Pistol shot with room tail |
| `shotgun` | 霰弹枪 | 射击 | Shotgun blast, wide and heavy |
| `shootRetro` | 复古射击 | 射击 | 8-bit shot |
| `railgun` | 电磁炮 | 射击 | Charge whine, then a piercing shot |
| `ray` | 射线 | 射击 | Warbling ray gun |
| `plasma` | 等离子弹 | 射击 | Plasma ball launch |
| `missile` | 导弹 | 射击 | Rocket launch whoosh |
| `ricochet` | 跳弹 | 射击 | Bullet ricochet: sharp tick and a falling whine |
| `dryFire` | 空扣扳机 | 射击 | Empty gun: the hammer clicks, nothing fires |
| `reload` | 装填 | 射击 | Reload: two metal clicks |
| `bowTwang` | 弓弦弹响 | 射击 | Bowstring released |
| `machineGun` | 机枪 | 射击 | Automatic burst, five rounds |
| `shellCasing` | 弹壳落地 | 射击 | Brass shell casings tinkle on the floor |
| `flamethrower` | 火焰喷射 | 射击 | Flamethrower burst: roaring hiss |
| `grenadeLaunch` | 发射榴弹 | 射击 | Grenade launcher: hollow thoomp |
| `stepGrass` | 草地脚步 | 脚步 | Soft step on grass |
| `stepStone` | 石地脚步 | 脚步 | Hard sole on stone |
| `stepWood` | 木地板脚步 | 脚步 | Step on a wooden floor |
| `stepMetal` | 金属地面脚步 | 脚步 | Step on a metal grate |
| `stepSnow` | 雪地脚步 | 脚步 | Crunchy step in snow |
| `stepGravel` | 碎石脚步 | 脚步 | Step on loose gravel |
| `stepWater` | 水中脚步 | 脚步 | Splashy step in a puddle |
| `stepSand` | 沙地脚步 | 脚步 | Muffled step in sand |
| `stepRetro` | 复古脚步 | 脚步 | 8-bit footstep tick |
| `stepHeavy` | 沉重脚步 | 脚步 | Heavy creature stomp |
| `stepCarpet` | 地毯脚步 | 脚步 | Muffled step on carpet or rug |
| `stepMud` | 泥地脚步 | 脚步 | Squelchy step in mud |
| `sparkle` | 闪光 | 魔法 | Twinkling sparkle |
| `spellCast` | 施法 | 魔法 | Generic spell: swell and release |
| `fireball` | 火球 | 魔法 | Fireball whoosh with roar |
| `ice` | 寒冰 | 魔法 | Ice spell: crack and glassy ring |
| `teleport` | 传送 | 魔法 | Teleport: fast warble upward |
| `portal` | 传送门 | 魔法 | Portal opens: deep swirling hum |
| `lightning` | 闪电 | 魔法 | Lightning strike: crack and rumble |
| `curse` | 诅咒 | 魔法 | Dark curse: low detuned drone |
| `enchant` | 附魔 | 魔法 | Enchant an item: bells in a row |
| `dispel` | 驱散 | 魔法 | Dispel: shimmer that falls away |
| `summon` | 召唤 | 魔法 | Summon: rising chord from the deep |
| `magicMissile` | 魔法飞弹 | 魔法 | Homing magic bolt |
| `harp` | 竖琴 | 魔法 | Harp glissando up, for wishes and revelations |
| `alarm` | 警报 | 警报 | Two-tone alarm, loops cleanly if repeated |
| `beep` | 蜂鸣 | 警报 | Plain beep |
| `warning` | 警告 | 警报 | Warning: three urgent pulses |
| `lowHealth` | 生命值过低 | 警报 | Low health: soft double beep |
| `heartbeat` | 心跳 | 警报 | Heartbeat: lub-dub |
| `countdown` | 倒计时 | 警报 | Countdown tick: 3, 2, 1 |
| `countdownGo` | 倒计时结束 | 警报 | Countdown end: GO! |
| `siren` | 警笛 | 警报 | Siren sweep |
| `radarPing` | 雷达脉冲 | 警报 | Sonar ping |
| `questNew` | 新任务 | 警报 | New quest or objective |
| `buzzerWrong` | 答错提示 | 警报 | Quiz-show wrong-answer buzzer |
| `dingCorrect` | 答对提示 | 警报 | Quiz-show correct-answer ding-ding |
| `timerDone` | 计时结束 | 警报 | Kitchen timer done: rapid bell trill |
| `victory` | 胜利 | 提示音乐 | Victory fanfare |
| `levelComplete` | 通关 | 提示音乐 | Level complete: rising run and a held chord |
| `gameOver` | 游戏结束 | 提示音乐 | Game over: slow sad descent |
| `lose` | 失败 | 提示音乐 | Lost a round: wah-wah |
| `secretFound` | 发现秘密 | 提示音乐 | Secret found: rising mystery arpeggio |
| `achievement` | 达成成就 | 提示音乐 | Achievement unlocked |
| `puzzleSolved` | 解谜成功 | 提示音乐 | Puzzle solved: clear 'ta-da' |
| `checkpoint` | 检查点 | 提示音乐 | Checkpoint reached: three quick mallet notes and a bell |
| `roundStart` | 回合开始 | 提示音乐 | Round start stinger |
| `highscore` | 刷新最高分 | 提示音乐 | New high score: excited climbing fanfare |
| `bossIntro` | 首领登场 | 提示音乐 | Boss appears: ominous low brass hits |
| `doorOpen` | 开门 | 机关 | Creaky wooden door opening |
| `doorClose` | 关门 | 机关 | Door shuts with a thud |
| `doorHeavy` | 重型门 | 机关 | Heavy dungeon door slams |
| `lockOpen` | 打开锁 | 机关 | Lock clicks open |
| `locked` | 上锁提示 | 机关 | Door is locked: rattle |
| `chestOpen` | 打开宝箱 | 机关 | Treasure chest creaks open |
| `lever` | 拉动摇杆 | 机关 | Pull a lever: clunk |
| `button` | 机关按钮 | 机关 | Press a mechanical floor button |
| `ratchet` | 棘轮 | 机关 | Gear or crank turning |
| `machine` | 机器运转 | 机关 | Machine starts up and hums |
| `engineIdle` | 引擎怠速 | 环境 | Engine idling, seamless loop (play with rate for revs) |
| `forceField` | 力场 | 环境 | Force field or reactor hum, seamless loop |
| `whoosh` | 快速掠过 | 环境 | Medium whoosh for dashes and swings |
| `swing` | 挥动 | 环境 | Sword or stick swing |
| `dash` | 冲刺 | 环境 | Quick dash with a burst |
| `splash` | 水花 | 环境 | Something falls in water |
| `waterDrop` | 水滴 | 环境 | Single water drop |
| `bubble` | 气泡 | 环境 | Bubbles rising |
| `wind` | 风声 | 环境 | Gust of wind |
| `glassBreak` | 玻璃碎裂 | 环境 | Glass shatters |
| `thud` | 撞击闷响 | 环境 | Generic body or crate falling |
| `toss` | 抛掷 | 环境 | Throw something |
| `fireCrackle` | 火焰噼啪 | 环境 | Campfire crackle |
| `crateBreak` | 木箱破裂 | 环境 | Wooden crate smashes into planks |
| `potBreak` | 罐子破碎 | 环境 | Clay pot shatters (Zelda pots) |
| `metalClang` | 金属碰撞 | 环境 | Metal object or pipe hits the floor |
| `rockCrumble` | 岩石碎裂 | 环境 | Rocks and rubble crumble down |
| `ignite` | 点燃 | 环境 | Torch or fire ignites: whoomph |
| `batFlap` | 蝙蝠扑翼 | 生物 | Wings flapping past |
| `slimeBlob` | 史莱姆蠕动 | 生物 | Slime squelches and wobbles |
| `chirp` | 啁啾 | 生物 | Small critter chirp |
| `growlSmall` | 小兽低吼 | 生物 | Low growl of a small monster |
| `ghostMoan` | 幽灵哀鸣 | 生物 | Ghostly 'oooh' |
| `beeBuzz` | 蜜蜂嗡鸣 | 生物 | Buzzing insect flying by |
| `creatureHurt` | 生物受伤 | 生物 | Creature yelps when hit |
| `creatureDie` | 生物倒下 | 生物 | Creature's last cry, falling away |
| `voiceBabble` | 咿呀低语 | 生物 | Gibberish dialogue blips, like a character talking |
| `zombieGroan` | 僵尸呻吟 | 生物 | Zombie groan |
| `roar` | 咆哮 | 生物 | Big monster roar |
| `dogBark` | 狗叫 | 生物 | Dog barks twice |
| `catMeow` | 猫叫 | 生物 | Cat meows |
| `rainLoop` | 持续雨声 | 自然 | Steady rain, seamless loop |
| `windLoop` | 持续风声 | 自然 | Wind blowing with slow gusts, seamless loop |
| `thunderFar` | 远处雷声 | 自然 | Distant thunder rolling in |
| `rainDrop` | 雨滴 | 自然 | A raindrop on a leaf |
| `birdChirp` | 鸟鸣 | 自然 | Songbird, three quick chirps |
| `frogCroak` | 蛙鸣 | 自然 | Frog croak |
| `leafRustle` | 树叶沙沙 | 自然 | Leaves rustling in a bush |
| `stoneDrop` | 石子落下 | 自然 | Pebble drops and bounces once |
| `thunderCrack` | 雷鸣 | 自然 | Close lightning: sharp crack into a rolling boom |
| `oceanWave` | 海浪 | 自然 | A wave rolls in and washes back |
| `rainBurst` | 骤雨 | 自然 | Short rain shower patter (layer or loop it) |
| `diveSplash` | 入水水花 | 自然 | Dive into deep water: plunge and bubbles |
| `cardFlip` | 翻牌 | 卡牌 | Flip a card face up: quick papery snap |
| `cardDeal` | 发牌 | 卡牌 | Deal a card across the table: swish and slap |
| `cardPlace` | 放牌 | 卡牌 | Lay a card down on felt |
| `cardShuffle` | 洗牌 | 卡牌 | Riffle shuffle: a fast burst of card ticks |
| `chipStack` | 堆叠筹码 | 卡牌 | Poker chips clack onto a stack |
| `diceRoll` | 掷骰子 | 卡牌 | Dice tumble across a table and settle |
| `slotSpin` | 转动转轴 | 卡牌 | Slot reels spinning: fast ratchet ticks |
| `slotStop` | 转轴停止 | 卡牌 | A reel locks into place: clunk and ding |
| `jackpot` | 赢得大奖 | 卡牌 | Jackpot: bell flurry over a rising arpeggio |
| `engineStart` | 启动引擎 | 载具 | Engine cranks, catches and idles |
| `engineRev` | 引擎轰鸣 | 载具 | Throttle blip: engine revs up and falls back |
| `tireScreech` | 轮胎尖啸 | 载具 | Tyres squeal on a hard turn or brake |
| `carCrash` | 撞车 | 载具 | Car crash: metal crunch, glass and debris |
| `carHorn` | 汽车喇叭 | 载具 | Two-tone car horn honk |
| `boost` | 车辆助推 | 载具 | Nitro / turbo boost: whoosh with a rising jet whine |
| `raceLight` | 发车信号 | 载具 | Start-light beep (ready, set): play three times then countdown-go |
| `jumpscare` | 突然惊吓 | 恐怖 | Jump scare: screeching sting with a sub hit |
| `dreadDrone` | 阴森低鸣 | 恐怖 | Rising dread: detuned low drone that swells |
| `whisper` | 耳语 | 恐怖 | Breathy unintelligible whisper |
| `horrorSting` | 惊悚重音 | 恐怖 | Dissonant orchestral-style stab for a reveal |
| `chainsRattle` | 铁链摇响 | 恐怖 | Chains clink and drag |
| `staticBurst` | 电流杂音 | 恐怖 | TV / radio static burst, for haunted screens |
| `musicBox` | 八音盒 | 恐怖 | Creepy music-box phrase, slightly detuned |
| `axeChop` | 斧头劈砍 | 农耕与制作 | Axe bites into a log |
| `treeFall` | 树木倒下 | 农耕与制作 | Tree creaks, topples and crashes down |
| `pickaxeMine` | 镐采矿石 | 农耕与制作 | Pickaxe strikes rock |
| `dig` | 挖掘 | 农耕与制作 | Shovel into soil |
| `plantSeed` | 播种 | 农耕与制作 | Pop a seed into the ground: soft pat and sprout chime |
| `wateringCan` | 浇水 | 农耕与制作 | Watering can pours over the soil |
| `harvest` | 收获 | 农耕与制作 | Pull up a crop: rustle, pluck and a happy pop |
| `fishingCast` | 抛竿 | 农耕与制作 | Cast a line: rod whip, reel whirr and a plop |
| `fishBite` | 鱼咬钩 | 农耕与制作 | Bobber dips: something is biting! |
| `computerBeep` | 电脑提示 | 科幻与科技 | Terminal data chirps: a burst of random blips |
| `scan` | 扫描 | 科幻与科技 | Scanner sweep: rising filtered tone with a ping |
| `accessGranted` | 允许访问 | 科幻与科技 | Keycard accepted: two bright beeps |
| `accessDenied` | 禁止访问 | 科幻与科技 | Keycard rejected: low double buzz with a crackle |
| `doorSlide` | 滑门 | 科幻与科技 | Sci-fi door slides open with a hiss |
| `robotChatter` | 机器人交谈 | 科幻与科技 | Cute robot beeps and boops |
| `shutdown` | 关机 | 科幻与科技 | System shutdown: whine falls and cuts |
| `glitch` | 电子故障 | 科幻与科技 | Digital glitch: stuttering crushed burst |
| `swap` | 交换 | 益智 | Swap two tiles: quick two-way swish |
| `match` | 匹配 | 益智 | Three in a row: bright glassy pop |
| `comboChain` | 连续组合 | 益智 | Cascade combo: each step a little higher (pitch it per chain) |
| `lineClear` | 消除一行 | 益智 | Clear a row: zipper sweep and a chime |
| `pieceLock` | 方块落定 | 益智 | Falling piece locks in place: tight thunk |
| `merge` | 合并 | 益智 | Two items merge into a bigger one: whoomp and sparkle |
