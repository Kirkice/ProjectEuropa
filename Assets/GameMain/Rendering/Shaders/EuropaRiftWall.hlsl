#ifndef EUROPA_RIFT_WALL_INCLUDED
#define EUROPA_RIFT_WALL_INCLUDED

// Reuse the IceLand strata across the two cut meshes. Local UVs on the
// submerged shell are scaled with the iceberg and cannot meet the upper rim.
TEXTURE2D(_SeaRiftStrata);
float4 _SeaRiftSpan; // waterline, join elevation, inverse transition height

float3 RiftWall(float3 world, float3 normal, float3 light)
{
    float2 uv = float2(world.x + world.z * .79, world.y);
    float4 beds = SAMPLE_TEXTURE2D(_SeaRiftStrata, s_linear_repeat_sampler, uv * float2(.009, .004));
    float4 chips = SAMPLE_TEXTURE2D(_SeaRiftStrata, s_linear_repeat_sampler, uv.yx * .041 + beds.rg * .11);
    float3 n = normalize(normal + float3(chips.r - .5, beds.g - .5, chips.g - .5) * .38);
    float key = saturate(dot(n, light));
    float frost = saturate(.56 * beds.a + .28 * chips.a + .46 * beds.b);
    float3 ice = lerp(float3(.022,.075,.15), float3(.21,.41,.58), frost);
    return ice * (.38 + .52 * key + .28 * beds.g) + float3(.05,.11,.16) * chips.b;
}
#endif
