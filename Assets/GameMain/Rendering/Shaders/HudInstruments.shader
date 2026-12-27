Shader "Europa/UI/Instruments"
{
    Properties { [PerRendererData] _MainTex ("Sprite", 2D) = "white" {} }
    SubShader
    {
        Tags { "Queue"="Transparent" "RenderType"="Transparent" "IgnoreProjector"="True" }
        Cull Off ZWrite Off ZTest [unity_GUIZTestMode]
        Blend One OneMinusSrcAlpha
        ColorMask RGB
        Pass
        {
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "UnityCG.cginc"
            #include "VisorSymbols.hlsl"

            struct Vertex
            {
                float4 position : POSITION;
                float4 color : COLOR;
                float2 uv : TEXCOORD0;
                float4 spec : TEXCOORD1;
                float4 baseAndTrail : TEXCOORD2;
            };
            struct Varying
            {
                float4 position : SV_POSITION;
                float4 color : COLOR;
                float2 p : TEXCOORD0;
                float4 spec : TEXCOORD1;
                float4 baseAndTrail : TEXCOORD2;
            };
            Varying Vert(Vertex v)
            {
                Varying o;
                o.position = UnityObjectToClipPos(v.position);
                o.color = v.color;
                o.p = (v.uv - .5) * v.spec.xy;
                o.spec = v.spec;
                o.baseAndTrail = v.baseAndTrail;
                #ifndef UNITY_COLORSPACE_GAMMA
                    o.baseAndTrail.rgb = GammaToLinearSpace(v.baseAndTrail.rgb);
                #endif
                return o;
            }

            float Cover(float d, float px) { return saturate(.5 - d / px); }
            void Over(inout float4 dst, float3 rgb, float alpha)
            {
                dst = lerp(dst, float4(rgb, 1), saturate(alpha));
            }

            // Recessed glass lens. Keep its cool reflections separate from the warning colour.
            float4 Glass(float2 p, float radius, float3 base, float px)
            {
                float r = length(p);
                float2 uv = p / radius;
                float4 lens = 0;
                Over(lens, base * .3, .55 * (1 - smoothstep(.82, 1.28, length(uv + float2(0, .06)))));
                float rim = exp2(-.32 * abs(r - radius));
                float sky = saturate(.5 + .5 * uv.y);
                float3 glass = base * (.72 + 1.8 * sky) + float3(.01, .15, .28) * rim;
                float reflection = smoothstep(.25, .3, uv.y + .23 * uv.x * uv.x - .12 * uv.x);
                glass += float3(.016, .043, .065) * reflection * sky;
                Over(lens, glass, .89 * Cover(r - radius, px));
                Over(lens, float3(.38, .84, 1), Cover(abs(r - radius) - .8, px) * (.24 + .6 * sky));
                return lens;
            }

            float4 Dial(Varying i, int kind, float px)
            {
                float2 p = i.p;
                float3 ink = i.color.rgb;
                float r = length(p);
                float a = atan2(p.x, p.y + 1e-5) / 5.3058 + .5;
                float4 dial = Glass(p, 73, i.baseAndTrail.rgb, px);
                float segment = abs(frac(a * 10) - .5);
                float arc = abs(a - .5) * 335 - 167.5;
                float gap = (segment - .455) * 33.5;
                float band = abs(r - 62) - 6;
                float d = max(max(gap, arc), band);
                float track = Cover(d, px);
                float fill = Cover((a - i.spec.w) * 335, px);
                float after = Cover((a - i.baseAndTrail.w) * 335, px);
                float pulse = .5 + .5 * sin(_Time.y * 3.4);
                float3 energy = lerp(ink * .54, ink, saturate((r - 56) / 8));
                energy = lerp(energy, 1, .24 * smoothstep(65, 68, r));
                Over(dial, float3(.08,.21,.32), track * .88);
                Over(dial, ink, track * after * .44);
                Over(dial, energy, track * fill);
                dial.rgb += ink * exp2(-.21 * abs(r - 62)) * fill * Cover(arc, px) * (.17 + .14 * pulse);
                float lineD = max(abs(r - 50) - .85, arc);
                Over(dial, float3(.48,.89,1), Cover(lineD, px) * .42);
                // The pulse and thermometer give the same gauge a distinct identity at boot and during EVA.
                float icon = InstrumentSymbol(p - float2(0, 25), kind);
                Over(dial, lerp(ink, 1, .2), Cover(icon, px));
                float2 dots = float2(min(abs(p.x), abs(abs(p.x) - 10)), p.y + 62);
                Over(dial, ink, Cover(length(dots) - 2.5, px) * (abs(p.x) < 5 ? 1 : .46));
                return dial;
            }

            float4 Locator(float2 p, float3 ink, float3 base, float px)
            {
                float4 marker = Glass(p, 26, base, px);
                float r = length(p);
                float phase = frac(_Time.y * .65);
                float waves = max(abs(r - 33 - 16 * phase) - 1.7, abs(p.y) - .52 * abs(p.x));
                Over(marker, ink, Cover(waves, px) * (.5 - .5 * cos(6.283185 * phase)));
                Over(marker, ink, Cover(abs(r - 26) - 2.2, px));
                Over(marker, lerp(ink, 1, .62), Cover(Rover(p), px));
                return marker;
            }

            float4 Action(Varying i, int kind, float px)
            {
                float2 p = i.p;
                float3 ink = i.color.rgb;
                float3 base = i.baseAndTrail.rgb;
                float halfKey = .5 * i.spec.x * i.spec.w;
                float2 q = p - float2(0, 8);
                float4 icon = Glass(q, 33, base, px);
                float accent = max(abs(length(q) - 33) - 2, abs(q.x) - 18);
                Over(icon, ink, Cover(accent, px));
                Over(icon, lerp(ink, 1, .72), Cover(ActionSymbol(q, kind), px));
                if (halfKey > 0)
                {
                    float key = Box(p + float2(0, 28), float2(halfKey, 14), 14);
                    Over(icon, base * .32, Cover(key - 3, px) * .73);
                    Over(icon, base * 2.1, Cover(key, px));
                    Over(icon, ink, Cover(abs(key) - 1.4, px));
                }
                return icon;
            }

            float4 Frag(Varying i) : SV_Target
            {
                float2 p = i.p;
                float px = max(.01, length(ddx(p)));
                float3 ink = i.color.rgb;
                float3 base = i.baseAndTrail.rgb;
                int kind = (int)round(i.spec.z);
                float4 result = 0;
                if (kind == READOUT_SHADE || kind == BEACON_SHADE)
                {
                    // A feathered contrast falloff, not an opaque backing behind the labels.
                    float2 uv = p / (.5 * i.spec.xy);
                    if (kind == BEACON_SHADE) uv.y = (uv.y + .42) * 1.65;
                    Over(result, base * .4, .83 * (1 - smoothstep(.26, 1, dot(uv, uv))));
                }
                else if (kind == THERMAL || kind == SYSTEM_DIAL) result = Dial(i, kind, px);
                else if (kind == LOCATOR) result = Locator(p, ink, base, px);
                else if (kind == ARROW)
                {
                    float d = Chevron(p);
                    Over(result, base, Cover(d - 2, px));
                    Over(result, ink, Cover(d, px));
                }
                else result = Action(i, kind, px);
                return result * i.color.a;
            }
            ENDHLSL
        }
    }
}
