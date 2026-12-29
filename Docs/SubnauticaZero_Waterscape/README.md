# Subnautica: Below Zero 水体渲染逆向笔记

目标：SubnauticaZero（`G:/Program Files (x86)/Steam/steamapps/common/SubnauticaZero`）
版本：`2019.4.36f1`（Mono，非 IL2CPP）
分析手段：
- REA 6.8.0 源码构建（`F:/Project/AIProject/rea`），`inspect-managed-members` 读取 `Assembly-CSharp.dll` 的元数据与 CIL
- ILSpy（ICSharpCode.Decompiler）将 `Assembly-CSharp.dll` / `Assembly-CSharp-firstpass.dll` 反编译为 C#
- UnityPy 1.25.4 + TypeTreeGeneratorAPI 解析 Unity 序列化文件、AssetBundle、Shader 的 `m_ParsedForm` 与编译后程序块
- Shader 的 OpenGL 平台程序块（platform 15）本身保存了 HLSLcc 生成的 GLSL 源码，带完整数学逻辑；D3D11 程序块（platform 4）为 DXBC

本文所有数值均来自 `main.unity` 场景包（`duplicateassetssorted` shader 包与 `main.unity_014092a6d84dd5b6d09accbdc07c4c27.bundle`）里的序列化对象，不是猜的默认值。

## 附件

```
Docs/SubnauticaZero_Waterscape/
├─ README.md                      ← 本文
├─ data/
│  ├─ mb_812.json                 WaterBiomeManager 完整序列化字段（101 个生物群系雾气参数）
│  ├─ mb_813.json                 WaterSurface 完整序列化字段
│  └─ mb_814.json                 WaterscapeVolume 完整序列化字段
└─ glsl/                          从 AssetBundle 解出的 GLSL（HLSLcc 输出）
   ├─ Custom_WaterSurface_p15_0.glsl          无 SSR 变体（完整 vertex + fragment）
   ├─ Custom_WaterSurface_p15_1.glsl          带 ENABLE_SCREEN_SPACE_REFLECTION 变体
   ├─ Hidden_WaterscapeFog_p15_{0,2,4,6}.glsl WaterscapeFog 4 个关键字组合（共 16 个变体）
   ├─ Hidden_Waterscape_WaterSunShafts_p15_0.glsl
   ├─ Hidden_Waterscape_LensWater_p15_0.glsl
   ├─ Hidden_AtmosphereVolume_*.glsl          Sphere/Box/Capsule × 单目标/MRT
   ├─ Hidden_BiomeMap*.glsl / Hidden_SettingsMapResize_p15_0.glsl
   ├─ Hidden_Waterscape_Update{Normals,Foam,Displacement}_p15_0.glsl
   ├─ Hidden_Waterscape_{InterpolateDisplacement,PackDisplacement,Resize}_p15_0.glsl
   └─ UWE_Marmoset_PropulsionCannon_p15_13.glsl
```

## 1. 资产 / 脚本 / Shader 对照表

| 功能 | Shader | 主要 C# | 所在资产 |
|---|---|---|---|
| 海面 | `Custom/WaterSurface` | `WaterSurface`, `WaterSurfaceOnCamera`, `HeightFieldMesh`, `WaterClipProxy`, `Ocean` | `main.unity` 场景包；Shader 在 `duplicateassetssorted_assets_bundle2299_99d18063d124ec5b53cffd428e6fa505.bundle` |
| 海面位移生成 | `Hidden/Waterscape/UpdateDisplacement`, `UpdateSpectrum`(Compute), `UpdateNormals`, `UpdateFoam`, `InterpolateDisplacement`, `PackDisplacement`, `Resize` | `WaterDisplacementGenerator`, `FFT512x512` | 同上 |
| 水下体积雾 | `Hidden/WaterscapeFog` | `WaterscapeVolume`, `WaterscapeVolumeOnCamera` | 同上 |
| 生物群系雾 LUT | `Hidden/AtmosphereVolume`, `Hidden/BiomeMapLookup`, `Hidden/BiomeMapBlur5x5x5`, `Hidden/BiomeMapUnwrap`, `Hidden/SettingsMapResize`, `Hidden/Waterscape/Resize` | `WaterBiomeManager`, `AtmosphereVolume`, `AtmosphereDirector` | 同上 |
| 从海底看海面光柱 | `Hidden/Waterscape/WaterSunShafts` | `WaterSunShaftsOnCamera`, `WBOIT` | 同上 |
| 出水进水镜头水珠 | `Hidden/Waterscape/LensWater` | `LensWater`, `LensWaterController` | `main.unity` 场景包内 |
| 推进冲击炮 | `UWE/Marmoset/PropulsionCannon` | `PropulsionCannon`, `PropulsionCannonWeapon`, `PropulseCannonAmmoHandler`, `RepulsionCannon`, `VFXElectricLine` | `duplicateassetssorted_assets_bundle2236_...` 等 |
| 局部雾体积 | `FX/WBOIT-BaseBoxFogVolume`, `FX/WBOIT-BaseCylinderFogVolume` | `SimpleFogBoxVolume`, `WBOIT` | `duplicateassetssorted_assets_bundle2542/2570` |
| 喷泉/水汽 | — | `Geyser`, `VFXWaterSpray` | `geyser*.prefab`、`xgeyser_eruption.prefab` |

场景根对象（`main.unity`）：
- `Waterscape` GameObject 挂 3 个脚本：`WaterSurface`(MB 813)、`WaterscapeVolume`(MB 814)、`WaterBiomeManager`(MB 812)
- `oceanPlane` GameObject 挂 `Ocean`（`defaultOceanLevel = 0`）
- 相机对象上挂 `LensWater`(MB 865)、`WaterSunShaftsOnCamera`(MB 912，场景里 `m_Enabled=0`，运行时按阴影质量启用)

## 2. 海面渲染总管线

每帧顺序（相机上的组件协作）：

1. `WaterSurface.Update` 累加 `time += Time.deltaTime * timeScale`。
2. `WaterSurfaceOnCamera`（`UpdateInput` 队列）：
   - 计算 `waterLevel = waterSurface.transform.position.y + waterOffset`（本场景 0）。
   - 距离剔除：`enableDepthCulling` 时，若 `waterLevel - cam.y >= cullingDepth(200)` 不渲染。
   - 调用 `WaterSurface.BeginRenderWaterSurface(camera)`：`HeightFieldMesh.BeginRender` 在 Burst Job 中用四叉/三角形细分生成 LOD 补丁矩阵。
3. `WaterSurfaceOnCamera.OnPreRender` → `WaterSurface.PreRender(camera)`：
   - `SetupSurfaceMaterial`（更新 `surfaceMaterial` 每相机参数）
   - `WaterscapeVolume.PreRender(camera)`（设置全局雾/光照/焦散 uniform）
4. `OnPreCull` → `WaterSurface.RenderWaterSurface(camera)` 逐个 `Graphics.DrawMesh` 绘制补丁（同一个 `surfaceMaterial`），之后 `settings.PostRender(camera)` 把 `_UweFogEnabled` 置 0。
5. `OnPostRender` → `WaterSurface.DoUpdate(isSurfaceVisible)`：
   - 更新位移图（实时 FFT 或 64 帧贴图插值）
   - 更新法线图（`UpdateNormals`）
   - 实时焦散生成（本场景是 `FromDisk`，不跑）
   - 更新泡沫累积图（`UpdateFoam`）
6. `[ImageEffectOpaque]` 的 `WaterscapeVolumeOnCamera.OnRenderImage` 在**不透明队列之后、透明队列之前**执行全屏雾合成（Blit）。海面在 `Transparent` 队列，所以**海面不经过该后处理**，而是在自己的 fragment shader 里内联同一套雾积分，见第 5 节。
7. `WBOIT.OnRenderImage` 最后合成 WBOIT 透明物体，并把 `WaterSunShaftsOnCamera` 的结果（`SUN_SHAFTS` 关键字）叠加进画面。

### 2.1 海面几何：`HeightFieldMesh`

- 构造参数 `numTrianglesPerPatch = 800` → `numRows = 2*ceil((-2+sqrt(4+8*800))/8) = 32` 行。
- 每个 patch 是预先生成的扇形/环状三角网格；`RenderJob` 对根三角形（两个，边长 `size=farClipPlane`）做自适应细分：
  - 细分条件：`height > minPatchSize * 1/√2` 且 `(height/errorThreshold + 2*height/√2)² > |mid - viewPoint|²`
  - 细分到 `height <= minPatchSize/√2`（`minPatchSize = 5`，`errorThreshold = 50`）。
  - 可选视锥剔除（`frustumCull = true`）；`castShadows` / `receiveShadows` 可通过控制台命令切换。
- 最终每个三角形生成一个 `float4x4` 变换矩阵，`Graphics.DrawMesh(patchMesh, matrix, material, 0, camera, 0, null, castShadows, receiveShadows)`。
- 海面是 LOD 化的大平面（`farClipPlane` 覆盖到远处），并非固定 Mesh。

### 2.2 位移图生成：`WaterDisplacementGenerator`

参数（`mb_813.json → displacementGenerator`）：
| 参数 | 值 | 含义 |
|---|---:|---|
| `patchLength` | 2000 | 位移纹理映射到世界 2000m 周期（UV = world.xz * 100 / 2000 = world.xz/20） |
| `choppyScale` | 4.2 | 水平位移（choppy）缩放 |
| `minWaveSize` | 0.1 | Phillips 最小波长截断 |
| `phillipsAmplitude` | 0.07 | 实际计算乘 `1e-7` |
| `windAngle` | 45° | 风向 |
| `windSpeed` | 400 | 风速 |
| `windDependency` | 0.07 | 逆风波抑制 |

