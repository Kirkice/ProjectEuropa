using System;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>Shared wave, lighting and optical data for the Sea camera and water materials.</summary>
[ExecuteAlways]
[DisallowMultipleComponent]
public sealed class EuropaOcean : MonoBehaviour
{
    [Header("Scene")]
    [SerializeField] float waterLevel;
    [SerializeField] int meshResolution = 120;
    [SerializeField] float meshSize = 2000f;
    [SerializeField] bool followCamera = true;
    [SerializeField] Camera targetCamera;
    [SerializeField] MeshRenderer riftSurface;

    [SerializeField] Transform diveLight;
    [SerializeField, Min(0f)] float diveLightRange = 26f;

    [Header("Water column")]
    [SerializeField] string biomeName = "EastArctic";
    [SerializeField] string shelfBiome = "glacialBay";
    [SerializeField] string twilightBiome = "thermalSpiresDeep";
    [SerializeField] string abyssBiome = "WorldEdge";
    [SerializeField] string kelpBiome = "kelpForest";

    [Header("Wave atlas")]
    [SerializeField] float sequenceLength = 5f;
    [SerializeField] float timeScale = 1f;
    [SerializeField] float patchLength = 2000f;
    [SerializeField] Vector3 maxDisplacement = new Vector3(100f, 300f, 100f);

    [Header("Surface (serialized values from mb_813)")]
    [SerializeField] Color reflectionColor = new Color(0.7069f, 0.9559f, 1f, 1f);
    [SerializeField] Color refractionColor = Color.white;
    [SerializeField] Color backLightTint = new Color(0.11418679f, 1f, 0.05882353f, 1f);
    [SerializeField] Color subSurfaceFoamColor = new Color(0.1f, 0.2f, 0.1f, 1f);
    [SerializeField] float refractionIndex = 1.33f;
    [SerializeField] float sunReflectionGloss = 400f;
    [SerializeField] float sunReflectionAmount = 1f;
    [SerializeField] float waveHeightThicknessScale = 0.16f;
    [SerializeField, Min(0f)] float foamRate = 9f;
    [SerializeField, Min(0f)] float foamDecay = 5f;
    [SerializeField] float foamScale = 6f;
    [SerializeField] float foamAmountMultiplier = 5f;
    [SerializeField] float subSurfaceFoamScale = 30f;

    [Header("Water illumination")]
    [SerializeField] float waterTransmission = 0.7f;
    [SerializeField, Range(-0.8f, 0.8f)] float scatteringPhase = -0.3f;
    [SerializeField] float sunAttenuation = 0.25f;
    [SerializeField] float sunIntensity = 100f;
    [SerializeField] Color sunColor = new Color(0.78f, 0.9f, 1f, 1f);
    [SerializeField] float ambientIntensity = 1.5f;
    [SerializeField] Color ambientColor = new Color(0.08f, 0.12f, 0.18f, 1f);
    [SerializeField, Range(0f, 2f)] float causticStrength = 1f;

    const int MapSize = 512;
    const int AtlasTiles = 8;

    RenderTexture displacementRT;
    RenderTexture normalsRT;
    RenderTexture foamRT;
    Material oceanMaterial;
    Material updateMaterial;
    MeshFilter meshFilter;
    MeshRenderer meshRenderer;
    Mesh mesh;

    Texture2D displacementAtlas;
    Texture2D foamTexture;
    Texture2D foamMaskTexture;
    Texture2D causticsAtlas, sediment, crust, contacts;
    EuropaMarineSnow snow;
    EuropaSeaTerrain terrain;
    EuropaTreeSpires treeSpires;
    EuropaShoals shoals;
    EuropaIceFloes iceFloes;
    CommandBuffer updateWaves;
    float time;
    bool initialized;

    [Serializable]
    class Vec3
    {
        public float x, y, z;
    }

    [Serializable]
    class BiomeEntry
    {
        public string name;
        public Vec3 absorption;
        public float scattering;
        public Color scatteringColor;
        public float murkiness;
        public Color emissive;
        public float emissiveScale;
        public float startDistance;
        public float sunlightScale;
        public float ambientScale;
        public float temperature;
    }

    [Serializable]
    class WaterBiomesFile
    {
        public BiomeEntry[] biomes;
    }

    void OnEnable()
    {
        Initialize();
#if UNITY_EDITOR
        RenderPipelineManager.beginCameraRendering += DrawSceneSeabed;
#endif
    }

    void OnDisable()
    {
#if UNITY_EDITOR
        RenderPipelineManager.beginCameraRendering -= DrawSceneSeabed;
#endif
        Release();
    }

#if UNITY_EDITOR
    // Scene navigation repaints independently of ExecuteAlways.LateUpdate.
    // Cull against each view without moving the wave grid or updating reflections.
    void DrawSceneSeabed(ScriptableRenderContext context, Camera cam)
    {
        if (!initialized || cam.cameraType != CameraType.SceneView || cam == targetCamera)
            return;
        if (UnityEditor.SceneManagement.StageUtility.IsGameObjectRenderedByCamera(gameObject, cam))
            DrawSeabed(cam);
    }
#endif

