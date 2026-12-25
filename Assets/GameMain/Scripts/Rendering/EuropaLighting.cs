using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

/// <summary>相机的常驻 HDRP 配置由预制体保存。只在面罩苏醒和车内视角生成折射需要的颜色金字塔。</summary>
[RequireComponent(typeof(Camera), typeof(HDAdditionalCameraData))]
[DisallowMultipleComponent]
public sealed class EuropaLighting : MonoBehaviour
{
    HDAdditionalCameraData cameraData;

    void Awake()
    {
        cameraData = GetComponent<HDAdditionalCameraData>();
        var pipeline = (HDRenderPipelineAsset)GraphicsSettings.currentRenderPipeline;
        bool motion = pipeline.currentPlatformRenderPipelineSettings.supportMotionVectors;
        cameraData.antialiasing = motion ? HDAdditionalCameraData.AntialiasingMode.TemporalAntialiasing
                                         : HDAdditionalCameraData.AntialiasingMode.FastApproximateAntialiasing;
        cameraData.renderingPathCustomFrameSettings.SetEnabled(FrameSettingsField.MotionVectors, motion);
    }

    internal void SetRefraction(bool visible)
    {
        cameraData.renderingPathCustomFrameSettings.SetEnabled(FrameSettingsField.Refraction, visible);
    }
}
