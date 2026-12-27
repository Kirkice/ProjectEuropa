using UnityEngine;
using UnityEngine.Rendering;

/// <summary>控制头盔内外镜片的可见性。苏醒时临时租用结霜纹理，动画结束或跳过时释放。</summary>
internal sealed class EuropaHelmet
{
    readonly Transform shell;
    readonly Renderer optics, outer;
    readonly Camera eye;
    readonly float scale;
    readonly Quaternion bind;
    readonly Vector3 bindScale;
    // Calibrated against the pressure bubble's UVs, with the seal just inside the corners.
    const float EyeAdvance = .011f;
    const float LensAspect = 1.91f;
    static readonly Vector3 EyePoint = new(0, 1.559f, -.034f + EyeAdvance);
    readonly Material clearGlass, wakeGlass;
    readonly ComputeShader condensation;
    readonly int kernel;
    RenderTexture color, mask;
    const int Resolution = 2048;
    static readonly int BaseMap = Shader.PropertyToID("_BaseColorMap");
    static readonly int MaskMap = Shader.PropertyToID("_MaskMap");
    static readonly int Wake = Shader.PropertyToID("_Wake");
    static readonly int ScreenScale = Shader.PropertyToID("_ScreenScale");

    public EuropaHelmet(EuropaSuit suit, Camera eye, float scale)
    {
        this.eye = eye;
        this.scale = scale;
        outer = suit.Visor;
        optics = suit.Optics;
        shell = optics.transform;
        bind = shell.localRotation;
        bindScale = shell.localScale;
        clearGlass = optics.sharedMaterial;
        wakeGlass = suit.WakeGlass;
        condensation = suit.Condensation;
        kernel = condensation.FindKernel("Condense");
        RenderPipelineManager.beginCameraRendering += SelectVisor;
    }

    // Both renderers use the same FBX mesh. Only the wearer sees the inner coating.
    void SelectVisor(ScriptableRenderContext context, Camera camera)
    {
        bool inside = camera == eye;
        optics.enabled = inside;
        outer.shadowCastingMode = inside ? ShadowCastingMode.ShadowsOnly : ShadowCastingMode.On;
    }

    public void WakeUp(float time, float breath, float purge, float closed)
    {
        // Use Lit's thin refraction only during wake-up, while the camera has a color pyramid.
        if (!color)
        {
            var desc = new RenderTextureDescriptor(
                Resolution, Resolution, RenderTextureFormat.ARGB32, 0) { enableRandomWrite = true, sRGB = false };
            color = RenderTexture.GetTemporary(desc);
            mask = RenderTexture.GetTemporary(desc);
            optics.sharedMaterial = wakeGlass;
            var maps = new MaterialPropertyBlock();
            maps.SetTexture(BaseMap, color);
            maps.SetTexture(MaskMap, mask);
            optics.SetPropertyBlock(maps);
        }
        // Match the blink and condensation to the shorter eye relief at the lens center.
        const float lensDepth = .2f;
        float projection =
            lensDepth / ((lensDepth - EyeAdvance) * Mathf.Tan(eye.fieldOfView * .5f * Mathf.Deg2Rad));
        Vector2 tiling = wakeGlass.GetTextureScale(BaseMap);
        condensation.SetVector(
            ScreenScale, new Vector4(projection / LensAspect, projection, 1 / tiling.x, 1 / tiling.y));
        condensation.SetVector(Wake, new Vector4(breath, purge, closed, time));
        condensation.SetTexture(kernel, "_Lens", clearGlass.GetTexture(BaseMap));
        condensation.SetTexture(kernel, "_Seal", wakeGlass.GetTexture(MaskMap));
        condensation.SetTexture(kernel, "_Color", color);
        condensation.SetTexture(kernel, "_Mask", mask);
        condensation.Dispatch(kernel, Resolution / 8, Resolution / 8, 1);
    }

    public void Clear()
    {
        if (!color)
            return;
        if (optics)
        {
            optics.SetPropertyBlock(null);
            optics.sharedMaterial = clearGlass;
        }
        RenderTexture.ReleaseTemporary(color);
        RenderTexture.ReleaseTemporary(mask);
        color = mask = null;
    }

    public void Pose(float headYaw, float pitch, float seal)
    {
        if (shell.gameObject.activeSelf != (seal > 0))
            shell.gameObject.SetActive(seal > 0);
        if (seal <= 0)
            return;
        // Fit only the inner coating to the viewport. The camera and exterior helmet stay unchanged.
        float width = eye.aspect / LensAspect;
        Vector3 fit = bindScale;
        fit.x *= width;
        if (shell.localScale != fit)
            shell.localScale = fit;
        // The eye leads the suit; the ring remains attached to the pressure collar.
        Quaternion q = eye.transform.rotation *
            Quaternion.Euler(-Mathf.Clamp(pitch * .05f, -2, 2.5f) * seal, -headYaw * .09f * seal, 0);
        Vector3 offset =
            new(-headYaw * .00008f * width, Mathf.Clamp(pitch * .00005f, -.003f, .004f), -.115f * (1 - seal));
        shell.SetPositionAndRotation(eye.transform.position + q * ((offset - EyePoint) * scale), q * bind);
    }

    public void Dispose()
    {
        RenderPipelineManager.beginCameraRendering -= SelectVisor;
        Clear();
        // Pose applies the current camera aspect and pitch relative to the original lens.
        // A new controller must not use that fitted transform as its bind pose.
        if (shell)
        {
            shell.localRotation = bind;
            shell.localScale = bindScale;
        }
    }
}