    void Initialize()
    {
        if (initialized)
            return;

        displacementAtlas = Resources.Load<Texture2D>("SubnauticaZero/Water/WaterDisplacementAtlas");
        foamTexture = Resources.Load<Texture2D>("SubnauticaZero/Water/WaterFoam");
        foamMaskTexture = Resources.Load<Texture2D>("SubnauticaZero/Water/FoamBubbles");
        causticsAtlas = Resources.Load<Texture2D>("SubnauticaZero/Water/WaterCausticsAtlas");
        sediment = Resources.Load<Texture2D>("SubnauticaZero/Terrain/ShelfSediment");
        crust = Resources.Load<Texture2D>("SubnauticaZero/Terrain/ShelfCrust");
        contacts = Resources.Load<Texture2D>("SubnauticaZero/Terrain/ShelfContact");
        var biomesAsset = Resources.Load<TextAsset>("SubnauticaZero/Water/WaterBiomes");

        Material oceanSource = Resources.Load<Material>("SubnauticaZero/Water/OceanSurface");
        Material updateSource = Resources.Load<Material>("SubnauticaZero/Water/WaterUpdate");
        if (!oceanSource || !updateSource || !biomesAsset || !displacementAtlas || !foamTexture || !foamMaskTexture || !causticsAtlas)
        {
            Debug.LogError("[EuropaOcean] Missing Resources/SubnauticaZero/Water assets.", this);
            return;
        }
        if (!SetWaterColumn(JsonUtility.FromJson<WaterBiomesFile>(biomesAsset.text).biomes))
            return;
        oceanMaterial = new Material(oceanSource) { hideFlags = HideFlags.HideAndDontSave };
        updateMaterial = new Material(updateSource) { hideFlags = HideFlags.HideAndDontSave };
        updateWaves = new CommandBuffer { name = "Sea wave atlas" };
        snow = new EuropaMarineSnow();
        terrain = new EuropaSeaTerrain(waterLevel);
        treeSpires = new EuropaTreeSpires(terrain);
        shoals = new EuropaShoals(terrain, treeSpires);

        displacementRT = CreateMap("WaterDisplacement", RenderTextureFormat.ARGBFloat, false);
        normalsRT = CreateMap("WaterNormals", RenderTextureFormat.RGFloat, true);
        foamRT = CreateMap("FoamAmount", RenderTextureFormat.RHalf, false);
        Clear(foamRT);
        iceFloes = new EuropaIceFloes(gameObject.scene, waterLevel);
        iceFloes.SetRift(riftSurface);

        mesh = EuropaOceanGrid.Build(meshResolution, meshSize);
        meshFilter = GetComponent<MeshFilter>();
        meshRenderer = GetComponent<MeshRenderer>();
        if (!meshFilter)
            meshFilter = gameObject.AddComponent<MeshFilter>();
        if (!meshRenderer)
            meshRenderer = gameObject.AddComponent<MeshRenderer>();
        meshFilter.sharedMesh = mesh;
        if (oceanMaterial)
            meshRenderer.sharedMaterial = oceanMaterial;
        meshRenderer.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
        meshRenderer.receiveShadows = false;

        initialized = true;
        ApplyMaterialProperties();
        Shader.SetGlobalTexture("_OceanCaustics", causticsAtlas);
        Shader.SetGlobalTexture("_ShelfSediment", sediment);
        Shader.SetGlobalTexture("_ShelfCrust", crust);
        Shader.SetGlobalTexture("_ShelfContact", contacts);
        time = 0f;
    }

    RenderTexture CreateMap(string name, RenderTextureFormat format, bool mipmaps)
    {
        var rt = new RenderTexture(MapSize, MapSize, 0, format, RenderTextureReadWrite.Linear)
        {
            name = name,
            wrapMode = TextureWrapMode.Repeat,
            filterMode = FilterMode.Bilinear,
            useMipMap = mipmaps,
            autoGenerateMips = mipmaps,
            anisoLevel = mipmaps ? 8 : 1,
            hideFlags = HideFlags.HideAndDontSave
        };
        rt.Create();
        return rt;
    }

    static void Clear(RenderTexture rt)
    {
        if (!rt) return;
        RenderTexture previous = RenderTexture.active;
        RenderTexture.active = rt;
        GL.Clear(true, true, Color.clear);
        RenderTexture.active = previous;
    }

