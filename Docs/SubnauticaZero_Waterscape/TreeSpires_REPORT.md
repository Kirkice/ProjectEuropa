# Tree Spires biome migration report

Subnautica: Below Zero Tree Spires assets extracted from the original Unity 2019.4.36f1
addressable bundles and wired into ProjectEuropa's Sea scene conventions.

Files created (no shared files were edited, Unity was not run):

- `Assets/GameMain/Rendering/Shaders/EuropaSeaFlora.shader` (+ `.meta`)
- `Assets/GameMain/Scripts/Ocean/EuropaTreeSpires.cs` (+ `.meta`)
- `Assets/GameMain/Resources/SubnauticaZero/TreeSpires/` (+ folder `.meta`)
  - `TreeSpires_manifest.json` (+ `.meta`) — prefabs, meshes, materials, textures
  - 28 `*.bytes` meshes (+ `TextScriptImporter` `.meta`)
  - 23 `*.png` textures (+ `TextureImporter` `.meta`)
  - 12 `*.mat` HDRP materials (+ `NativeFormatImporter` `.meta`)
- `Docs/SubnauticaZero_Waterscape/TreeSpires_REPORT.md` (this file)

## 1. Shader — `Europa/Sea Flora`

`Assets/GameMain/Rendering/Shaders/EuropaSeaFlora.shader` follows the `EuropaSeaBackdrop.shader`
pattern: HDRP `DepthForwardOnly` (`ZWrite On`, `ColorMask 0`) + `ForwardOnly` (`ZTest Equal`,
`ZWrite Off`), `Cull Back`, `#pragma target 4.5`, `Common.hlsl` + `ShaderVariables.hlsl`,
`CBUFFER_START(UnityPerMaterial)`.

Properties: `_MainTex`, `_NormalMap` (default `"bump"`), `_EmissionMap` (default `"black"`),
`_Color`, `[HDR] _EmissionColor`, `_NormalStrength`.

Output contract:

- Raw albedo is `_MainTex.rgb * _Color.rgb`, clamped to `<= 1`. A mild micro-crevice term
  (`lerp(1, 0.80 + 0.20 * saturate(n.z), _NormalStrength)`) uses the normal map without adding
  directional lighting.
- Emission is `_EmissionMap.rgb * _EmissionColor.rgb`, added unreservedly. With HDR
  `_EmissionColor` components > 1 the forward output exceeds 1 on glowing pixels, so the
  waterscape fog pass can preserve the excess above 1 as emission after `OceanLightHit` is
  updated by the parent.
- No shadow casting, no HDRP lighting/specular; the fog pass supplies irradiance, lamp light
  and depth-derived geometric shading normal. The normal map therefore does not affect fog
  lighting (only the small albedo contrast above).
- Vertex colors are not consumed (the binary mesh format has no color stream, and the
  optional vertex-color multiply was omitted).

## 2. Script — `EuropaTreeSpires`

`Assets/GameMain/Scripts/Ocean/EuropaTreeSpires.cs` (`UnityEngine`/`UnityEngine.Rendering` only,
no editor APIs):

- `public EuropaTreeSpires(Func<float, float, float> heightAt)`
- `public void Draw(Camera cam)` — one `Graphics.RenderMesh` per entity mesh group with
  `shadowCastingMode = Off`, `receiveShadows = false`, `lightProbeUsage = Off`,
  `reflectionProbeUsage = Off`, per-instance `worldBounds` for culling.
- `public void Dispose()` — destroys owned meshes and material instances.
- Extra read-only counters: `EntityCount`, `InstanceCount`.

Resource loading is through `Resources.Load` under `SubnauticaZero/TreeSpires/`:
`TreeSpires_manifest` JSON, `*.mat` (instantiated, then manifest parameters and PNG textures are
applied explicitly), `*.bytes` meshes, and PNG textures. Binary loader matches the assigned
format: `int32 vertexCount, int32 indexCount, float32 pos[3n], normal[3n], uv[2n],
int32 indices[m], float32 boundsMin[3], boundsMax[3]` (little-endian); bounds are applied to the
mesh before `UploadMeshData(true)`.

Scatter (computed once in the constructor, deterministic SplitMix64 PRNG seeded `0x7EE5B10E`,
no `UnityEngine.Random`, no camera dependence):

- Samples `heightAt(x, z)` and estimates slope/normal from `±2.5 m` central differences; site
  scoring also samples a `±18 m` ring for ridge height (`h - ring`) plus depth and slope terms.
