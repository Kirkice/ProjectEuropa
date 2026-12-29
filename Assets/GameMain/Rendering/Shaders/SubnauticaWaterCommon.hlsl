#ifndef SUBNAUTICA_WATER_COMMON_INCLUDED
#define SUBNAUTICA_WATER_COMMON_INCLUDED

// All lighting here and in the Sea custom pass is in camera pre-exposed linear RGB.
float _OceanWaterLevel;
float _OceanTime;
float4 _OceanFogSunParams;    // direction to sun, anisotropy
float4 _OceanFogLightColor;   // direct light, absorption on the incoming path
float3 _OceanFogAmbientColor;
float4 _OceanLamp;            // world origin, range (zero when off)
float4 _OceanLampAxis;        // world direction, cosine of outer angle
float4 _OceanOptics; // inverse patch metres, inverse IOR, caustic strength, transmitted sunlight
TEXTURE2D(_OceanCaustics);
float4 _OceanCausticTiles;
float _OceanCausticBlend;

float3 UnderwaterSun()
{
    float2 bend = _OceanFogSunParams.xz * _OceanOptics.y;
    return float3(bend.x, sqrt(saturate(1 - dot(bend, bend))), bend.y);
}

float2 SunEntry(float3 p, float depth)
{
    float3 sun = UnderwaterSun();
    return p.xz + sun.xz * (depth / max(0.1, sun.y));
}

// Orthographic projection along the refracted sun onto a plane 16 m down.
// Both the cached casters and the receivers use absolute world coordinates.
TEXTURE2D(_ShelfSunHeight);
float2 ShelfSunUV(float3 p)
{
    return (SunEntry(p, _OceanWaterLevel - 16 - p.y) - float2(0,16)) / 144 + .5;
}

float ShelfSunVisibility(float3 p, float depth)
{
    if (depth <= 0 || depth >= 55) return 1;
    float2 uv = ShelfSunUV(p);
    float2 edge = abs(uv - .5);
    float weight = (1 - smoothstep(.43, .49, max(edge.x,edge.y))) * (1 - smoothstep(40,55,depth));
    if (weight <= 0) return 1;

    // Compare before filtering so a canopy edge cannot interpolate down to
    // the sand. The soft bias covers the texel footprint on sloping rock.
    uint width, height;
    _ShelfSunHeight.GetDimensions(width, height);
    float2 pixel = uv * float2(width, height) - .5;
    float2 f = frac(pixel);
    int2 tap = int2(floor(pixel));
    float4 top = float4(LOAD_TEXTURE2D(_ShelfSunHeight,tap).r,
                        LOAD_TEXTURE2D(_ShelfSunHeight,tap+int2(1,0)).r,
                        LOAD_TEXTURE2D(_ShelfSunHeight,tap+int2(0,1)).r,
                        LOAD_TEXTURE2D(_ShelfSunHeight,tap+1).r);
    float4 blocked = smoothstep(.065, .24, top - (64 - depth));
    float2 row = lerp(blocked.xz, blocked.yw, f.x);
    return 1 - .82 * weight * lerp(row.x, row.y, f.y);
}

// Camera-local ice field in absolute XZ. The mip chain widens the penumbra
// with depth. Project along the refracted sun ray, not the camera ray.
float4 _FloeField; // centre XZ, inverse width (0 when inactive), mirror available
TEXTURE2D(_FloeHeights); // 32 + top, 32 - bottom, above-wave coverage, below-wave coverage

float2 FloeUV(float2 p)
{
    return (p - _FloeField.xy) * _FloeField.z + 0.5;
}

float FloeWeight(float2 uv)
{
    float2 edge = abs(uv - 0.5);
    return 1.0 - smoothstep(0.39, 0.49, max(edge.x, edge.y));
}

float WaveFade(float range)
{
    return saturate((200.0 - range) / 192.0);
}

// The atlas stores centimetres. The water and floating ice must sample the same wave.
float3 OceanDisplacement(TEXTURE2D_PARAM(waves, waveSampler), float2 uv, float range)
{
    return SAMPLE_TEXTURE2D_LOD(waves, waveSampler, uv, 0).xyz * (0.01 * WaveFade(range));
}

