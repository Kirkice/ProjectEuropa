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
in  vec4 in_TEXCOORD0;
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
uniform 	vec4 _Time;
uniform 	float _Amount;
uniform 	float _FlowSpeed;
UNITY_LOCATION(0) uniform  sampler2D _NoiseTexture;
UNITY_LOCATION(1) uniform  sampler2D _MainTex;
in  vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
float u_xlat0;
bool u_xlatb0;
vec4 u_xlat1;
vec4 u_xlat2;
vec4 u_xlat3;
vec4 u_xlat4;
vec3 u_xlat5;
vec2 u_xlat10;
float u_xlat15;
void main()
{
    u_xlat10.x = 0.0;
    u_xlat0 = _Time.y * 0.300000012;
    u_xlat10.y = (-u_xlat0) * _FlowSpeed;
    u_xlat5.xy = (-u_xlat10.xy) + vs_TEXCOORD0.xy;
    u_xlat5.xy = u_xlat5.xy * vec2(1.0, 0.25);
    u_xlat1 = texture(_NoiseTexture, u_xlat5.xy);
    u_xlat2.xz = sin(vec2(u_xlat0));
    u_xlat2.yw = _Time.yy;
    u_xlat2 = u_xlat2 * vec4(0.5, 0.300000012, 0.5, 0.300000012);
    u_xlat5.xy = vs_TEXCOORD0.xy * vec2(0.5, 0.5) + u_xlat2.xy;
    u_xlat5.xy = u_xlat5.xy * vec2(1.0, 0.25);
    u_xlat3 = texture(_NoiseTexture, u_xlat5.xy);
    u_xlat5.x = u_xlat1.w + u_xlat3.w;
    u_xlat10.x = log2(_Amount);
    u_xlat10.x = u_xlat10.x * 20.0;
    u_xlat10.x = exp2(u_xlat10.x);
    u_xlat5.x = u_xlat5.x * _Amount + u_xlat10.x;
    u_xlat5.x = u_xlat5.x + -0.5;
    u_xlat5.x = u_xlat5.x * 5.0;
    u_xlat5.x = clamp(u_xlat5.x, 0.0, 1.0);
    u_xlat15 = u_xlat5.x * u_xlat5.x;
    u_xlat15 = u_xlat15 * u_xlat15;
    u_xlat5.x = u_xlat15 * u_xlat5.x;
    u_xlat1 = vs_TEXCOORD0.xyxy + vec4(0.00100000005, 0.0, 0.0, 0.00100000005);
    u_xlat3.yw = vec2(u_xlat0) * vec2(vec2(_FlowSpeed, _FlowSpeed)) + u_xlat1.yw;
    u_xlat1 = u_xlat1 * vec4(0.5, 0.5, 0.5, 0.5) + u_xlat2;
    u_xlat3.xz = u_xlat1.yw;
    u_xlat2.xy = u_xlat3.xy * vec2(0.25, 0.25);
    u_xlat3.xy = u_xlat3.zw * vec2(0.25, 0.25);
    u_xlat2.z = u_xlat1.x;
    u_xlat3.z = u_xlat1.z;
    u_xlat1 = texture(_NoiseTexture, u_xlat3.zx);
    u_xlat4 = texture(_NoiseTexture, u_xlat2.zx);
    u_xlat2.w = vs_TEXCOORD0.x + 0.00100000005;
    u_xlat2 = texture(_NoiseTexture, u_xlat2.wy);
    u_xlat0 = u_xlat2.w + u_xlat4.w;
    u_xlat0 = u_xlat0 * _Amount + u_xlat10.x;
    u_xlat0 = u_xlat0 + -0.5;
    u_xlat0 = u_xlat0 * 5.0;
    u_xlat0 = clamp(u_xlat0, 0.0, 1.0);
    u_xlat15 = u_xlat0 * u_xlat0;
    u_xlat15 = u_xlat15 * u_xlat15;
    u_xlat1.x = u_xlat0 * u_xlat15 + (-u_xlat5.x);
    u_xlat3.w = vs_TEXCOORD0.x;
    u_xlat2 = texture(_NoiseTexture, u_xlat3.wy);
    u_xlat0 = u_xlat1.w + u_xlat2.w;
    u_xlat0 = u_xlat0 * _Amount + u_xlat10.x;
    u_xlat0 = u_xlat0 + -0.5;
    u_xlat0 = u_xlat0 * 5.0;
    u_xlat0 = clamp(u_xlat0, 0.0, 1.0);
    u_xlat10.x = u_xlat0 * u_xlat0;
    u_xlat10.x = u_xlat10.x * u_xlat10.x;
    u_xlat1.y = u_xlat0 * u_xlat10.x + (-u_xlat5.x);
    u_xlat0 = u_xlat5.x * u_xlat1.y;
    u_xlat5.xy = u_xlat1.xy + vs_TEXCOORD0.xy;
    u_xlat1 = texture(_MainTex, u_xlat5.xy);
    u_xlat5.x = u_xlat0 * 999.999939 + -15.0;
    u_xlatb0 = 0.0150000006<u_xlat0;
    u_xlat5.x = u_xlat5.x * 0.100000001;
    u_xlat5.xyz = u_xlat5.xxx * u_xlat1.xyz;
    SV_Target0.xyz = (bool(u_xlatb0)) ? u_xlat5.xyz : u_xlat1.xyz;
    SV_Target0.w = 1.0;
    return;
}

#endif