- **Giant spires/trees**: 7 cluster sites in ring bands 70–112, 82–120, 120–168, 138–178,
  175–238, 196–256, 225–272 m, scored for deeper ridges, minimum 58 m site separation. Each site
  gets 3–4 entities (centrepieces: 3 `tree_b`, 2 `spire_cluster_a`, 2 `spire_cluster_b`; ringed by
  singles/clusters 9–22 m from the site).
  - Keep the spawn view open: no giant inside `|x| < 30 m, -75 < z < 145 m`; cluster sites use a
    24 m margin on that corridor; minimum 22 m from `(0, -22)` at site selection, 18 m per entity.
- **Bioluminescent corals/crawlers**: 2–3 per giant base at 3.5–11.5 m (`bio_funnel_crawler_a/b`,
  `bio_tentacle_crawler`, `coral_a`), then up to 32 `cliff_lantern_a/b` on sampled slopes
  `slope >= 0.10` with 7 m spacing; if the height field is too smooth, remaining lanterns anchor
  to rock bases so at least 22 lanterns are placed. Total capped at 98.
- **Eroded rocks**: 20 (`eroded_rock_b/c`, 20 m spacing, 14 m from giants, radius 44–276 m,
  out of the view corridor).
- **Thermal vents**: 3 optional `thermal_vent` entities on radius 85–235 m, 35 m apart.
- **Clearances**: every placement rejects a 12 m circle around `(0, -22)` (actually uses
  14–18 m). Small flora/rocks also reject within 9–15 m of the spawn camera `(0, -30)`.
  Entities are seated on the terrain using each prefab's minimum Y: root Y =
  `heightAt(x,z) - minY * scale - height * scale * sink` (sink 0.03 giants, 0.10–0.22 smaller
  props). Rocks/corals/lanterns partially tilt toward the terrain normal
  (`Quaternion.Slerp(identity, FromToRotation(up, normal), 0.25–0.7)`), giants stay upright.
- Scales: giants 2.4–7.5 (visual heights ~30–77 m), lanterns 2.2–4.4, crawlers/corals 1.6–4.4,
  rocks 0.9–2.1, vents 2.0–3.2.

### Offline scatter check

The C# scatter was mirrored in Python and evaluated against the real
`Resources/SubnauticaZero/Terrain/SeaTerrainHeight.bytes` field (377×377, axis −640…640 m,
heights −559…−135 m) passed to `heightAt`. C# uses single-precision floats while the mirror uses
double precision, so borderline rejections may shift by a few entities in Unity (`[INFERENCE]`).

| Group | Entities | Notes |
| --- | ---: | --- |
| Giant spires/trees | 23 | 3 `tree_b`, 6 `spire_cluster_a`, 3 `spire_cluster_b`, 3 `spire_single_b`, 2 `spire_single_c`, 4 `spire_single_d`, 2 `spire_single_e`; radii 91–275 m; visual heights 30–77 m |
| Corals/crawlers around bases | 58 | 17 funnel_a, 12 funnel_b, 14 tentacle, 15 coral_a |
| Cliff lanterns | 32 | 16 `cliff_lantern_a`, 16 `cliff_lantern_b`; slope ≥ 0.108 |
| Eroded rocks | 20 | 13 `eroded_rock_b`, 7 `eroded_rock_c` |
| Thermal vents | 3 | optional |
| **Total** | **136** | 177 `Graphics.RenderMesh` calls per frame (one per mesh group) |

Checks from the offline run: 0 placements within 12 m of `(0, -22)` (minimum 33.6 m); nearest
entity to spawn camera `(0, 1.45, -30)` is 33.3 m to the right (~85° off the +Z view); nearest to
submersible `(0, -4, -14)` is 35.7 m; no giant inside the central view corridor; maximum entity
radius 278.5 m. Un-culled geometry load is 635,605 vertices / 917,237 triangles per frame
(frustum culling via `worldBounds` reduces this).

## 3. Extracted prefabs (LOD0, colliders/MonoBehaviours/LOD1-2 stripped)

