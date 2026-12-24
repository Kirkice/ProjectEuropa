Shader "Europa/EVA visor"
{
    Properties { _MainTex("Pressure seal and lens wear", 2D) = "white" {} }
    SubShader
    {
        Pass
        {
            Cull Off ZWrite Off ZTest Always
            Blend One OneMinusSrcAlpha
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "UnityCG.cginc"
            sampler2D _MainTex;
            float3 _SunVS, _UpVS;
            struct Varyings { float4 position : SV_POSITION; float2 uv : TEXCOORD0; };
            Varyings Vert(float4 pos : POSITION, float2 uv : TEXCOORD0)
            {
                Varyings o;
                o.position = UnityObjectToClipPos(pos);
                o.uv = uv;
                return o;
            }
            float4 Frag(Varyings i) : SV_Target
            {
                float2 p = i.uv*2-1;
                float r2 = dot(p,p);
                clip(r2-.61);
                float r = sqrt(r2);
                float4 seal = tex2D(_MainTex,i.uv);
                // Only the lens transmits light. Enforce coverage independently of
                // compressed texture alpha and allow one antialiased boundary pixel.
                float aa = max(.0001,fwidth(r));
                float opaque = smoothstep(.991-aa,.991+aa,r);
                float3 n = float3(p*.94,sqrt(saturate(1-r2*.8836)));
                float3 ray = reflect(float3(0,0,-1),n);
                float altitude = dot(ray,_UpVS);
                float edge = smoothstep(.79,1,r);
                float ice = (1-smoothstep(-.42,.08,altitude))*.027;
                float horizon = exp2(-abs(altitude)*37)*.046;
                float3 scatter = float3(.45,.72,1)*(ice+horizon);
                float sun = saturate(dot(float3(p,0),_SunVS));
                float sheen = pow(sun,6)*exp2(-abs(r-.97)*51);
                float3 gold = float3(1,.68,.31);
                scatter += gold*(sheen*.25+pow(sun,3)*exp2(-abs(r-.985)*260)*.17);
                float3 glass = seal.rgb*min(seal.a,.27)+scatter*edge;
                // IMGUI composites after tonemapping. Preserve the shadow-side
                // liner detail and let the ice light skim the inner bevel.
                float3 rim = LinearToGammaSpace(seal.rgb)*(.65+.36*saturate(-altitude)+sun*.64);
                float bevel = exp2(-abs(r-1.024)*170);
                rim += float3(.054,.089,.128)*bevel*(.34+saturate(-altitude));
                return float4(lerp(glass,rim,opaque),lerp(min(seal.a,.27),1,opaque));
            }
            ENDHLSL
        }
    }
}
