Shader "Europa/Laminated glazing"
{
    Properties
    {
        [NoScaleOffset] _Grain("Surface wear", 2D) = "gray" {}
        [NoScaleOffset] _Horizon("Exterior probe", Cube) = "black" {}
        _Density("Glass absorption",Range(0,1)) = .29
        _Convexity("Interior refraction", Range(0,.05)) = .022
    }
    SubShader
    {
        Tags { "RenderPipeline"="HDRenderPipeline" "Queue"="Transparent+5" "RenderType"="Transparent" }
        Pass
        {
            Name "Laminated windows"
            Tags { "LightMode"="ForwardOnly" }
            Cull Off ZWrite Off ZTest LEqual
            Blend One OneMinusSrcAlpha, Zero One
            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Common.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/ShaderLibrary/ShaderVariables.hlsl"
            #include "EuropaSurface.hlsl"
            #include "Packages/com.unity.render-pipelines.high-definition/Runtime/Lighting/AtmosphericScattering/EuropaMist.hlsl"
            TEXTURECUBE(_Horizon); SAMPLER(sampler_Horizon);
            TEXTURE2D(_Grain); SAMPLER(sampler_Grain);
            CBUFFER_START(UnityPerMaterial)
                float _Density;
                float _Convexity;
            CBUFFER_END
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionRWS : TEXCOORD0;
                float3 normalWS : TEXCOORD1;
                float2 uv : TEXCOORD2;
            };
            Varyings Vert(float3 pos : POSITION,float3 normal : NORMAL,float2 uv : TEXCOORD0)
            {
                Varyings o;
                o.positionRWS=TransformObjectToWorld(pos);
                o.positionCS=TransformWorldToHClip(o.positionRWS);
                o.normalWS=TransformObjectToWorldNormal(normal);
                o.uv=uv;
                return o;
            }
            // A thin curved laminate displaces the transmitted ray most at grazing angles.
            // Anchor the clear viewing axis to the rover, not to the driver's head.
            float3 ThroughCanopy(Varyings i, float3 V, float3 N, float nv)
            {
                float3 forward = TransformObjectToWorldDir(float3(0,0,1));
                float offAxis = 1 - saturate(dot(-V,forward));
                float3 tangent = N - V*nv;
                float strength = _Convexity * smoothstep(0,.65,offAxis) * (1.4 - nv);
                float2 uv = i.positionCS.xy * _ScreenSize.zw;
                float3 displaced = i.positionRWS + tangent * (strength * length(GetWorldSpaceViewDir(i.positionRWS)));
                float2 delta = ComputeNormalizedDeviceCoordinates(displaced, UNITY_MATRIX_VP) - uv;
                float2 border = min(uv,1-uv);
                delta *= smoothstep(0,.055,min(border.x,border.y));
                float2 target = clamp(uv + delta, _ScreenSize.zw, 1-_ScreenSize.zw);
                // Reject foreground geometry, including thin frame edges under the bilinear footprint.
                uint2 p = uint2(target * _ScreenSize.xy - .5);
                float nearDepth = max(max(LoadCameraDepth(p), LoadCameraDepth(p + uint2(1,1))),
                                      max(LoadCameraDepth(p + uint2(1,0)), LoadCameraDepth(p + uint2(0,1))));
                // The sill wraps around the pane, with its bright trim just behind the glass.
                float trimDepth = .16 * length(TransformObjectToWorldDir(float3(0,1,0),false));
                nearDepth = max(nearDepth, LoadCameraDepth(uint2(i.positionCS.xy)));
                if (LinearEyeDepth(nearDepth,_ZBufferParams) < i.positionCS.w + trimDepth) target = uv;
                return SampleCameraColor(target);
            }
            float4 Frag(Varyings i, FRONT_FACE_TYPE face : FRONT_FACE_SEMANTIC) : SV_Target
            {
                bool outside=IS_FRONT_VFACE(face,true,false);
                float3 V=GetWorldSpaceNormalizeViewDir(i.positionRWS);
                float3 N=normalize(i.normalWS)*(outside ? 1 : -1);
                float3 grain=SAMPLE_TEXTURE2D(_Grain,sampler_Grain,i.uv*1.8).xyz-.5;
                float2 edge=min(i.uv,1-i.uv);
                float rim=1-smoothstep(.012,.098,min(edge.x,edge.y)+grain.z*.066);
                float mist=rim*(.45+grain.z);
                float nv=saturate(dot(N,V));
                float fresnel=F_Schlick(.045,nv);
                // Two air/glass boundaries, with absorption along the longer oblique path.
                float reflectance=2*fresnel/(1+fresnel);
                float3 R=reflect(-V,normalize(N+grain*.009));
                float3 specular;
                if(outside)
                {
                    float3 field=SAMPLE_TEXTURECUBE_LOD(_Horizon,sampler_Horizon,R,mist*2).rgb*GetCurrentExposureMultiplier();
                    // Compress solar hot pixels while retaining detail in the dark sky.
                    field=4*field/(1+field);
                    specular=(field+EuropaSky(R,.09+mist*.3)*.56)*reflectance;
                    // A soft view-space MatCap band supplements (never replaces)
                    // the captured horizon, keeping the coated pane readable in shade.
                    float2 cap=TransformWorldToViewDir(R).xy;
                    float strip=cap.y+.32*cap.x;
                    float band=smoothstep(.06,.39,strip)*(1-smoothstep(.39,.47,strip));
                    specular+=float3(.21,.37,.52)*band*(.036+.5*reflectance);
                    if(_DirectionalLightCount>0)
                    {
                        float3 L=-_DirectionalLightDatas[0].forward;
                        specular+=EuropaDirect(0,0,.105+mist*.28,N,V,L,_DirectionalLightDatas[0].color*GetCurrentExposureMultiplier());
                    }
                }
                else
                {
                    // Interior anti-reflective coating: keep the horizon legible from the seat.
                    reflectance*=.24;
                    specular=float3(.11,.18,.23)*reflectance;
                }
                float absorption=(outside ? _Density : .047)*(1.32-.32*nv)+mist*.36;
                float alpha=saturate(1-(1-reflectance)*(1-absorption));
                float3 scatter=float3(.027,.083,.131)*absorption+float3(.32,.43,.51)*mist*.24;
                // Premultiplied glass: the scene behind the pane already includes its own fog.
                if (outside) ApplyEuropaSurfaceMist(i.positionRWS, alpha * GetCurrentExposureMultiplier(), scatter, specular);
                if (!outside && _Convexity > 0)
                    return float4(scatter+specular+(1-alpha)*ThroughCanopy(i,V,N,nv),1);
                return float4(scatter+specular,alpha);
            }
            ENDHLSL
        }
    }
}
