#ifndef SUBNAUTICA_WATER_COMMON_INCLUDED
#define SUBNAUTICA_WATER_COMMON_INCLUDED

// All lighting here and in the Sea custom pass is in camera pre-exposed linear RGB.
float _OceanWaterLevel;
float4 _OceanFogSunParams;    // direction to sun, anisotropy
float4 _OceanFogLightColor;   // direct light, absorption on the incoming path
float3 _OceanFogAmbientColor;
float _OceanShaftStrength;
float4 _OceanLamp;            // world origin, range (zero when off)
float4 _OceanLampAxis;        // world direction, cosine of outer angle
float4 _OceanCausticTiles;    // two tiles in the 8x8 atlas
float _OceanCausticBlend;
TEXTURE2D(_OceanCaustics);

// Camera-local ice field in absolute XZ. The mip chain widens the penumbra
// with depth. Project along the refracted sun ray, not the camera ray.
float4 _FloeField; // centre XZ, inverse width (0 when inactive), wave time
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

float IceSunlight(float3 p)
{
    float depth = max(_OceanWaterLevel - p.y, 0.0);
    if (_FloeField.z == 0 || depth > 55.0) return 1;
    float2 bend = _OceanFogSunParams.xz / 1.333;
    float2 uv = FloeUV(p.xz + bend * (depth * rsqrt(1.0 - dot(bend, bend))));
    float weight = FloeWeight(uv);
    if (weight <= 0) return 1;
    float mip = log2(3.2 + 1.14 * depth);
    float2 coverage = SAMPLE_TEXTURE2D_LOD(_FloeHeights, s_linear_clamp_sampler, uv, mip).ba;
    float shadow = dot(coverage, float2(0.68, 0.32));
    return 1 - shadow * weight * (0.93 - 0.93 * smoothstep(20.0, 55.0, depth));
}

// Surface, coastal shelf, twilight and abyss. Pack each optical coefficient with its scale.
float4 _OceanExtinction[4];
float4 _OceanScattering[4];
float4 _OceanEmission[4];

float3 OceanSky(float3 dir)
{
    float h = saturate(dir.y);
    float facing = saturate(dot(dir, _OceanFogSunParams.xyz));
    float3 sky = lerp(float3(0.39,0.55,0.77), float3(0.055,0.14,0.36), sqrt(h));
    float3 sun = _OceanFogLightColor.rgb * 0.033;
    return sky + sun * (0.16 * pow(facing, 5.0) + 0.52 * pow(facing, 38.0)
                      + 2.0 * pow(facing, 1600.0));
}

float3 OceanAerial(float3 color, float3 dir, float metres)
{
    float3 horizon = OceanSky(normalize(float3(dir.x, 0.001, dir.z)));
    return lerp(horizon, color, exp(-0.009 * metres));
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
    m.extinction = _OceanExtinction[0]*w.x + _OceanExtinction[1]*w.y + _OceanExtinction[2]*w.z + _OceanExtinction[3]*w.w;
    m.scattering = _OceanScattering[0]*w.x + _OceanScattering[1]*w.y + _OceanScattering[2]*w.z + _OceanScattering[3]*w.w;
    m.emission = _OceanEmission[0]*w.x + _OceanEmission[1]*w.y + _OceanEmission[2]*w.z + _OceanEmission[3]*w.w;
    // Open water has no self-lit haze at depth. Local lights are integrated separately.
    m.emission.rgb *= 1.0 - smoothstep(12.0, 115.0, depth);
    return m;
}

float3 OceanDaylight(float depth, float3 extinction)
{
    float path = max(0.0, depth) / max(_OceanFogSunParams.y, 0.25);
    // Spectral loss along the incoming sunlight path, independent of camera distance.
    return exp(-path * (extinction * _OceanFogLightColor.w + float3(0.024,0.010,0.0045)));
}

