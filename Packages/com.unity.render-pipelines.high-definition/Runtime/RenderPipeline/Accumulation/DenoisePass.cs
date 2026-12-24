// Path-traced denoising executes on 64-bit Windows only; UNITY_64 is deprecated (UAC0008),
// and no 32-bit player can run path tracing (it needs DXR), so bitness needs no gate.
// ENABLE_OPEN_IMAGE_DENOISE is unset on targets without the module (consoles); the editor
// still defines UNITY_EDITOR_WIN while one of them is the active build target.
#if ENABLE_OPEN_IMAGE_DENOISE && (UNITY_STANDALONE_WIN || UNITY_EDITOR_WIN)
#define ENABLE_PATH_TRACING_DENOISING
#endif

using System;
using System.Linq;
using System.Collections.Generic;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering.RenderGraphModule;

#if ENABLE_PATH_TRACING_DENOISING
using UnityEngine.Rendering.Denoising;
#endif

namespace UnityEngine.Rendering.HighDefinition
{
    public partial class HDRenderPipeline
    {
        class RenderDenoisePassData
        {
            public ComputeShader blitAndExposeCS;
            public int blitAndExposeKernel;
            public int blitAddAndExposeKernel;
            public int accumAndExposeKernel;
            public TextureHandle color;
            public TextureHandle volumetricFogHistory;
            public TextureHandle normalAOV;
            public TextureHandle albedoAOV;
            public TextureHandle motionVectorAOV;
            public TextureHandle outputTexture;
            public TextureHandle denoisedHistory;
            public TextureHandle denoisedVolumetricFogHistory;
            public SubFrameManager subFrameManager;
            public ScriptableRenderContext renderContext;

            public EntityId camID;
            public bool useAOV;
            public bool denoiseVolumetricFog;
            public bool temporal;
            public bool async;

            public int width;
            public int height;
            public int slices;
        }

        void RenderDenoisePass(RenderGraph renderGraph, ScriptableRenderContext renderContext, HDCamera hdCamera, in TextureHandle outputTexture)
        {
#if ENABLE_PATH_TRACING_DENOISING
            if (IntPtr.Size != 8) // Only supported on 64-bit
                return;

            // Early exit if there is no denoising
            if (!m_PathTracingSettings.denoising.value)
            {
                return;
            }

            using (var builder = renderGraph.AddUnsafePass<RenderDenoisePassData>("Denoise Pass", out var passData))
            {
                passData.blitAndExposeCS = runtimeShaders.blitAndExposeCS;
                passData.blitAndExposeKernel = passData.blitAndExposeCS.FindKernel("KMain");
                passData.subFrameManager = m_SubFrameManager;
                passData.useAOV = m_PathTracingSettings.useAOVs.value;
                passData.async = m_PathTracingSettings.asyncDenoising.value && hdCamera.camera.cameraType == CameraType.SceneView;
                // Until the accumulation pass allocates the fog history there is no separated fog to denoise.
                passData.denoiseVolumetricFog = m_PathTracingSettings.separateVolumetrics.value
                    && hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingVolumetricFog) != null;
                if (passData.denoiseVolumetricFog)
                {
                    passData.blitAddAndExposeKernel = passData.blitAndExposeCS.FindKernel("KAddMain");
                    passData.accumAndExposeKernel = passData.blitAndExposeCS.FindKernel("KAccumMain");
                }

                // copy camera params
                passData.camID = hdCamera.camera.GetEntityId();
                passData.width = hdCamera.actualWidth;
                passData.height = hdCamera.actualHeight;
                passData.slices = hdCamera.viewCount;

                passData.renderContext = renderContext;

                // Grab the history buffer
                TextureHandle ptAccumulation = renderGraph.ImportTexture(hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingOutput));
                TextureHandle denoisedHistory = renderGraph.ImportTexture(hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingDenoised)
                    ?? hdCamera.AllocHistoryFrameRT((int)HDCameraFrameHistoryType.PathTracingDenoised, PathTracingHistoryBufferAllocatorFunction, 1));

                passData.color = ptAccumulation;
                builder.UseTexture(passData.color, AccessFlags.ReadWrite);
                passData.outputTexture = outputTexture;
                builder.UseTexture(passData.outputTexture, AccessFlags.Write);
                passData.denoisedHistory = denoisedHistory;
                builder.UseTexture(passData.denoisedHistory, AccessFlags.Read);

