using System;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

/// <summary>在不透明物体和天空之后、木卫二和舷窗玻璃之前合成木星。</summary>
[Serializable]
public sealed class JupiterAtmospherePass : CustomPass
{
    [SerializeField] Transform planet;
    [SerializeField] Material atmosphere;

    static readonly int Eye = Shader.PropertyToID("_EyeInCloudRadii");
    static readonly int WorldToPlanet = Shader.PropertyToID("_WorldToPlanet");
    static readonly int CloudRadius = Shader.PropertyToID("_CloudRadius");
    static readonly int AtmosphereHeight = Shader.PropertyToID("_AtmosphereHeight");
    readonly Plane[] planes = new Plane[6];

    protected override void Execute(CustomPassContext ctx)
    {
        if (!planet || !atmosphere) return;
        Camera camera = ctx.hdCamera.camera;
        if (camera.orthographic || (camera.cullingMask & (1 << planet.gameObject.layer)) == 0) return;

        // Keep the original cloud radius: the outer 4% of the old sphere was halo padding.
        float radius = Mathf.Abs(planet.lossyScale.x) * 0.48f;
        Vector3 eye = camera.transform.position - planet.position;
        if (radius <= 0 || eye.sqrMagnitude <= radius * radius) return;
        float outerRadius = radius * (1f + atmosphere.GetFloat(AtmosphereHeight));
        GeometryUtility.CalculateFrustumPlanes(camera, planes);
        foreach (var plane in planes)
            if (plane.GetDistanceToPoint(planet.position) < -outerRadius) return;

        ctx.propertyBlock.SetVector(Eye, eye / radius);
        ctx.propertyBlock.SetMatrix(WorldToPlanet, Matrix4x4.Rotate(Quaternion.Inverse(planet.rotation)));
        ctx.propertyBlock.SetFloat(CloudRadius, radius);
        CoreUtils.DrawFullScreen(ctx.cmd, atmosphere, ctx.propertyBlock);
    }
}
