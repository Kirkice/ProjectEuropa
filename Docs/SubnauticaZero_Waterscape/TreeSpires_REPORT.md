# Tree Spires biome migration report

Subnautica: Below Zero Tree Spires assets extracted from the original Unity 2019.4.36f1
addressable bundles and wired into ProjectEuropa's Sea scene conventions.

## 1. Diving site

Descend from the Sea camera to about 400 m. The basalt arch opens to the north (+Z);
rock shelves support taller filter feeders, lamps cling to steep slopes and small colonies
grow around outcrops. Dark plumes mark hot vents on the lower benches.

## 2. Lighting and movement

The local lamps, coral and vents cast light on nearby rock. Each material controls its
own glow; the same water attenuation applies between the camera and all lit surfaces.
Fish swim on circuits above the reef. Solid rocks, spires and chimneys block the camera
and vehicle; small plants and fish are not barriers.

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

Tune color, normal strength and glow on the corresponding materials in
`Assets/GameMain/Resources/SubnauticaZero/TreeSpires/`. The source mesh groups are LOD0;
distant vegetation is culled rather than replaced by a second model.
