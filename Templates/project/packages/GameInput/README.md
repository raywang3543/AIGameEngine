# GameInput

游戏声明动作，设备写入来源，宿主在每次引擎更新开始时发布一份不可变的 `InputFrame`。核心接口由 `package:game_input/game_input.dart` 导出。使用 Flutter 键盘或虚拟控件时导入 `package:game_input/game_input_flutter.dart`，其中也包含核心接口。

```dart
final jump = ButtonAction('jump');
final touchJump = InputControl(DeviceKind.touch, ControlKind.button, 'jump');
final controller = InputController([
  ActionMap('Gameplay', [jump], [
    InputBinding.button(jump, KeyboardInput.logical(LogicalKeyboardKey.space)),
    InputBinding.button(jump, touchJump),
    InputBinding.button(jump,
        InputControl(DeviceKind.gamepad, ControlKind.button, 'south')),
  ]),
], 'Gameplay');
final pad = createGamepadAdapter(controller);
```

将 `controller`、`pad` 作为 `inputController`、`gamepadAdapter` 传给应用层的 2D `InputFlameGame` 或 3D `InputSceneHost`。将同一个控制器传给 HUD，例如 `VirtualButton(controller: controller, id: 'hud.jump', control: touchJump, child: ...)`。Flame 组件通过 `inputFrame.button(jump)` 读取当前帧，3D 使用 `onInputFrame(frame, dt)`。同一快照可以供多个读者反复读取。会话结束时由应用释放自己创建的适配器和控制器。

| 读取 | 语义 |
| --- | --- |
| `button(action)` | `held` 为所有来源的合并状态。`pressCount` 和 `releaseCount` 记录自上一帧起的整体变化次数，包括落在两帧之间的完整点击。 |
| `axis(action)` | 值域为 `[-1, 1]`。数字方向由正向减负向得到。扳机可用 `axisButton` 声明按下和释放阈值。 |
| `vector(action)` | 向右和向上为正。向量限制在单位圆内，模拟输入保留力度。多个连续绑定选处理后幅度最大者，平局依次使用绑定声明顺序和来源注册顺序。 |

映射内绑定引用原动作对象。控制器内的映射 ID 和动作 ID 分别唯一。来源用独立 ID 注册，`clear()` 清空贡献，`close()` 允许 ID 再用。切换映射时丢弃待发布的边沿，已按住的控件须归中后才能再次触发。宿主在游戏失焦、后台或暂停时挂起输入；可操作菜单通过 `activateMap()` 切换映射并保留帧循环。

Web 标准手柄提供 `leftStick`、`rightStick` 两个向量，`leftTrigger`、`rightTrigger` 两个标量。按钮路径为 `south`、`east`、`west`、`north`、`leftShoulder`、`rightShoulder`、`leftTrigger`、`rightTrigger`、`select`、`start`、`leftThumb`、`rightThumb`、`dpadUp`、`dpadDown`、`dpadLeft`、`dpadRight`、`home`。同名的扳机按钮和标量由 `ControlKind` 区分。非标准手柄仅登记连接。首采样和复位后的采样会屏蔽仍偏离中立的控件。
