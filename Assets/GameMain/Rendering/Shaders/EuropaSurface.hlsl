#ifndef EUROPA_SURFACE_INCLUDED
#define EUROPA_SURFACE_INCLUDED
#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/BSDF.hlsl"

// Incoming radiance is pre-exposed; roughness maps use perceptual roughness.
float3 EuropaDirect(float3 base, float metal, float rough, float3 N, float3 V, float3 L, float3 radiance)
{
    float nl = saturate(dot(N,L));
    float nv = max(.001,saturate(dot(N,V)));
    float3 H = SafeNormalize(V+L);
    float alpha = max(.035,rough*rough);
    float3 F = F_Schlick(lerp(.04,base,metal),saturate(dot(L,H)));
    float dv = DV_SmithJointGGX(saturate(dot(N,H)),nl,nv,alpha);
    return radiance * nl * ((1-F)*base*(1-metal)*INV_PI + F*dv);
}

float3 EuropaIndirect(float3 base, float metal, float rough, float nv, float3 diffuse, float3 reflected)
{
    float3 f0 = lerp(.04,base,metal);
    float grazing = 1-saturate(nv);
    float3 F = lerp(f0,max(1-rough,f0),grazing*grazing*grazing*grazing*grazing);
    return diffuse * base * (1-metal)*(1-F) + reflected*F/(1+rough*rough);
}

// Analytic ice field and horizon. Broad lobes blend into the mean sky radiance.
float3 EuropaSky(float3 R, float rough)
{
    float blur = .018 + .52*rough*rough;
    float h = R.y + .026*sin(R.x*17+R.z*11) + .014*sin(43*R.z);
    float ice = 1-smoothstep(-blur,blur,h);
    float3 horizon = float3(.65,.87,1.24)*exp2(-abs(h)*4/(.25+rough));
    return horizon + lerp(float3(.014,.033,.075),float3(.44,.65,.95),ice);
}

// Pre-exposed diffuse hemispheres. Window light survives loss of cabin power;
// warm floor and wall bounce builds independently of the task lights.
float3 CabinIrradiance(float up, float power)
{
    float3 daylight = lerp(float3(.48,.57,.68),float3(.84,1.02,1.23),up*.5+.5);
    float3 bounce = lerp(float3(.39,.32,.26),float3(.24,.22,.19),up*.5+.5);
    return daylight + power*bounce;
}

#if defined(SHADERPASS_GBUFFER) && SHADERPASS == SHADERPASS_GBUFFER
// The ice reflects direct sun back onto downward-facing surfaces. The sky
// and distant horizon also contribute radiance absent from the light probes.
float3 EuropaBounce(SurfaceData surface, float3 positionRWS, uint2 pixel)
{
    float3 N = surface.geomNormalWS;
    float3 V = GetWorldSpaceNormalizeViewDir(positionRWS);
    float3 irradiance = SampleBakedGI(positionRWS,surface.normalWS,pixel,0,0);
    if (_DirectionalLightCount>0)
    {
        float3 incident = _DirectionalLightDatas[0].color*(INV_PI*saturate(-_DirectionalLightDatas[0].forward.y));
        irradiance += incident*float3(.41,.56,.73)*(.49-.42*N.y);
    }
    float rough = 1-surface.perceptualSmoothness;
    float3 sky = lerp(float3(.115,.168,.241),float3(.036,.055,.098),N.y*.5+.5);
    float3 ice = EuropaSky(reflect(-V,surface.normalWS),rough);
    float3 indirect = EuropaIndirect(surface.baseColor,surface.metallic,rough,saturate(dot(N,V)),sky,ice*.52);
    return irradiance*surface.baseColor*(1-surface.metallic)+indirect*GetInverseCurrentExposureMultiplier();
}
#endif
#endif
