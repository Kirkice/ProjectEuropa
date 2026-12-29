#ifndef EUROPA_MARINE_AIR_INCLUDED
#define EUROPA_MARINE_AIR_INCLUDED

// Preserve the clear foreground, then let the fog become fully opaque
// before the distant ice shell and its cut edges reach the skyline.
float OceanAirTransmission(float metres, float rise)
{
    float opticalDepth = .009 * max(0, metres - 5);
    // Low cloud hides the upper reaches of the enclosing cliffs. Keep low
    // sight lines and nearby ice clear even when looking up beside a floe.
    float cloud = smoothstep(6, 36, rise) * smoothstep(30, 108, metres);
    return exp(-opticalDepth) * (1 - smoothstep(1, 2.5, opticalDepth)) * (1 - cloud);
}

// The ocean pass already fogs the camera-to-wave segment. The mirror's
// premultiplied alpha covers only the distance from waterline to ice.
float4 OceanIceMirror(float3 ice, float3 world, float3 mirroredEye, float level)
{
    float3 path = world - mirroredEye;
    float fraction = saturate((world.y - level) / max(.001, path.y));
    float weight = OceanAirTransmission(length(path) * fraction, world.y - level);
    return float4(ice * weight, weight);
}

#endif
