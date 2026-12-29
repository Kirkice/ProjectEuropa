Shader "Europa/Sea Floor"
{
    Properties
    {
        [NoScaleOffset] _MudAlbedo ("Sediment", 2D) = "white" {}
        [NoScaleOffset] _MudNormal ("Sediment slopes (AG)", 2D) = "gray" {}
        [NoScaleOffset] _MudSurface ("Sediment gloss (B)", 2D) = "gray" {}
        [NoScaleOffset] _RockAlbedo ("Basalt", 2D) = "white" {}
        [NoScaleOffset] _RockNormal ("Basalt slopes (AG)", 2D) = "gray" {}
        [NoScaleOffset] _RockSurface ("Basalt gloss (B)", 2D) = "gray" {}
        _MudTint ("Mud tint", Color) = (0.88, 0.95, 0.82, 1)
        _RockTint ("Rock tint", Color) = (0.72, 0.80, 0.95, 1)
        _AlbedoBoost ("Albedo scale", Float) = 2.5
        _TileMud ("Sediment scale (m)", Float) = 8
        _TileRock ("Basalt scale (m)", Float) = 7
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "RenderType"="Opaque" "Queue"="Geometry" }
        HLSLINCLUDE
        #pragma target 4.5
        #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
        #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
        #include "SubnauticaWaterCommon.hlsl"
        #include "EuropaShelfSurface.hlsl"

        TEXTURE2D(_MudAlbedo); TEXTURE2D(_MudNormal); TEXTURE2D(_MudSurface);
        TEXTURE2D(_RockAlbedo); TEXTURE2D(_RockNormal); TEXTURE2D(_RockSurface);
        CBUFFER_START(UnityPerMaterial)
            float4 _MudTint, _RockTint;
            float _AlbedoBoost, _TileMud, _TileRock;
        CBUFFER_END

        struct Varyings
        {
            float4 positionCS : SV_POSITION;
            float3 positionRWS : TEXCOORD0;
            float3 normalWS : TEXCOORD1;
            float2 habitat : TEXCOORD2;
        };

        Varyings Vert(float3 positionOS : POSITION, float3 normalOS : NORMAL, float4 visibility : COLOR)
        {
            Varyings o;
            o.positionRWS = TransformObjectToWorld(positionOS);
            o.positionCS = TransformWorldToHClip(o.positionRWS);
            o.normalWS = TransformObjectToWorldNormal(normalOS);
            o.habitat = visibility.rg;
            return o;
        }

        struct Layer { float4 pigment; float3 gradient; float gloss; };

        Layer Project(TEXTURE2D_PARAM(colorMap, smp), TEXTURE2D(slopeMap), TEXTURE2D(surfaceMap), float3 p, float3 w)
        {
            Layer a;
            a.pigment = SAMPLE_TEXTURE2D(colorMap, smp, p.zy) * w.x
                      + SAMPLE_TEXTURE2D(colorMap, smp, p.xz) * w.y
                      + SAMPLE_TEXTURE2D(colorMap, smp, p.xy) * w.z;
            float2 x = SAMPLE_TEXTURE2D(slopeMap, smp, p.zy).ag * 2 - 1;
            float2 y = SAMPLE_TEXTURE2D(slopeMap, smp, p.xz).ag * 2 - 1;
            float2 z = SAMPLE_TEXTURE2D(slopeMap, smp, p.xy).ag * 2 - 1;
            a.gradient = float3(0,x.y,x.x) * w.x + float3(y.x,0,y.y) * w.y + float3(z,0) * w.z;
            a.gloss = SAMPLE_TEXTURE2D(surfaceMap, smp, p.zy).b * w.x
                    + SAMPLE_TEXTURE2D(surfaceMap, smp, p.xz).b * w.y
                    + SAMPLE_TEXTURE2D(surfaceMap, smp, p.xy).b * w.z;
            return a;
        }
        ENDHLSL
        Pass
        {
            Name "ShelfSun"
            Tags { "LightMode"="ShelfSun" }
            Cull Off ZTest Always ZWrite Off
            Blend One One
            BlendOp Max
            HLSLPROGRAM
            #pragma vertex SunVert
            #pragma fragment SunFrag
            float4x4 _ShelfCaster;
            TEXTURE2D(_ShelfOpacity);
            struct Caster
            {
                float4 positionCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                float height : TEXCOORD1;
            };
            Caster SunVert(float3 vertex : POSITION, float2 uv : TEXCOORD0)
            {
                float3 p = mul(_ShelfCaster, float4(vertex,1)).xyz;
                float2 clipXY = ShelfSunUV(p) * 2 - 1;
                #if UNITY_UV_STARTS_AT_TOP
                    clipXY.y = -clipXY.y;
                #endif
                Caster o;
                o.positionCS = float4(clipXY, .5, 1);
                o.uv = uv;
                o.height = 64 + p.y - _OceanWaterLevel;
                return o;
            }
            float SunFrag(Caster i) : SV_Target
            {
                clip(SAMPLE_TEXTURE2D(_ShelfOpacity, s_trilinear_repeat_sampler, i.uv).r - .36);
                return i.height;
            }
            ENDHLSL
        }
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
            float4 Frag(Varyings i) : SV_Target
            {
                float3 p = GetAbsolutePositionWS(i.positionRWS);
                float3 n = normalize(i.normalWS);
                float3 w = n*n;
                w *= w;
                w /= w.x + w.y + w.z;
                Layer rock = Project(TEXTURE2D_ARGS(_RockAlbedo, s_linear_repeat_sampler), _RockNormal, _RockSurface, p / _TileRock, w);
                Layer mud = Project(TEXTURE2D_ARGS(_MudAlbedo, s_linear_repeat_sampler), _MudNormal, _MudSurface, p / _TileMud, w);
                float patchiness = SAMPLE_TEXTURE2D(_MudAlbedo, s_linear_repeat_sampler, p.xz * 0.018).a;
                float fill = smoothstep(0.55, 0.98, n.y + 0.45 * (patchiness - 0.5) + 0.24 * (mud.pigment.a - rock.pigment.a));
                float3 color = lerp(rock.pigment.rgb * _RockTint.rgb, mud.pigment.rgb * _MudTint.rgb, fill);
                float3 slope = lerp(rock.gradient, mud.gradient, fill);
                float rough = clamp(1 - lerp(rock.gloss, mud.gloss, fill), 0.23, 0.94);
                float cavity = lerp(rock.pigment.a, mud.pigment.a, fill);
                float ao = lerp(0.43, 1.0, smoothstep(0.08,0.58,cavity));
                float shallow = 1 - smoothstep(38, 68, _OceanWaterLevel - p.y);
                if (shallow > 0)
                {
                    float metres = length(GetAbsolutePositionWS(GetCurrentViewPosition()) - p);
                    float near = 1 - smoothstep(5, 29, metres);
                    // Tilt the sediment bed with the broad current. Fine ripples
                    // decouple from kilometre-scale geology and fade to a coarser bed.
                    float2 uv = p.xz * 0.25 + 0.13 * patchiness;
                    float4 grains = SAMPLE_TEXTURE2D(_ShelfSediment, s_trilinear_repeat_sampler, uv);
                    float4 gravel = SAMPLE_TEXTURE2D(_ShelfSediment, s_trilinear_repeat_sampler,
                        float2(.056*p.x + .076*p.z, .056*p.z - .076*p.x));
                    float2 coarse = gravel.rg - .5;
                    gravel.rg = float2(.594*coarse.x - .804*coarse.y, .804*coarse.x + .594*coarse.y) + .5;
                    grains = lerp(gravel, grains, .84 * near);
                    // Use the rock's projection weights for all three coating
                    // planes: a single oblique projection stretches on the scarp.
                    float4 cx = SAMPLE_TEXTURE2D(_ShelfCrust, s_trilinear_repeat_sampler, p.zy * .51);
                    float4 cy = SAMPLE_TEXTURE2D(_ShelfCrust, s_trilinear_repeat_sampler, p.xz * .51);
                    float4 cz = SAMPLE_TEXTURE2D(_ShelfCrust, s_trilinear_repeat_sampler, p.xy * .51);
                    float4 crust = cx * w.x + cy * w.y + cz * w.z;
                    float4 weather = SAMPLE_TEXTURE2D(_RockAlbedo, s_linear_repeat_sampler, p.xz * .046);
                    float cover = i.habitat.y + .61 * (crust.b - .48) + .42 * (weather.a - .44);
                    float mat = smoothstep(.44,.66,cover) * smoothstep(.52,.85,n.y);
                    float sand = smoothstep(.75,.965,n.y + .32 * (grains.b - rock.pigment.a) - .042);
                    float bed = .5 + .5 * sin(4.5 * p.y + dot(p.xz, float2(.38,.19)) + 4.5 * weather.a + rock.pigment.a);
                    float3 bank = rock.pigment.rgb * float3(.5,.64,.72) * (.43 + weather.a + .32 * bed);
                    float3 shelf = lerp(bank, ShelfSand(grains, mud.pigment.rgb), sand);
                    float hue = saturate(.34 + 1.75 * (patchiness - .41) + .32 * (weather.a - .4));
                    shelf = lerp(shelf, ShelfFilm(crust,hue), mat);
                    float3 sandSlope = float3(grains.r - .5, 0, grains.g - .5) * 2.32 + .46 * mud.gradient;
                    float3 coating = float3(0,cx.g-.5,cx.r-.5) * w.x + float3(cy.r-.5,0,cy.g-.5) * w.y
                                   + float3(cz.r-.5,cz.g-.5,0) * w.z;
                    float3 filmSlope = coating * 1.72 + rock.gradient * .46;
                    float3 shelfSlope = lerp(lerp(rock.gradient, sandSlope, sand), filmSlope, mat);
                    float pore = lerp(lerp(rock.pigment.a, grains.b, sand), crust.b, mat);
                    float shelfAO = (.38 + .62 * smoothstep(.07,.58,pore)) * ShelfContact(p);
                    color = lerp(color, shelf, shallow);
                    slope = lerp(slope, shelfSlope, shallow);
                    rough = lerp(rough, clamp(.65 + .18 * sand - .29 * mat + .37 * (.5 - pore), .3, .94), shallow);
                    ao = lerp(ao, shelfAO, shallow);
                }
                float3 normal = ShelfNormal(n, slope * 1.25);
                return float4(OceanShadeSurface(color * _AlbedoBoost, 0, p, normal, rough, ao, i.habitat.x), 1);
            }
            ENDHLSL
        }
    }
}
