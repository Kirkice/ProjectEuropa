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
uniform 	float _DstTextureSize;
in  vec4 in_POSITION0;
in  vec2 in_TEXCOORD0;
out vec3 vs_TEXCOORD0;
out vec2 vs_TEXCOORD1;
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
    u_xlat0.xy = in_TEXCOORD0.xy * vec2(_DstTextureSize);
    vs_TEXCOORD0.z = u_xlat0.y * _DstTextureSize;
    vs_TEXCOORD0.xy = u_xlat0.xy;
    vs_TEXCOORD1.xy = in_TEXCOORD0.xy;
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
uniform 	float _DstTextureSize;
uniform 	float _SrcTextureSize;
uniform 	float _InvDstTextureSize;
UNITY_LOCATION(0) uniform  sampler2D _MainTex;
in  vec3 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
vec4 u_xlat0;
float u_xlat1;
vec4 u_xlat2;
vec2 u_xlat3;
bool u_xlatb3;
float u_xlat9;
void main()
{
    u_xlat0.x = vs_TEXCOORD0.z / _DstTextureSize;
    u_xlatb3 = u_xlat0.x>=(-u_xlat0.x);
    u_xlat0.x = fract(abs(u_xlat0.x));
    u_xlat0.x = (u_xlatb3) ? u_xlat0.x : (-u_xlat0.x);
    u_xlat0.z = u_xlat0.x * _DstTextureSize;
    u_xlat9 = floor(vs_TEXCOORD0.y);
    u_xlat0.y = u_xlat9 + 0.5;
    u_xlat0.x = vs_TEXCOORD0.x;
    u_xlat0.xyz = u_xlat0.xyz * vec3(vec3(_InvDstTextureSize, _InvDstTextureSize, _InvDstTextureSize));
    u_xlat0.xyz = clamp(u_xlat0.xyz, 0.0, 1.0);
    u_xlat3.x = u_xlat0.y * _SrcTextureSize + -0.5;
    u_xlat1 = fract(u_xlat3.x);
    u_xlat3.x = u_xlat3.x + (-u_xlat1);
    u_xlat3.x = u_xlat3.x + u_xlat0.z;
    u_xlat2.y = float(1.0) / _SrcTextureSize;
    u_xlat0.w = u_xlat3.x * u_xlat2.y;
    u_xlat2.x = 0.0;
    u_xlat3.xy = u_xlat0.xw + u_xlat2.xy;
    u_xlat2 = textureLod(_MainTex, u_xlat0.xw, 0.0);
    u_xlat0 = textureLod(_MainTex, u_xlat3.xy, 0.0);
    u_xlat0 = (-u_xlat2) + u_xlat0;
    SV_Target0 = vec4(u_xlat1) * u_xlat0 + u_xlat2;
    return;
}

#endif
