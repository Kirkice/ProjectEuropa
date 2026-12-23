Shader "Europa/Ice Shell"
{
    Properties
    {
        [NoScaleOffset] _Shell("Relief RG / frost B / fault A", 2D) = "gray" {}
        [NoScaleOffset] _Fractures("Buried fractures", 2D) = "black" {}
        [Normal][NoScaleOffset] _Grain("Surface grain", 2D) = "bump" {}
        [NoScaleOffset] _Banks("Drift slope RG / height B / snow A", 2D) = "gray" {}
        _BankHeight("Snow ridge height (m)", Range(0, 5)) = 3.2
        _SnowCover("Snow cover", Range(0, 1)) = 0.44
        _PlateSize("Plate scale (m)", Range(20, 300)) = 92
        _Relief("Ridge relief", Range(0, 2)) = 0.75
        _Glint("Sun glint", Range(0, 6)) = 2
        _JupiterDirection("Direction to Jupiter (world)", Vector) = (0.02, 0.50, -0.866, 0)
        _JupiterFill("Jupiter bounce", Range(0, 2)) = 1
        _FogStart("Linear fog start (m)", Float) = 90
        _FogEnd("Linear fog end (m)", Float) = 780
        _FogStrength("Linear fog opacity", Range(0, 1)) = 0.38
        _CrystalSlope("Crystal slope", Range(0, 3)) = 1.55
        _Salts("Mineral deposits", Range(0, 2)) = 1
        _DeepIce("Dense ice", Color) = (0.14, 0.34, 0.46, 1)
        _Rime("Frost", Color) = (0.84, 0.92, 0.97, 1)
        _Mineral("Oxidized brine", Color) = (0.65, 0.36, 0.2, 1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull Back
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Packing.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"

        CBUFFER_START(UnityPerMaterial)
            float4 _DeepIce, _Rime, _Mineral;
            float _PlateSize, _Relief, _Salts, _Glint, _CrystalSlope;
            float _BankHeight, _SnowCover, _JupiterFill;
            float4 _JupiterDirection;
            float _FogStart, _FogEnd, _FogStrength;
        CBUFFER_END
        TEXTURE2D(_Banks);
        SAMPLER(sampler_Banks);

        float2 BankUV(float2 worldXZ)
        {
            return worldXZ / 224.0;
        }

        // Both passes must displace the same vertices for the equal-depth test.
        float3 IcePosition(float3 positionOS)
        {
            float3 pos = TransformObjectToWorld(positionOS);
            float2 uv = BankUV(GetAbsolutePositionWS(pos).xz);
            float height = SAMPLE_TEXTURE2D_LOD(_Banks, sampler_Banks, uv, 2).b;
            pos.y += _BankHeight * (height - 0.18);
            return pos;
        }
        ENDHLSL

        Pass
        {
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ZWrite On
            ColorMask 0
            HLSLPROGRAM
            #pragma vertex DepthVertex
            #pragma fragment DepthFragment
            float4 DepthVertex(float3 positionOS : POSITION) : SV_POSITION
            {
                return TransformWorldToHClip(IcePosition(positionOS));
            }
            void DepthFragment() {}
            ENDHLSL
        }

        Pass
        {
            Name "ForwardOnly"
            Tags { "LightMode"="ForwardOnly" }
            ZWrite Off
            ZTest Equal
            Stencil { Ref 0 WriteMask 3 Comp Always Pass Replace }
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag

            TEXTURE2D(_Shell);
            SAMPLER(sampler_Shell);
            TEXTURE2D(_Fractures);
            SAMPLER(sampler_Fractures);
            TEXTURE2D(_Grain);
            SAMPLER(sampler_Grain);

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
            };

            Varyings Vert(float3 positionOS : POSITION, float3 normalOS : NORMAL)
            {
                Varyings o;
                o.positionRWS = IcePosition(positionOS);
                o.positionCS = TransformWorldToHClip(o.positionRWS);
                o.normalWS = TransformObjectToWorldNormal(normalOS);
                return o;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float2 p = GetAbsolutePositionWS(i.positionRWS).xz;
                float2 uv = p / _PlateSize;
                float4 bank = SAMPLE_TEXTURE2D(_Banks, sampler_Banks, BankUV(p));
                // A second, rotated field breaks up repetition across the distant plain.
                float2 regionalUV = float2(0.8 * uv.x - 0.6 * uv.y, 0.6 * uv.x + 0.8 * uv.y) * 0.37;
                float4 region = SAMPLE_TEXTURE2D(_Shell, sampler_Shell, regionalUV);
                float4 shell = SAMPLE_TEXTURE2D(_Shell, sampler_Shell, uv);
                float fault = min(shell.a, lerp(0.5, region.a, 0.8));
                float fissure = saturate(1.0 - 2.2 * fault);
                float salts = saturate((max(shell.a, region.a) - 0.51) * 3.2 * _Salts);
                float frost = saturate(shell.b * 0.78 + region.b * 0.65 - 0.14);

                // One refracted layer beneath the surface instead of a parallax march.
                float2 regionalSlope = mul(float2x2(0.8, 0.6, -0.6, 0.8), region.rg - 0.5);
                float2 slope = (shell.rg - 0.5 + regionalSlope * 0.68) * _Relief;
                float2 offset = 0.22 * V.xz * rsqrt(0.72 + V.y * V.y) + slope * 0.065;
                float vein = SAMPLE_TEXTURE2D(_Fractures, sampler_Fractures, (p - offset) * 0.068).r;
                // Broad facets steer the reflection; fine grains break it into stable glints.
                float2 grain = UnpackNormal(SAMPLE_TEXTURE2D(_Grain, sampler_Grain, p * 0.008)).xy;
                float2 micro = UnpackNormal(SAMPLE_TEXTURE2D(_Grain, sampler_Grain, p.yx * 0.095)).yx;
                float accumulation = bank.a + 0.21 * (frost - 0.4) + 0.22 * grain.x - 0.14 * fissure;
                float snow = smoothstep(0.89, 1.06, accumulation + _SnowCover);
                float2 facets = (grain + 0.55 * micro) * _CrystalSlope;
                slope = lerp(slope + facets, 0.28 * facets, snow);
                slope += (bank.rg - 0.5) * (_BankHeight / 3.2);
                float3 N = normalize(i.normalWS + float3(slope.x, 0, slope.y));
                float3 base = lerp(_DeepIce.rgb, _Rime.rgb, frost * frost);
                base += float3(0.34, 0.65, 0.76) * saturate(vein * 2.6 - 0.035) * (1.0 - frost);
                base = lerp(base, _Mineral.rgb, salts);
                base *= lerp(1.0.xxx, float3(0.06, 0.24, 0.35), fissure);
                float3 snowAlbedo = _Rime.rgb * (0.84 + 0.28 * frost);

                // The exterior has one HDRP sun. No per-tile light list or scene-color copy.
                float3 L = float3(0, 1, 0);
                float3 sun = 0;
                if (_DirectionalLightCount > 0)
                {
                    L = -_DirectionalLightDatas[0].forward;
                    sun = _DirectionalLightDatas[0].color * (INV_PI * GetCurrentExposureMultiplier());
                }
                float NoL = saturate(dot(N, L));
                float NoV = saturate(dot(N, V));
                float3 H = SafeNormalize(L + V);
                float NoH = saturate(dot(N, H));
                float rough = lerp(0.13 + frost * frost * 0.32 + fissure * 0.25 + salts * 0.14, 0.88, snow);
                float alpha = rough * rough;
                float a2 = alpha * alpha;
                float denom = 1.0 + (a2 - 1.0) * NoH * NoH;
                float distribution = a2 / (denom * denom);
                // Dielectric ice (IOR 1.31): Schlick Fresnel and a correlated Smith visibility fit.
                float F = 0.018 + 0.982 * PositivePow(1.0 - saturate(dot(V, H)), 5.0);
                float visibility = 0.5 / max(0.001, lerp(2.0 * NoL * NoV, NoL + NoV, alpha));
                float3 glint = sun * NoL * min(distribution * F * visibility * _Glint, 12.0) * (1.0 - fissure);
                float rim = PositivePow(1.0 - NoV, 5.0) * (1.0 - rough);
                float3 sky = float3(0.045, 0.075, 0.13);
                float3 diffuse = base * (float3(0.055, 0.085, 0.14) + sun * (0.055 + 0.46 * NoL));
                // Diffuse multiple scattering in snow fills the blue shadows between ridges.
                float3 powder = snowAlbedo * (float3(0.14, 0.19, 0.27) + sun * (0.16 + 0.84 * NoL));
                // Europa is tidally locked. Approximate the broad Jovian disk, not a second point sun.
                float3 J = SafeNormalize(_JupiterDirection.xyz);
                float facing = saturate(dot(N, J));
                float reflected = smoothstep(0.70, 0.96, dot(reflect(-V, N), J));
                float3 bounce = lerp(base, snowAlbedo, snow) * facing * 0.14;
                bounce += reflected * (1.0 - snow) * (1.0 - rough) * (0.06 + 0.28 * F);
                float3 jovian = float3(1.0, 0.64, 0.38) * bounce * _JupiterFill;
                float3 ice = lerp(lerp(diffuse, sky, rim) + glint, powder, snow) + jovian;
                // Match the volume's constant fog color before HDRP applies height extinction.
                float distanceToEye = distance(GetCurrentViewPosition(), i.positionRWS);
                float ramp = saturate((distanceToEye - _FogStart) / max(_FogEnd - _FogStart, 0.01));
                float3 mist = _FogColor.rgb * GetCurrentExposureMultiplier();
                // Fade the finite sheet out before its edge, even when viewed from above.
                float3 boundsMin, boundsMax;
                GetAbsoluteWorldRendererBounds(boundsMin, boundsMax);
                float2 margin = min(p - boundsMin.xz, boundsMax.xz - p);
                float edgeVisibility = smoothstep(5.0, 115.0, min(margin.x, margin.y));
                float farFade = smoothstep(0.43, 0.95, ramp);
                float transmission = (1.0 - ramp * _FogStrength) * min(edgeVisibility, 1.0 - farFade);
                return float4(lerp(ice, mist, (1.0 - transmission) * _FogEnabled), 1.0);
            }
            ENDHLSL
        }
    }
}