两种质量模式（`WaterSurface.Quality`，默认 Medium）：
- **Medium（FromDisk）**：Addressables 加载 `WaterDisplacement`（64 张 256×256 RGBA32 位移帧（导出为 8×8 的 `WaterDisplacementAtlas.png`，运行时由 `EuropaWaterUpdate.shader` 插值到 512² ARGBFloat RT）），`sequenceLength = 5.0` 秒循环。取 4 个相邻帧（prev, cur, next, next2），`InterpolateDisplacement` shader 在帧 0/1 间按 fraction 插值；C# 还留了 `cubicInterpolation` 开关（本场景为 false，GLSL 里未用三次项）。贴图值先按 `scale = 2*maxDisplacement = (200,600,200)`、`offset = -maxDisplacement = (-100,-300,-100)` 还原，位移贴图 RGBAFloat 512² 的 xyz 是位移（米），w 未用。
- **High（Realtime）**：
  - `ComputeInitialSpectrum`：512² 网格（实际分配 `(512+4)*(512+1)`），Phillips 谱 `A * exp(-1/(k^4 L^2)) * (k·w)^2 / k^4 * minWaveSize截断`，`g=981`，`a = phillipsAmplitude*1e-7`，高斯随机数；逆风 `k·w<0` 乘 `1-windDependency`；`omega = floor(sqrt(g*|k|)/(2π/sequenceLength))*(2π/sequenceLength)`（时间量化 5s）。
  - `UpdateSpectrumCS` compute shader（kernel `UpdateSpectrumCS`，16×16 线程组）生成 `Ht`，再 `FFT512x512` 得到 `Dxyz` 三组 512² 数据。
  - `Hidden/Waterscape/UpdateDisplacement`：把 Dxyz 写进 512² ARGBFloat 贴图；符号按 `(x+y)&1` 交替（抵消 FFT 相位/共轭），xz 乘 `choppyScale`。
- 法线图：`UpdateNormals` 对位移贴图中央差分：`(d.y(x-1)-d.y(x+1))*0.5`、`(d.y(y-1)-d.y(y+1))*0.5`，写入 512² RGFloat、mipmap、aniso 8 的 `WaterNormals`。
- 泡沫累积图 `FoamAmount` 512² RHalf，`UpdateFoam` 以 `Blend One OneMinusSrcAlpha`（src 1，dest 5）反馈：
  - 读位移图 `x` 邻域高度差（`(d(x+eps).x - d(x).x)`、`(d(y+eps).y - d(y).y)`，乘 0.01），`len*11` clamp 到 1，用 smoothstep 反向 `(1 - s)^10` 得泡沫量，乘 `_FoamRate`；目标 alpha=`_FoamDecay`（C# 传 `max(1 - dt*foamDecay, 0)`），实现“累积+衰减”。
  - `_FoamRate = foamRate(9) * dt / (1/120)`（`0.008333 = 1/120`）。
- 相机/物体裁剪图 `_ClipTexture` 1024² RGHalf：
  - 独立正交相机 `Clip Camera` 在 y=30，向下（Euler 90,0,0），`orthographicSize = clipCameraSize(64)` → 128m×128m，对齐到像素网格，只照 `LayerID.BaseClipProxy` 层，clear color `(0,1,0,0)`。
  - `worldToClipMatrix = identity(0.5 scale/offset) * GL.GetGPUProjectionMatrix(...) * worldToCameraMatrix`。
  - 海面 shader 开头用该矩阵把世界坐标投到 clip texture：`val = (x + 10) + y*1000`，`val < 0` 就 `discard`；`WaterClipProxy` 写入的材质负责在基地/载具等几何体位置挖空海面。
- 焦散（本场景 `causticsGeneration = FromDisk`）：
  - 运行时 `Resources.Load("Data/WaterCaustics00..63")`（`numCausticsFrames=64`，25fps，`numCausticsFrames` 循环）。
  - `sunLight.cookie` 直接设为当前焦散帧；`GetCausticsTextureScale()` 在 FromDisk 时返回 6。
  - 实时模式（`WaterCausticsGenerator`，本场景未启用）用 255² 网格、`causticsSize=2.5`、`causticsFloorDepth=2`、`causticsRefractionIndex=1.33`、`causticsColorDispersion=0.08` 渲染 256² ARGBHalf 焦散贴图，三通道分别用折射率 `1.33/1.41/1.49` 叠加色散。

### 2.3 海面 Shader 顶点阶段

`Custom/WaterSurface` 只有一个 Pass（队列 `Transparent`，`Cull Off`，`ZTest LEqual`，`ZWrite` 由 `_ZWriteMode` 控制，C# 设为 1，混合关闭，无雾状态）。`m_NameIndices` 里只有 `ENABLE_SCREEN_SPACE_REFLECTION` 一个关键字；共 4 组编译变体（2 关键字 × D3D11/RenderTarget）。

顶点逻辑（来自 GLSL）：
- 世界坐标 `P = unity_ObjectToWorld * in_POSITION0`。
- 位移 UV：`uv = P.xz * 100 / _WaterPatchLength`。
- 位移随水平距离衰减：`fade = clamp((200 - |cam.xz - P.xz|) / 192, 0, 1)`；`height = tex(_WaterDisplacementMap, uv).xyz * 0.01`；`P.xyz += height * fade`（离相机 200m 外无位移）。
- 输出世界坐标、clip 坐标、视图空间坐标 `vs_TEXCOORD3 = unity_MatrixV * P`、屏幕坐标（`vs_TEXCOORD4 = clip.xy/clip.w * 0.5 + 0.5`）、投影后的屏幕坐标等。

### 2.4 海面材质参数（运行时 `new Material(surfaceShader)`，无序列化 Material）

`WaterSurface.SetupSurfaceMaterialConstantValues` + `SetupSurfaceMaterial` 每帧设置（`mb_813.json` 序列化值）：

| 参数 | 值 | 用途 |
|---|---:|---|
| `refractionIndex` | 1.33 | 空气→水折射率，`_Refraction0 = ((1-n)/(1+n))² = 0.0200` |
| `underWaterRefractionIndex` | 1.10 | 水下看海面基础折射率；每帧 `_UnderWaterRefraction = 1.1 + depth*0.01` |
| `underWaterRefractionDepthScale` | 0.01 | 随深度增加折射率 |
| `underWaterBrightnessCurve` | (0.00293, 1.5097), (46.932, 3.9798), (111.617, 1.0) | 水下看天空亮度曲线，按相机水深取值 → `_UnderWaterSkyBrightness` |
| `reflectionColor` | (0.7069, 0.9559, 1.0, 1) | 反射颜色乘子 |
| `refractionColor` | (1,1,1,1) | 折射/背光颜色乘子 |
| `backLightTint` | (0.1142, 1.0, 0.0588, 1)（再乘 `waterTransmission`） | 水下逆光/透光颜色 |
| `sunReflectionGloss` | 400 | 太阳高光指数 |
| `sunReflectionAmount` | 1 | 太阳高光强度 |
| `waveHeightThicknessScale` | 0.16 | 波高厚度/背光 |
| `foamSmoothing` | 6 | 泡沫法线 LOD |
| `foamRate` | 9 | 泡沫生成速率 |
| `foamScale` | 6 | 泡沫贴图 UV 缩放 |
| `foamDecay` | 5 | 泡沫衰减 |
| `foamDistance` | 5 | 泡沫边缘/近似深度尺度 |
| `subSurfaceFoamColor` | (0.1, 0.2, 0.1, 1) | 次表面泡沫颜色（C# 先乘 alpha 再传入 `(0.01,0.02,0.01)`） |
| `subSurfaceFoamScale` | 30 | 次表面泡沫 UV 缩放 |
| `displacementTextureFoamAmountMultiplier` | 5 | Medium 模式泡沫倍率（High 为 1） |
| `clipCameraSize` / `clipTextureSize` | 64 / 1024 | clip 相机覆盖范围/分辨率 |
| `ssrDownsample` | 0 | SSR 降采样 |
| `iterations` / `binarySearchIterations` | 200 / 0 | 屏幕空间折射射线步数/二分步数 |
| `pixelStride` / `pixelStrideZCutoff` / `pixelZSizeOffset` | 1 / 100 / 0.1 | 屏幕空间射线步进参数 |
| `maxRayDistance` | 100000 | 屏幕空间射线最大距离 |
| `enableReflection` | false | 是否启用 SSR（还要 `AtmosphereDirector.ShadowsEnabled()`） |
| `screenEdgeFadeStart` | 0.978 | 屏幕边缘反射淡出 |
| `eyeFadeStart` / `eyeFadeEnd` | 0 / 1 | 掠射角淡出 |
| `screenSpaceRefractionIndex` | 1.33 | 屏幕空间折射率，shader 用 `1/1.33` |
| `screenSpaceInternalReflectionFlatness` | 0.895 | 内反射平面化 |
| `screenSpaceReflectionMaxDistance` / `NumSteps` | 32 / 16（console 32 / 8） | SSR 距离/步数 |
| `numTrianglesPerPatch` / `minPatchSize` / `errorThreshold` | 800 / 5 / 50 | 海面 LOD |
| `timeScale` / `visible` | 1 / true | 时间倍率/可见 |

Shader 固定属性（`Custom/WaterSurface.m_PropInfo`）：`_MainTex`、`_NormalsTex`、`_ZWriteMode`、`_MyCullVariable`、`_TexelLength2`、`_Refraction0`、`_ReflectionColor`、`_RefractionColor`、`_FoamTexture`、`_FoamMaskTexture`、`_FoamSmoothing`、`_FoamAmountTexture`、`_FoamScale`、`_FoamDistance`、`_SubSurfaceFoamColor`、`_SubSurfaceFoamScale`、`_BackLightTint`、`_WaveHeightThicknessScale`、`_ClipTexture`、`_SunReflectionGloss`、`_SunReflectionAmount`、`_ScreenSpaceRefractionRatio`、`_ScreenSpaceInternalReflectionFlatness`、`_PixelStride`、`_PixelStrideZCuttoff`、`_PixelZSize`、`_Iterations`、`_BinarySearchIterations`、`_MaxRayDistance`、`_ScreenEdgeFadeStart`、`_EyeFadeStart`、`_EyeFadeEnd`、`_CapturedDepthSurface`、`_RefractionTexture`、`_SunBurstTexture`、`_GroundColor`、`_MoonSampler`、`_CloudsTexture`、`_CloudsAlphaSaturation`、`_CloudsAttenuation`、`_CloudsScatteringMultiplier`、`_CloudsScatteringExponent`。