float IceSunlight(float3 p)
{
    float depth = max(_OceanWaterLevel - p.y, 0.0);
    if (_FloeField.z == 0 || depth > 55.0) return 1;
    float2 uv = FloeUV(SunEntry(p, depth));
    float weight = FloeWeight(uv);
    if (weight <= 0) return 1;
    float mip = log2(3.2 + 1.14 * depth);
    float2 coverage = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, uv, mip).ba;
    float shadow = dot(coverage, float2(0.68, 0.32));
    return 1 - shadow * weight * (0.93 - 0.93 * smoothstep(20.0, 55.0, depth));
}

// Surface, coastal shelf, twilight, abyss and the local kelp basin.
float4 _OceanBiomeExtinction[5];
float4 _OceanBiomeScattering[5];
float4 _OceanBiomeEmission[5];

float SunlitLayer(float depth)
{
    return 1 - smoothstep(36, 78, depth);
}

// The eastern beds grow at X 28..62, Z -24..55. Blend through the clear
// water beyond their edges, not at an arbitrary distance from the camera.
float KelpBasin(float3 p)
{
    float2 fade = 1 - smoothstep(float2(17,40), float2(36,65), abs(p.xz - float2(45,16)));
    return fade.x * fade.y * SunlitLayer(_OceanWaterLevel - p.y);
}

#include "EuropaMarineAir.hlsl"

float3 OceanSky(float3 dir, float sunDisk = 1.0)
{
    float h = saturate(dir.y);
    float facing = saturate(dot(dir, _OceanFogSunParams.xyz));
    // Ease the horizon into the blue dome. A bare sqrt has infinite slope at
    // zero elevation, which draws a line across the low marine haze.
    float elevation = h * h * rsqrt(.01 + .99 * h * h * h);
    float3 sky = lerp(float3(0.39,0.55,0.77), float3(0.055,0.14,0.36), elevation);
    float3 sun = _OceanFogLightColor.rgb;
    return sky + sun * (0.16 * pow(facing, 5.0) + 0.52 * pow(facing, 38.0)
                      + sunDisk * 2.0 * pow(facing, 1600.0));
}

float3 OceanAerial(float3 color, float3 dir, float metres)
{
    // A distant wall must converge to the sky behind it on this exact ray,
    // including the solar halo. Flattening dir.y exposes the wall silhouette.
    return lerp(OceanSky(dir), color, OceanAirTransmission(metres, dir.y * metres));
}

struct OceanMedium
{
    float4 extinction;
    float4 scattering;
    float4 emission;
};

OceanMedium OceanWaterAt(float3 p)
{
    float depth = _OceanWaterLevel - p.y;
    // World-anchored shelf boundary. Crossing it changes water independently of camera depth.
    float shelf = smoothstep(45.0, 210.0, p.x + 48.0 * sin(p.z * 0.014));
    float twilight = smoothstep(18.0, 96.0, depth);
    float abyss = smoothstep(96.0, 235.0, depth);
    float4 w = float4((1.0 - shelf) * (1.0 - twilight), shelf * (1.0 - twilight),
                      twilight * (1.0 - abyss), abyss);
    OceanMedium m;
    m.extinction = _OceanBiomeExtinction[0]*w.x + _OceanBiomeExtinction[1]*w.y + _OceanBiomeExtinction[2]*w.z + _OceanBiomeExtinction[3]*w.w;
    m.scattering = _OceanBiomeScattering[0]*w.x + _OceanBiomeScattering[1]*w.y + _OceanBiomeScattering[2]*w.z + _OceanBiomeScattering[3]*w.w;
    m.emission = _OceanBiomeEmission[0]*w.x + _OceanBiomeEmission[1]*w.y + _OceanBiomeEmission[2]*w.z + _OceanBiomeEmission[3]*w.w;
    float kelp = KelpBasin(p);
    m.extinction = lerp(m.extinction, _OceanBiomeExtinction[4], kelp);
    m.scattering = lerp(m.scattering, _OceanBiomeScattering[4], kelp);
    m.emission = lerp(m.emission, _OceanBiomeEmission[4], kelp);
    return m;
}

float3 OceanSunLoss(float3 extinction)
{
    return extinction * (_OceanFogLightColor.w / max(_OceanFogSunParams.y, 0.0001));
}

