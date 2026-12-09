# GameInput 游戏输入插件

GameInput 将键盘、触屏和 Web 手柄的设备状态转换为游戏动作。包名为 `game_input`。Flame、Flutter Scene 和 Flutter HUD 可以共用同一个控制器，由游戏决定动作如何驱动移动、跳跃、镜头和菜单。[开发计划](../game-input/development-plan.md) · [包内说明](../../Templates/project/packages/GameInput/README.md)

## 详细功能

- **动作和场景模式。** 支持按钮、标量轴和二维向量三类动作。可声明多组 `ActionMap`，例如玩法和菜单，每次激活一组。映射 ID 在控制器内唯一，动作 ID 在该控制器的所有映射中唯一。绑定和读帧使用原先声明的动作实例。
- **合并多个设备来源。** 按钮在任一有效来源按住时保持 `held`，只有总状态变化才累加按下或释放次数。连续值选处理后幅度最大的结果，同幅度依次按绑定声明顺序、来源注册顺序决胜。数字组合在同一个来源内计算，相反方向抵消，斜向限幅到单位圆。二维坐标以向右和向上为正。
- **死区、反向与滞回。** 标量死区作用于绝对值，向量使用径向死区。幅度小于或等于死区时输出零，其余区间重新映射至单位范围。可反转指定轴，或通过不同的按下与释放阈值把扳机轴转为按钮。
- **按帧读取边沿。** 输入写入时更新聚合状态，宿主调用 `publishFrame()` 固化快照并清空本次的边沿计数。同一帧内按下再释放仍可读到两个边沿。旧快照可重复读取。切图或挂起会清空待发布状态和边沿，仍非中立的控件通常需要先回到中立。键盘挂起会清空已按状态，以处理失焦期间丢失的抬键事件。
- **接入多种设备。** 键盘适配器区分物理键位和逻辑键，忽略重复和合成事件产生的状态写入。虚拟按钮和摇杆各自跟踪一个触点，支持双指同时操作，抬起、取消、禁用或卸载后释放当前输入。Web 手柄在 `poll()` 时读取浏览器设备，支持 `standard` 映射、热插拔和非中立初始基线抑制。非标准手柄可使状态显示为 `connected`，其输入不会进入动作。原生条件实现报告 `unsupported`。[当前输入验收与设备范围](../game-input/acceptance.md)

## 公开 API

核心入口为 `package:game_input/game_input.dart`。Flutter 应用也可导入 `package:game_input/game_input_flutter.dart`，它同时导出核心和 Flutter 控件。

### 动作、控件与绑定

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `InputAction`、`ButtonAction`、`AxisAction`、`VectorAction` | 具体类型通过各自的 `(String id)` 构造，基类提供 `id`。 | 定义按钮、标量或二维游戏动作。 |
| `ActionMap` | `ActionMap(String id, Iterable<InputAction> actions, Iterable<InputBinding> bindings)`、`id`、`actions`、`bindings` | 声明一组动作和只读绑定。动作须属于当前映射且 ID 唯一。 |
| `DeviceKind`、`ControlKind` | `keyboard`、`touch`、`gamepad`。控件类型为 `button`、`axis`、`vector`。 | 指定物理来源和控件值类型。 |
| `InputControl` | `InputControl(DeviceKind device, ControlKind kind, String path)`、`device`、`kind`、`path` | 按设备、类型和路径判等。可用相同三个值重新构造绑定键。 |
| `InputVector` | `InputVector(double x, double y)`、`const InputVector.zero()`、`x`、`y`、`magnitude` | 保存不可变的有限二维值，输入来源写入时才执行单位圆限幅。 |
| `AxisOptions`、`VectorOptions` | `AxisOptions({double deadZone = 0, bool invert = false})`、`VectorOptions({double deadZone = 0, bool invertX = false, bool invertY = false})` 及同名属性 | 配置绑定的轴向或径向死区与反向。死区范围为 `[0, 1)`。 |
| `InputBinding` | `button(action, control)`、`axisButton(action, control, pressThreshold, releaseThreshold)` | 从数字控件或模拟轴生成按钮。阈值要求 `0 ≤ releaseThreshold < pressThreshold ≤ 1`，边界包含等号。 |
| `InputBinding` | `axis(action, control, [options])`、`compositeAxis(action, negative, positive, [options])` | 使用原生轴或两个同设备按钮生成标量。 |
| `InputBinding` | `vector(action, control, [options])`、`compositeVector(action, up, down, left, right, [options])` | 使用原生向量或四个同设备按钮生成二维向量。 |
| `InputBinding` | `action`、`controls` | 查看绑定目标和对应的只读控件列表。 |