全局 uniform 来自 `WaterscapeVolume.PreRender`：
- `_UweVsWaterPlane`：视图空间水面平面 `(n.xyz, d)`；`d<0` 时启用 `UWE_UNDER_WATER_PLANE`，否则 `UWE_ABOVE_WATER_PLANE`。
- `_UweCausticsScale = causticsScale(2) * 1/causticsGenerator.causticsSize(2.5) = 0.8`
- `_UweCausticsAmount = (causticsAmount=0.1, causticsTextureScale(6)*0.1=0.6, 6)`
- `_UweWaterTransmission = 0.7`、`_UweWaterEmissionAmbientScale = 2.5`
- `_UweExtinctionAndScatteringScale = lerp(1, aboveWaterDensityScale=10, t)`，`t = (cam.y - oceanLevel + 0.5) / 2.5`（水下 ≤ -0.5m 为 1，水面上 2m 为 10）
- `_UweFogVsLightDirection`、`_UweFogWsLightDirection`、`_UweFogLightColor`(w = `sunLightAmount 100 * waterTransmission 0.7 = 70`)、`_UweFogLightGreyscaleColor`
- `_UweColorCastFactor = (0.1, 0.0002)`
- `_UweAboveWaterFogStartDistance = 5`
- `_UweFogMiePhaseConst = ((1-g²)/(4π), 1+g², 2g)`，`g = scatteringPhase = -0.3` → `(0.07242, 1.09, -0.6)`
- `_UweSunAttenuationFactor = 0.25`
- 天空/大气全局：`_betaR`, `_betaM`, `_mieConst`, `_miePhase_g`, `_NightHorizonColor`, `_NightZenithColor`, `_colorCorrection`, `_SkyMultiplier`, `_SceneFogParams`, `_fParams`, `_UweFogHeightFallof`, `_UweTopAmbientColor`, `_UweAerialFogEnabled`, `_SpaceTransition`（来自 `uSkyManager` / `AerialPerspective` / `uSkyFog`）
- `settingsSampleDistance`：体积雾采样点偏移（GLSL 里是全局 float；C# 未找到显式 setter，可能由默认全局或其它程序集设置，待确认）。

### 2.5 海面 Shader 像素阶段（正对相机：从水上/空气中看）

设 `V` 为相机到片元的视线方向，`N` 为 `_NormalsTex` 采样后重建的法线：
- `uv = world.xz * 100 / _WaterPatchLength`；法线贴图 `n.xy * fade`（与顶点相同的 200m 衰减），第三分量 `_TexelLength2 = patchLength/512*2 = 7.8125`，再归一化。背面使用 `textureLod(_NormalsTex, uv, foamSmoothing)` 的模糊法线。
- 使用 `_ClipTexture` 裁剪（见 2.2）。
- 屏幕折射（正面向）：
  - `_RefractionTexture` 在 `BeforeForwardAlpha` 事件由命令缓冲从 `CameraTarget` Blit 出来（`SetupCameraCommandBuffer`），`_CapturedDepthSurface` 为深度拷贝。
  - 由 `_ScreenSpaceRefractionRatio = 1/1.33`、入射角计算折射方向，在视图空间折成屏幕偏移 `(-0.1, 0.2) * dirVS`；采样 `_RefractionTexture` 与 `_CameraDepthTexture`，用深度差 `clamp((surfaceDepth - refrDepth)*10,0,1)` 在折射样本与原始样本间融合。
  - Fresnel：`(1 - dot(N, V))^4 * (1 - _Refraction0) + _Refraction0`，再乘掠射/边缘淡出因子。
  - 反射：采样 `_SkyMap` cubemap（屏幕空间反射变体用 SSR 步进，`ENABLE_SCREEN_SPACE_REFLECTION`），乘 `_ReflectionColor`。
  - 背光/次表面散射：`(1 - _TexelLength2 * ...)^1.2` 与太阳方向 `pow(dot(V, -lightDirWorld), 3)` 结合，再乘 `_BackLightTint`、`_UweFogLightColor`；位移图 `y`（波高）也加 0.0001*15 项。
  - 太阳高光：`pow(saturate(dot(反射方向?, -lightDirWorld)), _SunReflectionGloss) * _UweFogLightColor * _SunReflectionAmount`。
  - 泡沫（见 2.6）。
  - 雾：正面最后只加 aerial fog（从 `_UweAboveWaterFogStartDistance` 起算的 uSky 大气透视），并乘距离淡出。
- 面剔除关闭，统一处理正反面；`gl_FrontFacing` 区分“水面正面（从水面上方看）”与“水面背面（从水下看）”。

### 2.6 泡沫合成（surface shader 内部）

```
foamNoise = exp2(-horizontalDistFromCamera * 0.0288539)   // 随距离衰减
foamAmount = clamp(_FoamAmountTexture(uv).x, 0, 1) * _FoamAmountMultiplier
edgeFade   = clamp(1 - clipDepth / _FoamDistance, 0, 1)    // 贴近裁剪边缘
threshold  = foamAmount * (30*edgeFade + 1) + 0.25*edgeFade

foamTex = _FoamTexture(uv * _FoamScale) * 2               // RGB 加亮
mask    = _FoamMaskTexture(uv * _FoamScale * 2).r         // 第二层遮罩
s = clamp((threshold - max(mask - 0.025, 0)) / (min(mask + 0.025, 1) - max(mask - 0.025, 0)), 0, 1)
s = s*s*(3 - 2*s)                                          // smoothstep
whiteFoam = foamTex.r * s
```
次表面泡沫：`threshold2 = clamp(threshold*10,0,1)` smoothstep 后乘 `_UweFogLightColor * _SubSurfaceFoamColor * _FoamMaskTexture(uv*_SubSurfaceFoamScale).r`。
最后按 `0.5 * ...` 把泡沫与海面基色混合，并叠加内置水下体积雾（见第 5 节）。

### 2.7 屏幕空间反射（可选变体）

- 由 `enableReflection && AtmosphereDirector.ShadowsEnabled()` 决定关键字 `ENABLE_SCREEN_SPACE_REFLECTION`（本场景 false）。
- 材质参数：`_ScreenSpaceReflectionMaxDistance=32`、`_ScreenSpaceReflectionMaxSteps=16`（console 8）、`_RenderBufferSize`、`_OneDividedByRenderBufferSize`、`_CameraProjectionMatrix`、`_CameraInverseProjectionMatrix`（`SetupSSRMaterialProperties`）。
- `pixelStride=1`、`pixelStrideZCutoff=100`、`pixelZSizeOffset=0.1`、`iterations=200`、`binarySearchIterations=0`、`maxRayDistance=100000`。
- 屏幕边缘淡出 `_ScreenEdgeFadeStart=0.978`，眼淡出 `_EyeFadeStart=0`、`_EyeFadeEnd=1`；内反射平面化 `_ScreenSpaceInternalReflectionFlatness=0.895`。

## 3. 海底朝海面看的效果

核心在 `Custom/WaterSurface` 的 `gl_FrontFacing == false` 分支（`Custom_WaterSurface_p15_0.glsl` 第 374–1120 行左右），由以下组成部分叠加：

1. **背面 / 全反射判定**
   - 水面单 Pass `Cull Off`，所以从水下能看到海面背面。
   - `cosI = dot(N, V)`（GLSL 中 `u_xlat32.x = dot(-N, -V)`，等价）。
   - 以 `_UnderWaterRefraction = 1.1 + depth*0.01` 计算 `1 - n²(1 - cos²)`：
     - `< 0`：发生全内反射 → 反射方向反射回水下，采样屏幕空间 `_RefractionTexture`（若无有效屏幕样本/深度≥1000 或深度小于水面深度，则退回 `_SkyMap` cubemap），得到水下反射色。
     - `>= 0`：折射穿过水面 → 屏幕空间折射采样 `_RefractionTexture` 或 `_SkyMap`（fresnel 混合）。
2. **天空亮度曲线**
   - `_UnderWaterSkyBrightness = underWaterBrightnessCurve.Evaluate(Ocean.GetDepthOf(cam))`
   - 曲线（序列化）：深度 0.003m→1.5097，46.93m→3.9798，111.6m→1.0。折射/反射到的天空样本最终乘这个系数（`SV_Target = skySample * _UnderWaterSkyBrightness`），这就是水下浅水看海面很亮、约 47m 最亮、再深变暗的“斯涅尔窗/全反射”观感来源。
3. **海面内联水下雾积分**
   - 因为 `WaterscapeVolumeOnCamera` 是 `[ImageEffectOpaque]`，运行在透明队列前，海面自己按同一套体积雾公式对“从相机到水面”的路径积分并叠加（代码见 `Custom_WaterSurface_p15_0.glsl` 中 `_UweFogEnabled != 0` 的多个分支）：
     - 射线方向 `V`、到水面平面距离由 `(-_UweVsWaterPlane.w)/dot(V, plane.xyz)` 得；
     - 有效雾长 = 到平面或到几何体的距离（受 `startDistance` 截断）；
     - 采样 `_UweExtinctionTexture` / `_UweScatteringTexture` / `_UweEmissiveTexture`（由 `_UweCameraToVolumeMatrix` 转到生物群系体积纹理，`_UweVolumeTextureSlices=32`）；
     - 太阳方向相位用 `_UweFogMiePhaseConst`；太阳光颜色 `_UweFogLightColor` + `_UweTopAmbientColor`；乘以 `_UweSunAttenuationFactor=0.25`；
     - 解析积分 `∫ E(t) dt`，最终 `水面颜色 = 水面基色 * transmittance + 散射 + 自发光`。
   - 水面上方的 aerial fog 同样内联（`_fParams` / `_SceneFogParams` / `_betaR` / `_betaM` / `_mieConst` / `_miePhase_g` / `_NightHorizonColor` / `_NightZenithColor` / `_colorCorrection`）。
