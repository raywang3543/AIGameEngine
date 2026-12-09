# GameAudio 音乐与音效插件

GameAudio 管理一局游戏的背景音乐、短音效、混音设置与音源缓存。包名为 `game_audio`，依赖 Flutter、GameAsset 和 `flutter_soloud`。Flame、Flutter Scene 和 Flutter HUD 可以共用一个会话。

## 详细功能

### 播放与混音

- **背景音乐。** 管理一条逻辑音乐轨，目录声明默认循环。可暂停并保留进度、恢复、停止或从头播放。切换成功后才将新曲设为当前曲，可用 `crossfade` 同时淡出旧曲并淡入新曲。连续换曲会先清理上次正在退场的曲目。
- **短音效。** 同一音源可以重叠播放，各实例有独立句柄。默认最多 16 路音效，背景音乐独立。满额时，新请求在音源加载完成后与当前最低优先级比较，满足条件则替换该优先级中最早启动的音效，优先级不足则返回 `null`。
- **音量。** 有主、音乐、音效三个音量及各自的静音开关。实际音量受主音量、类别音量、cue 增益以及相应的单次增益或淡化系数影响。修改混音会更新在播实例，也会应用于后续播放。静音保留音量设置值，应用可自行持久化设置。

### 音源格式与缓存

SoLoud 直接解码 GameAsset 中的 MP3、PCM WAV 等音频文件。新制背景音乐默认使用 `audio-make` 导出的 MP3。`MusicCue.loop` 控制整段音乐是否循环。迁移已有项目时，将旧 `.json` 乐谱替换为 MP3 或 WAV，在 GameAsset 登记新文件，并用目录 ID 播放。 [audio-make 技能](../../Skills/audio-make/SKILL.md)

用 `AudioCatalog` 中的字符串 ID 播放、预加载或卸载音源。缓存按底层资源键共享，多个 ID 引用同一音频文件时只需加载一次。失败条目可重试。`unload()` 标记某个资源待释放，仍在使用时延后到最后一个使用者退出。 [播放控制源码](../../Templates/project/packages/GameAudio/lib/src/game_audio.dart) · [缓存源码](../../Templates/project/packages/GameAudio/lib/src/audio_source_cache.dart)

### 启用音频与会话生命周期

应用先调用 `initialize()`，再调用 `enableOutput()`。Web 应在真实点击或触摸回调内调用后者，由后端启动设备并确认音频引擎时钟前进。输出尚未就绪或会话挂起时，新播放请求会报错。挂起停止正在播放的音效并暂停 BGM，恢复时可续播此前正在播放的曲目。若输出再次需要手势，成功启用后才继续播放。应用退出时等待异步释放。[SoLoud 后端源码](../../Templates/project/packages/GameAudio/lib/src/backend/soloud_backend.dart)

## 公开 API

导入 `package:game_audio/game_audio.dart`。资源声明同时使用 `package:game_asset/game_asset.dart` 的 `AssetRef` 和 `AssetCategory`。[公开入口源码](../../Templates/project/packages/GameAudio/lib/game_audio.dart)

### 资源与混音模型

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `MusicCue` | `MusicCue(AssetRef asset, {bool loop = true, double gain = 1})`、`asset`、`loop`、`gain` | 声明音乐及循环方式。 |
| `SoundCue` | `SoundCue(AssetRef asset, {double gain = 1, int priority = 50})`、`asset`、`gain`、`priority` | 声明短音效。优先级为 0–100，音量与增益为有限的 0–1。 |
| `AudioCatalog` | `AudioCatalog({Map<String, MusicCue> music = const {}, Map<String, SoundCue> sounds = const {}})`、`music`、`sounds` | 建立只读资源目录。ID 非空、无首尾空白，且两组之间唯一。 |
| `AudioCatalog` | `musicFor(String id)`、`soundFor(String id)`、`assetFor(String id)` | 按 ID 查询对应声明或资源。未知 ID 抛出 `ArgumentError`。 |
| `AudioMix` | `const AudioMix({master = 1, music = 1, sfx = 1, masterMuted = false, musicMuted = false, sfxMuted = false})`、同名属性、`copyWith(...)` | 表示不可变混音设置。复制设置时可单独修改某一通道。 |
| `AudioMix` | `validate()`、`musicLevel`、`soundLevel` | 校验三段音量为有限的 0–1，读取已应用主音量及静音后的音乐或音效系数。 |

### 会话与播放

