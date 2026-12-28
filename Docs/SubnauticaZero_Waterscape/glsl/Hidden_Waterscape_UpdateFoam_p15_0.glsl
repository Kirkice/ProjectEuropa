#ifdef VERTEX
#version 150
#extension GL_ARB_explicit_attrib_location : require
#ifdef GL_ARB_shader_bit_encoding
#extension GL_ARB_shader_bit_encoding : enable
#endif

in  vec4 in_POSITION0;
out vec2 vs_TEXCOORD0;
void main()
{
    gl_Position = in_POSITION0;
    vs_TEXCOORD0.x = in_POSITION0.x * 0.5 + 0.5;
    vs_TEXCOORD0.y = (-in_POSITION0.y) * 0.5 + 0.5;
    return;
}

#endif
#ifdef FRAGMENT
#version 150
#extension GL_ARB_explicit_attrib_location : require
#ifdef GL_ARB_shader_bit_encoding
#extension GL_ARB_shader_bit_encoding : enable
#endif

#define HLSLCC_ENABLE_UNIFORM_BUFFERS 1
#if HLSLCC_ENABLE_UNIFORM_BUFFERS
#define UNITY_UNIFORM
#else
#define UNITY_UNIFORM uniform
#endif
#define UNITY_SUPPORTS_UNIFORM_LOCATION 1
#if UNITY_SUPPORTS_UNIFORM_LOCATION
#define UNITY_LOCATION(x) layout(location = x)
#define UNITY_BINDING(x) layout(binding = x, std140)
#else
#define UNITY_LOCATION(x)
#define UNITY_BINDING(x) layout(std140)
#endif
uniform 	float _WaterPatchLength;
uniform 	float _DisplacementTexel;
uniform 	float _FoamDecay;
uniform 	float _FoamRate;
UNITY_LOCATION(0) uniform  sampler2D _MainTex;
in  vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
vec4 u_xlat0;
vec4 u_xlat1;
float u_xlat2;
float u_xlat4;
void main()
{
    u_xlat0.y = _DisplacementTexel;
    u_xlat0.x = 0.0;
    u_xlat0 = u_xlat0.yxxy + vs_TEXCOORD0.xyxy;
    u_xlat1 = texture(_MainTex, u_xlat0.xy);
    u_xlat0 = texture(_MainTex, u_xlat0.zw);
    u_xlat0.x = _WaterPatchLength * _DisplacementTexel;
    u_xlat0.x = u_xlat0.x * 0.00999999978;
    u_xlat4 = u_xlat1.x * 0.00999999978 + u_xlat0.x;
    u_xlat0.x = u_xlat0.y * 0.00999999978 + u_xlat0.x;
    u_xlat1 = texture(_MainTex, vs_TEXCOORD0.xy);
    u_xlat0.y = u_xlat1.x * 0.00999999978 + (-u_xlat4);
    u_xlat0.x = u_xlat1.y * 0.00999999978 + (-u_xlat0.x);
    u_xlat1.xy = abs(u_xlat0.yx);
    u_xlat0.x = dot(u_xlat1.xy, u_xlat1.xy);
    u_xlat0.x = sqrt(u_xlat0.x);
    u_xlat0.x = u_xlat0.x * 11.0;
    u_xlat0.x = min(u_xlat0.x, 1.0);
    u_xlat0.x = u_xlat0.x + -1.0;
    u_xlat2 = u_xlat0.x * 2.0 + 3.0;
    u_xlat0.x = u_xlat0.x * u_xlat0.x;
    u_xlat0.x = u_xlat0.x * u_xlat2;
    u_xlat0.x = log2(u_xlat0.x);
    u_xlat0.x = u_xlat0.x * 10.0;
    u_xlat0.x = exp2(u_xlat0.x);
    SV_Target0.x = u_xlat0.x * _FoamRate;
    SV_Target0.yz = vec2(0.0, 0.0);
    SV_Target0.w = _FoamDecay;
    return;
}

#endif
