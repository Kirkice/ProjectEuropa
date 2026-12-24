using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

// Own the overrides for the duration of the expedition, not the shared scene or quality asset.
internal sealed class EuropaLighting
{
    readonly HDAdditionalReflectionData probe;
    readonly HDAdditionalCameraData camera;
    readonly FrameSettings original;
    readonly FrameSettingsOverrideMask originalMask;
    readonly bool custom;
    readonly HDAdditionalLightData sun;
    public Vector3 SunDirection => sun ? -sun.transform.forward : Vector3.zero;
    readonly bool sunOverride, sunValue;
    readonly Volume volume;
    readonly VolumeProfile profile;
    readonly ContactShadows shadows;
    Vector3 captureForward;
    float nextCapture;

    public EuropaLighting(Camera view, Transform vehicle, Light task)
    {
        camera = view.GetComponent<HDAdditionalCameraData>();
        original = camera.renderingPathCustomFrameSettings;
        originalMask = camera.renderingPathCustomFrameSettingsOverrideMask;
        custom = camera.customRenderingSettings;
        camera.customRenderingSettings = true;
        Enable(FrameSettingsField.ReflectionProbe);
        Enable(FrameSettingsField.SkyReflection);
        Enable(FrameSettingsField.ContactShadows);

        foreach(var light in Object.FindObjectsByType<Light>())
        {
            if (light.type != LightType.Directional || !light.enabled) continue;
            sun = light.GetComponent<HDAdditionalLightData>();
            if (!sun) continue;
            sunOverride = sun.useContactShadow.useOverride;
            sunValue = sun.useContactShadow.@override;
            Contact(sun);
            break;
        }
        Contact(task.GetComponent<HDAdditionalLightData>());
        volume = vehicle.gameObject.AddComponent<Volume>();
        volume.isGlobal = true;
        volume.priority = 20;
        profile = ScriptableObject.CreateInstance<VolumeProfile>();
        volume.sharedProfile = profile;
        shadows = profile.Add<ContactShadows>();
        shadows.enable.Override(true);
        shadows.directionalOnly.Override(false);
        shadows.opacity.Override(.72f);
        shadows.length.Override(.075f);
        shadows.distanceScaleFactor.Override(.12f);
        shadows.maxDistance.Override(7);
        shadows.fadeDistance.Override(2);
        shadows.thicknessScale.Override(.1f);

        var go = new GameObject("EU-07 / bridge reflections");
        go.transform.SetParent(vehicle,false);
        go.transform.localPosition = new Vector3(0,2.08f,1.72f);
        probe = go.AddComponent<HDAdditionalReflectionData>();
        probe.enabled = false;
        probe.mode = ProbeSettings.Mode.Realtime;
        probe.realtimeMode = ProbeSettings.RealtimeMode.OnDemand;
        probe.timeSlicing = true;
        probe.settingsRaw.cubeResolution.useOverride = true;
        probe.settingsRaw.cubeResolution.@override = CubeReflectionResolution.CubeReflectionResolution128;
        probe.settingsRaw.cameraSettings.frustum.nearClipPlaneRaw = .025f;
        probe.settingsRaw.cameraSettings.frustum.farClipPlaneRaw = 32;
        probe.influenceVolume.shape = InfluenceShape.Box;
        probe.influenceVolume.boxSize = new Vector3(2.5f,2.26f,3.9f)*vehicle.lossyScale.x;
        probe.influenceVolume.boxBlendDistancePositive = probe.influenceVolume.boxBlendDistanceNegative = Vector3.one*.05f;
        probe.settingsRaw.proxySettings.useInfluenceVolumeAsProxyVolume = true;
        probe.weight = .86f;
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

    public void SetAboard(bool aboard)
    {
        shadows.length.value = aboard ? .032f : .075f;
        shadows.maxDistance.value = aboard ? 1.6f : 7;
        shadows.fadeDistance.value = aboard ? .42f : 2;
        if (!aboard) probe.enabled = false;
    }

    // Capture after the lamps reach full power. Translation alone does not change
    // the local interior; refresh after substantial turns, not on every frame.
    public void UpdateReflection(Vector3 forward)
    {
        if (probe.enabled && (Time.time < nextCapture || Vector3.Dot(captureForward,forward) > .866f)) return;
        probe.enabled = true;
        probe.RequestRenderNextUpdate();
        captureForward = forward;
        nextCapture = Time.time + 3;
    }

    public void Dispose()
    {
        if (sun)
        {
            sun.useContactShadow.useOverride = sunOverride;
            sun.useContactShadow.@override = sunValue;
        }
        if (camera)
        {
            camera.renderingPathCustomFrameSettings = original;
            camera.renderingPathCustomFrameSettingsOverrideMask = originalMask;
            camera.customRenderingSettings = custom;
        }
        if (probe) Object.Destroy(probe.gameObject);
        if (volume) Object.Destroy(volume);
        Object.Destroy(shadows);
        Object.Destroy(profile);
    }
}
