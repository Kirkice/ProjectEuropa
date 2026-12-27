#include <windows.h>
#include <d3d12.h>
#include "nvsdk_ngx.h"

extern "C" IMAGE_DOS_HEADER __ImageBase;

// Unity deploys native libraries under Plugins/x86_64, not next to Unity.exe.
// Use NGX's local search list without changing the process DLL path.
static NVSDK_NGX_Result InitWithPluginDirectory(unsigned long long appId, const wchar_t* appPath,
    ID3D12Device* device, const NVSDK_NGX_FeatureCommonInfo*, NVSDK_NGX_Version version)
{
    wchar_t path[MAX_PATH] = {};
    const DWORD length = GetModuleFileNameW(reinterpret_cast<HMODULE>(&__ImageBase), path, MAX_PATH);
    const wchar_t* directory = path;
    NVSDK_NGX_FeatureCommonInfo info = {};
    if (length > 0 && length < MAX_PATH)
    {
        if (auto separator = wcsrchr(path, L'\\'))
        {
            *separator = L'\0';
            info.PathListInfo = { &directory, 1 };
        }
    }
    return NVSDK_NGX_D3D12_Init(appId, appPath, device, &info, version);
}

#define NVSDK_NGX_D3D12_Init InitWithPluginDirectory
#include "UnityDlss5Bridge.cpp"
#undef NVSDK_NGX_D3D12_Init

namespace
{
    // The upstream plugin has one pending packet. Only set it on the render thread:
    // recording frame N+1 must not overwrite frame N's pointers or jitter.
    struct Packet
    {
        std::atomic<bool> busy{false};
        Dlss5FrameDesc frame;
    } packets[8];
    std::atomic<bool> evaluationFailed{false};
    std::atomic<uint64_t> token{0};

    void UNITY_INTERFACE_API Render(int eventId, void* data)
    {
        auto& packet = *static_cast<Packet*>(data);
        if (!evaluationFailed && DLSS5_IsD3D12Supported())
        {
            DLSS5_SetPendingFrame(&packet.frame);
            OnRenderEvent(eventId);
            if (DLSS5_GetLastSuccessfulFrameToken() != packet.frame.frameToken)
                evaluationFailed = true;
        }
        packet.busy = false;
    }
}

extern "C"
{
    UNITY_INTERFACE_EXPORT UnityRenderingEventAndData UNITY_INTERFACE_API EuropaDlssEvent()
    {
        return DLSS5_IsD3D12Supported() && !evaluationFailed ? Render : nullptr;
    }

    UNITY_INTERFACE_EXPORT void* UNITY_INTERFACE_API EuropaDlssPacket(uint32_t width, uint32_t height,
        float jitterX, float jitterY, int reset, uint64_t color, uint64_t depth, uint64_t motion, uint64_t output)
    {
        for (auto& packet : packets)
        {
            if (packet.busy.exchange(true)) continue;
            auto& f = packet.frame;
            f.renderWidth = f.outputWidth = width;
            f.renderHeight = f.outputHeight = height;
            f.jitterX = jitterX;
            f.jitterY = jitterY;
            f.flags = Dlss5FrameFlag_ReversedDepth | Dlss5FrameFlag_HdrInput | Dlss5FrameFlag_Dlaa |
                Dlss5FrameFlag_DebugBypass | Dlss5FrameFlag_NgxCapabilityProbe |
                Dlss5FrameFlag_NgxFeatureCreateProbe | Dlss5FrameFlag_NgxEvaluateProbe;
            if (reset) f.flags |= Dlss5FrameFlag_ResetHistory;
            f.frameToken = ++token;
            f.colorNativePtr = color;
            f.depthNativePtr = depth;
            f.motionNativePtr = motion;
            f.outputNativePtr = output;
            return &packet;
        }
        // The GPU guide pass has already seeded the output with this frame.
        return nullptr;
    }
}