Source bundles are from `SubnauticaZero_Data/StreamingAssets/aa/StandaloneWindows64/`. LOD0
renderers were selected from each bundle's `LODGroup.m_LODs[0]`, or by `_LOD0` renderer name when
no `LODGroup` exists (`bio_*`, `coral_*`), or all visible `MeshRenderer`s for `thermal_vent_01`.
External meshes/materials/textures were resolved through bundle `externals` and `CAB-*` grep in
`duplicateassetssorted_assets_bundle*.bundle`. Hierarchy transforms down to (but excluding) the
prefab root were applied to positions and inverse-transpose to normals. Multi-submesh meshes were
flattened per material group; extra submeshes without a matching material slot reuse the last
material. Legacy vertex streams use variable strides (28 bytes without color, 32 bytes with
`Color` at offset 24 and UV at 28); stride was derived from `m_StreamData.size / vertexCount`.

| Prefab key | Source bundle | Vertices | Triangles | Mesh groups (material, v/t) |
| --- | --- | ---: | ---: | --- |
| `spire_single_b` | `treespires_spire_01_single_b.prefab_5fec67b1240ba26ae6a6f936aeb2863a.bundle` | 7,552 | 12,017 | `spire_single_b_rock_a` (TreeSpires_RockA, 2,692 v / 4,862 t), `spire_single_b_bio` (TreeSpires_Bio, 4,860 v / 7,155 t) |
| `spire_single_c` | `treespires_spire_01_single_c.prefab_e03c7dacbf78bec614c953af71f13729.bundle` | 2,821 | 4,460 | `spire_single_c_rock_b` (TreeSpires_RockB, 790 v / 1,422 t), `spire_single_c_bio` (TreeSpires_Bio, 2,031 v / 3,038 t) |
| `spire_single_d` | `treespires_spire_01_single_d.prefab_aac3b3793bc88592f369e2f2ca161d4d.bundle` | 2,294 | 3,603 | `spire_single_d_rock_a` (TreeSpires_RockA, 674 v / 1,218 t), `spire_single_d_bio` (TreeSpires_Bio, 1,620 v / 2,385 t) |
| `spire_single_e` | `treespires_spire_01_single_e.prefab_32d393693bc16fb973135499443c97de.bundle` | 1,138 | 1,844 | `spire_single_e_rock_a` (TreeSpires_RockA, 316 v / 538 t), `spire_single_e_bio` (TreeSpires_Bio, 822 v / 1,306 t) |
| `spire_cluster_a` | `treespires_spire_01_cluster_a.prefab_435c7a881eb47a25471cccf37e8a8425.bundle` | 19,558 | 31,177 | `spire_cluster_a_rock_b` (TreeSpires_RockB, 4,235 v / 7,712 t), `spire_cluster_a_rock_a` (TreeSpires_RockA, 3,596 v / 6,344 t), `spire_cluster_a_bio` (TreeSpires_Bio, 11,727 v / 17,121 t) |
| `spire_cluster_b` | `treespires_spire_01_cluster_b.prefab_c219cb40a0b3e871a8b31b3041a8f1b1.bundle` | 12,820 | 20,331 | `spire_cluster_b_rock_a` (TreeSpires_RockA, 4,720 v / 8,406 t), `spire_cluster_b_bio` (TreeSpires_Bio, 8,100 v / 11,925 t) |
| `tree_b` | `treespires_tree_01_b.prefab_6aaac91a5bf31afa8b1c74aa5f975afb.bundle` | 59,405 | 54,713 | `tree_b_chimney` (TreeSpires_Chimney, 15,697 v / 11,823 t), `tree_b_modelled` (TreeSpires_Modelled, 7,703 v / 5,032 t), `tree_b_plateau` (TreeSpires_Plateau, 2,107 v / 1,262 t), `tree_b_spires` (TreeSpires_Spires, 7,895 v / 4,073 t), `tree_b_trunk` (TreeSpires_Trunk, 8,207 v / 6,515 t), `tree_b_bio` (TreeSpires_Bio, 17,796 v / 26,008 t) |
| `bio_funnel_crawler_a` | `treespires_bio_funnel_crawler_01_a.prefab_a16ddd1b20fd87e2f6059c52c05aff7d.bundle` | 570 | 906 | `bio_funnel_crawler_a_bio` (TreeSpires_Bio) |
| `bio_funnel_crawler_b` | `treespires_bio_funnel_crawler_01_b.prefab_2a63dab8e80986a504c79035299bf1ec.bundle` | 411 | 653 | `bio_funnel_crawler_b_bio` (TreeSpires_Bio) |
| `bio_tentacle_crawler` | `treespires_bio_tentical_crawler_twisted_01_a.prefab_d6c75999ec08e62f84140c4759a25cc6.bundle` | 1,209 | 1,732 | `bio_tentacle_crawler_bio` (TreeSpires_Bio) |
| `coral_a` | `treespires_coral_01_a.prefab_94af5769fcd66f78d69da1de3e5597cb.bundle` | 527 | 1,005 | `coral_a_coral` (TreeSpires_Coral) |
| `cliff_lantern_a` | `treespires_cliff_lanterns_01_a.prefab_514d74cf2166087b1d1795c7f45616cb.bundle` | 5,512 | 9,156 | `cliff_lantern_a_lantern` (TreeSpires_Lantern) |
| `cliff_lantern_b` | `treespires_cliff_lanterns_01_b.prefab_19e2b6c147d98cff3f7d890933ff3132.bundle` | 2,982 | 4,948 | `cliff_lantern_b_lantern` (TreeSpires_Lantern) |
| `eroded_rock_b` | `treespires_eroded_rock_01_b.prefab_80cacee3590e9e752d5df9e97d9720dc.bundle` | 3,509 | 6,288 | `eroded_rock_b_rock` (TreeSpires_ErodedRock) |
| `eroded_rock_c` | `treespires_eroded_rock_01_c.prefab_5bc968a11593db576acbb0c5ab5c4c18.bundle` | 3,646 | 6,333 | `eroded_rock_c_rock` (TreeSpires_ErodedRock) |
| `thermal_vent` | `thermal_vent_01.prefab_a578f0a444ba9962aeb0c28eee50a54d.bundle` | 5,112 | 9,224 | `thermal_vent_vent` (TreeSpires_Vent) |