4. **水下光柱（`Hidden/Waterscape/WaterSunShafts`）**
   - 相机屏幕后处理，`WaterSunShaftsOnCamera` 参数（MB 912，场景中默认禁用）：
     - `maxDistance=15`、`shaftsScale=-0.16`、`startDistance=5`、`reduction=2`、`intensity=3.93`、`traceStepSize=0.05`、`consoleReduction=4`、`consoleTraceStepSize=0.1`、`eventsOnly=false`。
   - Shader（`Hidden_Waterscape_WaterSunShafts_p15_0.glsl`）：
     - 由深度重建视线方向；若相机在水面上（`_UweVsWaterPlane.w > 0`）且视线朝上，返回 0；否则确定水中段起点/终点（`startDistance` 到 `min(sceneDepth, maxDistance)`）。
     - 从起点到终点按 `_LightTraceStep` 步进：采样 `_CausticsTexture`（经 `_CameraToCausticsMatrix`、`_ShaftsScale` 滚动）、`_UweSunShadowMap` 阴影（`_CascadeIndex` 对应级联）、`exp(-extinction * t * log2e)` 透射衰减，累加。
     - 输出色 = `sunColor * step * scattering.w(环境?) * _UweCausticsAmount.z * 累加 * _Intensity`，受 `_UweSunAttenuationFactor` 与 `_UweColorCastFactor` 的颜色偏移衰减。
   - 在 `WBOIT.OnRenderImage` 里以 `SUN_SHAFTS` 关键字叠加到最终画面。
5. **出水/进水镜头水珠（`Hidden/Waterscape/LensWater`）**
   - `LensWaterController` 监听 `Player.isUnderwater` 变化以及每帧 `transform.position.y` 穿越 `Ocean.GetOceanLevel()`，触发 `LensWater.CreateSplash()`。
   - `LensWater` 参数：`flowSpeed=10`、`duration=1.5`、`waterLevel=-1`（场景值）。
   - Shader：双噪声图滚动扰动 UV（`_FlowSpeed` 控制纵向流动，`_Time.y*0.3`），`_Amount` 从 1 衰减到 0；`amount^20 + noise` 形成水珠/扭曲阈值，当 `amount > 0.015` 时把扰动后的 `_MainTex` 采样乘 `(amount*999.999-15)*0.1` 做高亮/暗角折射，否则直接输出原图。`ImageEffect` 兼容 VR（`waterLevel`）。
6. **水下状态与可见性**
   - `Player.UpdateIsUnderwater()`：海洋关卡（没有子载具）时 `isUnderwater = wsPos.y < Ocean.GetOceanLevel()`；`isUnderwaterForSwimming` 约 `oceanLevel - 0.1`（游泳判定）。
   - `Player.SetDisplaySurfaceWater(bool)` → `WaterSurfaceOnCamera.SetVisible()`；`DisableWaterRenderingVolume` 触发器可关闭/开启海面显示。
   - `MainCameraV2` 在加载画面期间关闭 `WaterSurfaceOnCamera` 与 `WaterscapeVolumeOnCamera`。

## 4. 海底的雾（WaterscapeVolume + WaterBiomeManager）

### 4.1 `WaterscapeVolume` 序列化值（`mb_814.json`）

| 字段 | 值 |
|---|---:|
| `fogShader` | `Hidden/WaterscapeFog` |
| `waterTransmission` | 0.7 |
| `emissionAmbientScale` | 2.5 |
| `aboveWaterStartDistance` | 5 |
| `scatteringPhase` | -0.3 |
| `sunAttenuation` | 0.25 |
| `sunLightAmount` | 100 |
| `colorCastDistanceFactor` | 0.1 |
| `colorCastDepthFactor` | 0.0002 |
| `causticsScale` | 2 |
| `causticsAmount` | 0.1 |
| `aboveWaterDensityScale` | 10 |
| `aboveWaterMinHeight` | -0.5 |
| `aboveWaterMaxHeight` | 2.0 |

### 4.2 生物群系 `Settings` 的数据与打包公式

`WaterscapeVolume.Settings` 默认值：
- `absorption = (100, 18.29155, 3.531373)`（单位注释写 `1/cm`）
- `scattering = 1`
- `scatteringColor = white`
- `murkiness = 1`
- `emissive = black`、`emissiveScale = 1`
- `startDistance = 25`
- `sunlightScale = 1`、`ambientScale = 1`、`temperature = 24`

公式（C#）：
```csharp
float num = murkiness / 100f;
Vector3 coeff = absorption + scattering * Vector3.one;      // 吸收 + 散射 = 消光
Vector4 ext = new Vector4(coeff.x, coeff.y, coeff.z, scattering) * num;
// ext.xyz = 消光系数，ext.w = scattering * murkiness/100（散射系数）
Vector4 emis = emissive.linear * emissiveScale / 100f;
```

`WaterBiomeManager` 把每个群系打包到 3 张 1×N 的 RGBAFloat 查找纹理（N = 群系数 + 1，0 号为默认设置）：
| 纹理 | XYZ | W |
|---|---|---|
| `extinctionTexture` | `ext.xyz`（吸收+散射，乘 murkiness/100） | `startDistance` |
| `scatteringTexture` | `scatteringColor.linear.rgb * ext.w`（散射色 × 散射系数） | `sunlightScale * waterTransmission` |
| `emissiveTexture` | `emis.xyz`（自发光） | `ambientScale` |

场景 `WaterBiomeManager` 配置（`mb_812.json`）：
- `settingsTextureSize = 8`（8×8×8 体素，`regionBounds = 64` → 每体素 16m）
- `settingsTextureUpsampledSize = 32`（32³，每体素 4m）
- `enableBlur = true`（5×5×5 高斯模糊：权重 0.38774 / 0.24477 / 0.06136）
- `continuousRefresh = false`，`debugBiomeMap = false`
- `biomeSettings` 共 **101** 个群系（完整表见 `data/mb_812.json`）

代表性群系参数（吸收 RGB / scattering / murkiness / startDistance / sunlightScale / ambientScale）：

| 群系 | absorption | scattering | murkiness | start | sun | ambient |
|---|---|---:|---:|---:|---:|---:|
| `arctic` | (125, 20, 4) | 1.2 | 0.18 | 25 | 1.0 | 1.5 |
| `arcticKelp` | (5, 1.5, 2) | 0.25 | 3.0 | 35 | 1.0 | 1.25 |
| `lilyPads` | (20, 5, 6) | 0.5 | 0.45 | 20 | 1.0 | 1.25 |
| `twistyBridges` | (35, 5, 3) | 1.0 | 0.5 | 30 | 1.1 | 0.5 |
| `purpleVents` | (8, 7, 7) | 0.35 | 0.65 | 24 | 1.0 | 1.5 |
| `thermalSpires_cave` | (5, 2, 1) | 0.3 | 0.75 | 15 | 0 | 0.8 |
| `crystalCave` | (5, 5, 5.5) | 0 | 0.7 | 20 | 0 | 0（emissive (0.40,0.53,0.98)*0.2） |
| `GlacialBasin_DarkCave` | (255,255,255) | 0 | 3.0 | 0 | 0 | 0 |
| `EndGameAsteroids` | (10, 5, 4) | 0.5 | 0 | 25 | 0 | 0 |
| `wreck` | (25, 7, 12) | 0.4 | 0.3 | 0 | 0 | 1.5 |

### 4.3 体积纹理布局（8³ → 32³）

- `WaterBiomeManager` 用 `biomeIndexMapTexture`（`settingsTextureSize × settingsTextureSize²`，RGBA32，R 通道存群系索引+1）存 3D 索引网格。
- 每帧相机位置更新 3D 滚动窗口 `UpdateForPosition(cam.pos, force)`，只刷新变化的脏区域（`ComputeDirtyRegions`），用 `world.GetBiome(wsPos)` 取群系名，并通过 `GetEnclosingAtmosphereVolume`（Trigger 层碰撞体，按 priority+instanceID 排序）覆盖 `overrideBiome`。
- `BuildSettingsTextures()`：
  1. `BiomeMapUnwrap`：按滚动偏移展开 3D 索引网格；
  2. `RasterizeAtmosphereVolumes`（低精度 8³）：用 `Hidden/AtmosphereVolume` 的 Sphere/Box/Capsule pass 在索引图里写入 `(overrideBiomeIndex+1)/255` 和 `sun.shadowed` 标记；
  3. `BiomeMapLookup`：索引 * 255 + 0.5 → 查 1×N 的群系值纹理；
  4. `BiomeMapBlur5x5x5` 三次（X/Y/Z 各一次）做 3D 高斯模糊；
  5. `SettingsMapResize` 升采样到 32³，并以 MRT 再次高精度光栅化 `AtmosphereVolume`（`ENABLE_MRT`，同时写 extinction/scattering/emissive 三张目标）；
  6. 结果绑定到全局 `_UweExtinctionTexture` / `_UweScatteringTexture` / `_UweEmissiveTexture`，`_UweVolumeTextureSlices = 32`。
- `SetupConstantsForCamera` 设 `_UweCameraToVolumeMatrix = volumeWorldToLocal * cameraToWorld`、`_UweWorldToVolumeMatrix`，相机可随时在体积网格中查值。
- 这些 3D 纹理是 2D 图集形式：宽度=32（x），高度=32*32（y 切片 * 32 + z 切片），shader 中用 `floor(y*32)` 和 `fract(y*32)` 做相邻切片线性插值。

### 4.4 `Hidden/WaterscapeFog` 后处理 Shader

- Pass 状态：`Cull Off`、`ZTest Always`、`ZWrite Off`、无混合（覆盖全屏）。
- 入口：`WaterscapeVolumeOnCamera.OnRenderImage`（`[ImageEffectOpaque]`），`WaterscapeVolume.RenderImage(camera, cameraInside, source, destination)`：
  - `_CameraInside = cameraInside ? 1 : 0`（`cameraInside = Player.main.IsInsideWalkable()`，自由相机时强制 false）。
  - `Graphics.Blit(source, destination, material)`。
