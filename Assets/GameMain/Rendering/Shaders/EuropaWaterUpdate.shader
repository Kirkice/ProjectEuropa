Shader "Hidden/Europa/Water Update"
{
    Properties
    {
        _DisplacementAtlas("Displacement frames atlas (8x8)", 2D) = "black" {}
        _WaterDisplacementMap("Runtime displacement", 2D) = "black" {}
        _FoamPrev("Previous foam", 2D) = "black" {}
        _TileA("Frame A tile", Vector) = (0, 0, 0, 0)
        _TileB("Frame B tile", Vector) = (0, 0, 0, 0)
        _MaxDisplacement("Max displacement", Vector) = (100, 300, 100, 0)
        _Frac("Interpolation fraction", Float) = 0
        _DisplacementTexel("Displacement texel", Float) = 0.001953125
        _FoamDecay("Foam decay", Float) = 1
        _FoamRate("Foam rate", Float) = 0
        _WaterPatchLength("Patch length", Float) = 2000
    }

    HLSLINCLUDE
    #pragma target 4.5
    #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
    #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

    TEXTURE2D(_DisplacementAtlas);
    TEXTURE2D(_WaterDisplacementMap);
    TEXTURE2D(_FoamPrev);

    CBUFFER_START(UnityPerMaterial)
        float4 _TileA;
        float4 _TileB;
        float _Frac;
        float _DisplacementTexel;
        float _FoamDecay;
        float _FoamRate;
        float _WaterPatchLength;
        float4 _MaxDisplacement;
    CBUFFER_END

    struct Attributes
    {
        uint vertexID : SV_VertexID;
    };

    struct Varyings
    {
        float4 positionCS : SV_POSITION;
        float2 uv : TEXCOORD0;
    };

    Varyings Vert(Attributes input)
    {
        Varyings output;
        output.positionCS = GetFullScreenTriangleVertexPosition(input.vertexID, UNITY_RAW_FAR_CLIP_VALUE);
        output.uv = GetFullScreenTriangleTexCoord(input.vertexID);
        return output;
    }

    // Original InterpolateDisplacement: frames are 0..1 RGBA with green precision stored in alpha.
    float3 DecodeFrame(float4 tex, float3 maxDisplacement)
    {
        float3 v = float3(tex.r, tex.g + tex.a / 255.0, tex.b);
        return v * (2.0 * maxDisplacement) - maxDisplacement;
    }
    ENDHLSL

    SubShader
    {
        Cull Off ZWrite Off ZTest Always

        // 0: interpolate two displacement frames (256x256 tiles) into the 512x512 runtime map
        Pass
        {
            Name "InterpolateDisplacement"
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag

            float4 Frag(Varyings input) : SV_Target
            {
                // Keep bilinear taps inside the 256px tile (pixel centers are at (i+0.5)/256).
                float2 local = input.uv * (255.0 / 256.0) + 0.5 / 256.0;
                float2 uvA = (_TileA.xy + local) * 0.125;
                float2 uvB = (_TileB.xy + local) * 0.125;
                float4 a = SAMPLE_TEXTURE2D_LOD(_DisplacementAtlas, s_linear_repeat_sampler, uvA, 0.0);
                float4 b = SAMPLE_TEXTURE2D_LOD(_DisplacementAtlas, s_linear_repeat_sampler, uvB, 0.0);
                float3 da = DecodeFrame(a, _MaxDisplacement.xyz);
                float3 db = DecodeFrame(b, _MaxDisplacement.xyz);
                return float4(lerp(da, db, _Frac), 0.0);
            }
            ENDHLSL
        }

        // 1: UpdateNormals - central differences of the height (Y) channel
        Pass
        {
            Name "UpdateNormals"
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            float4 Frag(Varyings input) : SV_Target
            {
                float2 texel = float2(1.0 / 512.0, 1.0 / 512.0);
                float hL = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, input.uv - float2(texel.x, 0.0), 0.0).y;
                float hR = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, input.uv + float2(texel.x, 0.0), 0.0).y;
                float hD = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, input.uv - float2(0.0, texel.y), 0.0).y;
                float hU = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, input.uv + float2(0.0, texel.y), 0.0).y;
                return float4(0.5 * (hL - hR), 0.5 * (hD - hU), 0.0, 0.0);
            }
            ENDHLSL
        }

        // 2: UpdateFoam - ping-pong accumulation (new foam + previous * decay)
        Pass
        {
            Name "UpdateFoam"
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            float4 Frag(Varyings input) : SV_Target
            {
                float2 uv = input.uv;
                // Foam belongs on breaking crests, not on the flattest part of each tile.
                float3 center = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, uv, 0.0).xyz;
                float2 dx = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, uv + float2(_DisplacementTexel, 0), 0).xz;
                float2 dz = SAMPLE_TEXTURE2D_LOD(_WaterDisplacementMap, s_linear_repeat_sampler, uv + float2(0, _DisplacementTexel), 0).xz;
                float spacing = _DisplacementTexel * _WaterPatchLength;
                dx = (dx - center.xz) / spacing;
                dz = (dz - center.xz) / spacing;
                float compression = 1.0 - ((1.0 + dx.x) * (1.0 + dz.y) - dx.y * dz.x);
                float newFoam = smoothstep(0.38, 0.85, compression) * smoothstep(8.0, 36.0, center.y) * _FoamRate;
                float prev = SAMPLE_TEXTURE2D_LOD(_FoamPrev, s_linear_repeat_sampler, uv, 0.0).r;
                return float4(newFoam + prev * _FoamDecay, 0.0, 0.0, 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
