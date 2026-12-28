#ifdef VERTEX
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
uniform 	vec4 hlslcc_mtx4x4unity_ObjectToWorld[4];
uniform 	vec4 hlslcc_mtx4x4unity_MatrixVP[4];
uniform 	float _TextureSize;
in  vec4 in_POSITION0;
out vec3 vs_TEXCOORD0;
vec4 u_xlat0;
vec4 u_xlat1;
void main()
{
    u_xlat0 = in_POSITION0.yyyy * hlslcc_mtx4x4unity_ObjectToWorld[1];
    u_xlat0 = hlslcc_mtx4x4unity_ObjectToWorld[0] * in_POSITION0.xxxx + u_xlat0;
    u_xlat0 = hlslcc_mtx4x4unity_ObjectToWorld[2] * in_POSITION0.zzzz + u_xlat0;
    u_xlat0 = u_xlat0 + hlslcc_mtx4x4unity_ObjectToWorld[3];
    u_xlat1 = u_xlat0.yyyy * hlslcc_mtx4x4unity_MatrixVP[1];
    u_xlat1 = hlslcc_mtx4x4unity_MatrixVP[0] * u_xlat0.xxxx + u_xlat1;
    u_xlat1 = hlslcc_mtx4x4unity_MatrixVP[2] * u_xlat0.zzzz + u_xlat1;
    gl_Position = hlslcc_mtx4x4unity_MatrixVP[3] * u_xlat0.wwww + u_xlat1;
    u_xlat0.xy = in_POSITION0.xy * vec2(_TextureSize);
    vs_TEXCOORD0.z = u_xlat0.y * _TextureSize;
    vs_TEXCOORD0.xy = u_xlat0.xy;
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
uniform 	float _TextureSize;
uniform 	float _MetersPerPixel;
uniform 	vec4 _Value;
uniform 	vec4 _Value1;
uniform 	vec4 _Value2;
uniform 	vec3 _BoxExtents;
uniform 	vec4 hlslcc_mtx4x4_WorldToLocalMatrix[4];
in  vec3 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
layout(location = 1) out vec4 SV_Target1;
layout(location = 2) out vec4 SV_Target2;
vec4 u_xlat0;
bvec3 u_xlatb0;
vec3 u_xlat1;
bool u_xlatb2;
void main()
{
    u_xlat0.x = vs_TEXCOORD0.z / _TextureSize;
    u_xlatb2 = u_xlat0.x>=(-u_xlat0.x);
    u_xlat0.x = fract(abs(u_xlat0.x));
    u_xlat0.x = (u_xlatb2) ? u_xlat0.x : (-u_xlat0.x);
    u_xlat0.z = u_xlat0.x * _TextureSize;
    u_xlat0.y = floor(vs_TEXCOORD0.y);
    u_xlat0.x = vs_TEXCOORD0.x;
    u_xlat0.xyz = u_xlat0.xyz * vec3(vec3(_MetersPerPixel, _MetersPerPixel, _MetersPerPixel));
    u_xlat1.xyz = u_xlat0.yyy * hlslcc_mtx4x4_WorldToLocalMatrix[1].xyz;
    u_xlat0.xyw = hlslcc_mtx4x4_WorldToLocalMatrix[0].xyz * u_xlat0.xxx + u_xlat1.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4_WorldToLocalMatrix[2].xyz * u_xlat0.zzz + u_xlat0.xyw;
    u_xlat0.xyz = u_xlat0.xyz + hlslcc_mtx4x4_WorldToLocalMatrix[3].xyz;
    u_xlat0.xyz = abs(u_xlat0.xyz) + (-_BoxExtents.xyz);
    u_xlatb0.xyz = lessThan((-u_xlat0.xyzx), vec4(0.0, 0.0, 0.0, 0.0)).xyz;
    u_xlatb0.x = u_xlatb0.y || u_xlatb0.x;
    u_xlatb0.x = u_xlatb0.z || u_xlatb0.x;
    if(((int(u_xlatb0.x) * int(0xffffffffu)))!=0){discard;}
    SV_Target0 = _Value;
    SV_Target1 = _Value1;
    SV_Target2 = _Value2;
    return;
}

#endif
