using UnityEngine;
using UnityEngine.Rendering.HighDefinition;

/// <summary>Project the same caustics as the reef onto the opaque HDRP/Lit hull before water fog.</summary>
[System.Serializable]
public sealed class EuropaHullCausticsPass : CustomPass
{
    [SerializeField] MeshRenderer hull;
    [SerializeField] Material material;

    protected override void Execute(CustomPassContext ctx)
    {
        if (!hull || !hull.enabled || !hull.gameObject.activeInHierarchy || !material || !Shader.GetGlobalTexture("_OceanCaustics"))
            return;
        Vector4 optics = Shader.GetGlobalVector("_OceanOptics");
        float level = Shader.GetGlobalFloat("_OceanWaterLevel");
        Bounds bounds = hull.bounds;
        if (optics.z <= 0f || bounds.min.y >= level || bounds.max.y <= level - 70f)
            return;
        // BeforePreRefraction: fog later reads the color pyramid, not the live color target.
        ctx.cmd.DrawRenderer(hull, material, 0, 1);
    }
}
