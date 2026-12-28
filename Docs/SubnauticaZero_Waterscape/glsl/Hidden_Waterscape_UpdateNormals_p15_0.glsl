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

#define UNITY_SUPPORTS_UNIFORM_LOCATION 1
#if UNITY_SUPPORTS_UNIFORM_LOCATION
#define UNITY_LOCATION(x) layout(location = x)
#define UNITY_BINDING(x) layout(binding = x, std140)
#else
#define UNITY_LOCATION(x)
#define UNITY_BINDING(x) layout(std140)
#endif
UNITY_LOCATION(0) uniform  sampler2D _WaterDisplacementMap;
in  vec2 vs_TEXCOORD0;
layout(location = 0) out vec2 SV_Target0;
vec4 u_xlat0;
vec4 u_xlat1;
void main()
{
    u_xlat0 = textureOffset(_WaterDisplacementMap, vs_TEXCOORD0.xy, ivec2(-1, 0));
    u_xlat1 = textureOffset(_WaterDisplacementMap, vs_TEXCOORD0.xy, ivec2(1, 0));
    u_xlat0.x = u_xlat0.y + (-u_xlat1.y);
    SV_Target0.x = u_xlat0.x * 0.5;
    u_xlat0 = textureOffset(_WaterDisplacementMap, vs_TEXCOORD0.xy, ivec2(0, -1));
    u_xlat1 = textureOffset(_WaterDisplacementMap, vs_TEXCOORD0.xy, ivec2(0, 1));
    u_xlat0.x = u_xlat0.y + (-u_xlat1.y);
    SV_Target0.y = u_xlat0.x * 0.5;
    return;
}

#endif
