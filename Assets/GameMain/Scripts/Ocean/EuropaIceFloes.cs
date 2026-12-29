using System;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.SceneManagement;

/// <summary>Auxiliary waterline and reflection captures for the scene's ice renderers.</summary>
public sealed class EuropaIceFloes : IDisposable
{
    const float FieldSize = 128f;
    const int Resolution = 1024;
    readonly Scene scene;
    readonly float level;
    readonly RenderTexture heights, mirror;
    readonly CommandBuffer capture;
    Material captureMaterial;
    int heightPass, mirrorPass;
    MeshRenderer planet, cliff;
    MaterialPropertyBlock originalProperties;
    int planetPass, cliffPass;

    internal void SetEnvironment(MeshRenderer jupiter, MeshRenderer rift)
    {
        planet = jupiter;
        cliff = rift;
        if (planet) planetPass = planet.sharedMaterial.FindPass("IceMirror");
        if (!cliff) return;
        cliffPass = cliff.sharedMaterial.FindPass("IceMirror");

        // IceLand's outer skirt is a blend into distant terrain cards. The
        // freestanding Sea rift has no cards, and its scale is scene-authored.
        if (cliff.HasPropertyBlock())
        {
            originalProperties = new MaterialPropertyBlock();
            cliff.GetPropertyBlock(originalProperties);
        }
        var properties = new MaterialPropertyBlock();
        cliff.GetPropertyBlock(properties);
        var b = cliff.bounds;
        properties.SetFloat("_RiftDaylight", 1f);
        Shader.SetGlobalTexture("_SeaRiftStrata", cliff.sharedMaterial.GetTexture("_Strata"));
        Shader.SetGlobalVector("_SeaRiftSpan", new Vector4(level, b.min.y, 4f / b.size.y, 0));
        properties.SetVector("_IceBounds", new Vector4(b.min.x - 50, b.min.z - 50, b.max.x + 50, b.max.z + 50));
        if (planet)
        {
            var t = planet.transform;
            var p = t.position;
            var q = t.rotation;
            properties.SetVector("_JupiterSphere", new Vector4(p.x, p.y, p.z, t.lossyScale.x * .48f));
            properties.SetVector("_JupiterRotation", new Vector4(q.x, q.y, q.z, q.w));
        }
        cliff.SetPropertyBlock(properties);
    }

    public EuropaIceFloes(Scene scene, float waterLevel)
    {
        this.scene = scene;
        level = waterLevel;
        capture = new CommandBuffer { name = "Sea | ice footprint and reflection" };
        heights = Target("Ice span and waterline", Resolution, Resolution, true);
        mirror = Target("Ice reflection", 768, 432, false, 24);
        Shader.SetGlobalTexture("_FloeHeights", heights);
        Shader.SetGlobalTexture("_FloeMirror", mirror);
    }

    static RenderTexture Target(string name, int width, int height, bool mip, int depth = 0)
    {
        var rt = new RenderTexture(width, height, depth, RenderTextureFormat.ARGBHalf, RenderTextureReadWrite.Linear)
        {
            name = name, hideFlags = HideFlags.HideAndDontSave, wrapMode = TextureWrapMode.Clamp,
            filterMode = mip ? FilterMode.Trilinear : FilterMode.Bilinear,
            useMipMap = mip, autoGenerateMips = mip
        };
        rt.Create();
        return rt;
    }

    public void Draw(Camera cam, float time, RenderTexture waves, float patchLength)
    {
        Vector3 eye = cam.transform.position;
        bool reflect = eye.y > level - 1f;
        bool footprint = eye.y > level - 150f;
        // Snap the first two contact mips to world texels when the camera pans.
        const float step = 2f * FieldSize / Resolution;
        float cx = Mathf.Round(eye.x / step) * step;
        float cz = Mathf.Round(eye.z / step) * step;
        Shader.SetGlobalVector("_FloeField", new Vector4(cx, cz, footprint ? 1f / FieldSize : 0, 0));
        Shader.SetGlobalTexture("_FloeWaves", waves);
        Shader.SetGlobalVector("_FloeEye", new Vector4(eye.x, eye.y, eye.z, 100f / Mathf.Max(1, patchLength)));
        capture.Clear();
        if (footprint)
        {
            capture.SetRenderTarget(heights);
            capture.ClearRenderTarget(false, true, Color.clear);
        }
        foreach (var floe in EuropaIceFloe.Active)
        {
            if (floe.gameObject.scene != scene || !floe.Surface.enabled) continue;
            if (!floe.Anchored || !Application.isPlaying) floe.UpdatePose(time);
            var position = floe.Position;
            if (footprint && Mathf.Max(Mathf.Abs(position.x - cx), Mathf.Abs(position.z - cz)) < FieldSize * 0.5f + floe.Radius + 1f)
                Capture(floe.Surface, false);
        }
        if (!footprint) return;

        if (reflect)
        {
            // Mirror the sky proxy first; the opaque rift and nearby floes occlude it.
            Matrix4x4 vp = GL.GetGPUProjectionMatrix(cam.nonJitteredProjectionMatrix, true) * cam.worldToCameraMatrix;
            Shader.SetGlobalMatrix("_FloeVP", vp);
            capture.SetRenderTarget(mirror);
            capture.ClearRenderTarget(true, true, Color.clear);
            Mirror(planet, planetPass);
            Mirror(cliff, cliffPass);
            foreach (var floe in EuropaIceFloe.Active)
                if (floe.gameObject.scene == scene && floe.Surface.enabled &&
                    (floe.Anchored || (floe.Position - eye).sqrMagnitude < 260f * 260f))
                    Capture(floe.Surface, true);
        }
        Graphics.ExecuteCommandBuffer(capture);
    }

    void Mirror(MeshRenderer renderer, int pass)
    {
        if (!renderer || !renderer.enabled || !renderer.gameObject.activeInHierarchy || pass < 0) return;
        capture.SetGlobalMatrix("_MirrorObjectToWorld", renderer.localToWorldMatrix);
        capture.SetGlobalMatrix("_MirrorWorldToObject", renderer.worldToLocalMatrix);
        capture.DrawRenderer(renderer, renderer.sharedMaterial, 0, pass);
    }

    void Capture(MeshRenderer surface, bool reflection)
    {
        var material = surface.sharedMaterial;
        if (!material) return;
        if (material != captureMaterial)
        {
            captureMaterial = material;
            heightPass = material.FindPass("IceThickness");
            mirrorPass = material.FindPass("IceMirror");
        }
        int pass = reflection ? mirrorPass : heightPass;
        if (pass >= 0) capture.DrawRenderer(surface, material, 0, pass);
    }

    public void Dispose()
    {
        if (cliff) cliff.SetPropertyBlock(originalProperties);
        Shader.SetGlobalVector("_SeaRiftSpan", Vector4.zero);
        Shader.SetGlobalTexture("_SeaRiftStrata", null);
        capture.Release();
        Shader.SetGlobalVector("_FloeField", Vector4.zero);
        Shader.SetGlobalTexture("_FloeHeights", null);
        Shader.SetGlobalTexture("_FloeMirror", null);
        Release(heights);
        Release(mirror);
        Shader.SetGlobalTexture("_FloeWaves", null);
    }

    static void Release(RenderTexture texture)
    {
        texture.Release();
        if (Application.isPlaying) UnityEngine.Object.Destroy(texture);
        else UnityEngine.Object.DestroyImmediate(texture);
    }
}
