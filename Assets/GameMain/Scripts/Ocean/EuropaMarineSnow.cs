using System;
using UnityEngine;
using UnityEngine.Rendering;

/// <summary>One procedural draw for the suspended particles around the ocean camera.</summary>
internal sealed class EuropaMarineSnow : IDisposable
{
    const float TileSize = 30f;
    const int MoteCount = 2304;
    static readonly int SnowTime = Shader.PropertyToID("_SnowTime");
    readonly Material material;

    public EuropaMarineSnow()
    {
        var source = Resources.Load<Material>("SubnauticaZero/Water/MarineSnow");
        if (!source)
        {
            Debug.LogError("[EuropaOcean] Missing Resources/SubnauticaZero/Water/MarineSnow material.");
            return;
        }

        material = new Material(source) { hideFlags = HideFlags.HideAndDontSave };
        material.SetFloat("_SnowTileSize", TileSize);
    }

    public void Draw(Camera cam, float waterLevel, float time)
    {
        if (!cam || !material)
            return;

        Vector3 center = cam.transform.position;
        if (center.y > waterLevel)
            return;

        material.SetFloat(SnowTime, time);
        var parameters = new RenderParams(material)
        {
            camera = cam,
            worldBounds = new Bounds(center, Vector3.one * TileSize),
            shadowCastingMode = ShadowCastingMode.Off,
            receiveShadows = false
        };
        Graphics.RenderPrimitives(parameters, MeshTopology.Triangles, MoteCount * 3);
    }

    public void Dispose()
    {
        if (!material)
            return;

        if (Application.isPlaying)
            UnityEngine.Object.Destroy(material);
        else
            UnityEngine.Object.DestroyImmediate(material);
    }
}