Totals: 16 prefabs, 28 mesh groups, 129,066 vertices, 168,390 triangles, 6,151,688 bytes of
`.bytes` data. All selected meshes are uncompressed (`m_MeshCompression == 0`) and all exported
meshes pass header/size/finite/index-range/unit-normal validation.

Not exported (intentionally or unavailable): `treespires_tree_01_a` (≈144k vertices, 6 material
groups) and `treespires_tree_01_c` (≈75k vertices) as too heavy per entity; `tree_01_b` is the
representative giant tree. `treespires_spire_01_single_a` is not present in the source bundle set.
`treespires_eroded_rock_01_a` contains no mesh objects (empty prefab variant) so `eroded_rock_b`
and `_c` are used. Optional `_b/_c` variants of several prefabs were skipped when diverse coverage
was already met (`spire single` _b–_e all exported, `cluster_a/b`, `coral_01_b`, `cliff_lanterns_01_b`,
`bio_funnel_crawler_01_b`, `bio_tentical_crawler_twisted_01_a`, `eroded_rock_01_b/c`, `tree_01_b`,
`thermal_vent_01`).

## 4. Material and texture resolution

External materials were resolved through MeshRenderer `m_Materials` PPtrs and sources'
`m_SavedProperties`. Subnautica's multi-layer `thermalzone_spires_*` and `treespires_coral_01`
shaders (triplanar `_MainTexA/B/C`, `_BumpMapA/B/C`, `_SIGMap*`, `_MainBumpMap`) are represented by
one albedo layer (`_MainTexA`) and its matching normal (`_BumpMapA`); `TreeSpires_Bio` maps
`_MainTex`, `_BumpMap` and `_Illum` (glow map → `_EmissionMap`); `TreeSpires_Lantern` maps
`_MainTex` and `_Illum` (emissive map → `_EmissionMap`); tree materials map `_MainTex`/`_BumpMap`
(their `_Illum` is a copy of the diffuse, not a glow, so it is not used as emission).