float3 OceanDaylight(float depth, float3 extinction)
{
    // Refraction shortens the path to the sun inside the water. Keep the
    // calibrated low-light profile below the photic layer.
    float3 submergedLoss = extinction * (_OceanFogLightColor.w / UnderwaterSun().y);
    return exp(-max(0.0, depth) * lerp(OceanSunLoss(extinction), submergedLoss, SunlitLayer(depth)));
}

float3 OceanCaustic(float3 p, float depth)
{
    float2 projected = SunEntry(p, depth);
    // Keep bilinear taps inside the 256 px frame, including at the tile seam.
    float2 uv = (frac(projected / 2.0) * 255.0 + 0.5) / 256.0;
    float3 a = SAMPLE_TEXTURE2D_LOD(_OceanCaustics, s_linear_clamp_sampler, (uv + _OceanCausticTiles.xy) / 8.0, 0).rgb;
    float3 b = SAMPLE_TEXTURE2D_LOD(_OceanCaustics, s_linear_clamp_sampler, (uv + _OceanCausticTiles.zw) / 8.0, 0).rgb;
    float strength = .1 + .82 * SunlitLayer(depth);
    return lerp(a, b, _OceanCausticBlend) * (1.0 - smoothstep(6.0, 70.0, depth)) * (strength * _OceanOptics.z);
}

float OceanLampIntensity(float3 p)
{
    float3 delta = p - _OceanLamp.xyz;
    float d2 = dot(delta, delta);
    float cone = dot(delta, _OceanLampAxis.xyz) * rsqrt(max(d2, 0.001));
    float falloff = saturate(1.0 - d2 / max(_OceanLamp.w * _OceanLamp.w, 0.001));
    return smoothstep(_OceanLampAxis.w, 1.0, cone) * falloff * falloff / (1.0 + d2 * 0.035);
}

static const float3 OceanLampColor = float3(0.52, 0.83, 1.0);

// Sparse world tiles populated by EuropaReefLightGrid. Each record has a contact
// disk, its tangent plane, and an optional independent point emitter.
StructuredBuffer<float4> _ReefGrid;
float4 _ReefLayout; // inverse tile width, tiles per side, origin XZ

float3 ReefIrradiance(float3 p, float3 n, inout float ao)
{
    int2 tile = int2(floor((p.xz - _ReefLayout.zw) * _ReefLayout.x));
    if (any(tile < 0) || any(tile >= int(_ReefLayout.y))) return 0;
    int2 span = int2(_ReefGrid[tile.y * int(_ReefLayout.y) + tile.x].xy);
    float3 local = 0;
    [loop] for (int j = span.x; j < span.y; j += 4)
    {
        float4 base = _ReefGrid[j];
        float3 d = p - base.xyz;
        float r2 = dot(d,d) / (base.w * base.w);
        if (r2 < 1.0)
        {
            float h = abs(dot(d, _ReefGrid[j+1].xyz));
            float contact = (1.0 - smoothstep(0.04, 1.0, r2)) * saturate(1.0 - h / (0.12 + base.w * 0.25));
            ao *= 1.0 - 0.82 * contact;
        }
        float4 light = _ReefGrid[j+2];
        if (light.w <= 0.0) continue;
        float3 L = light.xyz - p;
        float d2 = dot(L,L);
        float fade = saturate(1.0 - d2 * light.w);
        float nl = saturate(dot(n,L) * rsqrt(max(0.001, d2)));
        local += _ReefGrid[j+3].rgb * ((0.12 + nl) * fade * fade / (1.0 + 0.35 * d2));
    }
    return local;
}

float OceanHighlight(float3 n, float3 L, float3 V, float roughness)
{
    float nh = saturate(dot(n, SafeNormalize(L + V)));
    float power = lerp(110.0, 5.0, roughness);
    return (0.012 + 0.0015 * power) * pow(nh, power) * saturate(dot(n, L));
}

// Dielectric interface under water. Broaden very sharp lobes to the angular
// footprint of the light and use correlated Smith visibility at grazing angles.
float MarineHighlight(float3 N, float3 L, float3 V, float roughness)
{
    float3 H = SafeNormalize(L + V);
    float nl = saturate(dot(N,L)), nv = saturate(dot(N,V));
    float nh = saturate(dot(N,H));
    float a2 = max(0.009, roughness * roughness * roughness * roughness);
    float d = 1.0 - nh * nh * (1.0 - a2);
    float visibility = nl * sqrt(nv*nv*(1.0-a2)+a2) + nv * sqrt(nl*nl*(1.0-a2)+a2);
    float fresnel = 0.018 + 0.982 * pow(1.0 - saturate(dot(V,H)), 5.0);
    return min(2.0, nl * fresnel * a2 / (2.0 * d*d * max(0.001, visibility)));
}

