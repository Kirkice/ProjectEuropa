# Subnautica: Below Zero Floating Ice Floes — Migration Report

Source: `G:/Program Files (x86)/Steam/steamapps/common/SubnauticaZero` (Unity 2019.4.36f1 bundles),
extracted with UnityPy 1.25.4 by `C:/Users/KirkH/decomp/export_ice_floes.py`.

## Assigned outputs

```
Assets/GameMain/Resources/SubnauticaZero/IceFloes/
├─ IceFloes_manifest.json             meshes, bounds, material/texture metadata
├─ IceFloes_placements.json           24 curated Sea placements (consumed at runtime)
├─ ice_floating_01_single_a.bytes     275 verts / 474 tris
├─ ice_floating_01_single_b.bytes     544 verts / 956 tris
├─ ice_floating_01_single_c.bytes     170 verts / 286 tris
├─ ice_floating_01_cluster_a.bytes    1978 verts / 3432 tris
├─ ice_floating_01_cluster_b.bytes    1533 verts / 2672 tris
├─ ice_floating_01_cluster_c.bytes    989 verts / 1716 tris
├─ ice_floating_01_cluster_d.bytes    1159 verts / 2002 tris
├─ ice_floating_01_diffuse.png        2048×2048 RGB, sRGB
├─ ice_floating_01_normal.png         1024×1024 RGB, linear, Normal map (re-encoded)
├─ ice_floating_01_spec.png           1024×1024 RGB, linear
├─ EuropaIceFloe.mat                  Resources material using Europa/Ice Floe
└─ *.meta                             TextAsset / PNG / folder / material importers
Assets/GameMain/Rendering/Shaders/EuropaIceFloe.shader (+ .meta)
Assets/GameMain/Scripts/Ocean/EuropaIceFloes.cs (+ .meta)
Docs/SubnauticaZero_Waterscape/IceFloes_REPORT.md   (this file)
```

## Mesh extraction

Each prefab bundle has one active `*_LOD0` GameObject; collision nodes (`*_collision`,
`BoxCollider`/`MeshCollider`) are skipped. The LOD0 node carries a `-90°` X rotation
(Subnautica source meshes are Z-up); the hierarchy transform from prefab root to LOD0 is baked
into vertices/normals so the exported geometry is Y-up and root-local (the source prefab's world
placement ~(-1490, 0..38, -900) is dropped). Vertex stream is the 28-byte legacy layout
(pos half4 @0, normal half4 @8, tangent half4 @16, uv half2 @24) read from the `.resS` file
referenced by `m_StreamData` (offset-aware; `cluster_a` LOD0 starts at offset 672).

| Mesh | Source bundle | Verts | Tris | Bounds min (x,y,z) | Bounds max (x,y,z) |
|---|---|---:|---:|---|---|
| ice_floating_01_single_a | single_a | 275 | 474 | (-1.991, -0.772, -3.121) | (1.991, 0.772, 3.121) |
| ice_floating_01_single_b | single_b | 544 | 956 | (-4.738, -1.201, -2.924) | (4.738, 1.201, 2.924) |
| ice_floating_01_single_c | single_c | 170 | 286 | (-2.430, -0.792, -1.484) | (2.430, 0.792, 1.484) |
| ice_floating_01_cluster_a | cluster_a | 1978 | 3432 | (-6.203, -2.865, -4.180) | (6.293, 2.865, 4.207) |
| ice_floating_01_cluster_b | cluster_b | 1533 | 2672 | (-4.840, -1.401, -4.469) | (5.402, 2.141, 2.830) |
| ice_floating_01_cluster_c | cluster_c | 989 | 1716 | (-4.582, -1.849, -5.078) | (4.742, 1.810, 5.289) |
| ice_floating_01_cluster_d | cluster_d | 1159 | 2002 | (-5.387, -0.747, -5.090) | (7.027, 1.723, 5.887) |

All 7 meshes have a single submesh/material (`ice_floating_01`), unit-length normals, UVs in
[0,1], and 100% triangle winding agreement with vertex normals. Collision meshes skipped:
cluster_a 28 verts, cluster_b 37 verts, cluster_c 60 verts; singles use primitive colliders.

Binary format (`.bytes`, little-endian): `int32 vertexCount, int32 indexCount, float32 pos[3n],
float32 normal[3n], float32 uv[2n], int32 indices[m], float32 boundsMin[3], float32 boundsMax[3]`.
`EuropaIceFloes.cs` reads the file, rebuilds the `Mesh` (vertices/normals/uvs/triangles),
calls `RecalculateBounds()` and `UploadMeshData(true)`.

## Material and textures

Source material `ice_floating_01` (bundle
`duplicateassetssorted_assets_bundle1418_8eaa18867df7fb07f5cac6788fd9d9b7.bundle`,
pathID -7281464973306371072):

- Shader reference: external PPtr `{m_FileID: 1, m_PathID: -2890442202465707664}` (Marmoset
  UWE ice shader in another `duplicateassetssorted` bundle; not located/extracted).
