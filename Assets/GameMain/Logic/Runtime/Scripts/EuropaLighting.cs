using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

// Own the overrides for the duration of the expedition, not the shared scene or quality asset.
internal sealed class EuropaLighting
{
    readonly HDAdditionalReflectionData probe, horizon;
    readonly HDAdditionalCameraData camera;
    readonly HDAdditionalCameraData.AntialiasingMode originalAA;
    readonly FrameSettings original;
    readonly FrameSettingsOverrideMask originalMask;
    readonly bool custom;
    readonly HDAdditionalLightData sun;
    readonly bool sunOverride, sunValue, customResolution;
    readonly int resolution;
    readonly HDShadowSettings cascades;
    readonly ScreenSpaceAmbientOcclusion occlusion;
    readonly ScreenSpaceRefraction refraction;
    readonly Volume volume;
    readonly VolumeProfile profile;
    readonly ContactShadows shadows;
    readonly float vehicleScale;

    public EuropaLighting(Camera view, Transform vehicle, Light task, Cubemap ice, Cubemap bridge)
    {
        vehicleScale = vehicle.lossyScale.x;
        camera = view.GetComponent<HDAdditionalCameraData>();
        original = camera.renderingPathCustomFrameSettings;
        originalMask = camera.renderingPathCustomFrameSettingsOverrideMask;
        custom = camera.customRenderingSettings;
        camera.customRenderingSettings = true;
        originalAA = camera.antialiasing;
        bool motion = ((HDRenderPipelineAsset)GraphicsSettings.currentRenderPipeline).currentPlatformRenderPipelineSettings.supportMotionVectors;
        camera.antialiasing = motion ? HDAdditionalCameraData.AntialiasingMode.TemporalAntialiasing
                                    : HDAdditionalCameraData.AntialiasingMode.FastApproximateAntialiasing;
        Enable(FrameSettingsField.Postprocess);
        Enable(FrameSettingsField.Refraction);
        Enable(FrameSettingsField.Antialiasing);
        if (motion) Enable(FrameSettingsField.MotionVectors);
        Enable(FrameSettingsField.ReflectionProbe);
        Enable(FrameSettingsField.SkyReflection);
        Enable(FrameSettingsField.ContactShadows);
        Enable(FrameSettingsField.ShadowMaps);
        Enable(FrameSettingsField.SSAO);

        foreach(var light in Object.FindObjectsByType<Light>())
        {
            if (light.type != LightType.Directional || !light.enabled) continue;
            sun = light.GetComponent<HDAdditionalLightData>();
            if (!sun) continue;
            sunOverride = sun.useContactShadow.useOverride;
            sunValue = sun.useContactShadow.@override;
            resolution = sun.shadowResolution.@override;
            customResolution = sun.shadowResolution.useOverride;
            sun.SetShadowResolutionOverride(true);
            sun.SetShadowResolution(Mathf.Max(1024,resolution));
            Contact(sun);
            break;
        }
        Contact(task.GetComponent<HDAdditionalLightData>());
        // The camera's volume mask excludes the rover's exterior layer.
        volume = view.gameObject.AddComponent<Volume>();
        volume.isGlobal = true;
        volume.priority = 20;
        profile = ScriptableObject.CreateInstance<VolumeProfile>();
        volume.sharedProfile = profile;
        // Avoid a bright probe fallback along the edges of the full-screen visor.
        refraction = profile.Add<ScreenSpaceRefraction>();
        refraction.screenFadeDistance.Override(.001f);
        cascades = profile.Add<HDShadowSettings>();
        cascades.maxShadowDistance.Override(75 * vehicleScale);
        cascades.cascadeShadowSplitCount.Override(2);
        cascades.cascadeShadowSplit0.Override(.19f);
        occlusion = profile.Add<ScreenSpaceAmbientOcclusion>();
        occlusion.intensity.Override(1.25f);
        occlusion.radius.Override(.8f * vehicleScale);
        occlusion.directLightingStrength.Override(.29f);
        occlusion.quality.Override((int)ScalableSettingLevelParameter.Level.Low);
        shadows = profile.Add<ContactShadows>();
        shadows.enable.Override(true);
        shadows.directionalOnly.Override(false);
        shadows.opacity.Override(.72f);
        shadows.length.Override(.1875f * vehicleScale);
        shadows.distanceScaleFactor.Override(.12f);
        shadows.maxDistance.Override(17.5f * vehicleScale);
        shadows.fadeDistance.Override(5 * vehicleScale);
        shadows.thicknessScale.Override(.1f);

        horizon = CreateProbe(vehicle,ice,new(0,4.18f,1.28f),new(9,6,16),false);
        probe = CreateProbe(vehicle,bridge,new(0,1.8f,1.72f),new(2.05f,1.46f,3.2f),true);
        probe.weight = .86f;
        probe.enabled = false;
    }

