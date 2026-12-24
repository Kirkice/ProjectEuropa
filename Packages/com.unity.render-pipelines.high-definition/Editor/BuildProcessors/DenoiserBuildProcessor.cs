using UnityEditor.Build.Reporting;
using UnityEngine.Rendering;
using UnityEngine.Rendering.HighDefinition;

namespace UnityEditor.Rendering.HighDefinition
{
    // Requests the OpenImageDenoise native libraries for the player when the project's
    // content will denoise path-traced frames. The libraries are large, so they ship only
    // when needed; a project that drives the denoising API directly instead can force the
    // decision either way with the OpenImageDenoise module include setting.
    class DenoiserBuildProcessor : IOpenImageDenoisePlayerBuildRequest
    {
        public bool RequiresOpenImageDenoise(BuildReport report)
        {
            // Path-traced denoising executes on 64-bit Windows only; keep in sync with the
            // platform gate in DenoisePass.cs.
            if (report.summary.platform != BuildTarget.StandaloneWindows64)
                return false;

            return AnyVolumeProfileEnablesDenoising();
        }

        static bool AnyVolumeProfileEnablesDenoising()
        {
            foreach (var guid in AssetDatabase.FindAssets("t:VolumeProfile"))
            {
                var profile = AssetDatabase.LoadAssetAtPath<VolumeProfile>(AssetDatabase.GUIDToAssetPath(guid));
                if (profile == null)
                    continue;

                // Not gated on the denoising parameter: volume stacks compose overridden
                // parameters across profiles and the parameter defaults to true, so any
                // profile that can enable path tracing can end up denoising at runtime.
                // The active check excludes disabled components, such as the ones HDRP's
                // own scene templates ship.
                if (profile.TryGet<PathTracing>(out var pathTracing)
                    && pathTracing.active && pathTracing.enable.value)
                    return true;
            }

            return false;
        }
    }
}
