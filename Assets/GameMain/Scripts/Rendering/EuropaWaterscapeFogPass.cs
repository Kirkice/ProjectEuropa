using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

/// <summary>
/// Fullscreen underwater fog pass. Mirrors Subnautica's [ImageEffectOpaque] WaterscapeVolumeOnCamera:
/// runs before transparents, samples depth and replaces the opaque+sky color with the volume-fogged result.
/// </summary>
[System.Serializable]
public sealed class EuropaWaterscapeFogPass : CustomPass
{
    [SerializeField] Material material;

    protected override void Execute(CustomPassContext ctx)
    {
        if (!material)
            return;
        CoreUtils.DrawFullScreen(ctx.cmd, material, ctx.propertyBlock, shaderPassId: 0);
    }
}
