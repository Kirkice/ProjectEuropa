#ifndef SUBNAUTICA_WATER_COMMON_INCLUDED
#define SUBNAUTICA_WATER_COMMON_INCLUDED

// All lighting here and in the Sea custom pass is in camera pre-exposed linear RGB.
float _OceanWaterLevel;
float4 _OceanWind; // downwind XZ, ocean clock in seconds, swell amplitude
float4 _OceanFogSunParams;    // direction to sun, anisotropy
float4 _OceanFogLightColor;   // direct light, absorption on the incoming path
float3 _OceanFogAmbientColor;
float _OceanShaftStrength;
float4 _OceanLamp;            // world origin, range (zero when off)
float4 _OceanLampAxis;        // world direction, cosine of outer angle
float4 _OceanOptics; // inverse patch metres, inverse IOR, focus strength, map resolution
TEXTURE2D(_OceanCaustics);
float4 _OceanCausticTiles;
float _OceanCausticBlend;
TEXTURE2D_X(_OceanShafts);
float _OceanShaftsActive;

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

// Both opaque receivers and the transparent underside of the ocean terminate
// the same camera ray. Suppress light leaking across a foreground silhouette.
float3 OceanShafts(float2 uv, float metres)
{
    if (_OceanShaftsActive == 0) return 0;
    float4 beam = SAMPLE_TEXTURE2D_X_LOD(_OceanShafts, s_linear_clamp_sampler, uv * _RTHandleScale.xy, 0);
    float buildup = lerp(0.16, 1.0, smoothstep(0.0, 16.0, metres));
    return beam.rgb * buildup * saturate((metres + 0.05) / max(beam.a, 0.05));
}

// Camera-local ice field in absolute XZ. The mip chain widens the penumbra
// with depth. Project along the refracted sun ray, not the camera ray.
float4 _FloeField; // centre XZ, inverse width (0 when inactive), unused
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

// A cross-sea train at a different wavelength and drift rate breaks the
// displacement atlas's spatial and five-second temporal repetition.
float2 CrossSeaUV(float2 uv)
{
    float2 p = uv * 0.617 - _OceanWind.xy * (0.021 * _OceanWind.z);
    return float2(0.8*p.x - 0.6*p.y, 0.6*p.x + 0.8*p.y);
}

float2 CrossSeaToWorld(float2 v)
{
    return float2(0.8*v.x + 0.6*v.y, -0.6*v.x + 0.8*v.y);
}

float3 OceanChop(TEXTURE2D_PARAM(waves, waveSampler), float2 uv, float range)
{
    float3 primary = SAMPLE_TEXTURE2D_LOD(waves, waveSampler, uv, 0).xyz;
    float3 crossSea = SAMPLE_TEXTURE2D_LOD(waves, waveSampler, CrossSeaUV(uv), 0).xyz;
    crossSea.xz = CrossSeaToWorld(crossSea.xz);
    return (primary * 0.91 + crossSea * 0.42) * (0.01 * saturate((200 - range) / 192));
}

