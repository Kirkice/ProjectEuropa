#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Texture.hlsl"

float3 GetDisplacementObjectScaleLayers()
{
    float3 objectScale = float3(1.0, 1.0, 1.0);
    float4x4 worldTransform = GetWorldToObjectMatrix();

    objectScale.x = length(float3(worldTransform._m00, worldTransform._m01, worldTransform._m02));
    objectScale.z = length(float3(worldTransform._m20, worldTransform._m21, worldTransform._m22));

    return objectScale;
}


float4 BlendLightenLayers(float4 Base, float4 Blend, float Opacity)
{
    float4 Out = max(Blend, Base);
    Out = lerp(Base, Out, Opacity);

    return Out;
}


void ParallaxLayers(float Steps, float2 uv, float StartOffset, float OffsetScale, float3 viewTangent, float3 viewWorld,
                    float blend, bool isPlanar, UnityTexture2D ParalaxMapTex, out float4 Out)
{
    float2 direction = isPlanar ? viewWorld.xz : viewTangent.xy;
    float2 origin = uv + direction * (StartOffset * 0.01);
    float2 layerOffset = direction * (OffsetScale * 0.01);
    // Steps also defines the authored depth. Skip layers rather than shortening the ray.
    float samples = min(Steps - 1.0, 24.0);
    float fade = 1.0;
#if defined(SHADER_STAGE_FRAGMENT)
    float2 dx = ddx(uv);
    float2 dy = ddy(uv);
    float footprint = max(length(dx), length(dy));
    float span = length(direction) * (abs(StartOffset) + abs(OffsetScale) * Steps) * 0.01;
    float pixels = span / max(footprint, 1e-6);
    fade = smoothstep(1.0, 4.0, pixels);
    samples = min(samples, max(4.0, pixels));
#endif

    Out = 0;
    if (samples <= 0 || fade == 0 || blend <= 0)
        return;

    float stride = (Steps - 1.0) / samples;
    // Preserve the accumulated blend weight when one sample replaces several layers.
    float weight = 1.0 - pow(saturate(1.0 - blend), stride);
    [loop]
    for (int i = 0; i < samples; ++i)
    {
        float layer = 1.0 + i * stride;
        float2 sampleUV = origin + layer * layerOffset;
#if defined(SHADER_STAGE_FRAGMENT)
        float4 value = SAMPLE_TEXTURE2D_GRAD(ParalaxMapTex.tex, ParalaxMapTex.samplerstate, sampleUV, dx, dy);
#else
        float4 value = SAMPLE_TEXTURE2D(ParalaxMapTex.tex, ParalaxMapTex.samplerstate, sampleUV);
#endif
        Out = BlendLightenLayers(Out, value * (1.0 - layer / Steps), weight);
    }
    Out *= fade;
}


void ParallaxLayers_float(float Steps, float2 uv, float StartOffset, float OffsetScale, float3 viewTangent,
                          float3 viewWorld, float blend, bool isPlanar, UnityTexture2D ParalaxMapTex, out
                          float4 Out)
{
    ParallaxLayers(Steps, uv, StartOffset, OffsetScale, viewTangent, viewWorld, blend, isPlanar, ParalaxMapTex, Out);
}
