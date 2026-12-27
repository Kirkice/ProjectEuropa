using System;
using System.Runtime.InteropServices;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering.RenderGraphModule;

namespace UnityEngine.Rendering.HighDefinition
{
    /// <summary>Single-camera DLSS5-URP bridge port. Stock NGX runs DLAA at native resolution.</summary>
    [DisallowMultipleComponent, RequireComponent(typeof(Camera))]
    public sealed class Dlss5Bridge : MonoBehaviour
    {
        [SerializeField] ComputeShader guides;

#if UNITY_EDITOR_WIN || (UNITY_STANDALONE_WIN && !UNITY_EDITOR)
        const string Library = "UnityDLSS5Bridge";
        const GraphicsFormat ColorFormat = GraphicsFormat.B10G11R11_UFloatPack32;
        [DllImport(Library)] static extern IntPtr EuropaDlssEvent();
        [DllImport(Library)] static extern int DLSS5_GetEventBase();
        [DllImport(Library)] static extern IntPtr EuropaDlssPacket(int width, int height,
            float jitterX, float jitterY, int reset, IntPtr color, IntPtr depth, IntPtr motion, IntPtr output);

        RTHandle color, depth, motion, output;
        IntPtr colorPtr, depthPtr, motionPtr, outputPtr, renderEvent;
        int eventId;
        bool unavailable;
        HDCamera owner;
        uint lastFrame;
        Vector3 lastPosition;
        Quaternion lastRotation;

        internal bool CanRender(HDCamera hd)
        {
            if (unavailable || !isActiveAndEnabled || !Application.isPlaying || !guides ||
                hd.camera.cameraType != CameraType.Game || hd.camera != Camera.main ||
                hd.xr.enabled || hd.msaaEnabled || hd.camera.allowDynamicResolution ||
                !hd.frameSettings.IsEnabled(FrameSettingsField.MotionVectors) ||
                hd.actualWidth != hd.camera.pixelWidth || hd.actualHeight != hd.camera.pixelHeight)
            {
                Release();
                return false;
            }

            if (renderEvent == IntPtr.Zero)
            {
                if (SystemInfo.graphicsDeviceType != GraphicsDeviceType.Direct3D12 ||
                    SystemInfo.graphicsDeviceVendorID != 0x10de || !SystemInfo.graphicsDeviceName.Contains("RTX") ||
                    !SystemInfo.IsFormatSupported(ColorFormat, GraphicsFormatUsage.LoadStore))
                {
                    unavailable = true;
                    return false;
                }
                try
                {
                    eventId = DLSS5_GetEventBase();
                    renderEvent = EuropaDlssEvent();
                }
                catch (Exception e) when (e is DllNotFoundException || e is EntryPointNotFoundException || e is BadImageFormatException)
                {
                    Debug.LogWarning($"[DLSS5 Bridge] {e.GetType().Name}; using HDRP TAA.", this);
                    unavailable = true;
                    return false;
                }
                if (renderEvent != IntPtr.Zero) return true;
            }
            else if (EuropaDlssEvent() != IntPtr.Zero) return true;

            Debug.LogWarning("[DLSS5 Bridge] Native evaluation unavailable; using HDRP TAA.", this);
            unavailable = true;
            Release();
            return false;
        }

        void OnDisable() => Release();

        void Release()
        {
            if (owner == null) return;
            owner.resetPostProcessingHistory = true;
            owner = null;
            color.Release();
            depth.Release();
            motion.Release();
            output.Release();
            color = depth = motion = output = null;
        }

        static RTHandle Buffer(int width, int height, GraphicsFormat format, string name, out IntPtr pointer)
        {
            var rt = RTHandles.Alloc(width, height, format, enableRandomWrite: true, name: name);
            pointer = rt.rt.GetNativeTexturePtr();
            return rt;
        }

        static bool Valid(RTHandle rt) => rt.rt && rt.rt.IsCreated();

        sealed class GuidePass
        {
            internal ComputeShader shader;
            internal TextureHandle source, rawDepth, velocity, color, depth, motion, output;
            internal int width, height;
        }

        sealed class NativePass
        {
            internal IntPtr callback, color, depth, motion, output;
            internal int eventId, width, height, reset;
            internal Vector2 jitter;
        }

        sealed class ResolvePass
        {
            internal TextureHandle output, destination;
            internal int width, height;
        }