// Opaque passes supply material normals and shade once, before the color pyramid.
// Emission escapes surface lighting, but travels through water just like reflected light.
float3 OceanShadeSurface(float3 albedo, float3 emission, float3 p, float3 normal, float roughness, float ao,
                         float skyVisibility = 1.0, bool marine = false, float transmission = 0.0, float sheen = 0.0,
                         bool reefLighting = true)
{
    float depth = max(0.0, _OceanWaterLevel - p.y);
    float3 sun = UnderwaterSun();
    float3 view = SafeNormalize(GetAbsolutePositionWS(GetCurrentViewPosition()) - p);
    OceanMedium water = OceanWaterAt(p);
    float3 daylight = OceanDaylight(depth, water.extinction.rgb);
    float photic = SunlitLayer(depth);
    // The sky model stores sun radiance; these materials consume irradiance.
    // Calibrate at the same exposure as the water pass. Only the direct term
    // sees the hard ice shadow; diffuse skylight also enters from the sides.
    // Account for the overhead canopy, strongest down near the roots.
    float cover = KelpBasin(p) * smoothstep(6, 29, depth);
    float energy = _OceanOptics.w * water.scattering.a * .045 * (1 - .51 * cover);
    float3 directTint = _OceanFogLightColor.rgb * float3(1.79,1.27,.97);
    float sunVisibility = ShelfSunVisibility(p, depth);
    float3 sky = daylight * IceSunlight(p) * sunVisibility * lerp(1, energy * directTint, photic);
    float nl = saturate(dot(normal, sun));
    float3 direct = sky * lerp(.27 - .13 * photic, 1, nl);
    if (depth > 0 && depth < 70 && nl > 0 && _OceanOptics.z > 0)
        direct += sky * OceanCaustic(p, depth) * nl;
    float3 ambient = float3(0.033,0.067,0.19) * exp(-depth * 0.0014)
                   * (0.19 + 0.81 * saturate(normal.y * 0.62 + 0.38));
    float hemisphere = .38 + .62 * saturate(.5 + .5 * normal.y);
    float3 diffuseSky = float3(.078,.19,.24) * daylight * (photic * energy * hemisphere * water.emission.a);
    diffuseSky *= lerp(float3(.46,.69,.86), 1, sunVisibility);
    ambient += diffuseSky;
    // Broad reflection of the blue upper hemisphere on wet, grazing facets.
    float grazing = 1.0 - saturate(dot(normal, view));
    float reflectedSky = saturate(reflect(-view, normal).y * 0.8 + 0.34);
    float3 skylight = ambient * reflectedSky * (0.018 + 0.46 * grazing * grazing * grazing)
                    * (1.0 - 0.65 * roughness);
    float3 local = reefLighting ? ReefIrradiance(p, normal, ao) : 0;
    float3 L = SafeNormalize(_OceanLamp.xyz - p);
    float3 lamp = 3.0 * OceanLampColor * OceanLampIntensity(p);
    if (marine)
    {
        float back = saturate(dot(-normal, sun));
        float scatter = transmission * back * (0.38 + 0.62 * saturate(dot(-view, sun)));
        // Shallow seabed bounce retains pigment in the shade of a fin or leaf.
        float3 bounce = float3(0.092, 0.156, 0.135) * (1.0 - smoothstep(4, 42, depth));
        float3 diffuse = direct + sky * (scatter + 0.13 * (nl - 1.0) + bounce + 0.18 * nl);
        // Thin fronds transmit the overhead field even when the solar disc
        // is occluded. This must modulate pigment, not turn leaves emissive.
        diffuse += (sky * scatter * .42 + diffuseSky * transmission * .54) * photic;
        float3 rim = (sky * 0.45 + ambient) * reflectedSky * grazing * grazing * sheen;
        float3 reflection = sky * MarineHighlight(normal, sun, view, roughness) + skylight + rim;
        float3 irradiance = (diffuse + ambient) * skyVisibility + local + lamp * saturate(dot(normal,L));
        return emission + ao * (albedo * irradiance + reflection * skyVisibility
                              + lamp * MarineHighlight(normal, L, view, roughness));
    }
    float3 spec = ((sky + ambient) * OceanHighlight(normal, sun, view, roughness) + skylight) * skyVisibility
                + lamp * OceanHighlight(normal, L, view, roughness);
    return emission + ao * (albedo * ((direct + ambient) * skyVisibility + local + lamp * saturate(dot(normal,L))) + spec);
}