                if (passData.useAOV)
                {
                    TextureHandle albedoHistory = renderGraph.ImportTexture(hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingAlbedo));
                    TextureHandle normalHistory = renderGraph.ImportTexture(hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingNormal));

                    passData.albedoAOV = albedoHistory;
                    builder.UseTexture(passData.albedoAOV, AccessFlags.Read);
                    passData.normalAOV = normalHistory;
                    builder.UseTexture(passData.normalAOV, AccessFlags.Read);
                }

                if (passData.temporal)
                {
                    TextureHandle motionVectorHistory = renderGraph.ImportTexture(hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingMotionVector));
                    passData.motionVectorAOV = motionVectorHistory;
                    builder.UseTexture(passData.motionVectorAOV, AccessFlags.Read);
                }

                if (passData.denoiseVolumetricFog)
                {
                    TextureHandle volumetricFogHistory = renderGraph.ImportTexture(hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingVolumetricFog));
                    TextureHandle denoisedVolumetricFogHistory = renderGraph.ImportTexture(hdCamera.GetCurrentFrameRT((int)HDCameraFrameHistoryType.PathTracingVolumetricFogDenoised)
                                                                             ?? hdCamera.AllocHistoryFrameRT((int)HDCameraFrameHistoryType.PathTracingVolumetricFogDenoised, PathTracingHistoryBufferAllocatorFunction, 1));
                    passData.volumetricFogHistory = volumetricFogHistory;
                    builder.UseTexture(passData.volumetricFogHistory, AccessFlags.Read);
                    passData.denoisedVolumetricFogHistory = denoisedVolumetricFogHistory;
                    builder.UseTexture(passData.denoisedVolumetricFogHistory, AccessFlags.Read);
                }

                builder.SetRenderFunc(
                (RenderDenoisePassData data, UnsafeGraphContext ctx) =>
                {
                    var natCmd = CommandBufferHelpers.GetNativeCommandBuffer(ctx.cmd);
                    CameraData camData = data.subFrameManager.GetCameraData(data.camID);
                    bool wasDenoisedResultRendered = false;

                    // If we don't have a pending denoising request, dispose any existing denoiser state.
                    if (camData.colorDenoiserData.activeRequest == false)
                    {
                        camData.colorDenoiserData.Dispose();
                        m_SubFrameManager.SetCameraData(data.camID, camData);
                    }
                    if (data.denoiseVolumetricFog != true && camData.volumetricFogDenoiserData.activeRequest == false)
                    {
                        camData.volumetricFogDenoiserData.Dispose();
                        m_SubFrameManager.SetCameraData(data.camID, camData);
                    }

                    // A discarded in-flight request is cancelled outright: the Init below
                    // would otherwise resize the denoiser under the pending request, which
                    // sizes its native copies from the current dimensions but reads buffers
                    // allocated when the request was made. Dispose joins any running worker.
                    if (camData.colorDenoiserData.activeRequest && camData.colorDenoiserData.discardRequest)
                    {
                        camData.colorDenoiserData.Dispose();
                        camData.colorDenoiserData.EndRequest(false);
                        m_SubFrameManager.SetCameraData(data.camID, camData);
                    }
                    if (camData.volumetricFogDenoiserData.activeRequest && camData.volumetricFogDenoiserData.discardRequest)
                    {
                        camData.volumetricFogDenoiserData.Dispose();
                        camData.volumetricFogDenoiserData.EndRequest(false);
                        m_SubFrameManager.SetCameraData(data.camID, camData);
                    }

                    camData.colorDenoiserData.denoiser.Init(data.width, data.height);
                    if (data.denoiseVolumetricFog)
                    {
                        camData.volumetricFogDenoiserData.denoiser.Init(data.width, data.height);
                    }

                    if (camData.currentIteration >= (data.subFrameManager.subFrameCount))
                    {
                        // Are we ready to launch a denoise request for the color result?
                        if (!camData.colorDenoiserData.validHistory)
                        {
                            if (!camData.colorDenoiserData.activeRequest)
                            {
                                CommandBufferDenoiser.State requestState = camData.colorDenoiserData.denoiser.DenoiseRequest(natCmd, DenoiseBufferType.Color, data.color);

                                if (data.useAOV)
                                {
                                    camData.colorDenoiserData.denoiser.DenoiseRequest(natCmd, DenoiseBufferType.Albedo, data.albedoAOV);
                                    camData.colorDenoiserData.denoiser.DenoiseRequest(natCmd, DenoiseBufferType.Normal, data.normalAOV);
                                }

                                if (requestState == CommandBufferDenoiser.State.Success)
                                    camData.colorDenoiserData.InitRequest();
                                else
                                    Debug.LogError($"Denoise Pass: color denoise request failed (color buffer: {(RenderTexture)data.color})");
                            }

                            if (camData.colorDenoiserData.activeRequest)
                            {
                                if (!data.async)
                                {
                                    camData.colorDenoiserData.denoiser.WaitForCompletion(data.renderContext, natCmd);

                                    CommandBufferDenoiser.State ret = camData.colorDenoiserData.denoiser.GetResults(natCmd, data.denoisedHistory);
                                    camData.colorDenoiserData.EndRequest(ret == CommandBufferDenoiser.State.Success);
                                }
                                else
                                {
                                    if (camData.colorDenoiserData.denoiser.QueryCompletion() != CommandBufferDenoiser.State.Executing)
                                    {
                                        CommandBufferDenoiser.State ret = camData.colorDenoiserData.denoiser.GetResults(natCmd, data.denoisedHistory);
                                        camData.colorDenoiserData.EndRequest(ret == CommandBufferDenoiser.State.Success && camData.colorDenoiserData.discardRequest == false);
                                    }
                                }
                            }

                            m_SubFrameManager.SetCameraData(data.camID, camData);
                        }

                        // Are we ready to launch a denoise request for the volumetrics result?
                        if (!camData.volumetricFogDenoiserData.validHistory && data.denoiseVolumetricFog)
                        {
                            if (!camData.volumetricFogDenoiserData.activeRequest)
                            {
                                CommandBufferDenoiser.State requestState = camData.volumetricFogDenoiserData.denoiser.DenoiseRequest(natCmd, DenoiseBufferType.Color, data.volumetricFogHistory);
                                if (requestState == CommandBufferDenoiser.State.Success)
                                    camData.volumetricFogDenoiserData.InitRequest();
                                else
                                    Debug.LogError($"Denoise Pass: volumetric fog denoise request failed (fog history: {(RenderTexture)data.volumetricFogHistory})");
                            }

                            if (camData.volumetricFogDenoiserData.activeRequest)
                            {
                                if (!data.async)
                                {
                                    camData.volumetricFogDenoiserData.denoiser.WaitForCompletion(data.renderContext, natCmd);

                                    CommandBufferDenoiser.State ret = camData.volumetricFogDenoiserData.denoiser.GetResults(natCmd, data.denoisedVolumetricFogHistory);
                                    camData.volumetricFogDenoiserData.EndRequest(ret == CommandBufferDenoiser.State.Success);
                                }
                                else
                                {
                                    if (camData.volumetricFogDenoiserData.denoiser.QueryCompletion() != CommandBufferDenoiser.State.Executing)
                                    {
                                        CommandBufferDenoiser.State ret = camData.volumetricFogDenoiserData.denoiser.GetResults(natCmd, data.denoisedVolumetricFogHistory);
                                        camData.volumetricFogDenoiserData.EndRequest(ret == CommandBufferDenoiser.State.Success && camData.volumetricFogDenoiserData.discardRequest == false);
                                    }
                                }
                            }

                            m_SubFrameManager.SetCameraData(data.camID, camData);
                        }

                        if (camData.colorDenoiserData.validHistory && (camData.volumetricFogDenoiserData.validHistory || !data.denoiseVolumetricFog))
                        {
                            int kernel = data.blitAndExposeKernel;

                            // Blit the denoised image from the history buffer and apply exposure. If we have denoised volumetrics, add it back as well.
                            if (camData.volumetricFogDenoiserData.validHistory && data.denoiseVolumetricFog)
                            {
                                kernel = data.blitAddAndExposeKernel;
                                natCmd.SetComputeTextureParam(data.blitAndExposeCS, kernel, HDShaderIDs._InputTexture2, data.denoisedVolumetricFogHistory);
                            }
                            natCmd.SetComputeTextureParam(data.blitAndExposeCS, kernel, HDShaderIDs._InputTexture, data.denoisedHistory);
                            natCmd.SetComputeTextureParam(data.blitAndExposeCS, kernel, HDShaderIDs._OutputTexture, data.outputTexture);
                            natCmd.DispatchCompute(data.blitAndExposeCS, kernel, (data.width + 7) / 8, (data.height + 7) / 8, data.slices);
                            wasDenoisedResultRendered = true;
                        }
                    }

                    if (data.denoiseVolumetricFog && !wasDenoisedResultRendered)
                    {
                        // Just add the volumetrics output on top of the color output to show a full picture to the user while the final denoising is ready to display
                        natCmd.SetComputeTextureParam(data.blitAndExposeCS, data.accumAndExposeKernel, HDShaderIDs._InputTexture, data.volumetricFogHistory);
                        natCmd.SetComputeTextureParam(data.blitAndExposeCS, data.accumAndExposeKernel, HDShaderIDs._OutputTexture, data.outputTexture);
                        natCmd.DispatchCompute(data.blitAndExposeCS, data.accumAndExposeKernel, (data.width + 7) / 8, (data.height + 7) / 8, data.slices);
                    }
                });
            }
#endif
        }
    }
}