| 成员 | 用途 |
| --- | --- |
| `GameAudio({required AudioCatalog catalog, int maxVoices = 16, AudioMix initialMix = const AudioMix()})`、`catalog`、`maxVoices` | 创建会话，音效并发上限必须为正整数。源码另提供带 `@visibleForTesting` 的 `GameAudio.withBackend(...)`，用于注入测试后端。 |
| `Future<void> initialize()`、`Future<void> enableOutput()` | 初始化并启用音频。并发初始化合并，初始化失败后可重试。启用成功后可以播放和预加载。 |
| `Future<void> preload(Iterable<String> ids)`、`Future<void> unload(String id)` | 按目录 ID 预加载音源或请求释放缓存。 |
| `Future<MusicPlayResult> playMusic(String id, {Duration crossfade = Duration.zero, bool restart = false})` | 启动、换曲或重播。淡化时长须非负。相同曲目默认保留原进度及暂停状态。 |
| `Future<void> pauseMusic()`、`resumeMusic()`、`stopMusic()` | 保留位置暂停、从当前位置恢复或清空曲目。 |
| `Future<SoundPlayback?> playSound(String id, {double gain = 1, int? priority})`、`Future<void> stopAllSounds()` | 播放一次音效或停止全部音效。单次 `gain` 乘以目录增益，`priority` 可覆盖默认值。 |
| `Future<void> setMix(AudioMix mix)`、`AudioSnapshot snapshot`、`Stream<AudioSnapshot> changes` | 应用混音设置，读取当前快照或订阅后续状态变化。 |
| `Future<void> suspend()`、`resume()`、`dispose()` | 处理前后台及会话关闭。释放取消待处理命令、结束在播音效、释放音源并关闭状态流。重复释放返回同一 Future。 |
| `SoundPlayback.cueId`、`Future<SoundEndReason> done`、`Future<void> stop()` | 单个音效句柄。可单独停止，`done` 在结束时完成一次。 |

### 状态与错误

| 类型 | 成员和含义 |
| --- | --- |
| `AudioSnapshot` | `const AudioSnapshot(mix, output, isSuspended, musicId, musicState)` 及同名只读字段。无当前曲目时 `musicId` 为 `null`。 |
| `AudioOutputState` | `uninitialized`、`initializing`、`needsGesture`、`ready`、`disposed`。输出状态与 `isSuspended` 独立。 |
| `MusicState` | `idle`、`playing`、`paused`、`failed`。 |
| `MusicPlayResult` | `started` 已启动，`unchanged` 沿用当前曲目，`superseded` 请求被后续操作取代。 |
| `SoundEndReason` | `completed` 自然结束，`stopped` 主动停止，`replaced` 被新音效替换，`interrupted` 被挂起打断，另有 `disposed` 和 `failed`。 |
| `AudioException`、`AudioErrorCode` | `const AudioException(code, {cueId, cause})` 及同名字段。错误码为 `initializationFailed`、`needsGesture`、`suspended`、`assetLoadFailed`、`playbackFailed`、`cancelled`。调用顺序或参数不符合约定时可出现 `StateError` 或 `ArgumentError`。 |

## 接入示例

先在生成工程添加 GameAudio、GameAsset 的本地依赖。将成品放到 `project/packages/GameAsset/assets/shared/audio/`，在 GameAsset 的 `flutter.assets` 登记对应文件或目录。Flutter Web 的 `web/index.html` 应在 Flutter 启动脚本前载入 SoLoud 的 `assets/packages/flutter_soloud/web/init_soloud.js`。 [包内接入说明](../../Templates/project/packages/GameAudio/README.md)

```dart
import 'package:game_asset/game_asset.dart';
import 'package:game_audio/game_audio.dart';

final audio = GameAudio(
  catalog: AudioCatalog(
    music: {'menu': MusicCue(AssetRef(AssetCategory.audio, 'music/menu.mp3'))},
    sounds: {'jump': SoundCue(AssetRef(AssetCategory.audio, 'sfx/jump.wav'))},
  ),
);

Future<void> setupAudio() => audio.initialize();

Future<void> onEnableAudioPressed() async {
  await audio.enableOutput();
  await audio.preload(['jump']);
  await audio.playMusic('menu');
}

Future<SoundPlayback?> onJump() => audio.playSound('jump');
```

## 目录结构图

```text
Templates/project/packages/GameAudio/
├── .gitignore
├── README.md
├── analysis_options.yaml
├── lib/
│   ├── game_audio.dart
│   └── src/
│       ├── audio_catalog.dart
│       ├── audio_source_cache.dart
│       ├── audio_state.dart
│       ├── backend/
│       │   ├── backend.dart
│       │   └── soloud_backend.dart
│       └── game_audio.dart
├── pubspec.yaml
└── test/
    ├── audio_catalog_test.dart
    └── audio_source_cache_test.dart
```