- 关键字共 16 个变体，由 `WaterscapeVolume` 和 `AerialPerspective/uSkyFog` 切换：
  - `UWE_FOG_ENABLE` / `UWE_FOG_DISABLE`
  - `UWE_ABOVE_WATER_PLANE` / `UWE_UNDER_WATER_PLANE`
  - `UWE_AERIAL_FOG_ENABLE` / `UWE_AERIAL_FOG_DISABLE`
  - shader 的 `m_NameIndices` 为：`UWE_ABOVE_WATER_PLANE=8`、`UWE_FOG_ENABLE=9`、`UWE_AERIAL_FOG_ENABLE=10`、`UWE_FOG_DISABLE=11`、`UWE_UNDER_WATER_PLANE=12`、`UWE_AERIAL_FOG_DISABLE=13`。
- 像素流程（GLSL `Hidden_WaterscapeFog_p15_0.glsl`）：
  1. 采样 `_MainTex` 原色、`_CameraDepthTexture` 深度、`_CameraGBufferTexture2`（法线，w 分量用于识别天空/特殊表面：`fract(abs(w*1.5)) < 0.25` 时不加雾）。
  2. 由 `_ZBufferParams` 线性化深度 → 世界距离 `d`；`dir = normalize(viewRay * d)`。
  3. 水面平面 `_UweVsWaterPlane = (n, D)`：
     - `tPlane = -D / dot(dir, n)`；若 `tPlane > 0` 且 `tPlane < d`，水面将视线分成两段；水中雾只在水中段积分，空气段走 aerial fog。
  4. **水中段体积雾**：
     - 采样点 `p = _UweCameraToVolumeMatrix * (viewDir * settingsSampleDistance)`（`p = camPos + dirWorld * settingsSampleDistance`），clamp 到 [0,1]，转换到 32³ 图集坐标并做线性切片插值，读 `_UweExtinctionTexture`（xyz=消光, w=startDistance）、`_UweScatteringTexture`（xyz=散射色, w=sunScale*waterTransmission）、`_UweEmissiveTexture`（xyz=自发光, w=ambientScale）。
     - `fogLen = max(waterLen - extinction.w, 0)`（`extinction.w = startDistance`，即 startDistance 以内的水雾被跳过）。
     - 若 `fogLen > 0`：
       - `E = extinction.xyz * _UweExtinctionAndScatteringScale`，`S = scattering.xyz * _UweExtinctionAndScatteringScale`（scale 水面下为 1，水面上最高 10）
       - 相位函数：`phase = ((1-g²)/(4π)) * (1 + g² - 2g*cosθ)^(-1.5)`，`g` 与 cos 来自 `_UweFogMiePhaseConst` 和 `dot(dir, -lightDir)`。
       - 环境光：`ambientLight = _UweFogLightColor.rgb * _UweFogLightColor.a + _UweTopAmbientColor`（`_UweTopAmbientColor` 来自 `uSky_uSkyLight`：`CurrentSkyColor.linear * indirectLightFraction * ambientLight`）。
       - 太阳内散射：`sunExt = E * _UweSunAttenuationFactor`，再按太阳与平面的几何比例 `dot(dir, plane)/max(dot(lightDir, plane), 1e-4)` 计算（GLSL 中与 `*1000` 项合并为指数），最后解析积分。
       - 定义 `E = extinction.xyz * _UweExtinctionAndScatteringScale`、`S = scattering.xyz * _UweExtinctionAndScatteringScale`；GLSL 用 `exp2(x * 1.442695)` 等价 `exp(x)`：
       - `transmittance = exp(-E * fogLen)`
       - `emissiveContrib = (1 - transmittance) / E * emissive`
       - `inscatter = (1 - transmittance) / E * S * phase * light`（太阳几何项按 `extinction * sunAttenuation * dot(dir,plane) / max(dot(lightDir,plane),1e-4)` 计算，见 GLSL 中的 `*1000` 项）
       - `fogged = original * transmittance + inscatter + emissiveContrib`
       - `E` 某分量为 0 时该分量退化用 `fogLen` 处理（GLSL 的 `equal(E,0)` 选择项，避免除零）。
  5. **空气段 aerial fog**（仅在 `UWE_AERIAL_FOG_ENABLE`）：
     - 纯数学近似 uSky 的大气散射：`_SceneFogParams`（`density*1.2011224`, `density*1.442695`, 线性模式项）、`_fParams`（`-startDistance`, `colorDecay`, `scattering`）、`_betaR`、`_betaM`、`_mieConst`、`_miePhase_g`、`_NightZenithColor`、`_NightHorizonColor`、`_SkyMultiplier`、`_colorCorrection`、`_UweFogHeightFallof`。
     - `t = min(exp2(-dist * _SceneFogParams.x), 1)`；再按 `h = saturate(dot(dir, plane) * _UweFogHeightFallof)` 修正为 `t = h * (1 - t) + t`（`t` 越大雾越少）。
     - 天空色按 `NightZenithColor`、`betaR/betaM` 透射、`mieConst` 与 Mie 相位、`SkyMultiplier.x/y`、`ColorCorrection` 计算（入射项还乘 `(1 - _Eclipse)`）；最后取三通道平均色，以 `clamp(_UweFogHeightFallof*0.1 + _SceneFogParams.x*0.05, 0, 1)` 与原雾色混合，再按 `t` 与原色混合。
  6. **混合**：`weight = clamp((specialSurface ? 0 : _CameraInside) + _SpaceTransition, 0, 1)`；`out = lerp(original, fogged, weight)`。即：天空等特殊像素不被雾影响；`_CameraInside` 表示玩家在基地内部；`_SpaceTransition` 来自 `uSkyManager` 太空过渡（0..1）。
- `WaterscapeVolume.SetFogEnabledKeywords` 在 OnEnable/OnDisable/PreRender 切换关键字；`PostRender` 关闭 `_UweFogEnabled`。

### 4.5 水下雾相关辅助

- `AtmosphereDirector` + `AtmosphereVolume`（Trigger 层碰撞体）：进入/离开体积时 Push/Pop `AtmosphereDirector.Settings`，设置 `FogSettings`（`color`, `startDistance=35`, `maxDistance=350`, `absorptionSpeed`, `sunGlowAmount`, `dayNightColor`, `depthDispersion=0.003`, `scatteringScale`）与阳光/环境光；同时 `AtmosphereVolume` 参与 `WaterBiomeManager` 的群系覆盖光栅化。
- `SimpleFogBoxVolume`：继承 `VolumetricObjectBase`，使用内置 shader `"Advanced SS/Volumetric/SimpleBoxFogVolume"` 做局部雾盒（传 `_BoxMin/_BoxMax/_Visibility/_Color`）。
- WBOIT 透明雾体积：`FX/WBOIT-BaseBoxFogVolume`、`FX/WBOIT-BaseCylinderFogVolume`（分别位于 `duplicateassetssorted_assets_bundle2570_...`、`2542_...`）。
- 透明物体渲染为 WBOIT（权重混合无序透明）→ `Hidden/WBOIT Composite` 在最后合成；`WBOIT` 同时验证 `sunShafts` 输出。

## 5. 推进冲击炮（“水汽炮”按最可能的理解）

> 注：官方中文里没有“水汽炮”这个物品；最接近的是 `PropulsionCannon`（“推进冲击炮 / 冲击炮”，引力拖拽/弹射）与 `RepulsionCannon`（“斥力炮”）。若你指的是地图里的喷泉/水汽喷口，见第 6 节。

### 5.1 `PropulsionCannon`（`propulsioncannon.prefab`）

序列化值（MB 390013420508989322）：
| 字段 | 值 |
|---|---:|
| `shootForce` | 50 |
| `attractionForce` | 140 |
| `massScalingFactor` | 0.02 |
| `pickupDistance` | 18 |
| `maxMass` | 1200 |
| `maxAABBVolume` | 120 |
| `firstUseGrabDelay` / `firstUseShootDelay` | 2.5 / 4.0 |
| `energyPerSecond` / `energyPerShot` | 0.7 / 4 |
| `grabTraceRadius` | 1.2 |
| `cameraDistance` | 2.5 |

逻辑：
- **拾取目标** `TraceForGrabTarget()`：从相机沿前向做 `Spherecast(半径 1.2, 距离 pickupDistance=18, mask=~Player)`；跳过 Trigger（除 Useable 层）、已在 `launchedObjects` 的物体；按 `ValidateNewObject`（有 Rigidbody、mass≤1200、可用抓取、能量有电、非 attached Pickupable、AABB 体积 ≤120、视线无遮挡）筛选最近目标。
- **抓取** `GrabObject(target)`：挂/重置 `PropulseCannonAmmoHandler`，`SetCannon`，`ResetHandler` 关重力、加 WorldForces、禁用 Living/Locomotion、禁用碰撞（可选）。`grabbedObject` setter 播放抓取音效、激活 `grabbedEffect`、`fxBeam`，并把 `_OverlayStrength` 驱动到 1。
- **每帧固定更新** `FixedUpdate`（相机目标点 `targetPosition`）：
  - 目标点：相机前向 `cameraDistance + AABB intersectRay 距离`，按 AABB 中心差偏移。
  - 力：`v += normalize(targetPos - objPos) * attractionForce(140) * clamp(dist,1,4) * dt / (1 + mass*0.02)`；
  - 阻尼：`v = Slerp(v, 0, (v * (10 + clamp01(1-dist)^1.75 * 40)) * dt)`（`UWE.Utils.SlerpVector`）。
  - 超过 `pickupDistance*1.5` 或失效自动释放。
- **发射** `OnShoot()`：
  - 有抓取物：`speed = shootForce(50) * min(1, charge/4) / (1 + mass*0.02)`；沿相机前向给速度；若当前速度与发射向点积<0 直接替换，否则 `v*0.3 + shootDir*speed`；调用 `PropulseCannonAmmoHandler.OnShot()`、消耗 4 能量、播放 `fxControl.Play(0)`。
  - 无抓取物：尝试抓取；失败播放失败音效。
