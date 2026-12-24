// Shared by the outer terrain, its non-colliding apron and the foot of the ridge cards.
float3 IceSkirt(float2 p, float dist, float3 horizon)
{
    float2 drift = SAMPLE_TEXTURE2D_LOD(_EuropaDrifts, s_linear_repeat_sampler, p / 56, 1).ba;
    float frost = .62 + dot(drift, float2(.44, .28));
    float3 ice = float3(5600, 8300, 13100) * frost * GetCurrentExposureMultiplier();
    return _FogEnabled ? lerp(ice, horizon, smoothstep(20, 245, dist) * .81) : ice;
}