    bool SetWaterColumn(BiomeEntry[] biomes)
    {
        string[] names = { biomeName, shelfBiome, twilightBiome, abyssBiome, kelpBiome };
        var extinction = new Vector4[names.Length];
        var scattering = new Vector4[names.Length];
        var emission = new Vector4[names.Length];
        for (int i = 0; i < names.Length; ++i)
        {
            var b = Array.Find(biomes, entry => string.Equals(entry.name, names[i], StringComparison.OrdinalIgnoreCase));
            if (b == null)
            {
                Debug.LogError($"[EuropaOcean] Unknown water biome '{names[i]}'.", this);
                return false;
            }
            float density = b.murkiness * 0.01f;
            Vector3 absorb = new Vector3(b.absorption.x, b.absorption.y, b.absorption.z);
            Vector3 e = (absorb + Vector3.one * b.scattering) * density;
            extinction[i] = new Vector4(e.x, e.y, e.z, b.startDistance);
            Color s = b.scatteringColor.linear * (b.scattering * density);
            scattering[i] = new Vector4(s.r, s.g, s.b, b.sunlightScale * waterTransmission);
            Color glow = b.emissive.linear * (0.01f * b.emissiveScale);
            emission[i] = new Vector4(glow.r, glow.g, glow.b, b.ambientScale);
        }
        Shader.SetGlobalVectorArray("_OceanBiomeExtinction", extinction);
        Shader.SetGlobalVectorArray("_OceanBiomeScattering", scattering);
        Shader.SetGlobalVectorArray("_OceanBiomeEmission", emission);
        return true;
    }

    void ApplyMaterialProperties()
    {
        if (!oceanMaterial) return;
        oceanMaterial.SetTexture("_NormalsTex", normalsRT);
        oceanMaterial.SetTexture("_FoamTexture", foamTexture);
        oceanMaterial.SetTexture("_FoamMaskTexture", foamMaskTexture);
        oceanMaterial.SetTexture("_WaterDisplacementMap", displacementRT);
        oceanMaterial.SetTexture("_FoamAmountTexture", foamRT);
        oceanMaterial.SetFloat("_TexelLength2", patchLength / MapSize * 2f);
        oceanMaterial.SetFloat("_Refraction0", Mathf.Pow((1f - refractionIndex) / (1f + refractionIndex), 2f));
        oceanMaterial.SetColor("_ReflectionColor", reflectionColor);
        oceanMaterial.SetColor("_RefractionColor", refractionColor);
        oceanMaterial.SetColor("_BackLightTint", backLightTint * waterTransmission);
        oceanMaterial.SetColor("_SubSurfaceFoamColor", subSurfaceFoamColor * subSurfaceFoamColor.a);
        oceanMaterial.SetFloat("_SunReflectionGloss", sunReflectionGloss);
        oceanMaterial.SetFloat("_SunReflectionAmount", sunReflectionAmount);
        oceanMaterial.SetFloat("_WaveHeightThicknessScale", waveHeightThicknessScale);
        oceanMaterial.SetFloat("_FoamScale", foamScale);
        oceanMaterial.SetFloat("_FoamAmountMultiplier", foamAmountMultiplier);
        oceanMaterial.SetFloat("_SubSurfaceFoamScale", subSurfaceFoamScale);
    }

    void UpdateTextures(float t, float dt)
    {
        if (!updateMaterial || !displacementRT || !displacementAtlas || !normalsRT || foamRT == null)
            return;

        float framesPerSecond = 64f / Mathf.Max(sequenceLength, 0.001f);
        float position = t * framesPerSecond;
        int baseFrame = Mathf.FloorToInt(position);
        float frac = position - baseFrame;
        int a = ((baseFrame % 64) + 64) % 64;
        int b = (a + 1) % 64;
        Vector2 tileA = new Vector2(a % AtlasTiles, a / AtlasTiles);
        Vector2 tileB = new Vector2(b % AtlasTiles, b / AtlasTiles);

        updateMaterial.SetTexture("_DisplacementAtlas", displacementAtlas);
        updateMaterial.SetTexture("_WaterDisplacementMap", displacementRT);
        updateMaterial.SetVector("_TileA", new Vector4(tileA.x, tileA.y, 0f, 0f));
        updateMaterial.SetVector("_TileB", new Vector4(tileB.x, tileB.y, 0f, 0f));
        updateMaterial.SetVector("_MaxDisplacement", new Vector4(maxDisplacement.x, maxDisplacement.y, maxDisplacement.z, 0f));
        updateMaterial.SetFloat("_Frac", frac);
        updateMaterial.SetFloat("_WaterPatchLength", patchLength);
        updateMaterial.SetFloat("_DisplacementTexel", 1f / MapSize);
        updateMaterial.SetFloat("_FoamDecay", Mathf.Max(1f - dt * foamDecay, 0f));
        updateMaterial.SetFloat("_FoamRate", foamRate * (dt * 120f));

        updateWaves.Clear();
        CoreUtils.DrawFullScreen(updateWaves, updateMaterial, displacementRT, null, 0);
        CoreUtils.DrawFullScreen(updateWaves, updateMaterial, normalsRT, null, 1);
        if (dt > 0f)
            CoreUtils.DrawFullScreen(updateWaves, updateMaterial, foamRT, null, 2);
        Graphics.ExecuteCommandBuffer(updateWaves);
    }