- **持续耗电**：`grabbedObject != null` 时 `energyInterface.ConsumeEnergy(dt * 0.7f)`。
- **光束/电效**：`VFXElectricLine[]`（`fxBeam` 下 3 条）每帧设 `origin=muzzle.position`、`target=grabbedObjectCenter`、`originVector=muzzle.forward`；`VFXElectricLine.Update` 用 `segments=60` 点、`originForce=2.0`、噪声参数 `noiseAmplitude=0.16`、`noiseFrequency=(2.18,2.5,3.0)`、`noiseSpeed=(3.0,2.6,2.8)`、`offset`（0/0.66/1.32 等）做正弦抖动线段（LineRenderer）。
- **枪体发光**：`fpCannonModelRenderer.material.SetFloat("_OverlayStrength", clamp01(cannonGlow))`；抓取时 `cannonGlow=1`，空闲按 `dt` 衰减。
- **`PropulseCannonAmmoHandler`**：被抓取时禁用重力、`Continuous` 碰撞、迁移 LargeWorldEntity 注册；发射后 `OnShot()` 启用碰撞、加 `DealDamageOnImpact`、生成 `fxTrailPrefab` 粒子拖尾（每帧跟随物体位置）；3 秒后或首次碰撞 → `UndoChanges()`（恢复碰撞/重力/Living/延迟恢复 Rigidbody 模式/清理 handler）。

### 5.2 相关 Shader / 材质

- `UWE/Marmoset/PropulsionCannon`（bundle2236，2 个 Pass：Pass0 `ZWrite=_ZWrite`、`Cull=_MyCullVariable`，Pass1 ZWrite=1）：
  - 属性含 `_Color`、`_MainTex`、`_BumpMap`、`_SIGMap`、`_SpecTex`、`_GlowColor`、`_GlowScrollColor`、`_ScrollTex`、`_ScrollSpeed`、`_GlowStrength`(0.3)、`_GlowStrengthNight`(0.6)、`_EmissionLM`(0.01)、`_NoiseStr`(0.2)、`_NoiseThickness`(0.05)、`_OverlayStrength`、`_EnableGlow`、`_EnableLighting`、`_EnableMainMaps`、`_EnableMisc`、`_EnableFXPropCannon`。
  - 材质 `Propulsion_Cannon` / `Repulsion_Cannon` 均启用关键字 `FX_PROPULSIONCANNON MARMO_EMISSION MARMO_SPECMAP _ZWRITE_ON`；`_GlowScrollColor=(25,120,750,1)`、`_ScrollSpeed=(0.1,0.1,0,0)`、`_GlowStrength=0.3`、`_NoiseStr=0.2`、`_NoiseThickness=0.05`、`_ScrollTex` 平铺 12×12。
  - 发光部分：GLSL 里以 `_NoiseStr` 与 `_GlowScrollMask` 生成噪声带，`_ScrollTex` 沿 `_ScrollSpeed * time` 滚动，`_GlowScrollColor * glowMask` 叠加；`_OverlayStrength` 控制整体叠加层和枪体充能高亮。
- 光束材质（bundle2200 / repulsion bundle）：
  - `Propulsion_Cannon_Beam`（WBOIT，VFX 通用粒子 shader）：`_Color=(0.4706,0.736,1)`, `_ColorStrength=(50,50,50,0.6)`, `_MainTex_Speed=(1.6,0,0)`, `_MainTex_TriplanarUV=(1,1,1)`，`_RefractStrength=0.01`，`_Mode=2`, `_FresnelFade=5`, `_InvFade=0.87`。
  - `x_PropulsionCannoGrabbedEffect`（WBOIT）：`_ColorStrength=(25,25,25,20)`，`_FresnelPow=4`，`_FresnelFade=1.5`，`_RefractStrength=0.2`，`_Mode=3`，`_MainTex_Speed=(0.15,0.2,-0.15,-0.15)`，`_MainTex2_Speed=(-0.15,-0.15)`。
  - `x_RepulsionCannon_Beam`：`_ColorStrength=(4,4,4,0.2)`，`_RefractStrength=0.12`，`_Mode=3`，`_MainTex_Speed=(1,0.1)`，`_MainTex2_Speed=(0.25,0)`。
- 电击/能量线模型与材质在 `propulsioncannon.prefab` 的 `xPropulsionCannon_Beams` 子物体下；`VFXElectricLine` 是通用 LineRenderer 扰动脚本。

### 5.3 `RepulsionCannon`（斥力炮）

- 常量（源码，非序列化）：`shootForce=70`、`massScalingFactor=0.005`、`maxDistance=35`、`maxMass=1300`、`maxAABBVolume=400`、`energyPerShot=4`、`sphereTraceRadius=1`。
- `OnToolUseAnim`：`Spherecast(cam.pos, 1f, forward, 35f, ~Player)`，对每个命中物体：`falloff = 1 - clamp01((dist-1)/35)`；速度 `forward * falloff * min(1, charge/4) * 70 / (1 + mass*0.005)`；无视 MeshCollider；Pickupable/Living 或 (mass≤1300 且 AABB 体积≤400) 才可推；累计质量 `num3`，玩家反推 `-forward * clamp01(sumMass/100) * 15` 速度；消耗 4 能量，播 `bubblesFX` 粒子在枪口位置。
- `ShootObject` 同样用 `PropulseCannonAmmoHandler` 触发拖尾/撞击伤害。
- `Repulsion_Cannon` 模型材质与 Propulsion_Cannon 使用同一个 shader，序列化的 float 参数一致，仅颜色/贴图不同；`x_RepulsionCannon_Beam` 见上。

## 6. 如果你说的“水汽炮”是喷泉/蒸汽喷口

- `Geyser`（`geyser.prefab` / `geyser(sphere).prefab` / `geysershort.prefab`）：
  - `CapsuleCollider` 触发；`Start()` 在自身位置生成 `warningSmokeParticles` 与 `eruptionParticles` 两个粒子系统，`warningSmokeEmitter.Play()`、`eruptionEmitter.Stop()`；按 `eruptionInterval + random*eruptionIntervalVariance` 定时 `Erupt()`。
  - `Erupt()`：`eruptionEmitter.Play()`、`warningSmokeEmitter.Stop()`、播 FMOD `event:/env/geyser_erupt`，持续 `eruptionLength` 后切回；喷发期间 `OnTriggerStay` 对 `LiveMixin` 每秒 `damage=20` 的 Fire 伤害。
  - 粒子 prefab：`xgeyser_eruption.prefab_f14850f8...`、`xgeyser_warning.prefab_f76822ec...`；材质/粒子在 VFX 通用 shader 体系里（`UWE/Particles/...`、`FX_UNDERWATER`、`WBOIT` 关键字）。
- `VFXWaterSpray`（基地漏水/喷水）：用射线找到碰撞面或水面（`GetPuddleOnWaterPlane` 求射线与水面的交点），生成 `puddlePrefab`/`flowMarkPrefab` 粒子，`waterlevel` 与 `isInBase` 控制水在基地内的水位；材质列表在 `InitMaterials` 收集并动态更新。
- 热泉/喷口相关材质名（catalog 中）：`Assets/Waterscape/WaterFoam.tga`、`Assets/Materials/vfx/waterSpray_01_add.mat`、`waterSpray_01_alpha_Lit.mat`、`thermalWaterfall_baseSheets.mat`、`thermalWaterfall_stringySheets.mat`、`arctic_mountains_hotsprings_WaterPlane.mat`、`brinicleWaterFoam.mat` 等。

## 7. 移植到 HDRP（ProjectEuropa）要点

- **架构映射**：
  - `WaterSurface` → 自定义 HDRP `CustomPass`/`RenderPipelineManager` 或 `ShaderGraph` + 动态细分/Compute；核心是 `HeightFieldMesh` 的 CPU/Burst 自适应三角形 LOD；HDRP 可改用 `WaterSystem`（2022+），但这里要实现原版“位移图 + 屏幕空间折射/反射 + 内联体积雾”。
  - `WaterscapeVolumeOnCamera` 的 `[ImageEffectOpaque]` → HDRP `CustomPass`（`BeforeTransparent` / `AfterOpaque`），并使用 HDRP 的 `_CameraDepthTexture` + `_NormalBufferTexture` GBuffer 判断天空。
  - 3D 群系 LUT → HDRP `Volume` 或 `Texture3D` 资源；原版是 8³ 索引 + 32³ 值图集，可直接移植为 32³ RGBA Half 三张 3D 纹理，或 2D atlas 兼容移动端。
  - `uSkyManager` 全局色 → HDRP `Physically Based Sky`/`SkySettings` 或保留原 uSky 常量；需要 `_UweFogLightColor`、`_UweTopAmbientColor`、`_betaR`、`_betaM` 等驱动雾色。
  - `WaterSunShaftsOnCamera` → HDRP 屏幕空间后处理 Volume 或 `CustomPass`（需开启 Depth/Shadow 采样）；`WBOIT` → HDRP 透明排序或自制 WBOIT CustomPass。
- **直接可用的数学**：第 2、3、4 节的公式均来自解出的 GLSL / C#，可直接改写成 HLSL；`glsl/` 下保留了全部源码级证据（HLSLcc 输出，`u_xlat` SSA 风格，可对照变量名）。
- **注意**：原版海面是透明队列且 `Cull Off`、`ZWrite=1`，依赖 `BeforeForwardAlpha` 复制相机颜色做屏幕折射；在 HDRP 中需要复制颜色/深度缓冲（`_CameraOpaqueTexture`/`_CameraDepthTexture` 或自定义 RT），并保证海面绘制在雾后处理之后或内联雾。
- **参数单位**：`WaterscapeVolume.Settings.absorption` 注释为 `1/cm`，且 shader 中太阳项有 `*1000` 的换算，移植时先做原版参数直译并对比截图，不要先“物理化”改单位。

## 8. 已验证与未确认项

已验证：
- 从 `main.unity` / shader bundle 实际读出上述组件字段、Shader 属性、渲染状态与材质参数
- 从 platform 15 程序块解出上列 shader 的 GLSL；`glsl/` 文件均由 AssetBundle 数据直接解出
- 群系雾公式与 101 个群系表来自 `mb_812.json`
- 推进冲击炮的参数来自 `propulsioncannon.prefab` 序列化对象与 ILSpy 反编译

