#ifndef EUROPA_SHELF_SURFACE
#define EUROPA_SHELF_SURFACE

// Linear surface tiles: tangent slopes in RG, relief in B, pigment in A.
TEXTURE2D(_ShelfSediment);
TEXTURE2D(_ShelfCrust);
TEXTURE2D(_ShelfContact);

float ShelfContact(float3 p)
{
    float2 uv = (p.xz + float2(64,48)) / 128;
    float3 imprint = SAMPLE_TEXTURE2D(_ShelfContact, s_linear_clamp_sampler, uv).rgb;
    float h = p.y + imprint.g * (255.0 / 4.0) / max(imprint.b, 0.002);
    // Do not project roots through the rock onto the floor of the arch.
    float weight = 1 - smoothstep(0.12, 1.3, abs(h));
    return 1 - weight * (0.63 * imprint.r + 0.29 * imprint.b);
}

float3 ShelfSand(float4 grains, float3 silt)
{
    float3 pale = lerp(float3(.165,.131,.084), float3(.45,.4,.285), grains.a);
    return pale * (.42 + grains.a) * (.8 + 3 * silt);
}

float3 ShelfFilm(float4 crust, float hue)
{
    float3 pigment = lerp(float3(.012,.024,.04), float3(.044,.098,.048), hue);
    return pigment * (.22 + 2.35 * crust.a) * (.42 + crust.b);
}

float3 ShelfNormal(float3 n, float3 slope)
{
    return SafeNormalize(n + slope - n * dot(n, slope));
}

#endif