| Material asset | Source material | `_MainTex` | `_NormalMap` | `_EmissionMap` | `_EmissionColor` (HDR) |
| --- | --- | --- | --- | --- | --- |
| `TreeSpires_RockA` | `thermalzone_spires_01_a` | `oceanridge_rock_cliff_04_diffuse` | `oceanridge_rock_cliff_04_normal` | — | 0 |
| `TreeSpires_RockB` | `thermalzone_spires_01_b` | `oceanridge_rock_cliff_04_diffuse` | `oceanridge_rock_cliff_04_normal` | — | 0 |
| `TreeSpires_Bio` | `treespires_bioluminescence_01_a` | `treespires_bioluminescence_01_diffuse` | `treespires_bioluminescence_01_normal` | `treespires_bioluminescence_01_emissive` | (8, 3, 12) |
| `TreeSpires_Chimney` | `treespires_chimney` | `treespires_chimney_diffuse` | `treespires_chimney_normal` | — | 0 |
| `TreeSpires_Modelled` | `treespire_modelled` | `treespire_modelled_diffuse` | `treespire_modelled_normal` | — | 0 |
| `TreeSpires_Plateau` | `treespire_plateau` | `treespire_plateau_diffuse` | `treespire_plateau_normal` | — | 0 |
| `TreeSpires_Spires` | `treespire_spires` | `treespire_spires_diffuse` | `treespire_spires_normal` | — | 0 |
| `TreeSpires_Trunk` | `treespire_trunk` | `treespire_trunk_diffuse` | `treespire_trunk_normal` | — | 0 |
| `TreeSpires_Coral` | `treespires_coral_01` | `treespires_coral_01_diffuse` | `treespires_coral_01_normal` | — | 0 |
| `TreeSpires_Lantern` | `treespires_cliff_lanterns_01_a` | `treespires_cliff_lanterns_01_a_diffuse` | — | `treespires_cliff_lanterns_01_a_emissive` | (4.0, 4.6, 3.4) |
| `TreeSpires_ErodedRock` | `treespires_eroded_rock_01_mat` | `treespires_eroded_rock_01_a_diffuse` | `treespires_eroded_rock_01_a_normal` | — | 0 |
| `TreeSpires_Vent` | `Thermal_Vent_01` | `thermal_vent_01_diffuse` | `thermal_vent_01_normal` | — | 0 |

23 PNG textures (45.3 MB). Normal maps were decoded from Unity DXT5nm (`x = A*2-1`,
`y = G*2-1`, `z = sqrt(1 - x² - y²)`) to standard linear RGB tangent-space normals; diffuse and
emissive maps keep their decoded sRGB values. `.meta` files specify `TextureImporter` with
`sRGBTexture: 1` for diffuse/emissive and `sRGBTexture: 0` for normals, `textureType: 0`
(Default — normals are already decoded RGB, not Unity normal-map format), mipmaps on,
bilinear/aniso 4, repeat wrap, max size 2048.

| File | Kind | Size | Source texture | Import |
| --- | --- | --- | --- | --- |
| `oceanridge_rock_cliff_04_diffuse.png` | diffuse | 1024×1024 | `oceanridge_rock_cliff_04_diffuse` | sRGB |
| `oceanridge_rock_cliff_04_normal.png` | normal | 1024×1024 | `oceanridge_rock_cliff_04_normal` | linear |
| `treespires_bioluminescence_01_diffuse.png` | diffuse | 1024×1024 | `treespires_bioluminescence_01_diffuse` | sRGB |
| `treespires_bioluminescence_01_normal.png` | normal | 1024×1024 | `treespires_bioluminescence_01_a_normal` | linear |
| `treespires_bioluminescence_01_emissive.png` | emissive | 1024×1024 | `treespires_bioluminescence_01_glow` | sRGB |
| `treespires_chimney_diffuse.png` | diffuse | 2048×2048 | `treespires_chimney` | sRGB |
| `treespires_chimney_normal.png` | normal | 1024×1024 | `treespires_chimney_Normal` | linear |
| `treespire_modelled_diffuse.png` | diffuse | 2048×2048 | `treespire_modelled` | sRGB |
| `treespire_modelled_normal.png` | normal | 1024×1024 | `treespire_modelled_Normal` | linear |
| `treespire_plateau_diffuse.png` | diffuse | 1024×1024 | `treespire_plateau` | sRGB |
| `treespire_plateau_normal.png` | normal | 512×512 | `treespire_plateau_normal` | linear |
| `treespire_spires_diffuse.png` | diffuse | 1024×1024 | `treespire_spires` | sRGB |
| `treespire_spires_normal.png` | normal | 512×512 | `treespire_spires_normal` | linear |
| `treespire_trunk_diffuse.png` | diffuse | 1024×1024 | `treespire_trunk` | sRGB |
| `treespire_trunk_normal.png` | normal | 512×512 | `treespire_trunk_normal` | linear |
| `treespires_coral_01_diffuse.png` | diffuse | 1024×1024 | `treespires_coral_01_diffuse` | sRGB |
| `treespires_coral_01_normal.png` | normal | 512×512 | `treespires_coral_01_normal` | linear |
| `treespires_cliff_lanterns_01_a_diffuse.png` | diffuse | 1024×1024 | `treespires_cliff_lanterns_01_a_diffuse` | sRGB |
| `treespires_cliff_lanterns_01_a_emissive.png` | emissive | 512×512 | `treespires_cliff_lanterns_01_a_emissive` | sRGB |
| `treespires_eroded_rock_01_a_diffuse.png` | diffuse | 2048×2048 | `treespires_eroded_rock_01_a_diffuse` | sRGB |
| `treespires_eroded_rock_01_a_normal.png` | normal | 1024×1024 | `treespires_eroded_rock_01_a_normal` | linear |
| `thermal_vent_01_diffuse.png` | diffuse | 2048×2048 | `Thermal_Vent_01` | sRGB |
| `thermal_vent_01_normal.png` | normal | 1024×1024 | `Thermal_Vent_01_normals` | linear |

