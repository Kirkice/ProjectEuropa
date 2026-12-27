#if UNITY_EDITOR_WIN
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

// Run in a fresh Editor via -executeMethod. ARMED alone does not mean a neural frame was rendered.
internal static class EuropaDlssSmoke
{
    const string Plugin = "UnityDLSS5Bridge";
    const string Key = "EuropaDlssSmoke.Mode";
    const string ExitKey = "EuropaDlssSmoke.ExitCode";
    [DllImport(Plugin)] static extern ulong DLSS5_GetLastSuccessfulFrameToken();
    [DllImport(Plugin)] static extern int DLSS5_GetDfcInteropAbi();
    [DllImport(Plugin)] static extern int DLSS5_GetDfcFeature1InterceptionState();

    static Camera camera;
    static RenderTexture target;
    static string mode;
    static double deadline;
    static ulong initialToken;

    public static void Run() => Start("Neural");
    public static void Dlaa() => Start("DLAA");

    static void Start(string test)
    {
        EditorSceneManager.OpenScene("Assets/GameMain/Scenes/Orbit.unity");
        SessionState.SetString(Key, test);
        EditorApplication.delayCall += EditorApplication.EnterPlaymode;
    }

    [InitializeOnLoadMethod]
    static void Subscribe() => EditorApplication.playModeStateChanged += OnPlayMode;

    static void OnPlayMode(PlayModeStateChange state)
    {
        if (state == PlayModeStateChange.EnteredEditMode)
        {
            int code = SessionState.GetInt(ExitKey, -1);
            if (code < 0) return;
            SessionState.EraseInt(ExitKey);
            EditorApplication.delayCall += () => EditorApplication.Exit(code);
            return;
        }
        if (state != PlayModeStateChange.EnteredPlayMode) return;
        mode = SessionState.GetString(Key, "");
        if (mode.Length == 0) return;
        SessionState.EraseString(Key);
        deadline = EditorApplication.timeSinceStartup + 90;
        Application.runInBackground = true;
        Time.captureDeltaTime = 1f / 60;
        EditorApplication.update += Tick;
    }

    static void Tick()
    {
        if (EditorApplication.timeSinceStartup > deadline)
        {
            Finish("No completed Orbit camera frames");
            return;
        }
        EditorApplication.QueuePlayerLoopUpdate();
        if (camera) return;
        camera = Camera.main;
        if (!camera) return;
        if (!camera.TryGetComponent<Dlss5Bridge>(out var bridge) || !bridge.isActiveAndEnabled)
        {
            Finish("Main camera bridge is disabled");
            return;
        }
        target = new RenderTexture(1280, 720, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB);
        camera.targetTexture = target;
        initialToken = DLSS5_GetLastSuccessfulFrameToken();
        RenderPipelineManager.endCameraRendering += Inspect;
    }

    static void Inspect(ScriptableRenderContext context, Camera rendered)
    {
        if (rendered != camera || Time.frameCount < 150) return;
        ulong token = DLSS5_GetLastSuccessfulFrameToken();
        int abi = DLSS5_GetDfcInteropAbi(), state = DLSS5_GetDfcFeature1InterceptionState();
        Debug.Log($"Europa {mode}: {SystemInfo.graphicsDeviceName}, {SystemInfo.graphicsDeviceType}, ABI={abi}, DFC={state}, NGX tokens={initialToken}->{token}");
        var previous = RenderTexture.active;
        var image = new Texture2D(target.width, target.height, TextureFormat.RGB24, false);
        try
        {
            RenderTexture.active = target;
            image.ReadPixels(new Rect(0, 0, target.width, target.height), 0, 0);
            Directory.CreateDirectory("Logs");
            File.WriteAllBytes($"Logs/Europa-{mode}.png", image.EncodeToPNG());
            var pixels = image.GetRawTextureData<byte>();
            int lit = 0, dark = 0;
            for (int i = 1; i < pixels.Length; i += 3)
            {
                if (pixels[i] > 45) lit++;
                if (pixels[i] < 20) dark++;
            }
            if (lit < 1000 || dark < 1000) Finish("Orbit frame lacks visible scene or background");
            else if (token < initialToken + 90) Finish("NGX frame tokens did not advance");
            else if (mode == "DLAA") Finish(state == -1 ? null : "Unexpected DFC in ordinary Editor");
            else if (abi != 1 || state != 2) Finish("No armed ABI-1 consumer");
            else Finish(VerifyNeuralFrames());
        }
        catch (Exception error) { Finish(error.ToString()); }
        finally
        {
            RenderTexture.active = previous;
            UnityEngine.Object.Destroy(image);
        }
    }

    static string VerifyNeuralFrames()
    {
        var path = Path.Combine(Environment.GetEnvironmentVariable("RESHADE_BASE_PATH_OVERRIDE"), "deep-fried-chicken.log");
        using var stream = File.Open(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
        using var reader = new StreamReader(stream);
        string log = reader.ReadToEnd();
        var pair = Regex.Match(log, @"standalone feature 18 created: native=([0-9A-F]+) neural=([0-9A-F]+) gameMode=DLAA game=1280x720->1280x720", RegexOptions.RightToLeft);
        if (!pair.Success)
        {
            var failure = Regex.Match(log, @"standalone feature 18 create failed: [^\r\n]+", RegexOptions.RightToLeft);
            return failure.Success ? $"{failure.Value}; native DLAA retained" : "No matching feature 18 for the Orbit camera";
        }
        string native = pair.Groups[1].Value;
        if (!Regex.IsMatch(log, $@"standalone native DLSS create #\d+: handle={native} .*neural=eligible feeder_marker=1"))
            return "Unity feeder was not adopted";
        var frames = Regex.Matches(log, $@"standalone neural frame succeeded: count=\d+ native={native} neural={pair.Groups[2].Value}\b");
        return frames.Count >= 2 ? null : "No repeated successful neural frames for this handle";
    }

    static void Finish(string error)
    {
        EditorApplication.update -= Tick;
        RenderPipelineManager.endCameraRendering -= Inspect;
        if (error == null) Debug.Log($"EUROPA_DLSS_PASS {mode}");
        else Debug.LogError($"EUROPA_DLSS_FAIL {mode}: {error}");
        // Leave Play mode before shutting down D3D12 so Unity can finish the camera's last submission.
        SessionState.SetInt(ExitKey, error == null ? 0 : 1);
        EditorApplication.delayCall += () =>
        {
            if (camera)
            {
                camera.enabled = false;
                camera.targetTexture = null;
            }
            if (target) UnityEngine.Object.Destroy(target);
            EditorApplication.ExitPlaymode();
        };
    }
}
#endif
