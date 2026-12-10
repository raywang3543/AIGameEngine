# 花だより通り

在 `apidemo` 根目录运行

```sh
flutter run -d macos --enable-flutter-gpu -t lib/sakuraCrossing/main.dart
```

WASD 或方向键移动，拖动画面转向，按 R 返回起点。滚轮和右下角的箭头也可以前后移动。

按 O 对比屏幕空间描边的开关效果，按 G 对比调色的开关效果。

## 源码复用

运行时直接使用 Sakura Crossing Flutter 移植版的 `lib/engine/post.dart`、`shaders/ink.frag` 和 `assets/toon_opaque.fmat`。描边取自线性深度的二阶差分，描边和调色在色调映射前执行。

平面街道的光照从原项目 `lib/engine/rig.dart` 适配，保留暖主光、冷补光、反弹光和半球环境光。天空在原项目 `assets/sakura_sky.fmat` 的渐变上加入程序云。店面将原项目 `lib/world/shops.dart` 中通用的内凹入口、窗框、玻璃与卷帘几何接到本演示的网格批次中。

街道布局、店名和陈设使用本演示的数据。复用源码的 MIT 许可及版权声明见 [LICENSE](LICENSE)。
