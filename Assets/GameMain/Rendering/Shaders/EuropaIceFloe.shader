Shader "Europa/Ice Floe"
{
    Properties
    {
        [NoScaleOffset] _MainTex("Diffuse", 2D) = "white" {}
        [Normal][NoScaleOffset] _BumpMap("Normal", 2D) = "bump" {}
        [NoScaleOffset] _SpecTex("Specular (R roughness, GB tint)", 2D) = "gray" {}
        _BumpScale("Normal strength", Range(0, 2)) = 1
        _SnowColor("Snow color", Color) = (0.95, 0.98, 1, 1)
        _SnowTint("Snow tint", Color) = (0.78, 0.86, 0.96, 1)
        _SnowCoverage("Snow coverage", Range(0, 1)) = 0.75
        _SnowScale("Snow noise scale", Range(0.005, 1)) = 0.38
        _SnowDepth("Snow depth (m)", Range(0, 0.65)) = 0.28
        _IceTint("Ice albedo tint", Color) = (1.4, 1.3, 1.2, 1)
        _SunScale("Pre-exposed sun scale", Range(0, 0.2)) = 0.07
        _AmbientSky("Sky ambient", Color) = (0.45, 0.58, 0.78, 1)
        _AmbientGround("Ground ambient", Color) = (0.12, 0.18, 0.28, 1)
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Packing.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/AtmosphericScattering/EuropaMist.hlsl"
        #include "EuropaRiftWall.hlsl"

        CBUFFER_START(UnityPerMaterial)
            float4 _SnowColor, _SnowTint, _IceTint, _AmbientSky, _AmbientGround;
            float _BumpScale, _SnowCoverage, _SnowScale, _SunScale, _SnowDepth;
            float4x4 _FloeModel;
            float4 _FloeSpan; // baseline radius, mobility, seed, uniform scale
        CBUFFER_END
        float4x4 _FloeVP;
        TEXTURE2D(_FloeWaves);
        TEXTURE2D(_MainTex); SAMPLER(sampler_MainTex);
        TEXTURE2D(_BumpMap); SAMPLER(sampler_BumpMap);
        TEXTURE2D(_SpecTex); SAMPLER(sampler_SpecTex);

        float Hash21(float2 p)
        {
            p = frac(p * float2(123.34, 456.21));
            p += dot(p, p + 45.32);
            return frac(p.x * p.y);
        }

        float Noise(float2 p)
        {
            float2 c = floor(p), f = frac(p);
            f = f * f * (3.0 - 2.0 * f);
            return lerp(lerp(Hash21(c), Hash21(c + float2(1,0)), f.x),
                        lerp(Hash21(c + float2(0,1)), Hash21(c + 1), f.x), f.y);
        }

        float3 Wave(float2 xz)
        {
            float range = distance(xz, _FloeEye.xz);
            float2 slope;
            return OceanSwell(xz, range, slope)
                 + OceanChop(TEXTURE2D_ARGS(_FloeWaves, s_linear_repeat_sampler), xz * _FloeEye.w, range);
        }

        float WaterHeight(float2 xz)
        {
            // Undo horizontal displacement before sampling the local crest.
            return Wave(xz - Wave(xz).xz).y;
        }

        // Shortest rotation from world up to the sampled normal, without shear.
        float3 Tilt(float3 v, float3 up)
        {
            float3 axis = float3(up.z, 0, -up.x);
            float3 turn = cross(axis, v);
            return v + turn + cross(axis, turn) / (1 + up.y);
        }

        struct Attributes
        {
            float3 position : POSITION;
            float3 normal : NORMAL;
            float4 tangent : TANGENT;
            float2 uv : TEXCOORD0;
            float2 support : TEXCOORD1;
        };
        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 p : TEXCOORD0;
            float3 normal : TEXCOORD1;
            float4 tangent : TEXCOORD2;
            float2 uv : TEXCOORD3;
            float3 snow : TEXCOORD4;
        };

        Varyings Pose(Attributes i)
        {
            float3 anchor = _FloeModel._m03_m13_m23;
            float2 dx = float2(_FloeSpan.x, 0);
            float west = Wave(anchor.xz - dx).y, east = Wave(anchor.xz + dx).y;
            float south = Wave(anchor.xz - dx.yx).y, north = Wave(anchor.xz + dx.yx).y;
            float3 motion = Wave(anchor.xz);
            motion.y = lerp((west + east + south + north) * 0.25, motion.y, 0.36);
            motion *= _FloeSpan.y;
            float3 up = normalize(float3((west-east) * _FloeSpan.y, 2 * dx.x, (south-north) * _FloeSpan.y));
            float3 relative = mul((float3x3)_FloeModel, i.position);
            float2 q = i.position.xz * _FloeSpan.w + _FloeSpan.z;
            float drift = Noise(q * _SnowScale * float2(0.63,1.36));
            float snow = smoothstep(0.23, 0.91, i.support.x + 0.22 * i.support.y + 0.45 * (drift - 0.5))
                       * smoothstep(-0.05, 0.45, anchor.y + relative.y - _OceanWaterLevel) * _SnowCoverage;
            relative.y += _SnowDepth * snow * (0.44 + 1.08 * drift);
            Varyings o;
            o.p = anchor + motion + Tilt(relative, up);
            o.positionCS = TransformWorldToHClip(GetCameraRelativePositionWS(o.p));
            o.normal = Tilt(mul((float3x3)_FloeModel, i.normal), up);
            o.tangent = float4(Tilt(mul((float3x3)_FloeModel, i.tangent.xyz), up), i.tangent.w);
            o.uv = i.uv;
            o.snow = float3(q, snow);
            return o;
        }

        float3 ShadeIce(Varyings i, float3 eye, float waterline, bool mirror)
        {
            float3 face = normalize(i.normal);
            float3 V = SafeNormalize(eye - i.p);
            float3 L = _OceanFogSunParams.xyz;
            if (_FloeSpan.y == 0 && waterline > 0.3 && _SeaRiftSpan.z > 0)
                return RiftWall(i.p, face, L);
            float3 diffuse = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, i.uv).rgb;
            float3 spec = SAMPLE_TEXTURE2D(_SpecTex, sampler_SpecTex, i.uv).rgb;
            float3 bump = UnpackNormal(SAMPLE_TEXTURE2D(_BumpMap, sampler_BumpMap, i.uv));
            float3 tangent = SafeNormalize(i.tangent.xyz - face * dot(face, i.tangent.xyz));
            float3 bitangent = cross(face, tangent) * i.tangent.w;
            float3 relief = (bump.x * tangent + bump.y * bitangent) * _BumpScale;

            // Wind scours long furrows in the cap. All noise lives on the moving ice.
            float2 p = i.snow.xy;
            float drift = Noise(p * _SnowScale * float2(0.63,1.36));
            float rime = Noise(p * float2(1.3,6.8) + drift * 4);
            float grain = (Noise(p * 108) - 0.5) * saturate(1 - length(fwidth(p)) * 38);
            float wet = 1 - smoothstep(0.025, 0.29, waterline + 0.056 * (rime - 0.5));
            float cover = i.snow.z + (drift - 0.5) * 0.56 + (rime - 0.5) * 0.22 + grain * 0.1;
            float snow = smoothstep(0.16, 0.39, cover) * smoothstep(0.04, 0.27, waterline)
                       * smoothstep(0.08, 0.4, face.y) * saturate(_SnowCoverage * 5);
            float3 ice = lerp(float3(0.014,0.093,0.15), float3(0.32,0.61,0.71), saturate(diffuse.g * 1.8));
            ice = lerp(ice, diffuse * _IceTint.rgb, 0.44) * (1 - 0.56 * wet);
            float3 powder = lerp(_SnowTint.rgb, _SnowColor.rgb, saturate(drift + 0.39 * rime));
            float wind = Noise(p * float2(2.8,22.0) + 2.5 * rime);
            float3 albedo = lerp(ice, powder * (0.8 + 0.25 * rime + 0.23 * wind + 0.31 * grain), snow);
            float3 N = normalize(face + relief * lerp(0.95, 0.21, snow) + tangent * snow * (grain * 0.4 + 0.13 * (rime-0.5)));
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
            transmission *= (0.052 + 0.18 * back * back + 0.085 * edge) * (1 - snow) * sun * (0.45 + spec.b);

            float3 ambient = lerp(_AmbientGround.rgb, _AmbientSky.rgb, N.y * 0.5 + 0.5);
            float3 reflected = reflect(-V, N);
            float3 sky = mirror ? _AmbientSky.rgb : SampleSkyTexture(reflected, rough * 6, 0).rgb * GetCurrentExposureMultiplier();
            float3 env = lerp(float3(0.018,0.095,0.145), sky, smoothstep(-0.14,0.19,reflected.y));
            float3 f0 = 0.028 + float3(0.0, spec.g, spec.b) * 0.047;
            float3 F = f0 + (1 - f0) * edge;
            float3 color = albedo * (ambient * (0.84 + snow * 0.35) + sun * (INV_PI * nl));
            color += transmission + sun * OceanHighlight(N, L, V, rough);
            color = lerp(color, env, saturate(F * (1 - rough) * (1 + wet * 0.42)));
            if (!mirror && waterline < 0.05)
                color = lerp(OceanShadeSurface(ice, transmission, i.p, N, rough, 0.9), color, smoothstep(-0.05,0.05,waterline));
            return min(color, 1.6);
        }
        ENDHLSL

        Pass
        {
            Name "DepthForwardOnly"
            Tags { "LightMode"="DepthForwardOnly" }
            ColorMask 0 ZWrite On
            HLSLPROGRAM
            #pragma vertex Pose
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
            #pragma vertex Pose
            #pragma fragment Frag
            float4 Frag(Varyings i) : SV_Target
            {
                float waterline = i.p.y - _OceanWaterLevel - WaterHeight(i.p.xz);
                float3 color = ShadeIce(i, _WorldSpaceCameraPos.xyz, waterline, false);
                float3 specular = 0;
                ApplyEuropaSurfaceMist(GetCameraRelativePositionWS(i.p), GetCurrentExposureMultiplier(), color, specular);
                return float4(RiftMist(color, i.p), 1);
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
            Varyings Top(Attributes i)
            {
                Varyings o = Pose(i);
                float2 pos = FloeUV(o.p.xz) * 2 - 1;
                #if UNITY_UV_STARTS_AT_TOP
                    pos.y = -pos.y;
                #endif
                o.positionCS = float4(pos,0.5,1);
                return o;
            }
            float4 Height(Varyings i) : SV_Target
            {
                float y = i.p.y - _OceanWaterLevel;
                float h = y - WaterHeight(i.p.xz);
                // Max blending over both sides records the upper/lower surfaces
                // and how far each extends across the local wave in one draw.
                return float4(32 + y, 32 - y, smoothstep(-0.14,0,h), smoothstep(-0.14,0,-h));
            }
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
            Varyings Mirror(Attributes i)
            {
                Varyings o = Pose(i);
                float3 p = o.p;
                p.y = 2 * _OceanWaterLevel - p.y;
                o.positionCS = mul(_FloeVP, float4(p,1));
                return o;
            }
            float4 ReflectIce(Varyings i) : SV_Target
            {
                float waterline = i.p.y - _OceanWaterLevel - WaterHeight(i.p.xz);
                clip(waterline);
                float3 eye = _FloeEye.xyz;
                eye.y = 2 * _OceanWaterLevel - eye.y;
                float3 color = ShadeIce(i, eye, waterline, true);
                float weight = _FloeSpan.y == 0 ? 1 : 1 - smoothstep(125, 230, distance(i.p, eye));
                return float4(color * weight, weight);
            }
            ENDHLSL
        }
    }
    Fallback Off
}
