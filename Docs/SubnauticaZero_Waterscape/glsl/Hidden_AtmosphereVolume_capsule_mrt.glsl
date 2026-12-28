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
uniform 	vec2 _CapsuleRadiusExtent;
uniform 	vec4 hlslcc_mtx4x4_WorldToLocalMatrix[4];
in  vec3 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
layout(location = 1) out vec4 SV_Target1;
layout(location = 2) out vec4 SV_Target2;
vec4 u_xlat0;
bool u_xlatb0;
vec4 u_xlat1;
vec3 u_xlat2;
bool u_xlatb3;
float u_xlat9;
void main()
{
    u_xlat0.x = vs_TEXCOORD0.z / _TextureSize;
    u_xlatb3 = u_xlat0.x>=(-u_xlat0.x);
    u_xlat0.x = fract(abs(u_xlat0.x));
    u_xlat0.x = (u_xlatb3) ? u_xlat0.x : (-u_xlat0.x);
    u_xlat0.z = u_xlat0.x * _TextureSize;
    u_xlat0.y = floor(vs_TEXCOORD0.y);
    u_xlat0.x = vs_TEXCOORD0.x;
    u_xlat0.xyz = u_xlat0.xyz * vec3(vec3(_MetersPerPixel, _MetersPerPixel, _MetersPerPixel));
    u_xlat1.xyz = u_xlat0.yyy * hlslcc_mtx4x4_WorldToLocalMatrix[1].xyz;
    u_xlat0.xyw = hlslcc_mtx4x4_WorldToLocalMatrix[0].xyz * u_xlat0.xxx + u_xlat1.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4_WorldToLocalMatrix[2].xyz * u_xlat0.zzz + u_xlat0.xyw;
    u_xlat0.xyz = u_xlat0.xyz + hlslcc_mtx4x4_WorldToLocalMatrix[3].xyz;
    u_xlat1.y = float(0.0);
    u_xlat1.z = float(0.0);
    u_xlat1.xw = (-_CapsuleRadiusExtent.xy);
    u_xlat0.xyz = u_xlat0.xyz + (-u_xlat1.yzw);
    u_xlat9 = _CapsuleRadiusExtent.y + _CapsuleRadiusExtent.y;
    u_xlat9 = u_xlat0.z / u_xlat9;
    u_xlat9 = clamp(u_xlat9, 0.0, 1.0);
    u_xlat2.x = float(0.0);
    u_xlat2.y = float(0.0);
    u_xlat2.z = _CapsuleRadiusExtent.y * 2.0;
    u_xlat0.xyz = (-u_xlat2.xyz) * vec3(u_xlat9) + u_xlat0.xyz;
    u_xlat0.x = dot(u_xlat0.xyz, u_xlat0.xyz);
    u_xlat0.x = sqrt(u_xlat0.x);
    u_xlat0.x = u_xlat1.x + u_xlat0.x;
    u_xlatb0 = (-u_xlat0.x)<0.0;
    if(((int(u_xlatb0) * int(0xffffffffu)))!=0){discard;}
    SV_Target0 = _Value;
    SV_Target1 = _Value1;
    SV_Target2 = _Value2;
    return;
}

#endif