// Integrate only inside the lamp's bounding sphere, stopping at the first opaque hit.
float3 OceanBeam(float3 start, float3 dir, float lengthInWater, float3 extinction)
{
    float3 delta = _OceanLamp.xyz - start;
    float centre = dot(delta, dir);
    float r2 = _OceanLamp.w * _OceanLamp.w - dot(delta, delta) + centre * centre;
    if (_OceanLamp.w <= 0.0 || r2 <= 0.0) return 0.0;
    float radius = sqrt(r2);
    float begin = max(0.0, centre - radius);
    float end = min(lengthInWater, centre + radius);
    // A broadside ray can cross only centimetres of the cone at its apex. Clip the
    // interval to the cone walls so evenly spaced samples don't skip the light source.
    float along = dot(dir, _OceanLampAxis.xyz);
    float axial = dot(delta, _OceanLampAxis.xyz);
    float cos2 = _OceanLampAxis.w * _OceanLampAxis.w;
    float a = cos2 - along * along;
    if (a > 0.0001)
    {
        float b = cos2 * centre - axial * along;
        float c = cos2 * dot(delta, delta) - axial * axial;
        float discriminant = b * b - a * c;
        if (discriminant <= 0.0) return 0.0;
        float halfWidth = sqrt(discriminant);
        begin = max(begin, (b - halfWidth) / a);
        end = min(end, (b + halfWidth) / a);
    }
    if (end <= begin || max(begin * along, end * along) <= axial) return 0.0;
    float ds = (end - begin) / 8.0;
    float light = 0.0;
    [unroll] for (int i = 0; i < 8; i++)
        light += OceanLampIntensity(start + dir * (begin + (i + 0.5) * ds));
    // Scattering back towards the pilot is far weaker than a side view of the
    // same beam. Otherwise the cone paints a grey disc over the lit rock.
    float scatter = lerp(0.00035, 0.022, 1.0 - smoothstep(0.0, 0.85, along));
    return OceanLampColor * (scatter * light * ds) * exp(-extinction * (begin + end) * 0.5);
}

