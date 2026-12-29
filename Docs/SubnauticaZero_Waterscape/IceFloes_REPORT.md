# Subnautica: Below Zero Floating Ice Floes — Migration Report

Source: `G:/Program Files (x86)/Steam/steamapps/common/SubnauticaZero` (Unity 2019.4.36f1 bundles),
extracted with UnityPy 1.25.4 by `C:/Users/KirkH/decomp/export_ice_floes.py`.

## Assigned outputs

```
SourceArt/IceFloes/
├─ IceFloes_manifest.json             meshes, bounds, material/texture metadata
├─ IceFloes_placements.json           original 24 Sea anchors (reference only)
├─ ice_floating_01_single_a.bytes     275 verts / 474 tris
├─ ice_floating_01_single_b.bytes     544 verts / 956 tris
├─ ice_floating_01_single_c.bytes     170 verts / 286 tris
├─ ice_floating_01_cluster_a.bytes    1978 verts / 3432 tris
├─ ice_floating_01_cluster_b.bytes    1533 verts / 2672 tris
├─ ice_floating_01_cluster_c.bytes    989 verts / 1716 tris
└─ ice_floating_01_cluster_d.bytes    1159 verts / 2002 tris
Assets/GameMain/Prefabs/World/IceFloes/       7 editable prefabs
Assets/GameMain/Art/Environment/Ice/Floes/    7 native meshes
Assets/GameMain/Resources/SubnauticaZero/IceFloes/
├─ ice_floating_01_diffuse.png        2048×2048 RGB, sRGB
├─ ice_floating_01_normal.png         1024×1024 RGB, linear, Normal map (re-encoded)
├─ ice_floating_01_spec.png           1024×1024 RGB, linear
└─ EuropaIceFloe.mat                  shared material using Europa/Ice Floe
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
The table lists source meshes, not the denser in-game meshes. Use **Tools → Europa →
Rebuild Ice Floe Meshes** to regenerate the seven native meshes from `SourceArt/IceFloes`.
Singles have three rounds of smoothing and subdivision, clusters two. Near the camera
this gives 18,304–61,184 triangles per single and 27,456–54,912 per cluster. Unity
selects progressively lighter versions at a distance. UV seams share their positions,
normals and snow support (UV2), while each texture island keeps its own tangents.
Edit the prefab instances under `SeaIceFloes` in `Sea.unity` to change the layout.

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
normal `textureType: 1` (Normal map).

## Shader — `EuropaIceFloe.shader` (`Europa/Ice Floe`)

- The snow cap has relief in metres (`_SnowDepth`), with irregular coverage (`_SnowCoverage`),
  drift size (`_SnowScale`), wind erosion and fine grains. The patterns stay attached as ice moves.
- Exposed ice transmits blue-green light. Thicker ice looks darker from below. Submerged ice
  receives underwater lighting; the wet margin just above a passing crest is glossy.
- Ice reflections are most visible at grazing angles. The reflection includes ice and sky,
  not vehicles. Near the camera, a ribbon of foam breaks against each waterline, and floes
  shade the water column and shallow objects. The shadows soften with depth.

## Viewing in Sea

From the start `(0, 1.45, -30)`, approach the right-hand floe near `(8.5, -7)` in XZ.
In Play mode, watch the ice drift, rise and tilt with the water. Rise above the cap to view
the snow, or dive a few metres and look up through the ice. Scene placements are anchors,
not fixed poses. Each has a vertical offset in metres relative to sea level, allowing the
three single meshes and four cluster meshes to sit at different drafts.
