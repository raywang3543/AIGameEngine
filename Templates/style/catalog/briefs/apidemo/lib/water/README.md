# 水面演示

在 `apidemo` 根目录运行

```sh
flutter run -d macos --enable-flutter-gpu -t lib/water/main.dart
```

Web 版可用 `flutter run -d chrome -t lib/water/main.dart`。

右上角的开关可在白天和夜晚之间切换。

- `water_scene.dart` 搭建湖面、程序化山体和循环坠落的星星。
- `materials/water.fmat` 把平面反射投影到水面，再用两层移动噪声扭曲倒影。
- `splash.dart` 在每个落点绘制扩散的光环和带重力的水花。

项目的 build hook 会编译 `materials/` 中的材质。
