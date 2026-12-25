
//
//  Precomputed Atmospheric Scattering
//  Copyright (c) 2008 INRIA
//  All rights reserved.
// 
//  Redistribution and use in source and binary forms, with or without
//  modification, are permitted provided that the following conditions
//  are met:
//  1. Redistributions of source code must retain the above copyright
//     notice, this list of conditions and the following disclaimer.
//  2. Redistributions in binary form must reproduce the above copyright
//     notice, this list of conditions and the following disclaimer in the
//     documentation and/or other materials provided with the distribution.
//  3. Neither the name of the copyright holders nor the names of its
//     contributors may be used to endorse or promote products derived from
//     this software without specific prior written permission.
// 
//  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
//  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
//  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
//  ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE
//  LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
//  CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
//  SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
//  INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
//  CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
//  ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF
//  THE POSSIBILITY OF SUCH DAMAGE.
// 
//  Author: Eric Bruneton
//  Modified and ported to Unity by Justin Hawkins 2013
//
Texture2D<float4> _Transmittance, _Irradiance;
Texture3D<float4> _Inscatter;
SamplerState sampler_Inscatter;

// PlanetSphereTest LUT coordinates (km). The textured sphere sits above Rg.
static const float Rg = 6360.0, Rt = 6580.0, CloudKm = 6430.0;
static const float RES_R = 32, RES_MU = 128, RES_MU_S = 32, RES_NU = 8;
static const float EPSILON_INSCATTER = 0.015;

float4 Texture4D(Texture3D<float4> table, float r, float mu, float muS, float nu)
{
   	float H = sqrt(Rt * Rt - Rg * Rg);
   	float rho = sqrt(max(r * r - Rg * Rg, 0.0));

    float rmu = r * mu;
    float delta = rmu * rmu - r * r + Rg * Rg;
    float4 cst = rmu < 0.0 && delta > 0.0 ? float4(1.0, 0.0, 0.0, 0.5 - 0.5 / RES_MU) : float4(-1.0, H * H, H, 0.5 + 0.5 / RES_MU);
    float uR = 0.5 / RES_R + rho / H * (1.0 - 1.0 / RES_R);
    float uMu = cst.w + (rmu * cst.x + sqrt(max(delta + cst.y, 0.0))) / max(rho + cst.z, 1e-5) * (0.5 - 1.0 / float(RES_MU));
    // paper formula
    //float uMuS = 0.5 / RES_MU_S + max((1.0 - exp(-3.0 * muS - 0.6)) / (1.0 - exp(-3.6)), 0.0) * (1.0 - 1.0 / RES_MU_S);
    // better formula
    float uMuS = 0.5 / RES_MU_S + (atan(max(muS, -0.1975) * tan(1.26 * 1.1)) / 1.1 + (1.0 - 0.26)) * 0.5 * (1.0 - 1.0 / RES_MU_S);

    float lep = (nu + 1.0) / 2.0 * (RES_NU - 1.0);
    float uNu = floor(lep);
    lep = lep - uNu;

    float3 uvw = float3((uNu + uMuS) / RES_NU, uMu, uR);
    return lerp(table.SampleLevel(sampler_Inscatter, uvw, 0),
                table.SampleLevel(sampler_Inscatter, uvw + float3(1.0 / RES_NU, 0, 0), 0), lep);
}

float3 Irradiance(float r, float muS) 
{
	float uR = (r - Rg) / (Rt - Rg);
   	float uMuS = (muS + 0.2) / (1.0 + 0.2);

    return _Irradiance.SampleLevel(sampler_Inscatter, float2(uMuS, uR), 0).rgb;
}

float3 GetMie(float4 rayMie) 
{	
	// approximated single Mie scattering (cf. approximate Cm in paragraph "Angular precision")
	// rayMie.rgb=C*, rayMie.w=Cm,r
   	return rayMie.rgb * rayMie.w / max(rayMie.r, 1e-4) * (_BetaR.r / max(_BetaR.rgb, 1e-6));
}

float PhaseFunctionR(float mu) 
{
	// Rayleigh phase function
    return (3.0 / (16.0 * PI)) * (1.0 + mu * mu);
}

