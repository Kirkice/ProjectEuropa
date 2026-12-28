using System;
using UnityEngine;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering;

/// <summary>One depth-clipped volume and its entrained minerals per active chimney.</summary>
internal sealed class EuropaVentPlumes : IDisposable
{
    const int MineralCount = 32;
    const int VertexCount = 36 + MineralCount * 3;
    const float MaxDistance = 115f;
    static readonly int Outlet = Shader.PropertyToID("_VentOutlet");
    static readonly int Flow = Shader.PropertyToID("_VentFlow");

    readonly Vector3[] outlets;
    readonly Material material;
    readonly MaterialPropertyBlock properties;
    readonly Texture3D turbulence;

    public EuropaVentPlumes(Vector3[] outlets)
    {
        this.outlets = outlets;
        if (outlets.Length == 0) return;

        material = Resources.Load<Material>("Ocean/VentPlumes");
        if (!material)
        {
            Debug.LogError("[EuropaOcean] Missing Resources/Ocean/VentPlumes material.");
            return;
        }

        // A small, periodic vector field. Hardware interpolation replaces eight corner
        // hashes per octave per ray step, and every outlet shares the same 128 KiB.
        turbulence = new Texture3D(32, 32, 32, GraphicsFormat.R8G8B8A8_UNorm, TextureCreationFlags.None)
        {
            name = "Vent turbulence",
            hideFlags = HideFlags.HideAndDontSave,
            wrapMode = TextureWrapMode.Repeat,
            filterMode = FilterMode.Bilinear
        };
        var pixels = turbulence.GetPixelData<uint>(0);
        uint state = 0x8eaf35d1u;
        for (int i = 0; i < pixels.Length; ++i)
        {
            state ^= state << 13;
            state ^= state >> 17;
            state ^= state << 5;
            pixels[i] = state;
        }
        turbulence.Apply(false, true);
        properties = new MaterialPropertyBlock();
        properties.SetTexture("_VentNoise", turbulence);
    }

    public void Draw(Camera cam, float time)
    {
        if (!cam || !material) return;

        Vector3 eye = cam.transform.position;
        var parameters = new RenderParams(material)
        {
            camera = cam,
            matProps = properties,
            shadowCastingMode = ShadowCastingMode.Off,
            receiveShadows = false
        };
        // Separate bounds let HDRP cull and depth-sort the columns independently.
        for (int i = 0; i < outlets.Length; ++i)
        {
            Vector3 p = outlets[i];
            float d2 = (p - eye).sqrMagnitude;
            if (d2 >= MaxDistance * MaxDistance) continue;

            float seed = Mathf.Repeat((i + 1) * 0.618034f, 1f);
            float height = 12f + 6f * seed;
            float distance = Mathf.Sqrt(d2);
            float fade = Mathf.InverseLerp(MaxDistance, 78f, distance);
            float detail = Mathf.InverseLerp(75f, 16f, distance);
            properties.SetVector(Outlet, new Vector4(p.x, p.y, p.z, seed));
            properties.SetVector(Flow, new Vector4(time, height, fade, detail));
            parameters.worldBounds = new Bounds(p + new Vector3(1.5f, height * 0.5f, 0.5f),
                new Vector3(15f, height + 0.5f, 13f));
            Graphics.RenderPrimitives(parameters, MeshTopology.Triangles, VertexCount);
        }
    }

    public void Dispose()
    {
        if (!turbulence) return;
        if (Application.isPlaying) UnityEngine.Object.Destroy(turbulence);
        else UnityEngine.Object.DestroyImmediate(turbulence);
    }
}
