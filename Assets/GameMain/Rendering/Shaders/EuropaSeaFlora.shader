Shader "Europa/Sea Flora"
{
    Properties
    {
        _MainTex("Albedo", 2D) = "white" {}
        [NoScaleOffset] _NormalMap("Tangent normal (linear RGB)", 2D) = "bump" {}
        [NoScaleOffset] _EmissionMap("Emission", 2D) = "black" {}
        _Color("Albedo tint", Color) = (1,1,1,1)
        [HDR] _EmissionColor("Emission radiance", Color) = (0,0,0,1)
        _NormalStrength("Normal strength", Range(0,1)) = 1
        _AlbedoBoost("Albedo scale", Float) = 2.1
        _Roughness("Roughness", Range(0.1,1)) = 0.66
        [Enum(Standard,0,Scales,1,Skin,2,Leaf,3,Coral,4,Stone,5)] _Habitat("Surface", Float) = 0
        [NoScaleOffset] _Relief("Reef micro slopes (AG)", 2D) = "gray" {}
        [NoScaleOffset] _Sediment("Sediment and cavities", 2D) = "white" {}
        [Enum(UnityEngine.Rendering.CullMode)] _CullMode("Cull", Float) = 2
        _Cutoff("Cutout", Range(0,1)) = 0
        _Motion("Bend: span, frequency, mode, pivot", Vector) = (0,0,0,0)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        Cull [_CullMode]
        HLSLINCLUDE
        #pragma target 4.5
        #pragma multi_compile_instancing
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        #include "EuropaShelfSurface.hlsl"
        CBUFFER_START(UnityPerMaterial)
            float4 _MainTex_ST, _Color, _EmissionColor;
            float _NormalStrength, _AlbedoBoost, _Roughness, _Cutoff;
            float _Habitat;
            float4 _Motion;
        CBUFFER_END
        TEXTURE2D(_MainTex); SAMPLER(sampler_MainTex);
        TEXTURE2D(_NormalMap); SAMPLER(sampler_NormalMap);
        TEXTURE2D(_EmissionMap); SAMPLER(sampler_EmissionMap);
        TEXTURE2D(_Relief);
        TEXTURE2D(_Sediment);

        struct Attributes
        {
            float3 positionOS : POSITION;
            float3 normalOS : NORMAL;
            float4 tangentOS : TANGENT;
            float2 uv : TEXCOORD0;
            UNITY_VERTEX_INPUT_INSTANCE_ID
        };
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float2 uv : TEXCOORD0;
            float3 positionRWS : TEXCOORD1;
            float3 normal : TEXCOORD2;
            float4 tangent : TEXCOORD3;
            float3 rest : TEXCOORD4;
        };
        // Local coordinates keep adjacent fins and the body on the same wave.
        float3 Bend(float3 p)
        {
            if (_Motion.z == 0) return p;
            float span = _Motion.x;
            float3 anchor = GetAbsolutePositionWS(TransformObjectToWorld(float3(0,0,0)));
            // A leviathan's stroke follows its size, not the distance travelled
            // through the world-space phase used to desynchronise small fry.
            float lengthWS = abs(span) * length(TransformObjectToWorldDir(
                _Motion.z == 2 ? float3(1,0,0) : float3(0,0,1), false));
            float massive = _Motion.z == 1 ? 0 : smoothstep(2.0, 8.0, lengthWS);
            float cadence = lerp(_Motion.y, min(_Motion.y, 5.0 * rsqrt(max(1.0, lengthWS))), massive);
            float clock = _OceanTime * cadence + dot(anchor, float3(0.22, 1.65, 0.14)) * (1.0 - massive);
            if (_Motion.z == 1)
            {
                float height = saturate((p.y - _Motion.w) / span);
                p.x += span * 0.064 * height * height * sin(clock - height);
            }
            else if (_Motion.z == 2)
            {
                float wing = saturate(2.0 * abs(p.x - _Motion.w) / span);
                p.y += span * 0.105 * wing * wing * sin(clock - 1.7 * wing);
            }
            else
            {
                float tail = saturate(0.5 - (p.z - _Motion.w) / span);
                float stroke = abs(span) * lerp(0.078, 0.051, massive) * tail * tail * sin(clock - 5.4 * tail);
                if (_Motion.z == 3) p.x += stroke;
                else p.y += stroke;
            }
            return p;
        }

        Varyings Vert(Attributes i)
        {
            UNITY_SETUP_INSTANCE_ID(i);
            Varyings o;
            o.positionRWS = TransformObjectToWorld(Bend(i.positionOS));
            o.rest = i.positionOS;
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normal = TransformObjectToWorldNormal(i.normalOS);
            o.tangent = float4(TransformObjectToWorldDir(i.tangentOS.xyz), i.tangentOS.w * GetOddNegativeScale());
            o.uv = TRANSFORM_TEX(i.uv, _MainTex);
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
            void Depth(Varyings i)
            {
                if (_Cutoff > 0) clip(SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).a - _Cutoff);
            }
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
            float4 Frag(Varyings i, bool front : SV_IsFrontFace) : SV_Target
            {
                float4 sampleColor = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv);
                if (_Cutoff > 0) clip(sampleColor.a - _Cutoff);
                float3 albedo = sampleColor.rgb * _Color.rgb * _AlbedoBoost;
                float3 n = SafeNormalize(i.normal) * (front ? 1 : -1);
                float3 t = SafeNormalize(i.tangent.xyz - n * dot(i.tangent.xyz, n));
                float3 b = cross(n,t) * i.tangent.w;
                float2 xy = (SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, i.uv).rg * 2 - 1) * _NormalStrength;
                n = SafeNormalize(n * sqrt(max(0.001, 1 - dot(xy,xy))) + t * xy.x + b * xy.y);
                float3 emission = SAMPLE_TEXTURE2D(_EmissionMap, sampler_EmissionMap, i.uv).rgb * _EmissionColor.rgb;
                float3 p = GetAbsolutePositionWS(i.positionRWS);
                if (_Habitat == 0)
                {
                    // Deep colonies: shade cavities, keep the actual light organs bright.
                    float relief = saturate(dot(sampleColor.rgb, float3(.21,.72,.07)) * 3.1);
                    float pores = SAMPLE_TEXTURE2D(_ShelfCrust, s_trilinear_repeat_sampler, (p.xz + p.y * float2(.65,-.36)) * .35).b;
                    return float4(OceanShadeSurface(albedo * (.74 + .48 * pores), emission, p, n,
                        saturate(_Roughness + .24 * (.5 - pores)), .63 + .37 * relief), 1);
                }

                float rough = _Roughness, ao = 1, transmission = 0, sheen = 0;
                if (_Habitat <= 2)
                {
                    // Rest space keeps scales attached through the tail stroke.
                    float3 body = i.rest / max(abs(_Motion.x), 0.001);
                    // Keep the back darker than the belly. Use pigment, not a
                    // uniform clear coat, to separate matte skin and silver flanks.
                    float flank = saturate(1 - abs(n.y));
                    float pigment = saturate(dot(sampleColor.rgb, float3(.22,.68,.10)) * 2.1);
                    albedo *= lerp(.76, 1.05, pigment) * (1 - .17 * saturate(n.y));
                    sheen = .12 + .27 * flank * pigment;
                    rough = clamp(rough + .13 - .18 * flank * pigment, .23, .72);
                    if (_Habitat == 1)
                    {
                        float2 grid = body.zy * float2(46, 58);
                        float visible = 1.0 - smoothstep(0.22, 0.7, max(fwidth(grid.x), fwidth(grid.y)));
                        grid.x += 0.5 * floor(grid.y);
                        float2 cell = frac(grid) - 0.5;
                        float scale = 1.0 - smoothstep(0.29, 0.5, length(cell));
                        n = SafeNormalize(n + (cell.x*t + cell.y*b) * (0.24 * visible * scale));
                        rough -= 0.065 * visible * scale;
                        float tail = saturate(0.5 - (i.rest.z - _Motion.w) / _Motion.x);
                        float fins = max(smoothstep(0.72, 0.92, tail), smoothstep(0.13, 0.22, abs(body.y)));
                        transmission = 0.58 * max(fins, 1.0 - sampleColor.a);
                    }
                }
                else if (_Habitat == 3)
                {
                    float tip = saturate((i.rest.y - _Motion.w) / _Motion.x);
                    // Fibres run with the leaf, so they follow the bend rather than
                    // sliding in world space. Older blades darken towards the holdfast.
                    float4 fibre = SAMPLE_TEXTURE2D(_ShelfCrust, s_trilinear_repeat_sampler, i.uv * float2(2.8,.27));
                    float age = saturate(.45 + .32 * sin(p.x * .47 + p.z * .26) + .48 * (fibre.a - .5));
                    float3 base = float3(.28,.48,.39);
                    float3 leaf = lerp(float3(.78,1.18,.97), float3(1.64,1.16,.57), age);
                    albedo *= lerp(base, leaf, smoothstep(.04,.79,tip)) * (.73 + fibre.a * .58);
                    n = SafeNormalize(n + t * (.41 * (fibre.r - .5)) + b * (.13 * (fibre.g - .5)));
                    float thin = smoothstep(.17,.86,tip);
                    rough = .63 - .23 * thin + .21 * (.5 - fibre.b);
                    transmission = .25 + .85 * thin;
                    ao = lerp(.28,1,smoothstep(.04,.42,tip)) * ShelfContact(p);
                    sheen = .07 + .09 * thin;
                }
                else
                {
                    bool stone = _Habitat == 5;
                    float2 uv = p.xz + p.y * float2(.54,-.84);
                    float4 crust = SAMPLE_TEXTURE2D(_ShelfCrust, s_trilinear_repeat_sampler, uv * (stone ? .51 : 1.9));
                    float2 micro = SAMPLE_TEXTURE2D(_Relief, s_trilinear_repeat_sampler, uv * (stone ? .82 : 3.8)).ag - .5;
                    float4 silt = SAMPLE_TEXTURE2D(_Sediment, s_trilinear_repeat_sampler, p.xz / 8);
                    float2 relief = micro * .52 + (crust.rg - .5) * (stone ? .83 : .49);
                    if (stone)
                    {
                        float4 grain = SAMPLE_TEXTURE2D(_ShelfSediment, s_trilinear_repeat_sampler, p.xz * .25);
                        float cap = smoothstep(.68,.97,n.y + .28 * (grain.b - crust.b));
                        float moss = smoothstep(.46,.76,crust.b + .4 * (silt.a - .5) + n.y * .13);
                        float luma = dot(albedo,float3(.24,.68,.08));
                        float3 slate = lerp(luma * float3(.44,.55,.62), albedo, .17);
                        float3 weathered = lerp(slate, ShelfFilm(crust,silt.a)*2.5, moss);
                        albedo = lerp(weathered, ShelfSand(grain,silt.rgb)*2.5, cap);
                        relief = lerp(relief, grain.rg - .5, cap);
                        rough = .68 + .14 * cap - .21 * moss;
                    }
                    else
                    {
                        float tissue = smoothstep(.25,.75,crust.b + .24 * (silt.a - .5));
                        albedo *= lerp(float3(.55,.63,.69), float3(1.14,1.02,.97), tissue);
                        rough = clamp(.79 - .44 * tissue + .13 * (.5 - crust.a), .28, .86);
                        transmission = .12 + .34 * tissue;
                        emission *= lerp(.27,1,smoothstep(12,60,_OceanWaterLevel - p.y)) * (.45 + .89*tissue);
                    }
                    n = ShelfNormal(n, float3(relief.x,dot(relief,float2(.54,-.84)),relief.y));
                    ao = ShelfContact(p) * lerp(.55,1,smoothstep(.06,.56,crust.b));
                }
                return float4(OceanShadeSurface(albedo, emission, p, n, rough, ao, 1, true, transmission, sheen), 1);
            }
            ENDHLSL
        }
    }
}
