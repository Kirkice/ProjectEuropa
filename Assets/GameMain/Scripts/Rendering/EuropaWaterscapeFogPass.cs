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
    static readonly int Shafts = Shader.PropertyToID("_OceanShafts");
    static readonly int Active = Shader.PropertyToID("_OceanShaftsActive");
    RTHandle shafts;

    protected override void Cleanup()
    {
        shafts?.Release();
        shafts = null;
        Shader.SetGlobalFloat(Active, 0f);
    }

    protected override void Execute(CustomPassContext ctx)
    {
        if (!material)
            return;
        var camera = ctx.hdCamera.camera;
        float depth = Shader.GetGlobalFloat("_OceanWaterLevel") - camera.transform.position.y;
        // Above water, HDRP owns the air path and the refracting surface
        // integrates the submerged path. Don't fog its source image twice.
        if (depth <= 0f)
        {
            ctx.cmd.SetGlobalFloat(Active, 0f);
            return;
        }
        bool visible = depth < 95f && Shader.GetGlobalFloat("_OceanShaftStrength") > 0f;
        ctx.cmd.SetGlobalFloat(Active, visible ? 1f : 0f);
        if (visible)
        {
            shafts ??= RTHandles.Alloc(Vector2.one * 0.5f, slices: TextureXR.slices, dimension: TextureXR.dimension,
                colorFormat: UnityEngine.Experimental.Rendering.GraphicsFormat.R16G16B16A16_SFloat,
                filterMode: FilterMode.Bilinear, useDynamicScale: true, name: "Sea | ice shafts");
            CoreUtils.SetRenderTarget(ctx.cmd, shafts);
            CoreUtils.DrawFullScreen(ctx.cmd, material, ctx.propertyBlock, shaderPassId: 1);
            ctx.cmd.SetGlobalTexture(Shafts, shafts.nameID);
            SetRenderTargetAuto(ctx.cmd);
        }
        CoreUtils.DrawFullScreen(ctx.cmd, material, ctx.propertyBlock, shaderPassId: 0);
    }
}
