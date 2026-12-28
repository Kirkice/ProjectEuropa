#ifdef VERTEX
#version 150
#extension GL_ARB_explicit_attrib_location : require
#ifdef GL_ARB_shader_bit_encoding
#extension GL_ARB_shader_bit_encoding : enable
#endif

in  vec4 in_POSITION0;
out vec2 vs_TEXCOORD0;
float u_xlat0;
void main()
{
    gl_Position = in_POSITION0;
    u_xlat0 = (-in_POSITION0.y) * 0.5 + 0.5;
    vs_TEXCOORD0.y = (-u_xlat0) + 1.0;
    vs_TEXCOORD0.x = in_POSITION0.x * 0.5 + 0.5;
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
uniform 	vec3 _Fraction;
uniform 	vec3 _DisplacementLoadScale;
uniform 	vec3 _DisplacementLoadOffset;
UNITY_LOCATION(0) uniform  sampler2D _Frame1Tex;
UNITY_LOCATION(1) uniform  sampler2D _Frame2Tex;
in  vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
vec4 u_xlat0;
vec4 u_xlat1;
void main()
{
    u_xlat0 = texture(_Frame2Tex, vs_TEXCOORD0.xy);
    u_xlat0.y = dot(u_xlat0.yw, vec2(1.0, 0.00392156886));
    u_xlat0.xyz = _DisplacementLoadScale.xyz * u_xlat0.xyz + _DisplacementLoadOffset.xyz;
    u_xlat1 = texture(_Frame1Tex, vs_TEXCOORD0.xy);
    u_xlat1.y = dot(u_xlat1.yw, vec2(1.0, 0.00392156886));
    u_xlat1.xyz = _DisplacementLoadScale.xyz * u_xlat1.xyz + _DisplacementLoadOffset.xyz;
    u_xlat0.xyz = u_xlat0.xyz + (-u_xlat1.xyz);
    SV_Target0.xyz = _Fraction.xxx * u_xlat0.xyz + u_xlat1.xyz;
    SV_Target0.w = 0.0;
    return;
}

#endif