float PhaseFunctionM(float mu) 
{
	// Mie phase function
   	 return 1.5 * 1.0 / (4.0 * PI) * (1.0 - _MieG*_MieG) * pow(1.0 + (_MieG*_MieG) - 2.0*_MieG*mu, -3.0/2.0) * (1.0 + mu * mu) / (2.0 + _MieG*_MieG);
}

float3 Transmittance(float r, float mu) 
{
	// transmittance(=transparency) of atmosphere for infinite ray (r,mu)
	// (mu=cos(view zenith angle)), intersections with ground ignored
   	float uR, uMu;
    uR = sqrt(saturate((r - Rg) / (Rt - Rg)));
    uMu = atan((mu + 0.15) / (1.0 + 0.15) * tan(1.5)) / 1.5;
    
    return _Transmittance.SampleLevel(sampler_Inscatter, float2(uMu, uR), 0).rgb;
}

float3 Transmittance(float r, float mu, float d) {
    float3 result;
    float r1 = sqrt(r * r + d * d + 2.0 * r * mu * d);
    float mu1 = (r * mu + d) / r1;
    
    if (mu > 0.0) {
        result = min(Transmittance(r, mu) / max(Transmittance(r1, mu1), 1e-6), 1.0);
    } else {
        result = min(Transmittance(r1, -mu1) / max(Transmittance(r, -mu), 1e-6), 1.0);
    }
    return result;
}

// transmittance(=transparency) of atmosphere for infinite ray (r,mu)
// (mu=cos(view zenith angle)), or zero if ray intersects ground
float3 transmittanceWithShadow(float r, float mu) {
    return mu < -sqrt(saturate(1.0 - (Rg / r) * (Rg / r))) ? float3(0,0,0) : Transmittance(r, mu);
}

// Bruneton 5.1.1: subtract the radiance beyond the cloud hit, weighted by transmission.
float4 SegmentScattering(float r, float mu, float muSun, float nu, float d, float endSun, float3 transmission)
{
    float endR = sqrt(max(r * r + d * (d + 2.0 * r * mu), 1.0));
    float endMu = (r * mu + d) / endR;
    float4 start = Texture4D(_Inscatter, r, mu, muSun, nu);
    float4 end = Texture4D(_Inscatter, endR, endMu, endSun, nu);
    return max(start - transmission.rgbr * end, 0.0);
}

float3 InscatteredLight(float3 entry, float3 ray, float3 light, float distanceKm,
                       bool hitCloud, out float3 transmission)
{
    float r = length(entry);
    float mu = dot(entry, ray) / r;
    float muSun = dot(entry, light) / r;
    float nu = clamp(dot(ray, light), -1.0, 1.0);
    float4 scatter;
    if (hitCloud)
    {
        transmission = Transmittance(r, mu, distanceKm);
        float endSun = dot(entry + distanceKm * ray, light) / CloudKm;
        // Blend samples on either side of the horizon to avoid LUT discontinuities (5.1.2).
        float horizon = -sqrt(saturate(1.0 - Rg * Rg / (r * r)));
        if (abs(mu - horizon) < EPSILON_INSCATTER)
        {
            float4 a = SegmentScattering(r, horizon - EPSILON_INSCATTER, muSun, nu, distanceKm, endSun, transmission);
            float4 b = SegmentScattering(r, horizon + EPSILON_INSCATTER, muSun, nu, distanceKm, endSun, transmission);
            scatter = lerp(a, b, 0.5 + 0.5 * (mu - horizon) / EPSILON_INSCATTER);
        }
        else scatter = SegmentScattering(r, mu, muSun, nu, distanceKm, endSun, transmission);
    }
    else
    {
        transmission = Transmittance(r, mu);
        scatter = Texture4D(_Inscatter, r, mu, muSun, nu);
    }
    scatter.w *= smoothstep(0.35, 0.7, muSun);
    return (scatter.rgb * PhaseFunctionR(nu) + GetMie(scatter) * PhaseFunctionM(nu)) * _SunIntensity;
}

float3 ReflectedLight(float3 albedo, float sun)
{
    float3 direct = transmittanceWithShadow(CloudKm, sun) * pow(saturate(sun), 2.0);
    return albedo * (direct + Irradiance(CloudKm, sun)) * (_SunIntensity / PI);
}


