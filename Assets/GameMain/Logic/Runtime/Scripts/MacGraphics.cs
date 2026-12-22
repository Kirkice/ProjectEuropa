using System;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;
using UnityEngine.SceneManagement;

internal sealed class MacGraphics : MonoBehaviour
{
    const int TargetFps = 30;
    const int SampleCount = 15;
    const int ScaleSteps = 6;
    readonly FrameTiming[] timing = new FrameTiming[1];
    int scaleStep = 4;
    int samples;
    int coolWindows;
    double totalGpuMs;

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
    static void Initialize()
    {
        if (Application.platform != RuntimePlatform.OSXPlayer)
            return;

        var settings = new GameObject("Mac Graphics");
        DontDestroyOnLoad(settings);
        settings.AddComponent<MacGraphics>();
    }

    void Awake()
    {
        // Standalone quality defaults are shared with Windows and Linux.
        int quality = Array.IndexOf(QualitySettings.names, "Performant");
        if (quality < 0)
            Debug.LogError("The Mac player requires the Performant quality level.");
        else
            QualitySettings.SetQualityLevel(quality, true);

        Application.targetFrameRate = TargetFps;
        SyncDisplay();
        var size = OutputSize(Screen.width, Screen.height);
        if (size.x != Screen.width || size.y != Screen.height)
            Screen.SetResolution(size.x, size.y, Screen.fullScreenMode);

        var volume = gameObject.AddComponent<Volume>();
        volume.isGlobal = true;
        volume.priority = 100;
        var profile = volume.profile;
        profile.Add<MotionBlur>().intensity.Override(0f);
        profile.Add<DepthOfField>().focusMode.Override(DepthOfFieldMode.Off);
        profile.Add<Bloom>().quality.Override((int)ScalableSettingLevelParameter.Level.Low);
        profile.Add<ContactShadows>().enable.Override(false);
        // Sky-coloured height fog otherwise washes out the ice without volumetric lighting.
        profile.Add<Fog>().tint.Override(new Color(0.56f, 0.56f, 0.56f));
        var shadows = profile.Add<HDShadowSettings>();
        shadows.maxShadowDistance.Override(80f);
        shadows.cascadeShadowSplitCount.Override(2);
        shadows.cascadeShadowSplit0.Override(0.25f);

        SceneManager.sceneLoaded += EnableScaling;
        DynamicResolutionHandler.SetDynamicResScaler(() => (float)scaleStep / ScaleSteps);
    }

    static Vector2Int OutputSize(int width, int height)
    {
        // HDRP still allocates full-size targets at the top of its scaling range.
        float scale = Mathf.Min(1600f / width, 1050f / height);
        return scale >= 1f ? new Vector2Int(width, height) :
            new Vector2Int(Mathf.RoundToInt(width * scale), Mathf.RoundToInt(height * scale));
    }

    static void SyncDisplay()
    {
        // Prefer display sync when 30 fps divides the refresh rate (including 59.94 Hz).
        double hz = Screen.currentResolution.refreshRateRatio.value;
        int interval = (int)Math.Round(hz / TargetFps);
        if (interval < 1 || interval > 4 || Math.Abs(hz - interval * TargetFps) >= 0.5)
            interval = 0;
        if (QualitySettings.vSyncCount != interval)
            QualitySettings.vSyncCount = interval;
    }

    static void EnableScaling(Scene scene, LoadSceneMode mode)
    {
        var camera = Camera.main;
        if (camera && camera.TryGetComponent<HDAdditionalCameraData>(out var data))
            data.allowDynamicResolution = true;
    }

    void Update()
    {
        FrameTimingManager.CaptureFrameTimings();
        if (FrameTimingManager.GetLatestTimings(1, timing) == 0 || timing[0].gpuFrameTime <= 0)
            return;

        RecordGpuTime(timing[0].gpuFrameTime);
    }

    void RecordGpuTime(double milliseconds)
    {
        totalGpuMs += milliseconds;
        if (++samples < SampleCount)
            return;

        double load = totalGpuMs * TargetFps / (1000 * SampleCount);
        samples = 0;
        totalGpuMs = 0;
        // Leave thermal headroom. Drop two steps quickly, recover one after four seconds.
        if (load > 0.9)
            scaleStep = Math.Max(0, scaleStep - 2);
        coolWindows = load < 0.7 ? coolWindows + 1 : 0;
        if (coolWindows == 8)
        {
            scaleStep = Math.Min(ScaleSteps, scaleStep + 1);
            coolWindows = 0;
        }
        SyncDisplay();
    }

    void OnDestroy()
    {
        SceneManager.sceneLoaded -= EnableScaling;
        DynamicResolutionHandler.SetDynamicResScaler(() => 1f);
    }
}