### 控制器与快照

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `InputController` | `InputController(Iterable<ActionMap> maps, String initialMapId)`、`activeMapId`、`isSuspended` | 创建输入会话，初始映射必须存在。 |
| `InputController` | `InputSource openSource(DeviceKind kind, String id)` | 注册独立设备实例。来源 ID 在控制器内唯一，关闭后可用同一 ID 再注册。 |
| `InputController` | `activateMap(String id)`、`isBound(InputControl control)` | 切换玩法或菜单映射，或检查当前映射是否绑定该控件。 |
| `InputController` | `InputFrame publishFrame()`、`InputFrame frame` | 发布不可变输入快照，或读取最近发布的一帧。初始帧号为 0。 |
| `InputController` | `suspend()`、`resume()`、`dispose()` | 控制输入生命周期。挂起时发布中立帧，销毁时关闭来源。 |
| `InputSource` | `kind`、`id`、`setButton(control, down)`、`setAxis(control, value)`、`setVector(control, value)` | 写入对应设备的控件状态。轴值限制为 `[-1, 1]`，向量限制在单位圆内。类型、来源、非有限数错误会被拒绝。 |
| `InputSource` | `clear()`、`close()` | 清除该来源的贡献，或清除后注销来源。已关闭来源会忽略迟到写入。 |
| `InputFrame` | `number`、`mapId`、`button(ButtonAction action)`、`axis(AxisAction action)`、`vector(VectorAction action)` | 读取动作快照。已知但当前没有值的动作返回中立值，未注册的动作抛出 `ArgumentError`。 |
| `ButtonFrame` | `held`、`pressCount`、`releaseCount` | 读取当前按住状态和自上一帧发布以来的按下、释放次数。 |

### Flutter 和 Web 设备入口

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `KeyboardInput` | `KeyboardInput(InputController controller, [String id = 'keyboard'])`、`controller`、`physical(key)`、`logical(key)` | 注册键盘来源，通过静态方法构造物理或逻辑按键控件。 |
| `KeyboardInput` | `KeyEventResult handle(KeyEvent event)`、`clear()`、`dispose()` | 在 Flutter 焦点路径中转发键盘事件并返回是否消费。失焦或卸载时可清除、注销来源。 |
| `VirtualButton` | `VirtualButton({key, required controller, required id, required control, required child, enabled = true})` | 用任意子 Widget 提供触屏按钮。控件须为 `touch/button`。 |
| `VirtualJoystick` | `VirtualJoystick({key, required controller, required id, required control, required double radius, enabled = true})` | 固定中心的虚拟摇杆。控件须为 `touch/vector`，半径为有限正值，表示达到满强度的位移。 |
| `GamepadAdapter` | `createGamepadAdapter(InputController controller)`、`status`、`poll()`、`reset()`、`dispose()` | 工厂选择平台实现。宿主在发布帧前采样，必要时重建基线，退出时注销手柄来源。 |
| `GamepadStatus` | `unsupported`、`awaitingInput`、`connected`、`blocked` | 表示不支持、尚未获得设备、设备已可见或浏览器读取受阻。 |

构造 Web 标准手柄控件时，`DeviceKind.gamepad` 的按钮路径包括 `south`、`east`、`west`、`north`、`leftShoulder`、`rightShoulder`、`leftTrigger`、`rightTrigger`、`select`、`start`、`leftThumb`、`rightThumb`、`dpadUp`、`dpadDown`、`dpadLeft`、`dpadRight`、`home`。两个 Trigger 也可作为轴使用，向量路径为 `leftStick` 和 `rightStick`。[标准手柄映射源码](../../Templates/project/packages/GameInput/lib/src/gamepad/standard_gamepads.dart)

## 接入示例

```dart
import 'package:flutter/services.dart';
import 'package:game_input/game_input_flutter.dart';

final jump = ButtonAction('jump');
final inputs = InputController([
  ActionMap('gameplay', [jump], [
    InputBinding.button(
      jump,
      KeyboardInput.physical(PhysicalKeyboardKey.space),
    ),
    InputBinding.button(
      jump,
      InputControl(DeviceKind.gamepad, ControlKind.button, 'south'),
    ),
  ]),
], 'gameplay');

final keyboard = KeyboardInput(inputs);
final gamepads = createGamepadAdapter(inputs);

bool sampleJump() {
  gamepads.poll();
  return inputs.publishFrame().button(jump).pressCount > 0;
}
```

将 `keyboard.handle` 接到游戏焦点范围的键盘事件，在每次宿主更新中调用一次 `sampleJump()`，退出时依次释放适配器和控制器。需要完整次数时直接读取 `pressCount`。

## 目录结构图

```text
Templates/project/packages/GameInput/
├── README.md
├── analysis_options.yaml
├── lib/
│   ├── game_input.dart
│   ├── game_input_flutter.dart
│   └── src/
│       ├── actions.dart
│       ├── binding_resolver.dart
│       ├── bindings.dart
│       ├── controls.dart
│       ├── flutter/
│       │   ├── input_keyboard.dart
│       │   ├── touch_control.dart
│       │   ├── virtual_button.dart
│       │   └── virtual_joystick.dart
│       ├── gamepad/
│       │   ├── gamepad_adapter.dart
│       │   ├── gamepad_adapter_stub.dart
│       │   ├── gamepad_adapter_web.dart
│       │   └── standard_gamepads.dart
│       ├── input_controller.dart
│       └── input_frame.dart
└── pubspec.yaml
```
