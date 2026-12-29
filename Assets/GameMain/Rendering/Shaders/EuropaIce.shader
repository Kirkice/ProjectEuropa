Shader "Europa/Ice Shell"
{
    Properties
    {
        [NoScaleOffset] _Shell("Relief RG / frost B / fault A", 2D) = "gray" {}
        [NoScaleOffset] _Strata("Ice microrelief RG / cracks B / lamination A", 2D) = "gray" {}
        [NoScaleOffset] _Fractures("Buried fractures", 2D) = "black" {}
        [Normal][NoScaleOffset] _Grain("Surface grain", 2D) = "bump" {}
        [NoScaleOffset] _Banks("Drift slope RG / height B / snow A", 2D) = "gray" {}
        _IceDepth("Buried ice depth (m)", Range(0, 2)) = 0.72
        _Transmission("Ice transmission", Range(0, 2)) = 1
        _SnowCover("Snow cover", Range(0, 1)) = 0.44
        _ScouredShelf("Exposed shelf: center XZ, half-width, half-length", Vector) = (-100,195,8,19)
        _PlateSize("Plate repeat (world units)", Range(20, 300)) = 42
        _DetailScale("Ice detail tiling", Range(0.5, 6)) = 2.5
        _Relief("Ridge relief", Range(0, 2)) = 0.75
        _Glint("Sun glint", Range(0, 6)) = 2
        [NoScaleOffset] _JupiterClouds("Jupiter cloud atlas", 2D) = "black" {}
        [NoScaleOffset] _RoverTracks("Rover tracks and contact shadow", 2D) = "black" {}
        _JupiterSphere("Jupiter center XYZ / cloud radius (m)", Vector) = (-139.6978,806.309,-1079.64,825.6)
        _JupiterRotation("Jupiter rotation (quaternion)", Vector) = (0.21315141,-0.03758434,-0.16953202,0.96146387)
        _JupiterReflection("Cloud reflection", Range(0, 2)) = 1
        _JupiterFill("Jupiter bounce", Range(0, 2)) = 1
        [HideInInspector] _IceBounds("Ice world XZ bounds", Vector) = (-600,-600,600,600)
        [HideInInspector] _RiftDaylight("Open ice wall", Float) = 0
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
            float4 _ScouredShelf;
            float _PlateSize, _DetailScale, _Relief, _Salts, _Glint, _CrystalSlope;
            float _IceDepth, _Transmission, _SnowCover, _JupiterFill;
            float4 _JupiterSphere, _JupiterRotation;
            float4 _IceBounds;
            float _JupiterReflection, _RiftDaylight;
            float4x4 _FloeModel;
            float4 _FloeSpan;
        CBUFFER_END
        TEXTURE2D(_Banks);
        SAMPLER(sampler_Banks);

        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/AtmosphericScattering/EuropaMist.hlsl"
        #include "IceSkirt.hlsl"
        #include "EuropaRiftWall.hlsl"
        // Match the sea ice cap geometry in all passes, including the waterline capture.
        static const float _SnowDepth = 0.34, _SnowScale = 0.38, _SnowCoverage = 0.9;
        #include "EuropaFloeMotion.hlsl"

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
            float4 DepthVertex(FloeInput i) : SV_POSITION
            {
                if (_FloeSpan.y > 0) return FloePose(i).positionCS;
                return TransformWorldToHClip(TransformObjectToWorld(i.position));
            }
            void DepthFragment() {}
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

        // Reduced shading for the ocean's mirrored camera, outside HDRP's light loop.
        Pass
        {
            Name "IceMirror"
            Tags { "LightMode"="IceMirror" }
            Cull Front ZWrite On ZTest LEqual
            HLSLPROGRAM
            #pragma vertex Mirror
            #pragma fragment MirrorIce
            float4x4 _MirrorObjectToWorld;
            TEXTURE2D(_Strata);
            SAMPLER(sampler_Strata);
            struct MirrorVertex
            {
                float4 positionCS : SV_POSITION;
                float3 world : TEXCOORD0;
                float3 normal : TEXCOORD1;
                float2 visibility : TEXCOORD2;
            };
            MirrorVertex Mirror(FloeInput i, float4 relief : COLOR)
            {
                MirrorVertex o;
                float3 world;
                if (_FloeSpan.y > 0)
                {
                    FloeVertex f = FloePose(i);
                    world = f.p;
                    o.normal = normalize(f.normal);
                    o.visibility = float2(1, f.snow.z);
                }
                else
                {
                    world = mul(_MirrorObjectToWorld, float4(i.position,1)).xyz;
                    o.normal = normalize(mul((float3x3)_MirrorObjectToWorld, i.normal));
                    o.visibility = relief.rg;
                }
                o.world = world;
                world.y = 2 * _OceanWaterLevel - world.y;
                o.positionCS = mul(_FloeVP, float4(world,1));
                return o;
            }
            float4 MirrorIce(MirrorVertex i) : SV_Target
            {
                clip(i.world.y - _OceanWaterLevel);
                float3 n = normalize(i.normal);
                float2 uv = float2(abs(n.x) > abs(n.z) ? i.world.z : i.world.x, i.world.y);
                float grain = SAMPLE_TEXTURE2D(_Strata, sampler_Strata, uv * _DetailScale * 0.04).g;
                float direct = saturate(dot(n, _OceanFogSunParams.xyz)) * i.visibility.x;
                if (_FloeSpan.y > 0)
                {
                    clip(i.world.y - _OceanWaterLevel - WaterHeight(i.world.xz));
                    float weight = 1 - smoothstep(125, 230, distance(i.world, _FloeEye.xyz));
                    float3 cap = lerp(_DeepIce.rgb, _Rime.rgb, saturate(n.y + grain * _SnowCover + i.visibility.y));
                    return float4(cap * (0.35 + 0.7 * direct) * weight, weight);
                }
                if (i.world.y < _SeaRiftSpan.y + 1.0 / _SeaRiftSpan.z)
                    return float4(RiftWall(i.world, n, _OceanFogSunParams.xyz), 1);
                float3 ice = lerp(_DeepIce.rgb, _Rime.rgb, saturate(n.y + 0.38 * grain));
                return float4(ice * (0.12 + 0.23 * i.visibility.y + 0.7 * direct), 1);
            }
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
            #define SHADOW_LOW
            #define DIRECTIONAL_SHADOW_LOW
            #define AREA_SHADOW_MEDIUM
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/CommonLighting.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/LightLoop/HDShadow.hlsl"

            TEXTURE2D(_Strata);
            SAMPLER(sampler_Strata);
            TEXTURE2D(_Shell);
            SAMPLER(sampler_Shell);
            TEXTURE2D(_Fractures);
            SAMPLER(sampler_Fractures);
            TEXTURE2D(_Grain);
            SAMPLER(sampler_Grain);
            TEXTURE2D(_JupiterClouds);
            SAMPLER(sampler_JupiterClouds);
            TEXTURE2D(_RoverTracks);
            SAMPLER(sampler_RoverTracks);
            float4 _Rover, _EVA, _LanderPose;
            float _RoverInverseScale;
            float4x4 _ArrivalPose;
            float Contact(float2 d)
            {
                float2 q = float2(abs(dot(d, _Rover.wz * float2(1,-1))), dot(d, _Rover.zw));
                float chassis = saturate((.078 - q.x) * 22) * saturate((.124 - abs(q.y)) * 23);
                // Wheel centres in terrain units, mirrored across the longitudinal axis.
                float dx = (q.x - .05656) * 42;
                float3 dz = (q.y - float3(.0917, -.0188, -.0755)) * 39;
                float3 r2 = dx * dx + dz * dz;
                float tyre = saturate(1.0 - min(r2.x, min(r2.y, r2.z)));
                return max(0.57 * chassis, 0.86 * tyre * tyre);
            }

            // Trace only the cloud sphere. Its radius is 0.48 of the Jupiter proxy scale.
            float3 CloudReflection(float3 ray, float3 center, float rough)
            {
                float3 eye = -center / _JupiterSphere.w;
                float along = -dot(eye, ray);
                float3 tangent = eye + ray * along;
                float r2 = dot(tangent, tangent);
                float disk = (1.0 - smoothstep(0.72, 1.04, r2)) * smoothstep(0.0, 0.34, ray.y);
                UNITY_BRANCH
                if (along <= 0.0 || disk <= 0.0 || rough >= 0.62)
                    return 0;
                float3 normal = tangent - ray * sqrt(saturate(1.0 - r2));
                float3 axis = _JupiterRotation.xyz;
                float3 local = normal + 2.0 * cross(axis, cross(axis, normal) - _JupiterRotation.w * normal);
                // Match the cloud deck's longitude and spin. Mip filtering hides the finer jet shear.
                float2 uv = float2(atan2(-local.x, local.z) * INV_TWO_PI + 0.459 - _Time.y * 0.0016,
                                   asin(clamp(local.y, -1.0, 1.0)) * INV_PI + 0.5);
                float3 clouds = SAMPLE_TEXTURE2D_LOD(_JupiterClouds, sampler_JupiterClouds, uv, 2.0 + 8.0 * rough).rgb;
                float day = smoothstep(-0.18, 0.54, dot(normal, normalize(float3(0.88, 0.48, 0.43))));
                return clouds * float3(1.27, 0.94, 0.74) * disk * (0.30 + 0.70 * day)
                     * (1.0 - smoothstep(0.13, 0.62, rough));
            }

            // One trapped air pocket per occupied cell, fading before it becomes subpixel.
            float Bubbles(float2 pos)
            {
                float2 cell = pos * 12.0;
                float footprint = max(length(ddx(cell)), length(ddy(cell)));
                UNITY_BRANCH
                if (footprint >= 0.32)
                    return 0;
                float3 seed = frac(floor(cell).xyx * float3(0.1031, 0.11369, 0.13787));
                seed += dot(seed, seed.yzx + 19.19);
                float3 jitter = frac((seed.xxy + seed.yzz) * seed.zyx);
                float2 delta = frac(cell) - 0.25 - 0.5 * jitter.xy;
                float radius = 0.025 + 0.088 * jitter.x * jitter.x;
                float radial = length(delta * float2(1.0, 0.8 + 0.6 * jitter.y));
                float lens = 1.0 - smoothstep(radius * 0.45, radius + 0.5 * footprint, radial);
                float highlight = saturate(0.46 + (delta.y - delta.x) / radius);
                return lens * (0.22 + highlight) * (1.0 - smoothstep(0.07, 0.32, footprint))
                     * smoothstep(0.56, 0.94, jitter.z);
            }

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
                // RG: solar and cavity visibility. B: broken face. A: plate layer or terrain depth.
                float4 relief : COLOR;
                float4 icePosition : TEXCOORD2; // local metres, snow support
            };

            Varyings Vert(FloeInput i, float4 relief : COLOR)
            {
                Varyings o;
                if (_FloeSpan.y > 0)
                {
                    FloeVertex f = FloePose(i);
                    o.positionRWS = GetCameraRelativePositionWS(f.p);
                    o.positionCS = f.positionCS;
                    o.normalWS = normalize(f.normal);
                    o.relief = float4(1, 1, 0, 0);
                    // Keep the fracture field attached to the ice as it drifts and pitches.
                    o.icePosition = float4(f.snow.x, i.position.y * _FloeSpan.w, f.snow.y, f.snow.z);
                    return o;
                }
                o.positionRWS = TransformObjectToWorld(i.position);
                o.relief = relief;
                o.positionCS = TransformWorldToHClip(o.positionRWS);
                o.normalWS = TransformObjectToWorldNormal(i.normal);
                o.icePosition = 0;
                return o;
            }

            float4 Frag(Varyings i) : SV_Target
            {
                float3 V = GetWorldSpaceNormalizeViewDir(i.positionRWS);
                bool floating = _FloeSpan.y > 0;
                float3 position = GetAbsolutePositionWS(i.positionRWS);
                float3 world = floating ? i.icePosition.xyz : position;
                float2 p = world.xz;
                float distanceToEye = distance(GetCurrentViewPosition(), i.positionRWS);
                float3 face = SafeNormalize(i.normalWS);
                float plate = step(0.1, i.relief.b);
                float depth = (1.0 - plate) * i.relief.a;
                float layer = plate * i.relief.a;
                float wall = 1.0 - smoothstep(0.22, 0.87, face.y);
                // World projections keep fractures continuous across the broken slab edges.
                float3 weights = face * face;
                weights *= weights;
                weights /= dot(weights, 1.0.xxx);
                float4 bank = SAMPLE_TEXTURE2D(_Banks, sampler_Banks, EuropaDriftUV(p));
                // Keep strata, trapped bubbles and glints at suit scale, independent of regional snow cover.
                float3 fine = world * _DetailScale;
                float3 q = fine * float3(0.167, 0.198, 0.167);
                // Internal bands follow the tilt of each displaced sheet instead of world height.
                q.y += (layer - 0.5) * 0.048 * plate;
                q.y += bank.b * 0.48 + dot(fine.xz, float2(0.032, -0.018));
                float4 top = SAMPLE_TEXTURE2D(_Strata, sampler_Strata, q.xz);
                float4 east = SAMPLE_TEXTURE2D(_Strata, sampler_Strata, q.zy);
                float4 north = SAMPLE_TEXTURE2D(_Strata, sampler_Strata, q.xy);
                float4 detail = top * weights.y + east * weights.x + north * weights.z;
                float3 relief = float3(0, east.g - 0.5, east.r - 0.5) * weights.x
                              + float3(top.r - 0.5, 0, top.g - 0.5) * weights.y
                              + float3(north.r - 0.5, north.g - 0.5, 0) * weights.z;
                float exposed = max(i.relief.b, wall);
                // Small wind-packed grains only within walking distance; rotate away from the bedding.
                float2 rock = fine.xz + float2(0.61, 0.79) * fine.y;
                float2 grainUV = float2(.8 * rock.x + .6 * rock.y, .8 * rock.y - .6 * rock.x);
                // Offset faults with altitude so cliffs don't inherit vertical streaks from a flat XZ projection.
                float2 uv = (p + float2(-.73, .51) * world.y) / _PlateSize;
                // A second, rotated field breaks up repetition across the distant plain.
                float2 regionalUV = float2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y) / 248.0;
                float4 region = SAMPLE_TEXTURE2D(_Shell, sampler_Shell, regionalUV);
                float4 shell = SAMPLE_TEXTURE2D(_Shell, sampler_Shell, uv);
                // Replace repeating small cracks by regional erosion on the distant escarpments.
                float distant = smoothstep(7.0, 46.0, distanceToEye);
                detail.ba = lerp(detail.ba, float2(.18 * shell.b, .16 + .43 * region.b + .2 * shell.b), distant);
                relief *= 1.0 - .94 * distant;
                float rind = smoothstep(0.61, 0.9, layer + 0.26 * (detail.a - 0.32));
                float hoar = smoothstep(0.26, 0.75, detail.a + 0.21 * detail.b + 0.08 * rind);
                float fault = min(shell.a, lerp(0.5, region.a, 0.8));
                float fissure = saturate(1.0 - 2.2 * fault);
                float salts = saturate((max(shell.a, region.a) - 0.51) * 3.2 * _Salts);
                float frost = saturate(shell.b * 0.78 + region.b * 0.65 - 0.14);
                // A wind-scoured shelf along the fault. Fixed in world space, independent of the rover.
                float2 shelf = (p - _ScouredShelf.xy) / max(_ScouredShelf.zw, .01);
                shelf.x += .24 * shelf.y + .25 * (shell.a - .5);
                float scour = (1 - smoothstep(.18, 1.15, dot(shelf,shelf))) * smoothstep(.64,.93,face.y);
                float packed = smoothstep(.43,.78,detail.a + .25 * detail.b + .18 * (shell.b - .5));
                float blueIce = floating ? 0 : scour * (.96 - .69 * packed);
                frost *= 1 - .78 * blueIce;
                salts *= 1 - .86 * blueIce;

                // Two refracted strata. The deeper layer moves farther and loses red light first.
                float2 regionalSlope = mul(float2x2(0.8, 0.6, -0.6, 0.8), region.rg - 0.5);
                float2 slope = (shell.rg - 0.5 + regionalSlope * 0.68) * _Relief;
                float incidence = saturate(dot(face, V));
                float thinEdge = saturate(layer * exposed + 0.55 * detail.b + 0.28 * wall);
                float thickness = lerp(0.76, 1.42, region.b) + 0.82 * depth - 0.52 * thinEdge;
                float path = _IceDepth * thickness * rsqrt(0.72 + incidence * incidence);
                float3 tangentView = V - face * incidence;
                float2 offset = (tangentView.xz + float2(0.61, 0.79) * tangentView.y + slope * 0.12) * path;
                float vein = SAMPLE_TEXTURE2D(_Fractures, sampler_Fractures, (rock - offset * 0.3) * 0.068).r;
                float buried = SAMPLE_TEXTURE2D(_Fractures, sampler_Fractures, (rock - offset).yx * 0.112).r;
                float3 absorption = exp2(-float3(2.9, 1.15, 0.78) * path);
                // Broad facets steer the reflection; fine grains break it into stable glints.
                float2 grain = UnpackNormal(SAMPLE_TEXTURE2D(_Grain, sampler_Grain, rock * 0.008)).xy;
                float2 micro = UnpackNormal(SAMPLE_TEXTURE2D(_Grain, sampler_Grain, rock.yx * 0.095)).yx;
                float accumulation = bank.a + 0.21 * (frost - 0.4) + 0.22 * grain.x - 0.14 * fissure;
                float snow = smoothstep(0.89, 1.06, accumulation + _SnowCover + 0.27 * smoothstep(2, 9, world.y)
                                                   + 0.15 * (detail.a - 0.3) + 0.10 * i.relief.b);
                snow = max(snow, rind * smoothstep(0.48, 0.94, face.y) * smoothstep(0.13, 0.46, detail.a));
                snow *= (1.0 - wall) * (1.0 - i.relief.b * 0.38) * (1.0 - depth);
                float chipped = smoothstep(0.12, 0.48, 1.0 - face.y) * (1.0 - wall);
                snow = max(snow, chipped * smoothstep(0.20, 0.56, detail.a + 0.25 * detail.b));
                snow *= 1 - blueIce;
                float waterline = 0;
                if (floating)
                {
                    waterline = position.y - _OceanWaterLevel - WaterHeight(position.xz);
                    // Let wind-packed snow collect on supported ledges, leaving
                    // steep faces, deep fissures and the wave-washed rim exposed.
                    float deposit = i.icePosition.w + .32 * (detail.a - .4) + .2 * (bank.a - .5);
                    float cap = smoothstep(.12, .61, deposit) * smoothstep(.25, .78, face.y);
                    snow = max(snow, cap * (1 - .65 * fissure)) * smoothstep(.04, .27, waterline);
                }
                float clearIce = (1.0 - snow) * (1.0 - saturate(frost + 0.65 * salts + fissure));
                float polish = clearIce * (1.0 - hoar) * (1.0 - exposed);
                float2 facets = (grain + 0.55 * micro) * _CrystalSlope * (1.0 - 0.48 * polish);
                slope = lerp(slope + facets, 0.28 * facets, snow);
                slope += (bank.rg - 0.5) * 0.5;
                float3 N = normalize(face + float3(slope.x, 0, slope.y) * (1.0 - 0.68 * wall)
                                     + relief * (0.32 + 0.86 * exposed + 0.34 * snow));
                float3 base = lerp(_DeepIce.rgb * lerp(1.0.xxx, float3(.28,.62,.86), blueIce), _Rime.rgb, frost * frost);
                base += float3(0.34, 0.65, 0.76) * saturate(vein * 2.6 - 0.035) * (1.0 - frost);
                base = lerp(base, _Mineral.rgb, salts * (1.0 - exposed) * (1.0 - chipped) * 0.62);
                base *= lerp(1.0.xxx, float3(0.06, 0.24, 0.35), fissure);
                base *= lerp(1.0.xxx, float3(0.54, 0.69, 0.82) + absorption * 0.57, clearIce);
                float3 frostTint = float3(0.65, 0.83, 0.91);
                float3 cutIce = lerp(float3(0.055, 0.21, 0.28), frostTint, saturate(hoar * 0.62 + rind * 0.39));
                base = lerp(base, cutIce, max(exposed * 0.86, plate * 0.72));
                base += frostTint * detail.b * (0.14 + 0.63 * exposed);
                float pockets = Bubbles(rock - offset * 0.16) * saturate(vein * 3.0 + detail.a);
                float internal = 0.41 * saturate(buried * 3.5 - 0.05) + 0.85 * pockets;
                base += absorption * internal * (1.0 - hoar * 0.6) * _Transmission;
                base += blueIce * absorption * float3(.09,.38,.50) * saturate(vein * 3 + buried * 2 + detail.b * .52);
                float3 snowAlbedo = _Rime.rgb * (0.72 + 0.28 * frost + 0.35 * detail.a);
                float2 grainDx = ddx(grainUV), grainDy = ddy(grainUV);
                UNITY_BRANCH if (distanceToEye < 6.0)
                {
                    float4 grit = SAMPLE_TEXTURE2D_GRAD(_Strata, sampler_Strata, grainUV, grainDx, grainDy);
                    float close = 1.0 - smoothstep(.45, 6.0, distanceToEye);
                    float2 gritSlope = mul(float2x2(.8,-.6,.6,.8), grit.rg - .5);
                    N = normalize(N + float3(gritSlope.x, 0, gritSlope.y) * (close * .72));
                    snowAlbedo *= 1.0 + close * (.38 * (grit.a - .38) - .19 * grit.b);
                }

                // The exterior has one HDRP sun. No per-tile light list or scene-color copy.
                float3 L = float3(0, 1, 0);
                float3 sun = 0;
                if (_DirectionalLightCount > 0)
                {
                    L = -_DirectionalLightDatas[0].forward;
                    sun = _DirectionalLightDatas[0].color * (INV_PI * GetCurrentExposureMultiplier()) * i.relief.r;
                    // Scene View has no expedition controller. Sample the active camera's cascades.
                    int shadowIndex=_DirectionalLightDatas[0].shadowIndex;
                    float2 offsetFromRig = p - _Rover.xy;
                    UNITY_BRANCH if (shadowIndex >= 0 && _CascadeShadowCount > 0 &&
                                     (_RoverInverseScale <= 0 || dot(offsetFromRig, offsetFromRig) < 400))
                    {
                        HDShadowContext context=InitShadowContext();
                        sun*=GetDirectionalShadowAttenuation(context,i.positionCS.xy,i.positionRWS,normalize(i.normalWS),shadowIndex,L);
                    }
                }
                float NoL = saturate(dot(N, L));
                float NoV = saturate(dot(N, V));
                float3 H = SafeNormalize(L + V);
                float NoH = saturate(dot(N, H));
                float rough = lerp(0.13 + frost * frost * 0.32 + fissure * 0.25 + salts * 0.14, 0.88, snow);
                rough = lerp(rough, 0.22 + 0.43 * hoar, exposed);
                rough = lerp(rough, 0.115, polish);
                if (floating)
                {
                    float wet = 1 - smoothstep(.025, .29, waterline);
                    rough = lerp(rough, .12, wet);
                    base *= 1 - .4 * wet;
                }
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
                float skyline = exp2(-5.5 * abs(reflect(-V,N).y));
                sky += blueIce * skyline * float3(.24,.36,.55);
                float3 diffuse = base * (float3(0.055, 0.085, 0.14) + sun * (0.055 + 0.46 * NoL));
                // Diffuse multiple scattering in snow fills the blue shadows between ridges.
                float3 powder = snowAlbedo * (float3(0.14, 0.19, 0.27) + sun * (0.16 + 0.84 * NoL));
                // Sea uses its own sky and submerged lighting, not the landing site's
                // Jupiter bounce, rover imprints or terrain skirt.
                if (floating)
                {
                    float3 reflection = OceanSky(reflect(-V, N));
                    float3 cap = lerp(lerp(diffuse, reflection, rim) + glint, powder, snow);
                    float2 field = FloeUV(position.xz);
                    float4 span = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, field, 0);
                    float coverage = max(span.b, span.a);
                    float column = max(0, (span.x + span.y) / max(.001, coverage) - 64);
                    float trust = smoothstep(.1, .92, coverage) * FloeWeight(field);
                    float width = lerp(1.4, column, _FloeField.z > 0 ? trust : 0);
                    float back = saturate(dot(-V, L));
                    float3 glow = exp(-float3(2.6,.61,.38) * (.2 + width)) * _Transmission
                                * (.052 + .18 * back * back + .085 * rim) * (1 - snow) * sun;
                    cap += glow;
                    if (waterline < .05)
                        cap = lerp(OceanShadeSurface(base, glow, position, N, rough, .9, 1, false, 0, 0, false),
                                   cap, smoothstep(-.05, .05, waterline));
                    return float4(cap, 1);
                }
                float3 center = _JupiterSphere.xyz - world;
                float facing = saturate(0.16 + 0.84 * dot(N, SafeNormalize(center)));
                float3 bounce = lerp(base, snowAlbedo, snow) * facing * (0.11 + 0.16 * exposed);
                float3 jovian = float3(1.0, 0.60, 0.33) * bounce * _JupiterFill;
                // The extended disk averages out crystal-scale slopes; the sun still glints off them.
                float3 diskNormal = normalize(lerp(face, N, 0.23 + 0.55 * rough));
                float3 reflected = CloudReflection(reflect(-V, diskNormal), center, rough);
                jovian += reflected * (0.24 + 0.67 * rim) * (1.0 - snow) * (1 - .52 * blueIce)
                        * (0.26 + 0.74 * clearIce) * _JupiterReflection;
                float3 ice = lerp(lerp(diffuse, sky, rim) + glint, powder, snow) + jovian;
                float backlit = saturate(dot(-V, L) * 0.75 + 0.25);
                float thin = exposed * (1.0 - snow) * (0.35 + 0.65 * (1.0 - incidence));
                float wrap = saturate((dot(face, L) + 0.42) * 0.704);
                float scatter = thin * (0.10 + backlit * 0.34 + 0.14 * thinEdge)
                              + clearIce * wrap * (0.06 + 0.12 * internal);
                ice += absorption * sun * scatter * (1.0 - hoar * 0.65) * _Transmission;
                ice += exposed * float3(0.085, 0.155, 0.21) * (0.24 + 0.44 * hoar + 0.72 * detail.b);
                ice += rind * frostTint * (0.018 + 0.06 * hoar);
                // The original terrain bakes a sealed trench into vertex G/A.
                // Only the open Sea cut receives skylight through the lower rim.
                float openWall = _RiftDaylight * depth;
                float cavity = lerp(i.relief.g, 1, openWall);
                ice *= cavity * lerp(1.0.xxx, float3(0.04, 0.16, 0.32), depth - openWall);
                // Preserve directional relief instead of lighting remote ice walls like flat snow.
                float massif = smoothstep(5.0, 24.0, world.y) * distant;
                float key = saturate(dot(face, L));
                ice *= lerp(1.0.xxx, float3(.31, .40, .54) + .59 * key, massif);
                float seam = saturate((world.y - _SeaRiftSpan.y) * _SeaRiftSpan.z);
                if (_RiftDaylight > 0 && seam < 1)
                    ice = lerp(RiftWall(world, face, L), ice, smoothstep(0, 1, seam));
                // The arrival tracks stay behind when the rover leaves.
                float2 roverXZ = mul(_ArrivalPose, float4(world, 1)).xz;
                float2 trackUV = (roverXZ + float2(10, 32)) / float2(28, 40);
                float2 trackDx = ddx(trackUV), trackDy = ddy(trackUV);
                UNITY_BRANCH if (_RoverInverseScale > 0 && all(trackUV > 0) && all(trackUV < 1))
                {
                    float4 tracks = SAMPLE_TEXTURE2D_GRAD(_RoverTracks, sampler_RoverTracks, trackUV, trackDx, trackDy);
                    ice *= 1.0 - tracks.r * (0.48 + 0.28 * tracks.a);
                    ice += frostTint * (0.13 * tracks.b + 0.045 * tracks.a * tracks.r);
                }
                float2 nearRover = p - _Rover.xy;
                if (dot(nearRover, nearRover) < .03 && _RoverInverseScale > 0)
                    ice *= 1.0 - Contact(nearRover);
                // Soft occlusion under the hull fades out as the landing struts leave the ice.
                float2 hullOffset = p - _LanderPose.xz;
                float radius = _LanderPose.w;
                UNITY_BRANCH if (dot(hullOffset, hullOffset) < 2.25 * radius * radius)
                {
                    float height = (_LanderPose.y - world.y) / radius;
                    float contact = 1.0 - smoothstep(0.56, 1.55, height);
                    float footprint = 1.0 - smoothstep(0.20, 1.78, dot(hullOffset, hullOffset) / (radius * radius));
                    ice *= 1.0 - 0.78 * contact * footprint;
                }
                float2 feet = (p - _EVA.xy) * _RoverInverseScale;
                ice *= 1.0 - _EVA.z * 0.69 * saturate(1.0 - dot(feet, feet) * 3.4);
                if (!_FogEnabled)
                    return float4(ice, 1);

                float3 horizon = EuropaHorizonRadiance(-V.y) * GetCurrentExposureMultiplier();
                float3 specular = 0;
                if (_EuropaMistDistance.y > 0)
                    ApplyEuropaMist(distanceToEye, world.y, bank.ba, horizon, ice, specular);
                // Keep the walkable foreground clear. Only the outer skirt meets the cards.
                float2 margin = min(p - _IceBounds.xy, _IceBounds.zw - p);
                float edge = 1.0 - smoothstep(20, 44, min(margin.x, margin.y));
                if (edge > 0)
                    ice = lerp(ice, IceSkirt(p, distanceToEye, horizon), edge);
                return float4(ice, 1);
            }
            ENDHLSL
        }
    }
}