Material `.mat` files reference the shader GUID (`221df2bd37be14759c3fa1316b64e701`) and texture
GUIDs from the generated `.meta` files. At runtime `EuropaTreeSpires` instantiates each material
and re-applies colors, `_NormalStrength` and textures from `TreeSpires_manifest.json`, so tuning
the manifest (and `.mat` for inspector parity) changes runtime appearance.

## 5. Limitations and integration notes

- LOD0 only; no LOD1/LOD2 fallback, no GPU instancing (one `Graphics.RenderMesh` per entity mesh
  group, 177 calls for the offline placement). Un-culled load is ~636k vertices / ~917k triangles;
  per-entity `worldBounds` allow frustum culling. If too heavy, reduce tree/cluster counts or
  export LOD1 groups.
- Emission intensities were chosen by hand: Subnautica's `_EmissionLM`/`_GlowStrength` values
  (bio 3.0/2.0, lanterns 0.0/1.0) do not map to the strong depth extinction of Europa's waterscape
  fog, so `TreeSpires_Bio` uses HDR (8, 3, 12) and `TreeSpires_Lantern` uses (4.0, 4.6, 3.4).
  Tune `emissionColor` in `TreeSpires_manifest.json` and the `.mat` files after seeing the fog
  pass once the parent preserves raw > 1 excess in `OceanLightHit`.
- `TreeSpires_Coral` (`treespires_coral_01`) and `TreeSpires_Vent` (`Thermal_Vent_01`) have no
  emissive/glow map in their source materials, so they render non-emissive; bioluminescence comes
  from `TreeSpires_Bio` (crawlers, spire coral geometry, giant-tree bio geometry) and
  `TreeSpires_Lantern` (cliff lanterns).
- Normal maps are bound and lightly used for albedo micro-contrast; the waterscape fog pass shades
  with its depth-derived normal, so tangent-space normal lighting/specular are not applied.
- The source triple-layer triplanar materials are simplified to a single albedo/normal set;
  `_SIGMap`, `_MainBumpMap` (UDM), `_SpecTex`, detail/parallax/infection/glow-scroll parameters are
  not reproduced.
- Prefab components not related to static opaque geometry were dropped: colliders, LODGroups and
  LOD1/LOD2 meshes, `MonoBehaviour`s (thermal volumes, VFX spawners, lights, FMOD emitters, etc.),
  and per-prefab root transform offsets. `thermal_vent_01` has no LODGroup in the bundle; its 4
  visible mesh parts (main + 3 branches) were flattened into one group.
- Vertex colors are not exported and not multiplied in the shader. Cameras/fog pass order: call
  `EuropaTreeSpires.Draw(cam)` after terrain/backdrop each frame (or wherever the Sea camera draws
  scene geometry) and `Dispose()` with the Sea systems.

## 6. Suggested parent verification

1. Unity import: shader compiles (`Europa/Sea Flora`), 12 materials resolve shader/texture GUIDs,
   23 PNGs import as sRGB/linear per `.meta`, 28 `.bytes` load as `TextAsset`.
2. Instantiate `EuropaTreeSpires` with `terrain.SampleHeight` (e.g. `new EuropaTreeSpires(terrain.SampleHeight)`)
   and call `Draw(cam)`; verify `EntityCount` is ~136 and `InstanceCount` ~177.
3. Confirm no entity sits within 12 m of `(0, -22)` and the spawn view (+Z from `(0, 1.45, -30)`)
   remains framed by clusters left/right/distance.
4. After updating `OceanLightHit` to preserve raw components > 1, check that bio/lantern glow
   reads as HDR emission while rock surfaces stay lit by fog irradiance only.
