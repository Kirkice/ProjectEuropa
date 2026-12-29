Shader "Europa/Ice Floe"
{
    Properties
    {
        [NoScaleOffset] _MainTex("Diffuse", 2D) = "white" {}
        [Normal][NoScaleOffset] _BumpMap("Normal", 2D) = "bump" {}
        [NoScaleOffset] _SpecTex("Specular (R roughness, GB tint)", 2D) = "gray" {}
        [NoScaleOffset] _SnowBanks("Snow slopes, height and coverage", 2D) = "gray" {}
        _BumpScale("Normal strength", Range(0, 2)) = 1
        _SnowColor("Snow color", Color) = (0.95, 0.98, 1, 1)
        _SnowTint("Snow tint", Color) = (0.78, 0.86, 0.96, 1)
        _SnowCoverage("Snow coverage", Range(0, 1)) = 0.92
        _SnowScale("Snow noise scale", Range(0.005, 1)) = 0.38
        _SnowDepth("Snow depth (m)", Range(0, 0.65)) = 0.28
        _IceTint("Ice albedo tint", Color) = (1.4, 1.3, 1.2, 1)
        _SunScale("Pre-exposed sun scale", Range(0, 4)) = 2.1
        _AmbientSky("Sky ambient", Color) = (0.78, 0.84, 0.93, 1)
        _AmbientGround("Ground ambient", Color) = (0.32, 0.48, 0.56, 1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Packing.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "EuropaRiftWall.hlsl"

        CBUFFER_START(UnityPerMaterial)
            float4 _SnowColor, _SnowTint, _IceTint, _AmbientSky, _AmbientGround;
            float _BumpScale, _SnowCoverage, _SnowScale, _SunScale, _SnowDepth;
            float4x4 _FloeModel;
            float4 _FloeSpan; // baseline radius, mobility, seed, uniform scale
        CBUFFER_END
        #include "EuropaFloeMotion.hlsl"
        TEXTURE2D(_MainTex); SAMPLER(sampler_MainTex);
        TEXTURE2D(_BumpMap); SAMPLER(sampler_BumpMap);
        TEXTURE2D(_SpecTex); SAMPLER(sampler_SpecTex);
        TEXTURE2D(_SnowBanks); SAMPLER(sampler_SnowBanks);

        float3 ShadeIce(FloeVertex i, float3 eye, float waterline, bool mirror)
        {
            float3 face = normalize(i.normal);
            float3 V = SafeNormalize(eye - i.p);
            float3 L = _OceanFogSunParams.xyz;
            float3 diffuse = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).rgb;
            float3 spec = SAMPLE_TEXTURE2D(_SpecTex, sampler_SpecTex, i.uv).rgb;
            float3 bump = UnpackNormal(SAMPLE_TEXTURE2D(_BumpMap, sampler_BumpMap, i.uv));
            float3 tangent = SafeNormalize(i.tangent.xyz - face * dot(face, i.tangent.xyz));
            float3 bitangent = cross(face, tangent) * i.tangent.w;
            float3 relief = (bump.x * tangent + bump.y * bitangent) * _BumpScale;

            // The cap follows the displaced ledge. Let its crust roll over the
            // bevel, leaving the wet vertical cut and the keel exposed.
            float2 p = i.snow.xy;
            float drift = Noise(p * _SnowScale * float2(0.63,1.36));
            float4 bank = SAMPLE_TEXTURE2D(_SnowBanks, sampler_SnowBanks, p * 0.19);
            float2 fineUV = float2(p.x + p.y, p.y - p.x) * 0.54;
            float4 grain = SAMPLE_TEXTURE2D(_SnowBanks, sampler_SnowBanks, fineUV);
            float rim = waterline + 0.12 * (grain.a - 0.4);
            float wet = 1 - smoothstep(0.015, 0.24, rim);
            float support = i.snow.z + 0.20 * (drift - 0.5) + 0.24 * (bank.a - 0.4) + 0.16 * (grain.a - 0.4);
            float snow = smoothstep(0.24, 0.34, support) * smoothstep(0.06, 0.15, rim)
                       * smoothstep(0.17, 0.34, face.y) * saturate(5 * _SnowCoverage);
            float3 ice = lerp(float3(0.065,0.30,0.46), float3(0.42,0.77,0.85), saturate(diffuse.g * 2.5));
            ice = lerp(ice, diffuse * _IceTint.rgb, 0.35) * (1 - 0.32 * wet);
            // Keep the original ridges visible through packed snow, but not
            // the blue fissures or the polished specular response of bare ice.
            float3 powder = lerp(_SnowTint.rgb, _SnowColor.rgb, saturate(0.15 + drift * 0.46 + bank.a));
            powder *= 0.77 + 0.27 * grain.a + 0.16 * bank.b + 0.14 * spec.g;
            float3 albedo = lerp(ice, powder, snow);
            float2 fineSlope = mul(float2x2(0.707,-0.707,0.707,0.707), grain.rg - 0.5);
            float2 slope = (bank.rg - 0.5) * 1.9 + fineSlope * 1.15;
            float3 driftNormal = mul((float3x3)_FloeModel, float3(slope.x, 0, slope.y)) / _FloeSpan.w;
            float3 N = normalize(face + relief * lerp(1.0, 0.55, snow) + driftNormal * snow);
            float rough = lerp(lerp(0.21 + 0.58 * spec.r, 0.12, wet), 0.84, snow);
            float nv = saturate(dot(N,V));
            float nl = saturate(dot(N,L));
            float edge = pow(1.0 - nv, 4.0);
            float3 sun = _OceanFogLightColor.rgb * _SunScale;
            float2 fieldUV = FloeUV(i.p.xz);
            float4 span = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, fieldUV, 0);
            // Unpremultiply before decoding the two heights. A bilinear sample
            // straddling empty space must not turn into a shard of clear glass.
            float coverage = max(span.b,span.a);
            float column = max(0, (span.x + span.y) / max(0.001,coverage) - 64);
            float trust = smoothstep(0.1,0.92,coverage) * FloeWeight(fieldUV);
            float thickness = lerp(1.4, column, _FloeField.z > 0 ? trust : 0);
            float back = saturate(dot(-V,L));
            float3 transmission = exp(-float3(2.6,0.61,0.38) * (0.2 + thickness));
            transmission *= (0.14 + 0.18 * back * back + 0.085 * edge) * (1 - snow) * sun * (0.45 + spec.b);

            float3 ambient = lerp(_AmbientGround.rgb, _AmbientSky.rgb, N.y * 0.5 + 0.5);
            float3 reflected = reflect(-V, N);
            float3 env = lerp(float3(0.018,0.095,0.145), OceanSky(reflected), smoothstep(-0.14,0.19,reflected.y));
            float3 f0 = 0.028 + float3(0.0, spec.g, spec.b) * 0.047;
            float3 F = f0 + (1 - f0) * edge;
            float3 color = albedo * (ambient * (0.84 + snow * 0.35) + sun * (INV_PI * nl));
            // The lip shades the ice immediately beneath it, not the submerged keel.
            float lip = smoothstep(0.07, 0.24, support) * (1 - snow) * (1 - wet);
            color *= 1 - 0.45 * lip;
            color += transmission + sun * OceanHighlight(N, L, V, rough) * (1 - 0.9 * snow);
            color = lerp(color, env, saturate(F * (1 - rough) * (1 + wet * 0.42)));
            if (!mirror && waterline < 0.05)
                color = lerp(OceanShadeSurface(ice, transmission, i.p, N, rough, 0.9, 1, false, 0, 0, false),
                             color, smoothstep(-0.05,0.05,waterline));
            return min(color, 1.6);
        }
        ENDHLSL

        Pass
        {
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex FloePose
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
            #pragma vertex FloePose
            #pragma fragment Frag
            float4 Frag(FloeVertex i) : SV_Target
            {
                float waterline = i.p.y - _OceanWaterLevel - WaterHeight(i.p.xz);
                if (_FloeSpan.y == 0 && waterline > 0.3 && _SeaRiftSpan.z > 0)
                    return float4(RiftWall(i.p, normalize(i.normal), _OceanFogSunParams.xyz), 1);
                return float4(ShadeIce(i, _WorldSpaceCameraPos.xyz, waterline, false), 1);
            }
            ENDHLSL
        }
        Pass
        {
            Name "IceThickness"
            Tags { "LightMode"="IceThickness" }
            Cull Off ZWrite Off ZTest Always Blend One One BlendOp Max
            HLSLPROGRAM
            #pragma vertex Top
            #pragma fragment Height
            ENDHLSL
        }
        Pass
        {
            Name "IceMirror"
            Tags { "LightMode"="IceMirror" }
            Cull Off ZWrite On ZTest LEqual
            HLSLPROGRAM
            #pragma vertex Mirror
            #pragma fragment ReflectIce
            FloeVertex Mirror(FloeInput i)
            {
                FloeVertex o = FloePose(i);
                float3 p = o.p;
                p.y = 2 * _OceanWaterLevel - p.y;
                o.positionCS = mul(_FloeVP, float4(p,1));
                return o;
            }
            float4 ReflectIce(FloeVertex i) : SV_Target
            {
                float waterline = i.p.y - _OceanWaterLevel - WaterHeight(i.p.xz);
                clip(waterline);
                float3 eye = _FloeEye.xyz;
                eye.y = 2 * _OceanWaterLevel - eye.y;
                float3 color;
                if (_FloeSpan.y == 0 && waterline > 0.3 && _SeaRiftSpan.z > 0)
                    color = RiftWall(i.p, normalize(i.normal), _OceanFogSunParams.xyz);
                else
                    color = ShadeIce(i, eye, waterline, true);
                float4 mirror = OceanIceMirror(color, i.p, eye, _OceanWaterLevel);
                if (_FloeSpan.y > 0) mirror *= 1 - smoothstep(125, 230, distance(i.p, eye));
                return mirror;
            }
            ENDHLSL
        }
    }
    Fallback Off
}
