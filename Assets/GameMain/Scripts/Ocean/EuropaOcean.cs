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
    [SerializeField] MeshRenderer jupiter;
    [SerializeField] MeshRenderer riftSurface;

    [SerializeField] Transform diveLight;
    [SerializeField, Min(0f)] float diveLightRange = 26f;

    [Header("Water column")]
    [SerializeField] string biomeName = "EastArctic";
    [SerializeField] string shelfBiome = "glacialBay";
    [SerializeField] string twilightBiome = "thermalSpiresDeep";
    [SerializeField] string abyssBiome = "WorldEdge";

    [Header("Surface wind")]
    [SerializeField, Range(-180f, 180f)] float windHeading = 32f;
    [SerializeField, Range(0f, 2f)] float swellStrength = 1f;

    [Header("Wave atlas")]
    [SerializeField] float sequenceLength = 5f;
    [SerializeField] float timeScale = 1f;
    [SerializeField] float patchLength = 2000f;
    [SerializeField] Vector3 maxDisplacement = new Vector3(100f, 300f, 100f);

    [Header("Surface (serialized values from mb_813)")]
    [SerializeField] Color reflectionColor = new Color(0.7069f, 0.9559f, 1f, 1f);
    [SerializeField] Color refractionColor = Color.white;
    [SerializeField] Color backLightTint = new Color(0.14f, 0.82f, 0.92f, 1f);
    [SerializeField] Color subSurfaceFoamColor = new Color(0.1f, 0.2f, 0.1f, 1f);
    [SerializeField] float refractionIndex = 1.33f;
    [SerializeField] float sunReflectionGloss = 400f;
    [SerializeField] float sunReflectionAmount = 0.05f;
    [SerializeField] float waveHeightThicknessScale = 0.16f;
    [SerializeField, Min(0f)] float foamRate = 3.6f;
    [SerializeField, Min(0f)] float foamDecay = 1.65f;
    [SerializeField] float foamScale = 6f;
    [SerializeField] float foamAmountMultiplier = 5f;
    [SerializeField] float subSurfaceFoamScale = 30f;

    [Header("Rift atmosphere")]
    [SerializeField, Range(0f, 2f)] float surfaceScattering = 1f;
    [SerializeField, Range(0f, 1f)] float seaMist = 0.64f;

    [Header("Water illumination")]
    [SerializeField] float waterTransmission = 0.7f;
    [SerializeField, Range(-0.8f, 0.8f)] float scatteringPhase = 0.24f;
    [SerializeField] float sunAttenuation = 0.25f;
    [SerializeField] float sunIntensity = 30f;
    [SerializeField] Color sunColor = new Color(0.78f, 0.9f, 1f, 1f);
    [SerializeField] float ambientIntensity = 1.5f;
    [SerializeField] Color ambientColor = new Color(0.08f, 0.12f, 0.18f, 1f);
    [SerializeField, Range(0f, 2f)] float shaftStrength = 0.35f;
    [SerializeField, Range(0f, 2f)] float causticStrength = 1f;

    const int MapSize = 512;
    const int AtlasTiles = 8;

    RenderTexture displacementRT;
    RenderTexture normalsRT;
    RenderTexture[] foamRT;
    int foamIndex;
    Material oceanMaterial;
    Material updateMaterial;
    MeshFilter meshFilter;
    MeshRenderer meshRenderer;
    Mesh mesh;

    Texture2D displacementAtlas;
    Texture2D foamTexture;
    Texture2D foamMaskTexture;
    RenderTexture shaftFlux;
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
        RenderPipelineManager.beginCameraRendering += DrawIce;
    }

    void OnDisable()
    {
        RenderPipelineManager.beginCameraRendering -= DrawIce;
        Release();
    }

    void Initialize()
    {
        if (initialized)
            return;

        displacementAtlas = Resources.Load<Texture2D>("SubnauticaZero/Water/WaterDisplacementAtlas");
        foamTexture = Resources.Load<Texture2D>("SubnauticaZero/Water/WaterFoam");
        foamMaskTexture = Resources.Load<Texture2D>("SubnauticaZero/Water/FoamBubbles");
        var causticsAtlas = Resources.Load<Texture2D>("SubnauticaZero/Water/WaterCausticsAtlas");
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
        normalsRT = CreateMap("WaterNormals", RenderTextureFormat.RGHalf, true);
        foamRT = new RenderTexture[2];
        foamRT[0] = CreateMap("FoamAmount0", RenderTextureFormat.RHalf, false);
        foamRT[1] = CreateMap("FoamAmount1", RenderTextureFormat.RHalf, false);
        Clear(foamRT[0]);
        Clear(foamRT[1]);
        foamIndex = 0;
        iceFloes = new EuropaIceFloes(gameObject.scene, waterLevel);
        iceFloes.SetEnvironment(jupiter, riftSurface);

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
        shaftFlux = CreateMap("Shaft light distribution", RenderTextureFormat.RHalf, true);
        updateMaterial.SetTexture("_WaveNormals", normalsRT);
        Shader.SetGlobalTexture("_OceanShaftFlux", shaftFlux);
        Shader.SetGlobalTexture("_OceanCaustics", causticsAtlas);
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
        string[] names = { biomeName, shelfBiome, twilightBiome, abyssBiome };
        var extinction = new Vector4[4];
        var scattering = new Vector4[4];
        var emission = new Vector4[4];
        // Scale the catalogue to an open ocean rather than short-range cave visibility.
        float[] densities = { 0.52f, 0.45f, 0.22f, 0.50f };
        for (int i = 0; i < names.Length; ++i)
        {
            var b = Array.Find(biomes, entry => string.Equals(entry.name, names[i], StringComparison.OrdinalIgnoreCase));
            if (b == null)
            {
                Debug.LogError($"[EuropaOcean] Unknown water biome '{names[i]}'.", this);
                return false;
            }
            float density = b.murkiness * densities[i] * 0.01f;
            Vector3 absorb = new Vector3(b.absorption.x, b.absorption.y, b.absorption.z);
            Vector3 e = (absorb + Vector3.one * b.scattering) * density;
            extinction[i] = new Vector4(e.x, e.y, e.z, b.startDistance);
            Color s = b.scatteringColor.linear * (b.scattering * density);
            scattering[i] = new Vector4(s.r, s.g, s.b, b.sunlightScale * waterTransmission);
            Color glow = b.emissive.linear * (0.01f * b.emissiveScale * densities[i]);
            emission[i] = new Vector4(glow.r, glow.g, glow.b, b.ambientScale);
        }
        Shader.SetGlobalVectorArray("_OceanExtinction", extinction);
        Shader.SetGlobalVectorArray("_OceanScattering", scattering);
        Shader.SetGlobalVectorArray("_OceanEmission", emission);
        return true;
    }

    void ApplyMaterialProperties()
    {
        if (!oceanMaterial) return;
        oceanMaterial.SetTexture("_NormalsTex", normalsRT);
        oceanMaterial.SetTexture("_FoamTexture", foamTexture);
        oceanMaterial.SetTexture("_FoamMaskTexture", foamMaskTexture);
        oceanMaterial.SetTexture("_WaterDisplacementMap", displacementRT);
        oceanMaterial.SetFloat("_WaterIOR", refractionIndex);
        oceanMaterial.SetTexture("_FoamAmountTexture", foamRT != null ? foamRT[foamIndex] : null);
        oceanMaterial.SetFloat("_WaterPatchLength", patchLength);
        oceanMaterial.SetFloat("_TexelLength2", patchLength / MapSize * 2f);
        oceanMaterial.SetFloat("_Refraction0", Mathf.Pow((1f - refractionIndex) / (1f + refractionIndex), 2f));
        oceanMaterial.SetColor("_ReflectionColor", reflectionColor);
        oceanMaterial.SetColor("_RefractionColor", refractionColor);
        oceanMaterial.SetColor("_BackLightTint", backLightTint);
        oceanMaterial.SetColor("_SubSurfaceFoamColor", subSurfaceFoamColor);
        oceanMaterial.SetFloat("_SunReflectionGloss", sunReflectionGloss);
        oceanMaterial.SetFloat("_SunReflectionAmount", sunReflectionAmount);
        oceanMaterial.SetFloat("_WaveHeightThicknessScale", waveHeightThicknessScale);
        oceanMaterial.SetFloat("_FoamScale", foamScale);
        oceanMaterial.SetFloat("_FoamAmountMultiplier", foamAmountMultiplier);
        oceanMaterial.SetFloat("_SubSurfaceFoamScale", subSurfaceFoamScale);
    }

    Vector4 PushWind(float t)
    {
        float heading = windHeading * Mathf.Deg2Rad;
        var wind = new Vector4(Mathf.Sin(heading), Mathf.Cos(heading), t, swellStrength);
        Shader.SetGlobalVector("_OceanWind", wind);
        return wind;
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
        // Surface drift of 32 cm/s in atlas coordinates.
        updateMaterial.SetVector("_FoamDrift", PushWind(t) * (dt * 32f / Mathf.Max(1f, patchLength)));
        float decay = Mathf.Exp(-dt * foamDecay);
        updateMaterial.SetFloat("_FoamDecay", decay);
        updateMaterial.SetFloat("_FoamRate", foamRate * (foamDecay > 0f ? (1f - decay) / foamDecay : dt));

        updateMaterial.SetTexture("_FoamPrev", foamRT[foamIndex]);
        updateWaves.Clear();
        CoreUtils.DrawFullScreen(updateWaves, updateMaterial, displacementRT, null, 0);
        CoreUtils.DrawFullScreen(updateWaves, updateMaterial, normalsRT, null, 1);
        CoreUtils.DrawFullScreen(updateWaves, updateMaterial, foamRT[1 - foamIndex], null, 2);
        // The refracted light grid is only used for volumetric shafts.
        if (shaftStrength > 0f)
        {
            updateWaves.SetRenderTarget(shaftFlux);
            updateWaves.ClearRenderTarget(false, true, Color.clear);
            updateWaves.DrawProcedural(Matrix4x4.identity, updateMaterial, 3, MeshTopology.Triangles, 192 * 192 * 6);
        }
        Graphics.ExecuteCommandBuffer(updateWaves);
        foamIndex = 1 - foamIndex;
        oceanMaterial.SetTexture("_FoamAmountTexture", foamRT[foamIndex]);
    }

    void PushFogGlobals()
    {
        Shader.SetGlobalFloat("_OceanWaterLevel", waterLevel);
        Shader.SetGlobalVector("_OceanAir", new Vector4(surfaceScattering, seaMist, waterLevel, 0));
        Shader.SetGlobalFloat("_OceanShaftStrength", shaftStrength);
        float frame = time * 25f;
        int index = Mathf.FloorToInt(frame);
        int a = index & 63;
        int b = (index + 1) & 63;
        Shader.SetGlobalVector("_OceanCausticTiles", new Vector4(a % 8, a / 8, b % 8, b / 8));
        Shader.SetGlobalFloat("_OceanCausticBlend", frame - index);
        Shader.SetGlobalVector("_OceanOptics", new Vector4(100f / Mathf.Max(1f, patchLength),
            1f / Mathf.Max(1f, refractionIndex), causticStrength, MapSize));

        Light sun = RenderSettings.sun;
        Vector3 sunDir = sun ? -sun.transform.forward : new Vector3(0.32f, 0.43f, 0.85f).normalized;
        Shader.SetGlobalVector("_OceanFogSunParams", new Vector4(sunDir.x, sunDir.y, sunDir.z, scatteringPhase));
        // Underwater radiance is calibrated to the expedition sun (130 klux).
        // Keep its spectral tint, but follow the same light as the HDRP sky.
        Color direct = sunColor.linear * sunIntensity;
        if (sun)
            direct *= sun.color.linear * (sun.isActiveAndEnabled ? sun.intensity / 130000f : 0f);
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
        PushFogGlobals();
        // In edit mode ExecuteAlways ticks when the scene changes, including
        // sun edits. Defer the first draw until shader imports have finished.
        float dt = Application.isPlaying ? Mathf.Min(Time.deltaTime, 0.1f) * timeScale : 0f;
        time += dt;
        UpdateTextures(time, dt);
        Camera cam = targetCamera ? targetCamera : Camera.main;
        if (!cam) return;
        float snap = 4f * EuropaOceanGrid.Cell(meshResolution, meshSize);
        Vector3 centre = followCamera ? cam.transform.position : Vector3.zero;
        transform.position = new Vector3(Mathf.Round(centre.x / snap) * snap, waterLevel,
                                         Mathf.Round(centre.z / snap) * snap);
        terrain?.Draw(cam);
        treeSpires.Draw(cam, time);
        shoals.Draw(cam, time);
        snow?.Draw(cam, waterLevel, time);
    }

    // Each view needs its own mirrored projection and waterline footprint.
    void DrawIce(ScriptableRenderContext context, Camera cam)
    {
        if (!initialized) return;
        if (cam.cameraType != CameraType.SceneView && cam != (targetCamera ? targetCamera : Camera.main)) return;
        iceFloes.Draw(cam, time, displacementRT, patchLength);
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
        Shader.SetGlobalTexture("_OceanShaftFlux", null);
        if (shaftFlux) { shaftFlux.Release(); DestroyImmediate(shaftFlux); shaftFlux = null; }
        if (foamRT != null)
        {
            for (int i = 0; i < foamRT.Length; i++)
            {
                if (!foamRT[i]) continue;
                foamRT[i].Release();
                DestroyImmediate(foamRT[i]);
            }
            foamRT = null;
        }
        if (oceanMaterial) { DestroyImmediate(oceanMaterial); oceanMaterial = null; }
        if (updateMaterial) { DestroyImmediate(updateMaterial); updateMaterial = null; }
    }
}
