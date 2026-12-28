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
in  vec4 in_POSITION0;
in  vec2 in_TEXCOORD0;
out vec2 vs_TEXCOORD0;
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
    vs_TEXCOORD0.xy = in_TEXCOORD0.xy;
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
uniform 	vec3 _TextureSize;
uniform 	vec3 _InvTextureSize;
UNITY_LOCATION(0) uniform  sampler2D _MainTex;
in  vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
vec4 u_xlat0;
vec4 u_xlat1;
vec4 u_xlat2;
float u_xlat3;
float u_xlat6;
float u_xlat9;
void main()
{
    u_xlat0.x = _TextureSize.z * _TextureSize.y;
    u_xlat0.x = float(1.0) / u_xlat0.x;
    u_xlat3 = u_xlat0.x + vs_TEXCOORD0.y;
    u_xlat0.x = u_xlat0.x * 2.0 + vs_TEXCOORD0.y;
    u_xlat6 = vs_TEXCOORD0.y * _TextureSize.z;
    u_xlat6 = floor(u_xlat6);
    u_xlat9 = u_xlat6 * _InvTextureSize.z + _InvTextureSize.x;
    u_xlat6 = u_xlat6 * _InvTextureSize.z;
    u_xlat1.y = min(u_xlat9, u_xlat3);
    u_xlat2.y = min(u_xlat9, u_xlat0.x);
    u_xlat1.w = max(u_xlat6, u_xlat1.y);
    u_xlat2.w = max(u_xlat6, u_xlat2.y);
    u_xlat1.xz = vs_TEXCOORD0.xx;
    u_xlat0 = texture(_MainTex, u_xlat1.zw);
    u_xlat1 = texture(_MainTex, u_xlat1.xy);
    u_xlat0 = u_xlat0 + u_xlat1;
    u_xlat0 = u_xlat0 * vec4(0.244770005, 0.244770005, 0.244770005, 0.244770005);
    u_xlat1 = texture(_MainTex, vs_TEXCOORD0.xy);
    u_xlat0 = u_xlat1 * vec4(0.387739986, 0.387739986, 0.387739986, 0.387739986) + u_xlat0;
    u_xlat2.xz = vs_TEXCOORD0.xx;
    u_xlat1 = texture(_MainTex, u_xlat2.xy);
    u_xlat2 = texture(_MainTex, u_xlat2.zw);
    u_xlat1 = u_xlat1 + u_xlat2;
    SV_Target0 = u_xlat1 * vec4(0.0613600016, 0.0613600016, 0.0613600016, 0.0613600016) + u_xlat0;
    return;
}

#endif
