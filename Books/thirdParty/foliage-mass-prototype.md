# Vegetation Studio 程序化植被与场景工作台

`ThirdParty/VegetationStudio` 是基于 Three.js 的 3D 资产工作台。它提供可编辑的参数化植被、石头、粘土风格植物、程序贴图与场景组装，适合制作游戏环境资产。网页可独立使用，Electron 桌面版另外提供本地 MCP 控制桥和文件导出。[项目说明](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/README.md) · [包定义](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/package.json)

## 项目功能与作用

| 工作台 | 网页路径 | 用途 |
| --- | --- | --- |
| Tree Studio | `/broadleaf.html`，也是主入口 | 从树木、竹子、藤蔓、荷花、草或花丛等预设开始。可调种子、枝干骨架、树冠、叶片、法线、材质和风动，支持局部编辑及 LOD。 |
| Scene Studio | `/scene.html` | 摆放植被和岩石、按参照图调整构图、刷草和绘制地表。可以打开内置案例或使用自有预设。 |
| AI 工作台 | `/ai.html` | 可导入参考图组织多部件植物，编辑部件参数、贴图、姿态与颜色。 |
| Rock Studio | `/rock.html` | 生成和调整风格化岩石，可切换厚涂、赛璐璐等材质表现，支持灰模、线框及 GLB 导出。 |
| Clay Studio | `/clay.html` | 编辑粘土风格资产，支持融合树冠体块、枝骨架、声明式几何蓝图和 QEM 网格简化。 |
| Sketch Studio | `/sketch.html` | 用 3D 笔画绘制枝干骨架，再添加叶片和风动效果。 |
| Legacy | `/legacy.html` | 使用旧版树木原型。 |

贴图编辑器可用节点图生成叶片、树皮、花朵等素材，输出颜色、法线、高度和粗糙度通道，也可将贴图存进素材库后复用。导出格式随工作台而异，项目提供 GLB、带贴图的拆分 glTF 或 FBX、LOD 打包和透明背景截图等入口。[贴图与导出说明](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/README.md) · [Clay 工作台入口](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/clay.html) · [Sketch 工作台入口](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/sketch.html)

## 启动方式

源码环境使用 **Node.js 20.19+ 或 22.12+**、npm 和支持 WebGL 2 的浏览器。从仓库根目录进入项目并安装锁定依赖。

```bash
cd "ThirdParty/VegetationStudio"
npm ci
```

| 入口 | 从项目目录运行 |
| --- | --- |
| 网页开发 | `npm run dev`。固定监听 `127.0.0.1:7005`。 |
| 网页预览 | `bash start-service.sh web`。首次构建后在 `http://127.0.0.1:7006/` 提供 Vite 预览。 |
| Electron 桌面 | `bash start-client.sh` 使用已有网页构建并在缺少时构建。也可使用 `npm run electron` 先构建再启动，或用 `npm run electron:dev` 联动 Vite 热更新。 |
| Windows | `start.cmd scene` 等命令可直接打开开发网页。运行 `npm run dist:win` 可构建 Windows x64 目录版和便携版。 |

`start-service.sh web` 使用 7006，开发端口使用 7005，与其他第三方项目（7001–7004、7007–7008）互不冲突，可以同时启动。[网页启动脚本](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/start-service.sh) · [桌面启动脚本](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/start-client.sh) · [Windows 启动脚本](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/start.cmd)

## 使用方法

