Shader "Europa/Ice Floe"
{
    Properties
    {
        [NoScaleOffset] _MainTex("Diffuse", 2D) = "white" {}
        [Normal][NoScaleOffset] _BumpMap("Normal", 2D) = "bump" {}
        [NoScaleOffset] _SpecTex("Specular (R roughness, GB tint)", 2D) = "gray" {}
        _BumpScale("Normal strength", Range(0, 2)) = 1
        _SnowColor("Snow color", Color) = (0.88, 0.94, 1.0, 1)
        _SnowTint("Snow tint", Color) = (0.62, 0.76, 0.9, 1)
        _SnowCoverage("Snow coverage", Range(0, 1)) = 0.5
        _SnowScale("Snow noise scale", Range(0.005, 0.5)) = 0.06
        _IceTint("Ice albedo tint", Color) = (1.4, 1.3, 1.2, 1)
        _SunScale("Pre-exposed sun scale", Range(0, 0.2)) = 0.07
        _AmbientSky("Sky ambient", Color) = (0.34, 0.46, 0.66, 1)
        _AmbientGround("Ground ambient", Color) = (0.10, 0.15, 0.24, 1)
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

        #include "SubnauticaWaterCommon.hlsl"

        CBUFFER_START(UnityPerMaterial)
            float4 _SnowColor, _SnowTint, _IceTint, _AmbientSky, _AmbientGround;
            float _BumpScale, _SnowCoverage, _SnowScale, _SunScale;
        CBUFFER_END

        TEXTURE2D(_MainTex);
        SAMPLER(sampler_MainTex);
        TEXTURE2D(_BumpMap);
        SAMPLER(sampler_BumpMap);
        TEXTURE2D(_SpecTex);
        SAMPLER(sampler_SpecTex);

        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
            float2 uv : TEXCOORD2;
        };

        Varyings Vert(float3 positionOS : POSITION, float3 normalOS : NORMAL, float2 uv : TEXCOORD0)
        {
            Varyings o;
            o.positionRWS = TransformObjectToWorld(positionOS);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normalWS = TransformObjectToWorldNormal(normalOS);
            o.uv = uv;
            return o;
        }
        ENDHLSL

        Pass
        {
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Depth
            void Depth() {}
            ENDHLSL
        }
        Pass
        {
            Name "ForwardOnly"
            Tags { "LightMode"="ForwardOnly" }
            ZTest Equal ZWrite Off
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag

            float Hash21(float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float ValueNoise(float2 p)
            {
                float2 c = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                float a = Hash21(c);
                float b = Hash21(c + float2(1.0, 0.0));
                float d = Hash21(c + float2(0.0, 1.0));
                float e = Hash21(c + float2(1.0, 1.0));
                return lerp(lerp(a, b, f.x), lerp(d, e, f.x), f.y);
            }

            // Low-frequency breakup so the snow cap is patchy rather than a hard normal cut.
            float SnowNoise(float2 p)
            {
                float2 q = p * _SnowScale;
                return ValueNoise(q) * 0.62 + ValueNoise(q * 3.17 + float2(17.3, -9.1)) * 0.38;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float3 P = GetAbsolutePositionWS(i.positionRWS);
                float3 face = SafeNormalize(i.normalWS);
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float2 uv = i.uv;

                float3 diffuse = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, uv).rgb;
                float3 specTex = SAMPLE_TEXTURE2D(_SpecTex, sampler_SpecTex, uv).rgb;
                float3 bump = UnpackNormal(SAMPLE_TEXTURE2D(_BumpMap, sampler_BumpMap, uv));

                // Derivative tangent frame: the exported mesh carries positions/normals/UVs only.
                float3 dp1 = ddx(i.positionRWS);
                float3 dp2 = ddy(i.positionRWS);
                float2 duv1 = ddx(uv);
                float2 duv2 = ddy(uv);
                float3 T = dp1 * duv2.y - dp2 * duv1.y;
                float3 B = dp2 * duv1.x - dp1 * duv2.x;
                T = SafeNormalize(T - face * dot(face, T));
                B = SafeNormalize(B - face * dot(face, B));

                float noise = SnowNoise(P.xz);
                float snow = smoothstep(0.32, 0.68, face.y + (noise - 0.5) * 0.55 + (_SnowCoverage - 0.5) * 0.5);

                float3 iceAlbedo = diffuse * _IceTint.rgb;
                float3 snowAlbedo = lerp(_SnowTint.rgb, _SnowColor.rgb, saturate(0.35 + 0.75 * noise));
                float3 albedo = lerp(iceAlbedo, snowAlbedo, snow);

                // Snow flattens the normal-mapped relief toward the geometric normal.
                float3 nb = normalize(float3(bump.xy * (_BumpScale * (1.0 - 0.72 * snow)), max(bump.z, 0.05)));
                float3 N = SafeNormalize(T * nb.x + B * nb.y + face * nb.z);
                N = SafeNormalize(lerp(N, face, snow * 0.55));

                // Spec map: R is roughness (low = clear glossy ice, high = frosted cracks),
                // GB tint the dielectrics' specular colour.
                float iceRough = lerp(0.14, 0.86, saturate(specTex.r * 1.35 + 0.05));
                float3 iceF0 = float3(0.028, 0.032, 0.036) + float3(0.0, specTex.g, specTex.b) * 0.12;
                float rough = lerp(iceRough, 0.86, snow);
                if (P.y < _OceanWaterLevel)
                    return float4(OceanShadeSurface(albedo, 0, P, N, rough, 1.0), 1.0);
                float3 f0 = lerp(iceF0, float3(0.022, 0.026, 0.034), snow);

                float3 L = SafeNormalize(_OceanFogSunParams.xyz);
                float3 sun = _OceanFogLightColor.rgb * _SunScale;
                float nl = saturate(dot(N, L));
                float nv = max(saturate(dot(N, V)), 0.05);
                float3 H = SafeNormalize(L + V);
                float nh = saturate(dot(N, H));
                float vh = saturate(dot(V, H));

                float a = max(rough * rough, 0.02);
                float a2 = a * a;
                float dn = nh * nh * (a2 - 1.0) + 1.0;
                float D = a2 / (PI * dn * dn);
                float k = (rough + 1.0) * (rough + 1.0) * 0.125;
                float gl = nl / (nl * (1.0 - k) + k);
                float gv = nv / (nv * (1.0 - k) + k);
                float3 F = f0 + (1.0 - f0) * pow(1.0 - vh, 5.0);

                float3 direct = sun * (albedo * (INV_PI * nl)
                                     + F * (D * gl * gv / max(4.0 * nl * nv, 0.001)) * nl);

                // Hemisphere sky ambient plus a soft sky reflection on clear ice.
                float3 skyR = SafeNormalize(reflect(-V, N));
                float3 ambient = lerp(_AmbientGround.rgb, _AmbientSky.rgb, N.y * 0.5 + 0.5);
                float3 reflection = lerp(_AmbientGround.rgb, _AmbientSky.rgb, skyR.y * 0.5 + 0.5);
                float3 Fenv = f0 + (max((1.0 - rough).xxx, f0) - f0) * pow(1.0 - nv, 5.0);
                float ao = lerp(0.58, 1.0, face.y * 0.5 + 0.5);
                float3 color = albedo * ambient * (ao * lerp(1.0, 1.2, snow))
                             + reflection * Fenv * ((1.0 - rough) * ao)
                             + direct;
                // Keep pre-exposed range around 0..1.5 for Neutral tonemapping.
                return float4(min(color, 1.5), 1.0);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