未确认 / 限制：
- `settingsSampleDistance` 为 GLSL 全局 uniform，但 C# 反编译结果里未找到显式赋值（可能由引擎/其他程序集/默认值设置）；若移植需自行定为采样偏移（原版值需运行时验证）。
- Shader 的 16 个 `WaterscapeFog` 关键字变体中只保留了 4 个片段变体的 GLSL 文件（`p15_0/2/4/6`），其余为顶点/不同关键字组合；具体关键字→变体对应关系以 `m_SubPrograms` 的 keyword mask 为准。
- `UpdateSpectrum` 是 ComputeShader（`m_SubProgramBlob` 非 GLSL），其逐行实现未展开；C# 侧的 Phillips 谱与 FFT512x512 已记录。
- D3D11 程序块（platform 4）为 DXBC 而不是 GLSL；本文数学以 platform 15 的 GLSL 为准，二者应等价，但未逐指令比对。
- 反编译得到的 `ShaderPropertyID` 在 `Assembly-CSharp-firstpass.dll`，本文只引用与水体相关的常量；完整常量表可反编译该 DLL 获取。


## 9. 接入 ProjectEuropa（HDRP 17.7 / Unity 7000.0.0b2，Sea 场景）

已落地文件：

```
Assets/GameMain/Resources/SubnauticaZero/Water/
├─ WaterFoam.png                 WaterFoam (1024², 游戏原贴图)
├─ FoamBubbles.png               FoamBubbles (512², 游戏原贴图)
├─ WaveBump.png                  LensWater noise texture (1024², 游戏原贴图)
├─ WaterDisplacementAtlas.png    64 帧 WaterFrame00..63 打包 8×8 (2048², RGBA32)
├─ WaterCausticsAtlas.png        64 帧 WaterCaustics00..63 打包 8×8 (2048², RGBA)
├─ WaterBiomes.json              101 个群系雾气参数（完整表）
├─ OceanSurface.mat              海面材质（引用 EuropaOceanSurface.shader）
├─ WaterUpdate.mat               位移/法线/泡沫更新材质
└─ UnderwaterFog.mat             全屏雾材质

Assets/GameMain/Rendering/Shaders/
├─ EuropaOceanSurface.shader     HDRP 透明队列海面（正反面、折射/反射、水下 Snell/TIR、泡沫、内联雾）
├─ EuropaWaterscapeFog.shader    HDRP CustomPass 全屏雾（BeforeTransparent）
├─ EuropaWaterUpdate.shader      位移帧插值 → 法线 → 单张泡沫图混合
└─ SubnauticaWaterCommon.hlsl    统一雾积分（后处理与海面共用）

Assets/GameMain/Resources/SubnauticaZero/Terrain/
├─ treespires_ground_mud_01_a_*.png  原版泥地顶面/法线/SIG 贴图（2048/1024）
├─ treespires_ground_rock_01_a_*.png 原版岩面顶面/法线/SIG 贴图（2048/1024）
└─ SeaTerrain.mat                 海床材质（Europa/Sea Floor）

Assets/GameMain/Resources/SubnauticaZero/TreeSpires/
├─ TreeSpires_manifest.json       16 个原版 prefab、28 个网格组、12 个材质
├─ *.bytes                        原版 LOD0 网格（129,066 顶点 / 168,390 三角）
└─ *.png                          原版漫反射/法线/发光贴图（23 张）

Assets/GameMain/Prefabs/World/IceFloes/    7 种浮冰预设
Assets/GameMain/Art/Environment/Ice/Floes/ 原生 Mesh 资源
Assets/GameMain/Resources/SubnauticaZero/IceFloes/
└─ ice_floating_01_diffuse/normal/spec.png  原版冰面贴图
SourceArt/IceFloes/              原始网格和布局存档，不参与运行时加载

Assets/GameMain/Scripts/Ocean/
├─ EuropaOcean.cs                运行时编排：资源加载、512² RT、海面网格、群系参数、全局 uniform
├─ EuropaSeaTerrain.cs           分块海床、洞穴、岩拱与碰撞
├─ EuropaTreeSpires.cs           深海岩架上的柱林、珊瑚、悬崖灯笼和喷口
├─ EuropaVentPlumes.cs           热泉烟柱与矿物颗粒
├─ EuropaShoals.cs               分层游动鱼群
├─ EuropaIceFloe.cs              单块浮冰的起伏、漂移和相位
├─ EuropaIceFloes.cs             浮冰倒影与水线
└─ EuropaSeaCamera.cs            驾驶舱及艇外跟随视角
Assets/GameMain/Rendering/Shaders/
├─ EuropaSeaFloor.shader         世界坐标三平面泥岩混合
├─ EuropaSeaFlora.shader         独立生物发光、表面光照与接触阴影
├─ EuropaIce.shader              冰原与浮冰共用的冰层、裂纹、霜雪和透光
└─ EuropaIceFloe.shader          裂隙下部冰体和水线
Assets/GameMain/Scripts/Rendering/EuropaWaterscapeFogPass.cs  HDRP CustomPass
 Assets/GameMain/Art/SubnauticaZero/Editor/SubnauticaWaterImport.cs  纹理导入设置（线性、无压缩、无 sRGB）
 Assets/GameMain/Prefabs/World/SeaOcean.prefab   海面 + 雾 CustomPassVolume
 Assets/GameMain/Prefabs/Systems/SeaCamera.prefab  潜艇驾驶相机

Assets/GameMain/Art/SubnauticaZero/PropulsionCannon/  推进/斥力冲击炮原版贴图与光束网格
├─ Propulsion_Cannon.png / _normal / _spec / _illum / _mask
├─ Repulsion_Cannon.png / _spec / _illum
├─ voronoi_tile_02.png
└─ x_RepulsionCannon_Beam.obj
```

打开 `Assets/GameMain/Scenes/Sea.unity` 进入 Play。场景使用独立的海洋曝光与天空配置，不改动冰原和轨道场景。直接移动鼠标转向，按 `Esc` 释放光标，左键点击游戏画面恢复控制。

- 在 `Sea` 场景的 `SeaIceFloes` 下移动、旋转或复制浮冰预设，使用等比缩放。Transform 是漂浮锚点，`Phase` 控制漂移相位。保存场景即可保留布局。
- 七种浮冰使用独立的 `EuropaIceFloe` 材质，`Snow Coverage` 和 `Snow Depth` 分别调节积雪覆盖和厚度。冰原与裂隙上层仍使用 `M_Metallic_Ice_Lake_1`，不再影响浮冰。起点前方两侧可近看积雪和冰缘，中间留有航道。
- `SeaOcean` 的海浪按 5 秒一轮播放，浮冰跟随同一组波浪。`Foam Rate` 和 `Foam Decay` 控制白沫产生和消散的速度。靠近浮冰可观察冰缘泡沫和倒影。
- 在 Game 视图按 Q/E 下潜和上浮。仰视时，透过波面可见的天空随下潜逐渐收窄，亮度约在 47 米达到峰值。不叠加额外的水下光柱、镜头水线、水膜或水滴。
- `SeaRift` 是固定冰裂隙，浮冰分布在两壁之间。沿冰壁下潜至冰底以下可进入开阔海域。
- 进入场景时从潜艇前窗望向西侧珊瑚礁。上浮可看浮冰和海面倒影；下潜几米仰视可看蓝绿色冰底和透光变化。在 88 米深处抬头可见折射亮窗。
- 沿起点下潜至约 400 米，前方是原创玄武岩海沟。向 +Z 游到主拱下方，左右有阶地和洞口。相机和潜航器遇岩壁会滑移，潜航器用 PageDown 下潜、PageUp 上浮。
- 在岩架边缘可见柱林、珊瑚和发光灯笼。低处有热泉、矿物颗粒和随水流扩散的烟柱。鱼群分布在浅水、中层以及海床上方。
- 起点前方是连续陆架。左前方 `(-11,-5,-12)` 是紫色矮草与珊瑚浅滩，沿沙沟向北到 `(5,-18,15)` 是潮汐岩桥。向东到 `(40,-18,4)` 可进入带状海藻林。沿陆架前缘向下可以到达反悬岩壁下的深海沟。
- 鲸类在起点南侧的外海巡游，不再从潜艇窗前排队经过。座头鲸巡游中心为 `(-92,-43,-134)`，抹香鲸在 `(-31,-152,-202)` 附近。
- 两条巨型灯笼鱼分别在 `(32, -111, -96)` 和 `(7, -291, -106)` 周围约 30 米半径内巡游。海沟东南侧 `(28, -400, -43)` 附近有发光菌岩群。
- `SeaMarineLife/Shelf Habitats` 按栖息地分组；独立预设在 `Assets/GameMain/Prefabs/World/Marine/`。用 **Tools → Europa → Rebuild Shelf Habitats** 根据地形重建布点和接触阴影。重建会替换该组内的手动调整；需保留的手工布置请放在组外。鱼类的初始朝向即巡游起始方向，`EuropaReefSwimmer` 的 `Radius`、`Speed`、`Vertical Travel` 控制巡游半径、游速和起伏，`Drift` 让水母保持竖直。
- `Europa/Sea Flora` 材质的 `Surface` 区分鳞片鱼、光滑鱼皮、叶片、珊瑚和岩石。`Roughness` 越低，高光越集中。鱼类和叶片沿用 `Motion` 的尺寸和轴向，珊瑚及岩石分别用 `Reef micro slopes` 和 `Sediment and cavities` 补充细节。近处水雾较淡，远景保留水体颜色与纵深。
- 浅海的沙脊、碎砾、裸岩和附着藻随坡度与海床起伏过渡。海草和珊瑚倾向于生长在有附着层的区域。石块顶部可见积沙，叶尖比叶根更透光。
- `Resources/Ocean/Growth` 的卷叶海带、球茎藻和琥珀藻组成林冠，底层混种多孔草和两种遗迹草。浅滩的 `Coral*`、`Plant*` 与 `GlowLettuce` 预制体使用 `Art/Environment/Marine/Vegetation` 下的独立 FBX。修改植被颜色、发光或随流摆幅时，编辑该目录内对应的材质。
- 沿 +X 向东约 45 米可进入海带林，`SeaOcean` 的 `kelpBiome` 指定这片水域的预设（默认 `kelpForest`）。向东离开海带林后，约 230 米处是青色陆架。沿起点下潜，水体在 18–96 米过渡到中层，96–235 米过渡到深海。`biomeName`、`shelfBiome`、`twilightBiome`、`abyssBiome` 分别指定开阔浅海、陆架、中层、深海的水体预设。修改后重新启用组件。
- 潜航器的 `NoseLight` 控制水下照明方向，`Dive Light Range` 控制光束范围。`SeaOcean` 的 `Caustic Strength` 控制鱼群、地形和艇身的水下焦散。焦散按 25 帧/秒循环混合 64 帧，沿折射的阳光方向每 2 米平铺，6 至 70 米深度逐渐淡出。
- 水下仰视时，透光窗口由 `Refraction Index` 决定，窗口外显示水体散射而非海底或潜艇的镜像。浮冰倒影只在拍摄倒影的水上相机中显示。水下基地裁剪与推进冲击炮玩法未接入。