1. **单个资产。** 用 Tree Studio 打开对应类别的内置预设，在枝干骨架或大型树冠视图检查结构，调节枝干、树叶和颜色，再切回成品视图，从多个角度检查轮廓。需要新贴图时打开节点编辑器，将结果保存并应用到相应槽位。
2. **可复用素材。** 保存预设或导出 JSON 以便后续编辑。把资产优化到所需的 LOD 后导出 GLB，再导入目标引擎。需要保持贴图和模型可独立编辑时，可选择工作台提供的拆分导出。
3. **组装环境。** 打开 Scene Studio，放入库中资产并设置位置、旋转、比例。可以导入参照图、绘制地面与草层。导出场景时可勾选 Three.js 光照 JSON。桌面版把它放在 GLB 旁，网页则可下载包含两者的 ZIP。
4. **转到 Blender。** 项目附带 `blender/vegetation_studio_bridge.py`，工作台可以把活跃资产交给可用的本机 Blender 桥接。用于渲染可选择 `lookdev`，需要原始导入时可选 `raw`。[场景导出及光照说明](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/README.md#在-threejs-中加载场景和光照) · [Blender 桥接脚本](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/blender/vegetation_studio_bridge.py)

## MCP 支持与调用方法

### 接入 MCP 客户端

MCP 操作的是 Electron 里的当前工作台。先用桌面入口启动工作台，再从菜单 **桌面与 MCP → 复制 MCP 配置 (mcp_config.json)** 获取本机配置。命令行也可在项目目录运行 `npm run mcp`，或执行相同的 `node mcp/server.mjs`。源码桌面默认把连接信息写到项目根的 `.vegetation_studio_mcp.json`，自定义数据目录或打包版应以菜单复制出的实际路径为准。

下面是支持 `mcpServers` 格式的客户端配置示例。将占位路径替换成实际的绝对路径。

```json
{
  "mcpServers": {
    "vegetation-studio": {
      "command": "node",
      "args": [
        "/path/to/AIGameEngine/ThirdParty/VegetationStudio/mcp/server.mjs",
        "--token-file",
        "/path/to/AIGameEngine/ThirdParty/VegetationStudio/.vegetation_studio_mcp.json",
        "--no-autolaunch"
      ]
    }
  }
}
```

上例的 `--no-autolaunch` 让调用只连接已经启动的桌面。省略它时，首次需要桥接的调用可尝试启动可用的 Electron 或打包应用，源码版应先安装依赖并构建前端。只请求 `tools/list` 时服务可以直接返回工具定义。若使用 Streamable HTTP，先启动 Electron，再将 MCP 客户端指向连接文件中的 `mcpHttpUrl`，并以同文件的 `token` 设置 `Authorization: Bearer <token>`。连接地址和凭据以当前文件为准。[stdio 桥接源码](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/mcp/server.mjs) · [桌面配置生成源码](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/electron/main.mjs) · [HTTP MCP 入口](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/electron/app-server.mjs)

### 工具及参数

当前本地服务通过 `tools/list` 发布 **31 个工具**。导出和截屏应优先传服务端可访问的绝对路径。

| 工作台 | 工具 | 主要参数和作用 |
| --- | --- | --- |
| 通用 | `studio_status` | `{}`。读取当前工作台、URL、窗口尺寸、数据目录和可用的实时统计。 |
| 通用 | `studio_switch` | 必填 `workbench`，可选 `query`。可切换 `broadleaf`、`scene`、`ai`、`rock`、`clay`、`sketch` 或 `legacy`。 |
| 通用 | `studio_screenshot` | 可选 `target: "canvas"` 或 `"window"`，及 `outputPath`。省略路径时保存到数据目录的 `mcp-screenshots/`。 |
| 通用 | `studio_eval` | 必填 `code`。在当前工作台执行 JavaScript，返回可序列化结果。 |
| 树木 | `tree_list_presets` | 列出内置及已保存预设。 |
| 树木 | `tree_load_preset` | 以 `presetId` 加载内置预设，可选确定性 `seed`。 |
| 树木 | `tree_get_spec` | 返回当前 `TreeSpec`、几何统计、光照、风动及贴图状态。 |
| 树木 | `tree_set_params` | 必填 `params`，以点分路径更新字段，例如 `{"trunk.height": 6.5}`。 |
| 树木 | `tree_set_camera_lighting` | 可设置 `cameraPreset` 或坐标、`lighting`、`view` 与 `wind`。 |
| 树木 | `tree_optimize_lod` | 通过 `level` 或 `targetTriangles` 调整网格的 LOD。 |
| 树木 | `tree_export_glb` | 导出树木 GLB。可选路径、合并模式、装饰、树皮烘焙及风动 UV。 |
| 贴图 | `texture_list` | 查询已保存的程序贴图及内置节点模板。 |
| 贴图 | `texture_apply` | 传 `savedId` 或 `templateId`，将匹配的贴图应用到当前植被。 |
| 贴图 | `texture_editor_open` | 用 `open` 和 `slot` 打开指定槽位的节点图或关闭编辑器。 |
| 贴图 | `texture_graph_patch` | 查看当前节点图，或传 `ops` 批量修改。可用 `saveName` 保存并应用。 |
| 场景 | `scene_load_case` | 必填 `caseId`，如 `birch-meadow`，也可用 `clear` 清空场景。 |
| 场景 | `scene_inspect` | 读取对象 ID、变换、地面与草层、参考图和面数等信息。 |
| 场景 | `scene_add_item` | 必填 `presetId`。可指定位置、旋转、比例及藤蔓宿主 `hostItemId`。 |
| 场景 | `scene_update_item` | 必填场景对象 `id`。可变更变换、宿主、删除或送到树木工作台编辑。 |
| 场景 | `scene_set_reference` | 传 `imagePath` 加载本地图片或 URL，可指定对照模式和透明度，也可传 `clear`。 |
| 场景 | `scene_grass_and_terrain` | 通过 `grassAction`、`terrainAction` 及坐标等参数操作草层和地表，支持 `rvt` 及风动设置。 |
| 场景 | `scene_export_glb` | 写入场景 GLB。传 `includeLighting: true` 时同时写相邻光照 JSON，并在结果里返回 `lightingPath`。 |
| 石头 | `rock_control` | 可传 `presetId`、`style`、`lighting`、`camera`、`params`，返回岩石规格与统计。 |
| 粘土 | `clay_list_presets` | 枚举内置和自定义预设、蓝图模板、基元和参数定义。可用 `includeParamSchema: false` 缩短结果。 |
| 粘土 | `clay_load_preset` | 用 `presetId`、`templateId` 或 `savedId` 读取资产，可选种子、光照、相机和视图。 |
| 粘土 | `clay_get_spec` | 读取 `ClayAssetSpec`、尺寸、网格统计、枝条、体块和蓝图节点。 |
| 粘土 | `clay_set_params` | 用 `params` 的点分路径更新规格，也可设置相机、光照、视图和编辑模式。 |
| 粘土 | `clay_edit_structure` | 传 `ops` 编辑体块、枝条和蓝图节点，也可传完整 `blueprint`。 |
| 粘土 | `clay_optimize_lod` | 支持 `level` 或 `targetTriangles`，可配合接缝保护和切面风格。 |
| 粘土 | `clay_export_glb` | 保存当前粘土资产的 GLB。可选路径、合并方式和装饰。 |
| Blender | `blender_send_asset` | 将当前工作台资产交给 Blender，接受 `format`、`renderMode`、`assetName`、`collection` 等设置。 |

[MCP 工具参数和实现](https://github.com/raywang3543/VegetationStudio/blob/deb3dd63db8162a18c5cc9f36a476a9b9750144b/mcp/tools.mjs)

### 调用示例

连接后先用 `tools/list` 获取工具参数。用下列调用检查桌面连接和当前工作台。

```json
{
  "jsonrpc": "2.0",
  "id": 2,
  "method": "tools/call",
  "params": {
    "name": "studio_status",
    "arguments": {}
  }
}
```

查看现有场景可调用 `scene_inspect({})`。需要切换工作台时，可调用 `studio_switch({"workbench": "scene"})`。准备好场景后，将 `name` 改为 `scene_export_glb`，并传入 `{"outputPath": "/path/to/scene.glb", "includeLighting": true}`，从结果读取两个实际文件路径。