// Integrate a homogeneous water interval with sunlight attenuated on both
// paths. Factoring by the brighter endpoint keeps both exponentials bounded.
float3 OceanWaterRay(float3 color, float3 start, float3 dir, float metres)
{
    if (metres <= 0.0) return color;
    float height = GetAbsolutePositionWS(GetCurrentViewPosition()).y - _OceanWaterLevel;
    // The denser aerial column starts above the waterline. Do not lose
    // shallow-water scattering while the eye is still submerged.
    float scale = lerp(1.0, 10.0, smoothstep(0, 2, height));
    // Sample in optical metres. From the air, the denser water shortens
    // both the clear interval and the distance at which we sample the column.
    float clear = OceanWaterAt(start).extinction.w;
    float photic = SunlitLayer(_OceanWaterLevel - start.y) * (1 - smoothstep(0, 1, scale - 1));
    // A long ray used to skip the entire kelp bed and pick up the offshore
    // colour. In shallow water sample the first illuminated stretch instead.
    float reach = lerp((clear + 50.0) / scale, min(.5 * metres, 12), photic);
    float3 samplePoint = start + dir * min(metres, reach);
    OceanMedium m = OceanWaterAt(samplePoint);
    // Begin shallow in-scattering inside the foreground, not behind the
    // entire reef. Limit this change to submerged, sunlit camera rays.
    float nearDistance = m.extinction.w * lerp(1, .025, photic) / scale;
    float3 extinction = max(1e-6, m.extinction.rgb * scale);
    float3 beam = 0;
    [branch] if (_OceanLamp.w > 0)
        beam = OceanBeam(start, dir, metres, extinction);
    float lengthFog = metres - nearDistance;
    // Ease in the first metres without a sharp clear-water boundary.
    float transition = clamp(lengthFog, 0, 12);
    float clearOffset = photic * transition * (1 - .5 * transition / 12.0);
    nearDistance += clearOffset;
    lengthFog -= clearOffset;
    // Even in the clear interval, light from a submerged receiver loses
    // colour along its path. Scattered light starts only beyond this interval.
    float receiverDepth = max(0, _OceanWaterLevel - start.y - dir.y * metres);
    float cast = 0.1 * min(metres, nearDistance) + 0.0002 * receiverDepth * receiverDepth;
    color *= exp(-extinction * cast);
    if (lengthFog <= 0) return color + beam;

    float g = _OceanFogSunParams.w;
    float mu = dot(dir, -_OceanFogSunParams.xyz);
    float phase = (1.0 - g*g) / (4.0 * PI) * pow(max(0.001, 1.0 + g*g - 2.0*g*mu), -1.5);
    float3 light = _OceanFogLightColor.rgb * _OceanOptics.w + _OceanFogAmbientColor;
    // Skylight scattered into the view is not all shadowed by the ice above
    // the eye. Filter the broad white scattering of the kelp profile towards
    // turquoise and keep the warm light on nearby surfaces.
    float kelp = KelpBasin(samplePoint) * photic;
    float3 tint = lerp(float3(1,1.63,1.2), float3(.046,.87,.57), kelp);
    // Less light penetrates the canopy along low rays. Keep overhead water
    // luminous without filling every gap between stems with a bright veil.
    tint *= lerp(1, .44 + .76 * smoothstep(-.35,.55,dir.y), kelp);
    float3 scatter = m.scattering.rgb * lerp(1, tint, photic);
    // Use the sun direction in water for the bright lobe below the surface.
    // Test ice along the ray rather than darkening the entire field of view
    // as the camera passes under a floe.
    float visibility = IceSunlight(start);
    [branch] if (photic > 0)
    {
        float alignment = saturate(dot(dir, UnderwaterSun()));
        float forward = alignment * alignment;
        float shaft = IceSunlight(samplePoint);
        visibility = lerp(visibility, .42 + shaft * (.61 + .72 * forward * forward), photic);
    }
    float3 source = light * (phase * m.scattering.a * scale * visibility) * scatter;
    float3 loss = OceanSunLoss(extinction);
    float d0 = max(0, _OceanWaterLevel - start.y - dir.y * nearDistance);
    float d1 = max(0, _OceanWaterLevel - start.y - dir.y * metres);
    float3 opticalDepth = extinction * lengthFog;
    float3 a = loss * d0;
    float3 b = opticalDepth + loss * d1;
    float3 delta = max(abs(b - a), 0.0001);
    float3 integral = exp(-min(a, b)) * (1 - exp(-delta)) * lengthFog / delta;
    float3 trans = exp(-opticalDepth);
    float3 ambient = _OceanFogAmbientColor * float3(0.04, 0.10, 0.45) * m.emission.a;
    ambient *= smoothstep(-0.85, 0.75, dir.y) * exp(-0.0014 * d0);
    return trans * color + source * integral + (m.emission.rgb / extinction + ambient) * (1 - trans) + beam;
}

float3 EuropaOceanFog(float3 color, float3 dir, float distanceToHit, float3 eye)
{
    float height = eye.y - _OceanWaterLevel;
    // Match the sky pass at exactly sea level. A ray looking up there
    // travels entirely through air, not through two zero length segments.
    if (height >= 0)
    {
        if (dir.y >= 0 || height + dir.y * distanceToHit >= 0)
            return OceanAerial(color, dir, distanceToHit);
        float entry = -height / dir.y;
        color = OceanWaterRay(color, eye + dir * entry, dir, distanceToHit - entry);
        return OceanAerial(color, dir, entry);
    }

    // A trough can expose the distant shore while the eye is slightly
    // below the mean plane. Attenuate the far air segment before the water.
    if (height + dir.y * distanceToHit > 0)
    {
        float exitDist = -height / dir.y;
        color = OceanAerial(color, dir, distanceToHit - exitDist);
        distanceToHit = exitDist;
    }
    return OceanWaterRay(color, eye, dir, distanceToHit);
}
#endif