## 10. 载具水下气泡/水流拖尾（Vehicle WaterTrail）

用户确认的“水泡”不是冲击炮或海面泡沫，而是载具在水中游动时，从前/侧方沿尾部向后拖出的气泡与水流水花（Subnautica Below Zero 的 `WaterTrail_bubbles*` / `xSeamothTrail` 粒子系统）。

### 原版 prefab 证据

Seatruck（`seatruck.prefab_2574f3a3f8cfd2d3717bdb922558d925.bundle`）：

- 层级：`SeaTruck/FX/xSeamothTrail/WaterTrail_bubblesLeft`、`WaterTrail_bubblesRight`
- `xSeamothTrail` 本地位置 `(1.84, 0.027, 0.56)`，旋转 Y=180°，缩放 `0.5`（锥形粒子方向因此指向载具后方）
- 两侧 `WaterTrail_bubbles*` 使用同一材质 `bubble_01_sheet_premul_underwaterClipCloseVertexLit`（`ParticlesUBER` 粒子 Shader，关键字 `FX_LIGHTMODE_VERTEX FX_NEARCLIP FX_REFRACT FX_SOFTEDGES FX_UNDERWATER WBOIT`）
- 主模块：`looping=true`, `playOnAwake=false`, `moveWithTransform=true`, `useRigidbodyForVelocity=true`, `scalingMode=Shape`, `maxNumParticles=45`
- 寿命 `2–4 s`，初速 `0.5–5 m/s`，尺寸 `0.05–0.2`，重力系数 `-0.1`（负值，气泡整体上浮），起始旋转 0–360°
- 发射：每秒 15 颗/侧，锥体 `angle=12°`, `length=5`, `radius=1`, `radiusThickness=1`
- 生命周期：尺寸 `1→0` 线性缩小；Alpha `1→0` 线性淡出；旋转速率 `±80°`
- 贴图序列帧：`bubble_01_sheet`（256×256，`numTilesX=8`, `numTilesY=4`，`cycleCount=2`，Random Row，30 fps，整张图集播放）

Seamoth（`seamoth.prefab_06d6d963842e357f6062d4a1cedd6cbb.bundle`）：

- `Model/xSeamothTrail`（粒子系统即 `SeaMoth.bubbles`，在 `OnPilotModeBegin()` 中 `Play()`，`OnPilotModeEnd()` 中 `Stop()`）：位置 `(0, -0.106, -2)`，旋转 Y=180°，缩放 `0.5`；材质 `waterBlob_01_sheet_premul_underwaterClipClose`（`ParticlesUBER`，关键字 `FX_NEARCLIP FX_SOFTEDGES FX_UNDERWATER WBOIT`）
  - 寿命 `4 s`，初速 `1–2 m/s`，尺寸 `2.8–3.5`，`maxNumParticles=8`，每秒 2 颗
  - 锥体 `angle=5°`, `length=5`, `radius=1`；尺寸 `0.7→1`；Alpha 曲线 `0 → 0.235 (t≈0.07) → 0`
  - 贴图序列帧：`waterBlob_01_sheet`（1024×1024，`numTilesX=5`, `numTilesY=5`，`cycleCount=4`，Random Row，30 fps）
- `xSeamothTrail/WaterTrail_bubbles`：位置 `(0,0,0)`，旋转 Y=180°，缩放 `0.5`；材质 `bubble_01_sheet_premul_underwaterCamera`（`FX_REFRACT FX_SOFTEDGES FX_UNDERWATER WBOIT`）
  - 寿命 `2–4 s`，初速 `0.5–2 m/s`，尺寸 `0.05–0.12`，`maxNumParticles=15`，每秒 8 颗；锥体 `angle=12°`, `length=5`, `radius=1`；其余同 8×4 气泡图集

原版粒子 Shader 为 `ParticlesUBER`（bundle 内 pathID `-2188259611642823778`），通过 `_MainTex` 读取图集，并带 `FX_SOFTEDGES`（软粒子）+ `FX_NEARCLIP`（近裁剪）+ `FX_REFRACT`（背景折射）+ `WBOIT`（顺序无关加权透明）。材质使用 `_SrcBlend=One`、预乘输出、`_ColorStrength=2`（气泡）/`1`（水花）。完整模块数据见 `data/vehicle_watertrail_particles.json`，材质参数见 `data/vehicle_watertrail_materials.json`。

### 导出的贴图与 ProjectEuropa 接入

```
Assets/GameMain/Resources/SubnauticaZero/VehicleBubbles/
├─ Bubble01Sheet.png             bubble_01_sheet 原版 256×256 8×4 帧气泡图集
├─ WaterBlob01Sheet.png          waterBlob_01_sheet 原版 1024×1024 5×5 帧水花图集
├─ EuropaVehicleBubble.mat       气泡粒子材质
├─ EuropaVehicleWaterBlob.mat    水花粒子材质
└─ (两个 .mat 走 EuropaVehicleBubble.shader)
Assets/GameMain/Rendering/Shaders/EuropaVehicleBubble.shader   HDRP ForwardOnly 透明粒子 Shader
Assets/GameMain/Scripts/Ocean/EuropaVehicleWake.cs             运行时重建原版参数的双侧气泡锥 + 水花锥
Assets/GameMain/Scripts/Ocean/EuropaSeaVehicle.cs               Sea 场景可移动测试潜航器
Assets/GameMain/Prefabs/Vehicles/SeaSubmersible.prefab          A945 Odyssey 潜航器 + EuropaSeaVehicle + EuropaVehicleWake
Assets/GameMain/Art/Vehicles/A945 卡通潜艇/Materials/           HDRP/Lit 材质和线性 Mask Map
```

HDRP 移植说明：

- `EuropaVehicleBubble.shader`：`Blend One OneMinusSrcAlpha` 预乘透明、`ZWrite Off`、`ZTest LEqual`、`Cull Off`；粒子系统直接把 8×4 / 5×5 图集当前帧写入 `TEXCOORD0`，Shader 直接采样 `_MainTex`；顶部注释与参数保留原版 `_ColorStrength`。
- 用 `LoadCameraDepth` 实现原版 `FX_SOFTEDGES` / `FX_NEARCLIP` 的软交叠与近裁剪淡出（`_SoftDistance`, `_NearFade`）。
- 气泡和水花使用与海面、背景相同的水体散射和衰减，出水时淡出。
- 未移植 `WBOIT`（HDRP 无内置 WBOIT；使用预乘 Alpha 按距离排序）与 `FX_REFRACT` 屏幕折射（避免在透明队列破坏海面折射颜色金字塔）；视觉上保留原版的白色预乘气泡/水花、闪烁序列帧和雾衰减。
- `EuropaVehicleWake` 在 `Awake()` 中动态创建三个 `ParticleSystem`（`WaterTrail_waterBlob` + `WaterTrail_bubblesUpper/Lower`），参数取自上表：每个推进器每秒发射 15 个气泡，寿命 `2–4`、初速 `0.5–5`、尺寸 `0.05–0.2 × bubbleSizeScale`、锥角 12°、8×4 图集 2 循环；水花 `2/s`、寿命 4、初速 1–2、尺寸 2.8–3.5、锥角 5°、5×5 图集 4 循环；`simulationSpace=Local` 对应原版 `moveWithTransform=true`。
- 发射强度由载具速度和是否在水下驱动：`emit = saturate((|ForwardSpeed| - 0.1) / (2.2 - 0.1))`，离水或静止时停止发射并自然淡出，匹配“载具在水中游动时才有拖尾水泡”。

Sea 场景测试：

- `Sea Submersible` 初始位置 `(0, -4, -26)`，朝向西侧礁台。预设使用约 4.4 米长的 Odyssey 模型，`NoseLight` 位于艇首灯组，两个气泡发射器对应艇尾上下推进器。
- 艇壳沿用水下环境的焦散图集和 `Caustic Strength`。透明舷窗与灯组不接收额外投影。
- 默认坐在 `DiveCabin` 驾驶舱内，仪表从左到右显示艇体深度（米）、航向（度）和纵向速度（米/秒）。`V` 切换艇内和艇外跟随视角，艇外按住左键横向拖动可环视艇身。松开推进键后减速悬停。
- `W/S` 前进或倒车，`A/D` 转向，`Q/E` 下潜或上浮；也可用方向键与 `PageDown/PageUp`。直接移动鼠标控制航向和俯仰，`R` 回正俯仰，左 Shift 加速。
- `Sea Camera` 的 `Pilot Fov` 控制驾驶位垂直视场角（默认 84°，范围 70°–100°），不会改变仪表大小或艇外镜头。
- `SeaSubmersible` 的 `EuropaVehicleWake` 可调 `wakeScale`, `bubbleSizeScale`, `bubbleEmission`, `waterBlobEmission`, `wakeOrigin`, `bubbleSeparation`（默认值对齐原版或为便于观察做了尺寸适配）。

如需手动恢复数据贴图的导入设置，可使用 `Tools/Europa/Reimport Subnautica Water Textures`。