float3 OceanCaustic(float3 p)
{
    float3 sun = _OceanFogSunParams.xyz;
    float2 projected = p.xz + sun.xz * ((_OceanWaterLevel - p.y) / max(sun.y, 0.25));
    float2 uv = (frac(projected / 6.0) * 255.0 + 0.5) / 256.0;
    float3 a = SAMPLE_TEXTURE2D_LOD(_OceanCaustics, s_linear_clamp_sampler, (uv + _OceanCausticTiles.xy) / 8.0, 0).rgb;
    float3 b = SAMPLE_TEXTURE2D_LOD(_OceanCaustics, s_linear_clamp_sampler, (uv + _OceanCausticTiles.zw) / 8.0, 0).rgb;
    return lerp(a, b, _OceanCausticBlend);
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

// Opaque passes supply material normals and shade once, before the color pyramid.
// Emission escapes surface lighting, but travels through water just like reflected light.
float3 OceanShadeSurface(float3 albedo, float3 emission, float3 p, float3 normal, float roughness, float ao, float skyVisibility = 1.0)
{
    float depth = max(0.0, _OceanWaterLevel - p.y);
    float3 sun = _OceanFogSunParams.xyz;
    float3 view = SafeNormalize(GetAbsolutePositionWS(GetCurrentViewPosition()) - p);
    float3 sky = OceanDaylight(depth, OceanWaterAt(p).extinction.rgb) * IceSunlight(p);
    float nl = saturate(dot(normal, sun));
    float3 direct = sky * (0.27 + 0.73 * nl);
    if (depth > 0.0 && depth < 70.0)
        direct += sky * OceanCaustic(p) * nl * (1.0 - smoothstep(6.0, 70.0, depth)) * 1.8;
    float3 ambient = float3(0.033,0.067,0.19) * exp(-depth * 0.0014)
                   * (0.19 + 0.81 * saturate(normal.y * 0.62 + 0.38));
    // Broad reflection of the blue upper hemisphere on wet, grazing facets.
    float grazing = 1.0 - saturate(dot(normal, view));
    float reflectedSky = saturate(reflect(-view, normal).y * 0.8 + 0.34);
    float3 skylight = ambient * reflectedSky * (0.018 + 0.46 * grazing * grazing * grazing)
                    * (1.0 - 0.65 * roughness);
    float3 local = ReefIrradiance(p, normal, ao);
    float3 L = SafeNormalize(_OceanLamp.xyz - p);
    float3 lamp = 3.0 * OceanLampColor * OceanLampIntensity(p);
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

// Integrate front to back. Bounded segments keep the near water visible on sky rays.
float3 OceanWaterRay(float3 color, float3 start, float3 dir, float metres)
{
    if (metres <= 0.0) return color;
    float3 L = _OceanFogSunParams.xyz;
    float g = _OceanFogSunParams.w;
    float mu = dot(dir, L);
    float phase = (1.0 - g*g) * pow(max(1.0 + g*g - 2.0*g*mu, 0.001), -1.5);
    // Keep the moving caustic atlas on solid receivers. In open water, integrate
    // a broad sun lobe with the same path attenuation as the surrounding light.
    float shaft = _OceanShaftStrength * pow(saturate(mu), 8.0);
    // The open upper hemisphere supplies diffuse light; the trench floor absorbs it.
    float skyView = smoothstep(-0.68, 0.82, dir.y);
    float verticalLight = 0.055 + 1.85 * skyView;
    float3 trans = 1.0;
    float3 sum = 0.0;
    float from = 0.0;
    float3 nearExtinction = 0.0;
    [unroll] for (int i = 0; i < 3; ++i)
    {
        float to = min(metres, i == 0 ? 32.0 : (i == 1 ? 112.0 : 560.0));
        if (to > from)
        {
            float3 p = start + dir * ((from + to) * 0.5);
            float depth = max(0.0, _OceanWaterLevel - p.y);
            OceanMedium m = OceanWaterAt(p);
            float3 E = max(m.extinction.rgb, 1e-6);
            if (i == 0) nearExtinction = E;
            float ds = to - from;
            // Gentle near-field contrast instead of a hard fog start plane.
            float3 T = exp(-E * ds * lerp(0.48, 1.0, smoothstep(0.0, max(m.extinction.w, 0.001), to)));
            // Weight the shadow towards the visible end of the ray. A shallow
            // diver should see the shadow before the 32 m segment leaves it.
            float visibility = IceSunlight(p);
            if (i == 0 && _FloeField.z > 0 && start.y > _OceanWaterLevel - 32)
                visibility = lerp(visibility, IceSunlight(start + dir * min(3.0, ds * 0.25)), 0.52);
            float3 daylight = OceanDaylight(depth, E) * visibility;
            float sunPhase = phase + shaft * (1.0 - smoothstep(0.0, 95.0, depth));
            float3 sun = _OceanFogLightColor.rgb * (sunPhase * m.scattering.a * 0.055);
            float3 ambient = _OceanFogAmbientColor * saturate(m.emission.a) * skyView;
            // The remaining blue skylight decays even below the last biome transition.
            float3 indirect = float3(0.005,0.015,0.090) * exp(-depth * float3(0.0020,0.0027,0.0014));
            indirect *= verticalLight * saturate(m.emission.a);
            float3 source = m.scattering.rgb * (sun + ambient) * daylight + m.emission.rgb + E * indirect;
            sum += trans * (1.0 - T) * source / E;
            trans *= T;
            from = to;
        }
    }
    [branch] if (_OceanLamp.w > 0.0)
        sum += OceanBeam(start, dir, metres, nearExtinction);
    return color * trans + sum;
}

float3 EuropaOceanFog(float3 color, float3 dir, float distanceToHit, float3 eye)
{
    float height = eye.y - _OceanWaterLevel;
    float crossing = -height / (abs(dir.y) > 1e-6 ? dir.y : 1e-6);
    float entry = height > 0.0 ? (dir.y < 0.0 ? min(crossing, distanceToHit) : distanceToHit) : 0.0;
    float exitDist = height <= 0.0 && dir.y > 0.0 ? min(crossing, distanceToHit) : distanceToHit;
    color = OceanWaterRay(color, eye + dir * entry, dir, exitDist - entry);
    return entry > 0.0 ? OceanAerial(color, dir, entry) : color;
}
#endif