    void PushFogGlobals()
    {
        Shader.SetGlobalFloat("_OceanWaterLevel", waterLevel);
        Shader.SetGlobalFloat("_OceanTime", time);
        float frame = time * 25f;
        int index = Mathf.FloorToInt(frame);
        int a = index & 63;
        int b = (index + 1) & 63;
        Shader.SetGlobalVector("_OceanCausticTiles", new Vector4(a % 8, a / 8, b % 8, b / 8));
        Shader.SetGlobalFloat("_OceanCausticBlend", frame - index);
        Shader.SetGlobalVector("_OceanOptics", new Vector4(100f / Mathf.Max(1f, patchLength),
            1f / Mathf.Max(1f, refractionIndex), causticStrength, sunIntensity * waterTransmission));

        Light sun = RenderSettings.sun;
        Vector3 sunDir = sun ? -sun.transform.forward : new Vector3(0.32f, 0.43f, 0.85f).normalized;
        Shader.SetGlobalVector("_OceanFogSunParams", new Vector4(sunDir.x, sunDir.y, sunDir.z, scatteringPhase));
        Color direct = sunColor.linear;
        Shader.SetGlobalVector("_OceanFogLightColor", new Vector4(direct.r, direct.g, direct.b, sunAttenuation));
        Shader.SetGlobalVector("_OceanFogAmbientColor", ambientColor.linear * ambientIntensity);
        if (diveLight && diveLight.gameObject.activeInHierarchy && diveLight.position.y < waterLevel)
        {
            Vector3 p = diveLight.position;
            Vector3 axis = diveLight.forward;
            Shader.SetGlobalVector("_OceanLamp", new Vector4(p.x, p.y, p.z, diveLightRange));
            Shader.SetGlobalVector("_OceanLampAxis", new Vector4(axis.x, axis.y, axis.z, 0.88f));
        }
        else Shader.SetGlobalVector("_OceanLamp", Vector4.zero);
    }

    void LateUpdate()
    {
        if (!initialized) return;
        // In edit mode ExecuteAlways ticks when the scene changes, including
        // sun edits. Defer the first draw until shader imports have finished.
        float dt = Application.isPlaying ? Mathf.Min(Time.deltaTime, 0.1f) * timeScale : 0f;
        time += dt;
        PushFogGlobals();
        terrain.UpdateSunlight(gameObject.scene);
        UpdateTextures(time, dt);
        Camera cam = targetCamera ? targetCamera : Camera.main;
        if (!cam) return;
        float snap = 4f * EuropaOceanGrid.Cell(meshResolution, meshSize);
        Vector3 centre = followCamera ? cam.transform.position : Vector3.zero;
        transform.position = new Vector3(Mathf.Round(centre.x / snap) * snap, waterLevel,
                                         Mathf.Round(centre.z / snap) * snap);
        DrawSeabed(cam);
        shoals.Draw(cam, time);
        iceFloes.Draw(cam, time, displacementRT, patchLength);
        snow?.Draw(cam, waterLevel, time);
    }

    void DrawSeabed(Camera cam)
    {
        terrain.Draw(cam);
        treeSpires.Draw(cam, time);
    }

    void Release()
    {
        initialized = false;
        updateWaves?.Release();
        updateWaves = null;
        snow?.Dispose();
        snow = null;
        iceFloes?.Dispose();
        iceFloes = null;
        shoals?.Dispose();
        shoals = null;
        treeSpires?.Dispose();
        treeSpires = null;
        terrain?.Dispose();
        terrain = null;
        if (mesh)
        {
            DestroyImmediate(mesh);
            mesh = null;
        }
        if (displacementRT) { displacementRT.Release(); DestroyImmediate(displacementRT); displacementRT = null; }
        if (normalsRT) { normalsRT.Release(); DestroyImmediate(normalsRT); normalsRT = null; }
        Shader.SetGlobalTexture("_OceanCaustics", null);
        Shader.SetGlobalTexture("_ShelfSediment", null);
        Shader.SetGlobalTexture("_ShelfCrust", null);
        Shader.SetGlobalTexture("_ShelfContact", null);
        if (foamRT) { foamRT.Release(); DestroyImmediate(foamRT); foamRT = null; }
        if (oceanMaterial) { DestroyImmediate(oceanMaterial); oceanMaterial = null; }
        if (updateMaterial) { DestroyImmediate(updateMaterial); updateMaterial = null; }
    }
}
