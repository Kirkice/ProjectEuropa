# Tree Spires 真实海床地形迁移（Subnautica: Below Zero → ProjectEuropa）

## 数据来源

- 原版：`SubnauticaZero_Data/StreamingAssets/SNUnmanagedData/Expansion/`
  - `index.txt`：`4096 × 3200 × 4096` 体素，`128 × 100 × 128` 个 `32³` 八叉树，`5×5×5` 八叉树/批。
  - `CompiledOctreesCache/compiled-batch-X-Y-Z.optoctrees`：每文件 `int32 version`，随后按 X 外层/Y 中层/Z 内层顺序 125 个八叉树，`uint16 nodeCount` + `nodeCount × 4` 字节（type, density, firstChildLo, firstChildHi）。
  - 体素判定：`density != 0 ? density >= 126 : type > 0`（`VoxelandData.OctNode.IsBelowSurface`）。
  - 坐标：`worldX = blockX - 2048`，`worldY = blockY - 3040`，`worldZ = blockZ - 2048`；海平面为 `worldY = 0`。
  - 群系：`biomeMap.bin`（1024×1024，倒数 2 字节为宽高 `×64`）与 `biomes.csv` 确认所选区域为 `treeSpires`。
- 选定接入区域：原版世界 `(-88, -1400)` 附近 Tree Spires 深海盆地；中心海床高度约 `-453m`，外围 `-213..-515m`，位于原版 400m 深海带，附近为巨型树柱与生物发光群落。

## 提取结果

- 高度场：`Resources/SubnauticaZero/Terrain/SeaTerrainHeight.bytes`
  - 377×377 顶点自适应坐标：内圈 `[-288, 288]` 每 2m 采样（原版 1m 体素顶部高度），外圈至 `±640m` 每 8m 采样。
  - 文件布局（小端）：`int32 nx, nz` → `float32 x[nx]` → `float32 z[nz]` → `float32 height[nz*nx]`。
  - 原版世界边界 `waterVoid` 空洞/深渊（`-801`、`-2401`）用相邻有效海床迭代补全并限制在外圈 `[-520, -135]`，避免场景边缘出现世界边界竖井。
  - 局部坐标 = 原版世界坐标减去 `(-88, -1400)`；高度为 worldY，场景水线 `0`。
- 海床贴图（原版 `BlockPrefabs/Expansion/treespires/`）：
  - `treespires_ground_mud_01_a_diffuse/normal/SIG`（2048/1024）
  - `treespires_ground_rock_01_a_diffuse/normal/SIG`（2048/1024）
  - 运行时混合泥地与岩面 albedo（坡度 + 双频噪声）；法线/镜面原版贴图已保留，但当前 HDRP 雾通道使用深度重建法线，质感主要来自 albedo 混合。
- HDRP 组件：
  - `Assets/GameMain/Rendering/Shaders/EuropaSeaFloor.shader`
  - `Assets/GameMain/Scripts/Ocean/EuropaSeaTerrain.cs`（生成 Mesh、`SampleHeight`、`Graphics.RenderMesh`）
  - `Assets/GameMain/Resources/SubnauticaZero/Terrain/SeaTerrain.mat`
  - 已删除原程序化海床 `EuropaSeaBackdrop.cs/.shader` 与 `SeaBackdrop.mat`。

## 群落与浮冰

- 生物群落（由 `TreeSpires_REPORT.md` 详细记录）：16 个原版 Tree Spires prefab 导出的 28 个网格组、12 个材质、23 张贴图；运行时随机种子 `0x7EE5B10E` 确定性散布 274 个实体（315 次 RenderMesh），包含巨型树柱/树、生物发光漏斗/触手/珊瑚、悬崖灯笼、侵蚀岩与热泉。前景 `PlaceCentralLife` 额外布置发光植物与岩石，巨型结构保持通道不遮挡相机起点。
- 海面浮冰（由 `IceFloes_REPORT.md` 详细记录）：7 个原版 `ice_floating_01_single_a/b/c`、`cluster_a/b/c/d` LOD0 网格，原版 `ice_floating_01_diffuse/normal/spec` 贴图；`EuropaIceFloe.shader` 在法线朝上区域叠加程序化积雪；24 个确定性摆放，根部半浸于水线。

## 渲染约定

- `EuropaSeaFloor` 与 `EuropaSeaFlora` 输出 raw albedo（≤1）；`EuropaSeaFlora` 的生物发光以 raw>1 输出。
- `SubnauticaWaterCommon.hlsl::OceanLightHit`：
  - 保留 raw>1 的 excess 作为 emission（不受水体表面光衰减），其余 albedo 用随深度衰减的蓝移海面入射光 + 局部潜航器灯照明。
  - 400m 海床使用剩余深海散射蓝光，保证地形/树柱轮廓与细节仍可读。
- 海冰在相机位于水上时自算太阳+天空环境+GGX；相机在水下时输出 raw albedo，由全屏雾通道统一照明与衰减。

## 验证

- Unity 7.0 Beta (HDRP 17.7, DX12) 编辑器实际渲染：10 个视角（水面、刚入水、150m、400m 多方向、浮冰下方等）。
- 着色器编译（`ShaderUtil.CompilePass`）：`OceanSurface`、`WaterscapeFog`、`WaterUpdate`、`MarineSnow`、`VehicleBubble`、`SeaFloor`、`IceFloe`、`SeaFlora` 全部 `error=False`。
- 资源重载后日志：`terrain verts=142129 heights(0,-30)=-453.0 ice=24 trees=274/315`。
- 未验证：持续运行帧率；当前未给真实地形/植被添加碰撞体；未移植原版 Tree Spires 的局部体积雾与生物行为。
