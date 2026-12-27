using System;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

/// <summary>将深空材质接入 HDRP 天空配置。材质变化时使反射环境缓存失效。</summary>
[VolumeComponentMenu("Sky/Europa Deep Space")]
[SupportedOnRenderPipeline(typeof(HDRenderPipelineAsset))]
[SkyUniqueID(52002)]
public sealed class EuropaSky : SkySettings
{
    public MaterialParameter material = new MaterialParameter(null);

    public override Type GetSkyRendererType() => typeof(EuropaSkyRenderer);
    public override int GetHashCode() => HashCode.Combine(base.GetHashCode(), material.GetHashCode());
}

/// <summary>主相机与反射捕获共用天空材质，按渲染目标选用不同的着色器通道。</summary>
public sealed class EuropaSkyRenderer : SkyRenderer
{
    static readonly int ViewDirection = Shader.PropertyToID("_PixelCoordToViewDirWS");
    static readonly int Sun = Shader.PropertyToID("_EuropaSun");
    static readonly int Sky = Shader.PropertyToID("_EuropaSky");
    MaterialPropertyBlock properties;

    public override void Build() => properties = new MaterialPropertyBlock();
    public override void Cleanup() => properties = null;

    public override void RenderSky(BuiltinSkyParameters p, bool renderForCubemap, bool renderSunDisk)
    {
        var sky = (EuropaSky)p.skySettings;
        if (!sky.material.value)
            return;

        Vector4 sun = Vector4.zero;
        if (renderSunDisk && p.sunLight && p.sunLight.TryGetComponent(out HDAdditionalLightData lightData))
        {
            sun = -p.sunLight.transform.forward;
            sun.w = lightData.angularDiameter * (0.5f * Mathf.Deg2Rad);
        }
        properties.Clear();
        properties.SetVector(Sun, sun);
        properties.SetVector(Sky, new Vector4(sky.GetIntensityFromSettings(), sky.rotation.value / 360f, 0, 0));
        properties.SetMatrix(ViewDirection, p.pixelCoordToViewDirMatrix);
        CoreUtils.DrawFullScreen(p.commandBuffer, sky.material.value, properties, renderForCubemap ? 0 : 1);
    }
}
