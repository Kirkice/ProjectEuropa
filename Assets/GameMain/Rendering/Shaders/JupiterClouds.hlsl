float CloudHeight(float3 albedo)
{
    // Bright ammonia plumes above the darker belts; compress the bright zones.
    return sqrt(saturate(dot(albedo, float3(0.25, 0.6, 0.15))));
}

float3 CloudDeck(float3 n, float3 lightOS, float sun, float time, out float relief)
{
    float2 uv = float2(atan2(-n.x, n.z) * INV_TWO_PI + _Longitude - time * _RotationSpeed,
                       asin(clamp(n.y, -1.0, 1.0)) * INV_PI + 0.5);
    // Wrap derivatives at the longitude seam before selecting mip levels.
    float2 dx = ddx(uv), dy = ddy(uv);
    dx.x -= round(dx.x);
    dy.x -= round(dy.x);
    float2 storm = float2(frac(uv.x - 0.364 + 0.5) - 0.5, uv.y - 0.387);
    float2 q = storm * float2(24, 25);
    float vortex = saturate(1.0 - dot(q, q));
    // Alternate jet directions with latitude, keeping the storm core coherent.
    float equator = saturate(1.0 - n.y * n.y);
    float jets = sin(uv.y * 78.0) + 0.4 * sin(uv.y * 153.0);
    // Blend fixed frequencies so latitude gradients stay bounded over long sessions.
    float shear = lerp(sin(time * 0.065 + n.y * 6.0), sin(time * 0.12 + n.y * 6.0), equator);
    float drift = sin(time * 0.048 + n.y * 3.0);
    uv.x += (0.007 * jets * shear + 0.011 * equator * drift) * _Wind * (1.0 - vortex) * equator;
    float s, c;
    sincos(0.85 * sin(time * 0.27) * vortex * vortex * _Wind, s, c);
    uv += (c - 1.0) * storm + s * float2(-storm.y, storm.x);
    float3 clouds = SAMPLE_TEXTURE2D_GRAD(_BaseColorMap, sampler_BaseColorMap, uv, dx, dy).rgb;
    relief = 1.0;
    UNITY_BRANCH
    if (sun > -0.16 && _CloudRelief > 0.0)
    {
        // Convert the light tangent to longitude/latitude, damping pole distortion.
        float invLat = rsqrt(max(equator, 0.025));
        float3 east = float3(-n.z, 0, n.x) * invLat;
        float2 toward = float2(dot(east, lightOS) * (0.5 * invLat),
                               dot(cross(east, n), lightOS));
        toward *= 0.0012 + 0.0024 * (1.0 - saturate(sun));
        float height = CloudHeight(clouds);
        float nearH = CloudHeight(SAMPLE_TEXTURE2D_GRAD(_BaseColorMap, sampler_BaseColorMap, uv + toward, dx, dy).rgb);
        float farH = CloudHeight(SAMPLE_TEXTURE2D_GRAD(_BaseColorMap, sampler_BaseColorMap, uv + toward * 3.2, dx * 2, dy * 2).rgb);
        float shade = max(nearH - height, (farH - height) * 0.72 - 0.04 * saturate(sun));
        relief += clamp((height - nearH) * 0.65 - max(shade, 0.0) * 1.4, -0.46, 0.18) * _CloudRelief;
    }
    return clouds;
}