- Keywords: `MARMO_SPECMAP UWE_DETAILMAP UWE_RBD_FLOATING UWE_RDB_FLOATING UWE_SURFACE_FLOATING _ZWRITE_ON`.
- Extracted textures:
  - `ice_floating_01_diffuse` — 2048×2048, source DXT1 sRGB → `ice_floating_01_diffuse.png` (2048×2048 RGB, sRGB import).
  - `ice_floating_01_normal` — 1024×1024, source DXT5. Raw decode has R=1 constant, G/B≈Y, A=X
    (Unity DXT5nm-style packing); re-encoded to a standard tangent-space RGB normal map
    (R=X, G=Y, B=Z, reconstructed Z) → `ice_floating_01_normal.png` (1024×1024 RGB, linear,
    `textureType: 1` Normal map).
  - `ice_floating_01_spec` — 1024×1024, source DXT1 (source flagged sRGB) → `ice_floating_01_spec.png`
    (1024×1024 RGB, linear import per project convention). Content: R low (0.03..0.58), G/B mid
    (0.12..1.0), A constant 255.
- Unresolved material details:
  - Detail maps `_DetailDiffuseTex` / `_DetailBumpTex` / `_DetailSpecTex` (external PPtrs,
    fileIDs 3/2/4) and `_SIGMap` (pathID -4762619818476175425) were not extracted; the base
    diffuse/normal/spec maps cover the visible look.
  - Source shader source/GLSL was not located, so the exact `MARMO_SPECMAP` channel convention is
    inferred: R treated as roughness (low = clear glossy ice, high = frosted cracks / snow),
    G/B treated as a teal specular tint. Exposed as shader property; tunable.
  - Vertex colors are disabled in the source material (`_EnableVertexColor = 0`); no vertex
    color stream was exported.

Required Unity import settings (encoded in the `.png.meta` files): diffuse sRGB, mipmaps on,
max size 2048, wrap repeat, trilinear/aniso 4; normal + spec linear (`sRGBTexture: 0`);
normal `textureType: 1` (Normal map); `.bytes`/`.json` are `TextAsset` (`TextScriptImporter`).

## Shader — `EuropaIceFloe.shader` (`Europa/Ice Floe`)

HDRP unlit-style opaque shader following `EuropaSeaBackdrop.shader`: `DepthForwardOnly`
(`ColorMask 0`, `ZWrite On`) + `ForwardOnly` (`ZTest Equal`, `ZWrite Off`), `Cull Back`,
properties `_MainTex`, `_BumpMap`, `_SpecTex`, `_SnowColor`, `_SnowTint`, `_SnowCoverage`,
`_SnowScale`, `_IceTint`, `_BumpScale`, `_SunScale`, `_AmbientSky`, `_AmbientGround`.

- Snow cap: `smoothstep` over geometric normal `y` perturbed by two octaves of world-XZ value
  noise; blends between `_SnowTint` and `_SnowColor`; snow flattens normal-map relief.
- Ice: diffuse texture × `_IceTint`; normal map through a derivative tangent frame (mesh has no
  exported tangents). Spec/roughness from `_SpecTex` (R → roughness, GB → dielectric F0 tint).
- Lighting (pre-exposed linear RGB, clamped to 0..1.5 for Neutral tonemap):
  sun direction `_OceanFogSunParams.xyz`, direct radiance `_OceanFogLightColor.rgb * _SunScale`
  (GGX + Smith + Schlick, Lambert diffuse), hemisphere ambient `_AmbientSky`/`_AmbientGround`
  plus a soft sky reflection on clear ice.
- Above/below water: `GetAbsolutePositionWS(GetCurrentViewPosition()).y > _OceanWaterLevel`
  (absolute camera position — `_WorldSpaceCameraPos` is camera-relative in HDRP, matching
  `EuropaWaterscapeFog.shader`) selects prelit shading; otherwise outputs raw albedo clamped to
  ≤1 so the waterscape fog pass (`OceanLightHit`) applies underwater lighting.
- Globals used are declared at file scope: `_OceanWaterLevel`, `_OceanFogSunParams`,
  `_OceanFogLightColor` (pushed by `EuropaOcean.PushFogGlobals()`).

## Runtime — `EuropaIceFloes.cs`

`public EuropaIceFloes(float waterLevel)`, `public void Draw(Camera cam)`, `public void Dispose()`.
Loads `Resources/SubnauticaZero/IceFloes/IceFloes_placements.json` via `JsonUtility`, loads each
referenced mesh as a `TextAsset` and each texture via `Resources`, instantiates the material from
`Resources/SubnauticaZero/IceFloes/EuropaIceFloe.mat` (fallback `Shader.Find("Europa/Ice Floe")`),
and renders every placement each frame with `Graphics.RenderMesh` (`ShadowCastingMode.Off`,
`receiveShadows = false`, `LightProbeUsage.Off`, `ReflectionProbeUsage.Off`). Instances are
`Matrix4x4.TRS(position + waterLevel on Y, Euler(tiltX, yaw, tiltZ), uniform scale)`.

## Placements

24 deterministic floes in local Sea coordinates (water level 0), camera spawn (0, 1.45, -30)
facing +Z; the 0..20 m corridor ahead (z ∈ [-30, -10], |x| < 15) is clear.

- x range -300..140 (within -450..+450), z range -7..640 (within -10..+650).
- 5 small singles near (-7..+13 m), 9 singles/clusters mid-near (22..130 m), 10 large clusters
  and wide singles far (150..640 m), scale 0.65..5.6.
- Root `y = yFactor * scale` with `yFactor` in 0.05..0.30 (inside the specified -0.4..0.6 range),
  so the slab waterline sits inside each mesh body; yaw 15..330°, tilt ±1.5°.
- Mesh selection: 4 singles (single_a/b/c) and 4 clusters (cluster_a/b/c/d).
