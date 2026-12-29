using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

[System.Serializable]
public sealed class EuropaUnderwaterPostPass : CustomPass
{
    [SerializeField] Shader shader;
    [SerializeField, Range(0, 1)] float grading = 1;
    [SerializeField, Range(0, 1)] float glow = .20f;
    [SerializeField, Range(0, .5f)] float vignette = .16f;
    [SerializeField, Range(0, 1)] float adaptation = .7f;

    static readonly int WaterLevel = Shader.PropertyToID("_OceanWaterLevel");
    static readonly int Source = Shader.PropertyToID("_DiveSource");
    static readonly int Grade = Shader.PropertyToID("_DiveGrade");
    static readonly int Settings = Shader.PropertyToID("_DiveSettings");
    static readonly int Meter = Shader.PropertyToID("_DiveMeter");
    static readonly int Response = Shader.PropertyToID("_DiveResponse");
    static readonly int Halo = Shader.PropertyToID("_DiveHalo");
    readonly Dictionary<Camera, RenderTexture> meters = new();
    Material material;
    Texture3D grade;
    RTHandle source, halo, blur;

    // Store linear RGB gains, not display colours. The bounded square-root
    // coordinates keep resolution in dark water without clipping HDR lights.
    static Texture3D BuildGrade()
    {
        const int n = 32;
        var pixels = new Color[n * n * n * 3];
        var channel = new float[n];
        for (int i = 0; i < n; i++)
        {
            float u = (float)i / (n - 1);
            channel[i] = u * u / Mathf.Max(.01f, 1 - u * u);
        }
        void Bake(int layer, Color shade, Color sun, float contrast, float saturation)
        {
            int index = layer * n * n * n;
            for (int b = 0; b < n; b++)
            for (int g = 0; g < n; g++)
            for (int r = 0; r < n; r++)
            {
                float red = channel[r], green = channel[g], blue = channel[b];
                float y = .2126f * red + .7152f * green + .0722f * blue;
                float mid = y / (y + .18f);
                Color tint = Color.Lerp(shade, sun, mid);
                // Preserve coloured emitters and roll bright sand into HDRP's Neutral shoulder.
                float curve = 1 + contrast * (2 * mid - 1);
                float chroma = saturation / (.05f + Mathf.Max(red, Mathf.Max(green, blue)));
                pixels[index++] = new Color(tint.r * curve * (1 + (red - y) * chroma),
                    tint.g * curve * (1 + (green - y) * chroma), tint.b * curve * (1 + (blue - y) * chroma));
            }
        }
        Bake(0, new Color(.77f,.96f,1.22f), new Color(1.22f,1.15f,1.11f), .19f, .24f);
        Bake(1, new Color(.81f,1.05f,1.12f), new Color(1.34f,1.14f,.98f), .21f, .25f);
        Bake(2, new Color(.89f,.96f,1.08f), new Color(1.1f,1.07f,1.12f), .065f, .12f);
        var lut = new Texture3D(n, n, 3 * n, TextureFormat.RGBAHalf, false)
        {
            name = "Dive | reef, kelp, abyss", wrapMode = TextureWrapMode.Clamp,
            filterMode = FilterMode.Bilinear, hideFlags = HideFlags.HideAndDontSave
        };
        lut.SetPixels(pixels);
        lut.Apply(false, true);
        return lut;
    }

    static RTHandle Buffer(float scale, string label) => RTHandles.Alloc(Vector2.one * scale,
        slices: TextureXR.slices, dimension: TextureXR.dimension, useDynamicScale: true,
        colorFormat: GraphicsFormat.R16G16B16A16_SFloat, filterMode: FilterMode.Bilinear, name: label);

    protected override void Execute(CustomPassContext ctx)
    {
        var camera = ctx.hdCamera.camera;
        if (!shader || (camera.cameraType != CameraType.Game && camera.cameraType != CameraType.SceneView)) return;
        float depth = Shader.GetGlobalFloat(WaterLevel) - camera.transform.position.y;
        if (depth <= 0) return;
        if (!material)
        {
            material = CoreUtils.CreateEngineMaterial(shader);
            grade = BuildGrade();
            material.SetTexture(Grade, grade);
            source = Buffer(1, "Dive | HDR");
            halo = Buffer(.5f, "Dive | bright areas");
            blur = Buffer(.5f, "Dive | diffusion");
        }

        var cmd = ctx.cmd;
        var block = ctx.propertyBlock;
        CustomPassUtils.Copy(ctx, ctx.cameraColorBuffer, source);
        block.SetTexture(Source, source);
        block.SetVector(Settings, new Vector4(grading, glow, vignette, adaptation));
        if (!meters.TryGetValue(camera, out var meter))
        {
            List<Camera> expired = null;
            foreach (var pair in meters)
                if (!pair.Key)
                {
                    CoreUtils.Destroy(pair.Value);
                    (expired ??= new List<Camera>()).Add(pair.Key);
                }
            if (expired != null)
                foreach (var key in expired) meters.Remove(key);
            meter = new RenderTexture(1, 1, 0, RenderTextureFormat.RHalf, RenderTextureReadWrite.Linear)
            {
                name = "Dive | eye adaptation", hideFlags = HideFlags.HideAndDontSave
            };
            meters.Add(camera, meter);
        }
        bool reset = !meter.IsCreated();
        if (reset) meter.Create();
        cmd.SetRenderTarget(meter);
        if (reset) cmd.ClearRenderTarget(false, true, Color.clear);
        block.SetFloat(Response, !Application.isPlaying || reset ? 1 : 1 - Mathf.Exp(-Time.unscaledDeltaTime * 1.6f));
        CoreUtils.DrawFullScreen(cmd, material, block, 0);
        block.SetTexture(Meter, meter);
        CoreUtils.SetRenderTarget(cmd, halo);
        CoreUtils.DrawFullScreen(cmd, material, block, 1);
        CustomPassUtils.GaussianBlur(ctx, halo, halo, blur, 9, 10, downSample: false);
        block.SetTexture(Halo, halo);
        CoreUtils.SetRenderTarget(cmd, ctx.cameraColorBuffer);
        CoreUtils.DrawFullScreen(cmd, material, block, 2);
    }

    protected override void Cleanup()
    {
        foreach (var meter in meters.Values) CoreUtils.Destroy(meter);
        meters.Clear();
        source?.Release();
        halo?.Release();
        blur?.Release();
        CoreUtils.Destroy(grade);
        CoreUtils.Destroy(material);
    }
}