// Deep-water dispersion: omega = sqrt(g * k). Long waves travel independently
// of the short, tiled displacement sequence. Evaluate the same pose on ice.
float3 OceanSwell(float2 xz, float distanceXZ, out float2 slope)
{
    float2 wind = _OceanWind.xy;
    float2 side = float2(wind.y, -wind.x);
    float3 along = float3(1, 0.8660254, 0.9396926);
    float3 across = float3(0, 0.5, -0.3420201);
    float3 k = TWO_PI / float3(96, 43, 13);
    float3 angle = (dot(xz,wind) * along + dot(xz,side) * across) * k
                 - sqrt(9.81 * k) * _OceanWind.z + float3(0.4, 2.7, 1.3);
    float3 s, c;
    sincos(angle, s, c);
    // Fade before the grid's horizon strip and before shorter bands undersample.
    float3 amplitude = _OceanWind.w * float3(0.34, 0.17, 0.075)
                     * (1 - smoothstep(float3(150,110,36), float3(230,205,105), distanceXZ));
    c *= amplitude;
    slope = -wind * dot(c * k, along) - side * dot(c * k, across);
    float2 drift = 0.48 * (wind * dot(c, along) + side * dot(c, across));
    return float3(drift.x, dot(s, amplitude), drift.y);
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

// Surface, coastal shelf, twilight and abyss. Pack each optical coefficient with its scale.
float4 _OceanExtinction[4];
float4 _OceanScattering[4];
float4 _OceanEmission[4];

float3 OceanSky(float3 dir, float sunDisk = 1.0)
{
    float h = saturate(dir.y);
    float facing = saturate(dot(dir, _OceanFogSunParams.xyz));
    float3 sky = lerp(float3(0.39,0.55,0.77), float3(0.055,0.14,0.36), sqrt(h));
    float3 sun = _OceanFogLightColor.rgb * 0.033;
    return sky + sun * (0.16 * pow(facing, 5.0) + 0.52 * pow(facing, 38.0)
                      + sunDisk * 2.0 * pow(facing, 1600.0));
}

float3 OceanAerial(float3 color, float3 dir, float metres)
{
    float3 horizon = OceanSky(normalize(float3(dir.x, 0.001, dir.z)));
    return lerp(horizon, color, exp(-0.0058 * metres));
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

float3 OceanSunLoss(float3 extinction)
{
    return (extinction * _OceanFogLightColor.w + float3(0.024,0.010,0.0045)) / max(UnderwaterSun().y, 0.25);
}

float3 OceanDaylight(float depth, float3 extinction)
{
    return exp(-max(0.0, depth) * OceanSunLoss(extinction));
}

float3 OceanCaustic(float3 p, float depth)
{
    float3 sun = _OceanFogSunParams.xyz;
    float2 projected = p.xz + sun.xz * (depth / max(sun.y, 0.25));
    // Keep bilinear taps inside the 256 px frame, including at the tile seam.
    float2 uv = (frac(projected / 6.0) * 255.0 + 0.5) / 256.0;
    float3 a = SAMPLE_TEXTURE2D_LOD(_OceanCaustics, s_linear_clamp_sampler, (uv + _OceanCausticTiles.xy) / 8.0, 0).rgb;
    float3 b = SAMPLE_TEXTURE2D_LOD(_OceanCaustics, s_linear_clamp_sampler, (uv + _OceanCausticTiles.zw) / 8.0, 0).rgb;
    return lerp(a, b, _OceanCausticBlend) * (1.0 - smoothstep(6.0, 70.0, depth)) * (1.8 * _OceanOptics.z);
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
    float3 sky = OceanDaylight(depth, OceanWaterAt(p).extinction.rgb) * IceSunlight(p);
    float nl = saturate(dot(normal, sun));
    float3 direct = sky * (0.27 + 0.73 * nl);
    if (depth > 0 && depth < 70 && nl > 0 && _OceanOptics.z > 0)
        direct += sky * OceanCaustic(p, depth) * nl;
    float3 ambient = float3(0.033,0.067,0.19) * exp(-depth * 0.0014)
                   * (0.19 + 0.81 * saturate(normal.y * 0.62 + 0.38));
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

// Integrate front to back. Bounded segments keep the near water visible on sky rays.
float3 OceanWaterRay(float3 color, float3 start, float3 dir, float metres)
{
    if (metres <= 0.0) return color;
    float3 L = UnderwaterSun();
    float g = _OceanFogSunParams.w;
    float mu = dot(dir, L);
    float phase = (1.0 - g*g) * pow(max(1.0 + g*g - 2.0*g*mu, 0.001), -1.5);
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
            // Keep the local water clear without changing the optical depth
            // beyond the first segment, including rays crossing the surface.
            float nearDensity = lerp(0.12, 0.48, smoothstep(8.0, 32.0, to));
            float opticalLength = ds * lerp(nearDensity, 1.0, smoothstep(0.0, max(m.extinction.w, 0.001), to));
            float3 T = exp(-E * opticalLength);
            // Weight the shadow towards the visible end of the ray. A shallow
            // diver should see the shadow before the 32 m segment leaves it.
            float visibility = IceSunlight(p);
            if (i == 0 && _FloeField.z > 0 && start.y > _OceanWaterLevel - 32)
                visibility = lerp(visibility, IceSunlight(start + dir * min(3.0, ds * 0.25)), 0.52);
            float3 daylight = OceanDaylight(depth, E) * visibility;
            float3 sun = _OceanFogLightColor.rgb * (phase * m.scattering.a * 0.055);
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
