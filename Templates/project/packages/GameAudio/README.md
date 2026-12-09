# GameAudio

Flutter 跨平台音乐和音效播放器。一个游戏会话创建一个 `GameAudio` 实例，Flame、Flutter Scene 和 HUD 可以共享。Web、Android、iOS、macOS、Windows 和 Linux 共用 `flutter_soloud` 播放后端，由 SoLoud 解码 MP3、PCM WAV 等音频文件。

## 接入

在应用的 `pubspec.yaml` 中为 `game_audio` 和 `game_asset` 添加本地路径依赖。将音频文件放在 GameAsset 的 `assets/shared/audio/` 下，在 **GameAsset** 的 `flutter.assets` 登记对应文件或目录。模板的 Web 入口已包含 SoLoud 的加载脚本。如果接入其他 Flutter Web 应用，请在其 `web/index.html` 的 Flutter 启动脚本前加入以下标签。相对路径随页面的 base href 解析，SoLoud 的 JS 和 WASM 资源由 Flutter 打包。

```html
<script src="assets/packages/flutter_soloud/web/init_soloud.js" defer></script>
```

```dart
import 'package:game_asset/game_asset.dart';
import 'package:game_audio/game_audio.dart';

final audio = GameAudio(
  catalog: AudioCatalog(
    music: {
      'menu': MusicCue(AssetRef(AssetCategory.audio, 'music/menu.mp3')),
      'level': MusicCue(AssetRef(AssetCategory.audio, 'music/level.mp3')),
    },
    sounds: {'jump': SoundCue(AssetRef(AssetCategory.audio, 'sfx/jump.wav'))},
  ),
);

Future<void> enterGame() async {
  await audio.initialize();
}

// 绑定到真实点击或触摸。先启用声音，再加载素材。
Future<void> onEnablePressed() async {
  await audio.enableOutput();
  await audio.preload(['level', 'jump']);
  await audio.playMusic('level');
}

Future<MusicPlayResult> onMenu() =>
    audio.playMusic('menu', crossfade: const Duration(milliseconds: 300));

Future<SoundPlayback?> onJump() => audio.playSound('jump', gain: 0.8);
```

- 音乐默认整段循环。`pauseMusic()` 保留位置，`resumeMusic()` 续播，`playMusic('level', restart: true)` 从头播放。`playSound('jump')` 返回的句柄支持 `stop()` 和 `done`。
- `setMix(audio.snapshot.mix.copyWith(music: 0.5))` 同时作用于正在播放和后续的实例。用 `changes` 更新 HUD。
- 同一音频文件按资源键共享缓存。关卡结束后可 `await audio.unload('level')`，最后一个使用者结束时释放。资源缺失或解码失败以 `AudioException` 报告，修复资源后可重试。
- 宿主通过 `WidgetsBindingObserver` 或 `AppLifecycleListener` 在进入后台时转发 `suspend()`，回前台时转发 `resume()`。若快照显示 `needsGesture`，在下一次点击中调用 `enableOutput()`。退出会话时取消订阅并等待 `dispose()`。
- `maxVoices` 默认 16，只限制音效。达到上限时按优先级、再按开始顺序替换，优先级过低返回 `null`。

Web 环境运行包测试可用 `flutter test --platform chrome`。播放 API 见 [GameAudio 说明](../../../../Books/packages/GameAudio.md)。