        internal TextureHandle Record(RenderGraph graph, HDCamera hd, TextureHandle source,
            TextureHandle rawDepth, TextureHandle velocity, TextureHandle destination)
        {
            int width = hd.actualWidth, height = hd.actualHeight;
            var view = hd.camera.transform;
            bool reset = hd.resetPostProcessingHistory || hd.cameraFrameCount != lastFrame + 1 ||
                         (view.position - lastPosition).sqrMagnitude > 100f || Quaternion.Angle(lastRotation, view.rotation) > 45f;
            if (owner != hd || !Valid(color) || !Valid(depth) || !Valid(motion) || !Valid(output) ||
                color.rt.width != width || color.rt.height != height)
            {
                Release();
                color = Buffer(width, height, ColorFormat, "DLSS5 Color", out colorPtr);
                depth = Buffer(width, height, GraphicsFormat.R32_SFloat, "DLSS5 Depth", out depthPtr);
                motion = Buffer(width, height, GraphicsFormat.R16G16_SFloat, "DLSS5 Motion", out motionPtr);
                output = Buffer(width, height, ColorFormat, "DLSS5 Output", out outputPtr);
                owner = hd;
                reset = true;
            }
            lastFrame = hd.cameraFrameCount;
            lastPosition = view.position;
            lastRotation = view.rotation;

            var c = graph.ImportTexture(color);
            var d = graph.ImportTexture(depth);
            var m = graph.ImportTexture(motion);
            var o = graph.ImportTexture(output);
            using (var builder = graph.AddComputePass<GuidePass>("DLSS5 Guides and fallback", out var pass))
            {
                pass.shader = guides;
                pass.width = width;
                pass.height = height;
                pass.source = source;
                pass.rawDepth = rawDepth;
                pass.velocity = velocity;
                pass.color = c;
                pass.depth = d;
                pass.motion = m;
                pass.output = o;
                builder.UseTexture(source, AccessFlags.Read);
                builder.UseTexture(rawDepth, AccessFlags.Read);
                builder.UseTexture(velocity, AccessFlags.Read);
                builder.UseTexture(c, AccessFlags.WriteAll);
                builder.UseTexture(d, AccessFlags.WriteAll);
                builder.UseTexture(m, AccessFlags.WriteAll);
                builder.UseTexture(o, AccessFlags.WriteAll);
                builder.SetRenderFunc(static (GuidePass p, ComputeGraphContext ctx) =>
                {
                    var cmd = ctx.cmd;
                    cmd.SetComputeTextureParam(p.shader, 0, "_Source", p.source);
                    cmd.SetComputeTextureParam(p.shader, 0, "_RawDepth", p.rawDepth);
                    cmd.SetComputeTextureParam(p.shader, 0, "_Velocity", p.velocity);
                    cmd.SetComputeTextureParam(p.shader, 0, "_ColorGuide", p.color);
                    cmd.SetComputeTextureParam(p.shader, 0, "_DepthGuide", p.depth);
                    cmd.SetComputeTextureParam(p.shader, 0, "_MotionGuide", p.motion);
                    cmd.SetComputeTextureParam(p.shader, 0, "_Output", p.output);
                    cmd.DispatchCompute(p.shader, 0, (p.width + 7) / 8, (p.height + 7) / 8, 1);
                });
            }

            using (var builder = graph.AddUnsafePass<NativePass>("DLSS5 NGX DLAA", out var pass))
            {
                builder.UseTexture(c, AccessFlags.Read);
                builder.UseTexture(d, AccessFlags.Read);
                builder.UseTexture(m, AccessFlags.Read);
                builder.UseTexture(o, AccessFlags.ReadWrite);
                builder.AllowPassCulling(false);
                builder.AllowGlobalStateModification(true);
                pass.callback = renderEvent;
                pass.eventId = eventId;
                pass.width = width;
                pass.height = height;
                pass.reset = reset ? 1 : 0;
                // HDRP applies the opposite projection offset from URP.
                pass.jitter = new Vector2(-hd.taaJitter.x, -hd.taaJitter.y);
                pass.color = colorPtr;
                pass.depth = depthPtr;
                pass.motion = motionPtr;
                pass.output = outputPtr;
                builder.SetRenderFunc(static (NativePass p, UnsafeGraphContext ctx) =>
                {
                    var frame = EuropaDlssPacket(p.width, p.height, p.jitter.x, p.jitter.y, p.reset,
                        p.color, p.depth, p.motion, p.output);
                    if (frame != IntPtr.Zero)
                        CommandBufferHelpers.GetNativeCommandBuffer(ctx.cmd).IssuePluginEventAndData(p.callback, p.eventId, frame);
                });
            }

            // Return to HDRP's scalable array target, not a fixed-size native texture.
            using (var builder = graph.AddUnsafePass<ResolvePass>("DLSS5 Camera resolve", out var pass))
            {
                builder.UseTexture(o, AccessFlags.Read);
                builder.UseTexture(destination, AccessFlags.Write);
                pass.output = o;
                pass.destination = destination;
                pass.width = width;
                pass.height = height;
                builder.SetRenderFunc(static (ResolvePass p, UnsafeGraphContext ctx) =>
                    ctx.cmd.CopyTexture(p.output, 0, 0, 0, 0, p.width, p.height, p.destination, 0, 0, 0, 0));
            }
            return destination;
        }
#endif
    }
}
