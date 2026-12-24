using System;

using UnityEditor.Rendering;
using UnityEditor.Rendering.HighDefinition;
using UnityEngine.Rendering.HighDefinition;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering;

namespace UnityEditor.Experimental.Rendering.HighDefinition
{
    [CanEditMultipleObjects]
    [CustomEditor(typeof(PathTracing))]
    class PathTracingEditor : VolumeComponentEditor
    {
        SerializedDataParameter m_Enable;
        SerializedDataParameter m_LayerMask;
        SerializedDataParameter m_MaxSamples;
        SerializedDataParameter m_MinDepth;
        SerializedDataParameter m_MaxDepth;
        SerializedDataParameter m_MaxIntensity;
        SerializedDataParameter m_SkyImportanceSampling;
        SerializedDataParameter m_SeedMode;
        SerializedDataParameter m_Denoising;
        SerializedDataParameter m_UseAOV;
        SerializedDataParameter m_VolumetricFogDenoising;

        public override void OnEnable()
        {
            var o = new PropertyFetcher<PathTracing>(serializedObject);

            m_Enable = Unpack(o.Find(x => x.enable));
            m_LayerMask = Unpack(o.Find(x => x.layerMask));
            m_MaxSamples = Unpack(o.Find(x => x.maximumSamples));
            m_MinDepth = Unpack(o.Find(x => x.minimumDepth));
            m_MaxDepth = Unpack(o.Find(x => x.maximumDepth));
            m_MaxIntensity = Unpack(o.Find(x => x.maximumIntensity));
            m_SkyImportanceSampling = Unpack(o.Find(x => x.skyImportanceSampling));
            m_SeedMode = Unpack(o.Find(x => x.seedMode));

#if ENABLE_OPEN_IMAGE_DENOISE && UNITY_EDITOR_WIN
            m_Denoising = Unpack(o.Find(x => x.denoising));
            m_UseAOV = Unpack(o.Find(x => x.useAOVs));
            m_VolumetricFogDenoising = Unpack(o.Find(x => x.separateVolumetrics));
#endif
        }

        public override void OnInspectorGUI()
        {
            HDEditorUtils.EnsureFrameSetting(FrameSettingsField.RayTracing);

            HDRenderPipelineAsset currentAsset = HDRenderPipeline.currentAsset;
            bool notSupported = currentAsset != null && !currentAsset.currentPlatformRenderPipelineSettings.supportRayTracing;
            if (notSupported)
            {
                EditorGUILayout.Space();
                HDEditorUtils.QualitySettingsHelpBox(HDRenderPipelineUI.Styles.rayTracingUnsupportedMessage,
                    MessageType.Warning, HDRenderPipelineUI.ExpandableGroup.Rendering,
                    "m_RenderPipelineSettings.supportRayTracing");
            }
            using var disableScope = new EditorGUI.DisabledScope(notSupported);

            PropertyField(m_Enable, L10n.TextContent("State", null, null, null));

            if (m_Enable.overrideState.boolValue && m_Enable.value.boolValue)
            {
                using (new IndentLevelScope())
                {
                    if (RenderPipelineManager.currentPipeline is not HDRenderPipeline { rayTracingSupported: true })
                        HDRenderPipelineUI.DisplayRayTracingSupportBox();

                    PropertyField(m_LayerMask);
                    PropertyField(m_MaxSamples);
                    PropertyField(m_MinDepth);
                    PropertyField(m_MaxDepth);
                    PropertyField(m_MaxIntensity);
                    PropertyField(m_SkyImportanceSampling);
                    PropertyField(m_SeedMode);
                    var seedMode = m_SeedMode.value.GetEnumValue<SeedMode>();
                    if(seedMode == SeedMode.Custom)
                    {
                        EditorGUILayout.HelpBox("You have selected the Custom Seed Mode. Please ensure to update the customSeed parameter on the Path Tracing override through a custom script.", MessageType.Info, wide: true);
                    }
#if ENABLE_OPEN_IMAGE_DENOISE && UNITY_EDITOR_WIN
                    PropertyField(m_Denoising);
                    if (m_Denoising.value.boolValue)
                    {
                        using (new IndentLevelScope())
                        {
                            PropertyField(m_UseAOV);
                            PropertyField(m_VolumetricFogDenoising);
                        }
                    }
#endif
                }

                // Make sure MaxDepth is always greater or equal than MinDepth
                m_MaxDepth.value.intValue = Math.Max(m_MinDepth.value.intValue, m_MaxDepth.value.intValue);
            }
        }
    }
}