    // Keep the influence volumes attached to the convoy, but never render a probe camera.
    static HDAdditionalReflectionData CreateProbe(Transform vehicle,Cubemap map,Vector3 position,Vector3 size,bool boxProjection)
    {
        var go = new GameObject(map.name);
        go.transform.SetParent(vehicle,false);
        go.transform.localPosition = position;
        var probe = go.AddComponent<HDAdditionalReflectionData>();
        probe.mode = ProbeSettings.Mode.Baked;
        probe.bakedTexture = map;
        probe.settingsRaw.proxySettings.useInfluenceVolumeAsProxyVolume = boxProjection;
        probe.influenceVolume.shape = InfluenceShape.Box;
        probe.influenceVolume.boxSize = size*vehicle.lossyScale.x;
        probe.influenceVolume.boxBlendDistancePositive = probe.influenceVolume.boxBlendDistanceNegative = Vector3.one * (.125f * vehicle.lossyScale.x);
        return probe;
    }

    void Enable(FrameSettingsField field)
    {
        camera.renderingPathCustomFrameSettingsOverrideMask.mask[(uint)field] = true;
        camera.renderingPathCustomFrameSettings.SetEnabled(field,true);
    }

    static void Contact(HDAdditionalLightData light)
    {
        light.useContactShadow.useOverride = true;
        light.useContactShadow.@override = true;
    }

    public void EndArrival()
    {
        // Only the waking visor needs the camera color pyramid.
        refraction.active = false;
        const FrameSettingsField field = FrameSettingsField.Refraction;
        camera.renderingPathCustomFrameSettings.SetEnabled(field, original.IsEnabled(field));
        camera.renderingPathCustomFrameSettingsOverrideMask.mask[(uint)field] = originalMask.mask[(uint)field];
    }

    public void SetAboard(bool aboard)
    {
        shadows.length.value = (aboard ? .08f : .1875f) * vehicleScale;
        shadows.maxDistance.value = (aboard ? 4 : 17.5f) * vehicleScale;
        shadows.fadeDistance.value = (aboard ? 1.05f : 5) * vehicleScale;
        probe.enabled = aboard;
    }

    public void Dispose()
    {
        if (sun)
        {
            sun.SetShadowResolution(resolution);
            sun.SetShadowResolutionOverride(customResolution);
            sun.useContactShadow.useOverride = sunOverride;
            sun.useContactShadow.@override = sunValue;
        }
        if (camera)
        {
            camera.renderingPathCustomFrameSettings = original;
            camera.renderingPathCustomFrameSettingsOverrideMask = originalMask;
            camera.customRenderingSettings = custom;
            camera.antialiasing = originalAA;
        }
        if (probe) Object.Destroy(probe.gameObject);
        if (horizon) Object.Destroy(horizon.gameObject);
        Object.Destroy(cascades);
        Object.Destroy(occlusion);
        Object.Destroy(refraction);
        if (volume) Object.Destroy(volume);
        Object.Destroy(shadows);
        Object.Destroy(profile);
    }
}
