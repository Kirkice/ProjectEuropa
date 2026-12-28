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
uniform 	vec3 _WorldSpaceCameraPos;
uniform 	vec4 _ProjectionParams;
uniform 	vec4 _ScreenParams;
uniform 	vec4 hlslcc_mtx4x4unity_ObjectToWorld[4];
uniform 	vec4 hlslcc_mtx4x4unity_WorldToObject[4];
uniform 	vec4 unity_WorldTransformParams;
uniform 	vec4 hlslcc_mtx4x4unity_MatrixVP[4];
uniform 	vec2 _UVmultiplier;
in  vec4 in_POSITION0;
in  vec4 in_TANGENT0;
in  vec3 in_NORMAL0;
in  vec4 in_TEXCOORD0;
out vec4 vs_TEXCOORD0;
out vec4 vs_TEXCOORD1;
out vec4 vs_TEXCOORD2;
out vec4 vs_TEXCOORD3;
out vec4 vs_TEXCOORD4;
out vec3 vs_TEXCOORD5;
out vec3 vs_TEXCOORD6;
out vec3 vs_TEXCOORD7;
vec4 u_xlat0;
vec4 u_xlat1;
vec4 u_xlat2;
vec3 u_xlat3;
vec3 u_xlat4;
vec2 u_xlat10;
float u_xlat15;
float u_xlat17;
void main()
{
    u_xlat0.xyz = in_NORMAL0.xyz * vec3(0.000199999995, 0.000199999995, 0.000199999995) + in_POSITION0.xyz;
    u_xlat1 = u_xlat0.yyyy * hlslcc_mtx4x4unity_ObjectToWorld[1];
    u_xlat1 = hlslcc_mtx4x4unity_ObjectToWorld[0] * u_xlat0.xxxx + u_xlat1;
    u_xlat0 = hlslcc_mtx4x4unity_ObjectToWorld[2] * u_xlat0.zzzz + u_xlat1;
    u_xlat1 = u_xlat0 + hlslcc_mtx4x4unity_ObjectToWorld[3];
    u_xlat0.xyz = hlslcc_mtx4x4unity_ObjectToWorld[3].xyz * in_POSITION0.www + u_xlat0.xyz;
    u_xlat2 = u_xlat1.yyyy * hlslcc_mtx4x4unity_MatrixVP[1];
    u_xlat2 = hlslcc_mtx4x4unity_MatrixVP[0] * u_xlat1.xxxx + u_xlat2;
    u_xlat2 = hlslcc_mtx4x4unity_MatrixVP[2] * u_xlat1.zzzz + u_xlat2;
    gl_Position = hlslcc_mtx4x4unity_MatrixVP[3] * u_xlat1.wwww + u_xlat2;
    vs_TEXCOORD0.w = u_xlat0.x;
    u_xlat15 = in_TANGENT0.w * unity_WorldTransformParams.w;
    u_xlat2.x = dot(in_NORMAL0.xyz, hlslcc_mtx4x4unity_WorldToObject[0].xyz);
    u_xlat2.y = dot(in_NORMAL0.xyz, hlslcc_mtx4x4unity_WorldToObject[1].xyz);
    u_xlat2.z = dot(in_NORMAL0.xyz, hlslcc_mtx4x4unity_WorldToObject[2].xyz);
    u_xlat17 = dot(u_xlat2.xyz, u_xlat2.xyz);
    u_xlat17 = inversesqrt(u_xlat17);
    u_xlat2.xyz = vec3(u_xlat17) * u_xlat2.xyz;
    u_xlat3.xyz = in_TANGENT0.yyy * hlslcc_mtx4x4unity_ObjectToWorld[1].xyz;
    u_xlat3.xyz = hlslcc_mtx4x4unity_ObjectToWorld[0].xyz * in_TANGENT0.xxx + u_xlat3.xyz;
    u_xlat3.xyz = hlslcc_mtx4x4unity_ObjectToWorld[2].xyz * in_TANGENT0.zzz + u_xlat3.xyz;
    u_xlat17 = dot(u_xlat3.xyz, u_xlat3.xyz);
    u_xlat17 = inversesqrt(u_xlat17);
    u_xlat3.xyz = vec3(u_xlat17) * u_xlat3.xyz;
    u_xlat4.xyz = u_xlat2.zxy * u_xlat3.yzx;
    u_xlat4.xyz = u_xlat2.yzx * u_xlat3.zxy + (-u_xlat4.xyz);
    u_xlat4.xyz = vec3(u_xlat15) * u_xlat4.xyz;
    vs_TEXCOORD0.y = u_xlat4.x;
    vs_TEXCOORD0.x = u_xlat3.x;
    vs_TEXCOORD0.z = u_xlat2.x;
    vs_TEXCOORD1.x = u_xlat3.y;
    vs_TEXCOORD1.z = u_xlat2.y;
    vs_TEXCOORD1.w = u_xlat0.y;
    vs_TEXCOORD1.y = u_xlat4.y;
    vs_TEXCOORD2.x = u_xlat3.z;
    vs_TEXCOORD2.z = u_xlat2.z;
    vs_TEXCOORD2.w = u_xlat0.z;
    u_xlat0.xyz = (-u_xlat0.xyz) + _WorldSpaceCameraPos.xyz;
    vs_TEXCOORD2.y = u_xlat4.z;
    vs_TEXCOORD5.y = dot(u_xlat0.xyz, u_xlat4.xyz);
    vs_TEXCOORD3.xy = in_TEXCOORD0.xy * vec2(_UVmultiplier.x, _UVmultiplier.y) + in_TEXCOORD0.xy;
    vs_TEXCOORD3.zw = vec2(0.0, 0.0);
    u_xlat4.xyz = in_POSITION0.yyy * hlslcc_mtx4x4unity_ObjectToWorld[1].xyz;
    u_xlat4.xyz = hlslcc_mtx4x4unity_ObjectToWorld[0].xyz * in_POSITION0.xxx + u_xlat4.xyz;
    u_xlat4.xyz = hlslcc_mtx4x4unity_ObjectToWorld[2].xyz * in_POSITION0.zzz + u_xlat4.xyz;
    vs_TEXCOORD4.xyz = hlslcc_mtx4x4unity_ObjectToWorld[3].xyz * in_POSITION0.www + u_xlat4.xyz;
    vs_TEXCOORD4.w = 0.0;
    vs_TEXCOORD5.x = dot(u_xlat0.xyz, u_xlat3.xyz);
    vs_TEXCOORD5.z = dot(u_xlat0.xyz, u_xlat2.xyz);
    vs_TEXCOORD6.xyz = vec3(0.0, 0.0, 0.0);
    u_xlat0.xyz = u_xlat1.yyy * hlslcc_mtx4x4unity_MatrixVP[1].xyw;
    u_xlat0.xyz = hlslcc_mtx4x4unity_MatrixVP[0].xyw * u_xlat1.xxx + u_xlat0.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4unity_MatrixVP[2].xyw * u_xlat1.zzz + u_xlat0.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4unity_MatrixVP[3].xyw * u_xlat1.www + u_xlat0.xyz;
    u_xlat1.xz = u_xlat0.xz * vec2(0.5, 0.5);
    u_xlat0.x = u_xlat0.y * _ProjectionParams.x;
    vs_TEXCOORD7.z = u_xlat0.z;
    u_xlat1.w = u_xlat0.x * 0.5;
    u_xlat0.xy = u_xlat1.zz + u_xlat1.xw;
    u_xlat10.xy = _ScreenParams.xy * vec2(0.25, 0.25);
    vs_TEXCOORD7.xy = u_xlat10.xy * u_xlat0.xy;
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
uniform 	vec3 _WorldSpaceCameraPos;
uniform 	vec4 unity_LODFade;
uniform 	vec4 _SpecColor;
uniform 	float _EnableSimpleGlass;
uniform 	vec4 _Color;
uniform 	vec4 _MainTex_ST;
uniform 	float _UWE_EditorTime;
uniform 	float _UwePowerLoss;
uniform 	float _UweLocalLightScalar;
uniform 	float _IBLreductionAtNight;
uniform 	vec4 _BumpMap_ST;
uniform 	float _GlowStrengthNight;
uniform 	float _EmissionLMNight;
uniform 	float _minYpos;
uniform 	float _maxYpos;
uniform 	vec4 _BorderColor;
uniform 	float _NoiseThickness;
uniform 	float _NoiseStr;
uniform 	vec4 _BuildParams;
uniform 	float _BuildLinear;
uniform 	float _Built;
uniform 	float _SubConstructProgress;
uniform 	vec4 _ScrollSpeed;
uniform 	vec4 _ScrollTex_ST;
uniform 	vec4 _GlowScrollColor;
uniform 	float _OverlayStrength;
uniform 	float _Gray;
uniform 	float _Brightness;
uniform 	float _SpecInt;
uniform 	float _Shininess;
uniform 	float _Fresnel;
uniform 	vec4 _SpecTex_ST;
uniform 	vec4 _Illum_ST;
uniform 	vec4 _GlowColor;
uniform 	float _GlowStrength;
uniform 	float _EmissionLM;
uniform 	float _AffectedByDayNightCycle;
uniform 	float _Outdoors;
uniform 	vec4 _ExposureIBL;
uniform 	vec2 _UniformOcclusion;
uniform 	vec4 hlslcc_mtx4x4_SkyMatrix[4];
uniform 	vec3 _SH0;
uniform 	vec3 _SH1;
uniform 	vec3 _SH2;
uniform 	vec3 _SH3;
uniform 	vec3 _SH4;
uniform 	vec3 _SH5;
uniform 	vec3 _SH6;
uniform 	vec3 _SH7;
uniform 	vec3 _SH8;
UNITY_LOCATION(0) uniform  sampler2D unity_DitherMask;
UNITY_LOCATION(1) uniform  sampler2D _MainTex;
UNITY_LOCATION(2) uniform  sampler2D _BumpMap;
UNITY_LOCATION(3) uniform  sampler2D _SpecTex;
UNITY_LOCATION(4) uniform  sampler2D _Illum;
UNITY_LOCATION(5) uniform  samplerCube _SpecCubeIBL;
UNITY_LOCATION(6) uniform  sampler2D _EmissiveTex;
UNITY_LOCATION(7) uniform  sampler2D _GlowScrollMask;
UNITY_LOCATION(8) uniform  sampler2D _ScrollTex;
in  vec4 vs_TEXCOORD0;
in  vec4 vs_TEXCOORD1;
in  vec4 vs_TEXCOORD2;
in  vec4 vs_TEXCOORD3;
in  vec4 vs_TEXCOORD4;
in  vec3 vs_TEXCOORD5;
in  vec3 vs_TEXCOORD7;
layout(location = 0) out vec4 SV_Target0;
layout(location = 1) out vec4 SV_Target1;
layout(location = 2) out vec4 SV_Target2;
layout(location = 3) out vec4 SV_Target3;
vec4 u_xlat0;
bool u_xlatb0;
vec4 u_xlat1;
bool u_xlatb1;
vec4 u_xlat2;
vec4 u_xlat3;
vec4 u_xlat4;
vec4 u_xlat5;
vec3 u_xlat6;
vec4 u_xlat7;
vec3 u_xlat8;
vec3 u_xlat9;
vec3 u_xlat10;
vec2 u_xlat11;
float u_xlat12;
vec3 u_xlat14;
vec3 u_xlat15;
vec3 u_xlat16;
vec2 u_xlat26;
float u_xlat30;
float u_xlat31;
bool u_xlatb31;
float u_xlat32;
float u_xlat33;
float u_xlat34;
void main()
{
    u_xlat0.x = max(vs_TEXCOORD7.z, 9.99999975e-06);
    u_xlat0.xy = vs_TEXCOORD7.xy / u_xlat0.xx;
    u_xlat0 = texture(unity_DitherMask, u_xlat0.xy);
    u_xlatb0 = 0.0<unity_LODFade.x;
    u_xlat0.x = (u_xlatb0) ? 1.0 : -1.0;
    u_xlat0.x = (-u_xlat0.w) * u_xlat0.x + unity_LODFade.x;
    u_xlatb0 = u_xlat0.x<0.0;
    if(((int(u_xlatb0) * int(0xffffffffu)))!=0){discard;}
    u_xlat0.xyz = vs_TEXCOORD4.xyz * _BuildParams.xxx;
    u_xlat0.xw = u_xlat0.xy + u_xlat0.xy;
    u_xlat1.xyz = fract(u_xlat0.wxx);
    u_xlat1.xyz = u_xlat1.xyz + vec3(-0.5, -0.5, -0.5);
    u_xlat0.xyz = u_xlat0.zzy * vec3(2.0, 2.0, 2.0) + abs(u_xlat1.xyz);
    u_xlat0.xyz = fract(u_xlat0.xyz);
    u_xlat0.xyz = u_xlat0.xyz + vec3(-0.5, -0.5, -0.5);
    u_xlat0.xyz = vs_TEXCOORD4.xyz * _BuildParams.xxx + abs(u_xlat0.xyz);
    u_xlat10.x = fract(u_xlat0.y);
    u_xlat10.x = u_xlat10.x + -0.5;
    u_xlat0.x = abs(u_xlat10.x) + u_xlat0.x;
    u_xlat0.x = fract(u_xlat0.x);
    u_xlat0.x = u_xlat0.x + -0.5;
    u_xlat0.x = abs(u_xlat0.x) + u_xlat0.z;
    u_xlat0.x = fract(u_xlat0.x);
    u_xlat0.x = u_xlat0.x + -0.5;
    u_xlat1.x = vs_TEXCOORD0.z;
    u_xlat1.y = vs_TEXCOORD1.z;
    u_xlat1.z = vs_TEXCOORD2.z;
    u_xlat10.x = dot(u_xlat1.xyz, u_xlat1.xyz);
    u_xlat10.x = inversesqrt(u_xlat10.x);
    u_xlat10.xyz = u_xlat10.xxx * u_xlat1.xyz;
    u_xlat10.xyz = u_xlat10.xyz * u_xlat10.xyz;
    u_xlat10.xyz = u_xlat10.xyz * vec3(1.96000004, 1.96000004, 1.96000004);
    u_xlat10.xyz = u_xlat10.xyz * u_xlat10.xyz;
    u_xlat10.xyz = u_xlat10.xyz + u_xlat10.xyz;
    u_xlat1.x = dot(u_xlat10.xyz, vec3(1.0, 1.0, 1.0));
    u_xlat10.xyz = u_xlat10.xyz / u_xlat1.xxx;
    u_xlat1.xyz = vs_TEXCOORD4.xyz * _BuildParams.yyy;
    u_xlat1.xyz = u_xlat1.xyz * vec3(3.0, 3.0, 3.0);
    u_xlat2 = texture(_EmissiveTex, u_xlat1.xz);
    u_xlat2.xyz = u_xlat10.yyy * u_xlat2.xyz;
    u_xlat3 = texture(_EmissiveTex, u_xlat1.yz);
    u_xlat1 = texture(_EmissiveTex, u_xlat1.yx);
    u_xlat2.xyz = u_xlat10.xxx * u_xlat3.xyz + u_xlat2.xyz;
    u_xlat10.xyz = u_xlat10.zzz * u_xlat1.xyz + u_xlat2.xyz;
    u_xlat1.x = float(0.0);
    u_xlat1.z = float(0.0);
    u_xlat31 = _Time.y + _UWE_EditorTime;
    u_xlat1.y = u_xlat31 * _BuildParams.w;
    u_xlat1.xyz = vs_TEXCOORD4.xyz * _BuildParams.zzz + u_xlat1.xyz;
    u_xlat2.xy = u_xlat1.xy + u_xlat1.xy;
    u_xlat2.xyz = fract(u_xlat2.yxx);
    u_xlat2.xyz = u_xlat2.xyz + vec3(-0.5, -0.5, -0.5);
    u_xlat2.xyz = u_xlat1.zzy * vec3(2.0, 2.0, 2.0) + abs(u_xlat2.xyz);
    u_xlat2.xyz = fract(u_xlat2.xyz);
    u_xlat2.xyz = u_xlat2.xyz + vec3(-0.5, -0.5, -0.5);
    u_xlat1.xyz = u_xlat1.xyz + abs(u_xlat2.xyz);
    u_xlat11.x = fract(u_xlat1.y);
    u_xlat11.x = u_xlat11.x + -0.5;
    u_xlat1.x = abs(u_xlat11.x) + u_xlat1.x;
    u_xlat1.x = fract(u_xlat1.x);
    u_xlat1.x = u_xlat1.x + -0.5;
    u_xlat1.x = abs(u_xlat1.x) + u_xlat1.z;
    u_xlat1.x = fract(u_xlat1.x);
    u_xlat1.x = u_xlat1.x + -0.5;
    u_xlat11.xy = abs(u_xlat1.xx) * vec2(0.714285731, 0.649350643);
    u_xlat1.x = abs(u_xlat1.x) * -1.29870129 + 3.0;
    u_xlat2.x = u_xlat10.x * u_xlat11.x;
    u_xlat0.x = abs(u_xlat0.x) * 0.714285731 + u_xlat2.x;
    u_xlat2.x = _NoiseStr * 0.219999999;
    u_xlat0.x = u_xlat0.x * _NoiseStr + (-u_xlat2.x);
    u_xlat2.x = (-vs_TEXCOORD4.y) + _minYpos;
    u_xlat12 = (-_minYpos) + _maxYpos;
    u_xlat2.x = u_xlat2.x / abs(u_xlat12);
    u_xlat12 = _Built + _SubConstructProgress;
    u_xlat2.x = u_xlat2.x + u_xlat12;
    u_xlat12 = (-u_xlat0.x) + u_xlat12;
    u_xlat0.x = u_xlat0.x + u_xlat2.x;
    u_xlat0.x = clamp(u_xlat0.x, 0.0, 1.0);
    u_xlat0.x = u_xlat0.x + 0.400000006;
    u_xlat0.x = (-u_xlat12) + u_xlat0.x;
    u_xlat0.x = _BuildLinear * u_xlat0.x + u_xlat12;
    u_xlat2.x = u_xlat0.x;
    u_xlat2.x = clamp(u_xlat2.x, 0.0, 1.0);
    u_xlat0.x = (-u_xlat0.x) + _NoiseThickness;
    u_xlat0.xyz = u_xlat10.xyz * u_xlat11.xxx + u_xlat0.xxx;
    u_xlat30 = u_xlat11.y * u_xlat11.y;
    u_xlat30 = u_xlat30 * u_xlat1.x;
    u_xlat0.xyz = u_xlat0.xyz * vec3(8.0, 8.0, 8.0);
    u_xlat0.xyz = clamp(u_xlat0.xyz, 0.0, 1.0);
    u_xlat0.xyz = u_xlat0.xyz * _BorderColor.xyz;
    u_xlat0.xyz = u_xlat0.xyz * vec3(20.0, 20.0, 20.0);
    u_xlat1.x = u_xlat2.x + -0.5;
    u_xlatb1 = u_xlat1.x<0.0;
    if(((int(u_xlatb1) * int(0xffffffffu)))!=0){discard;}
    u_xlat2.xy = vs_TEXCOORD3.xy * _ScrollTex_ST.xy + _ScrollTex_ST.zw;
    u_xlat2.zw = u_xlat2.xy * vec2(-0.699999988, -0.699999988);
    u_xlat1 = _ScrollSpeed * vec4(u_xlat31) + u_xlat2;
    u_xlat2 = texture(_ScrollTex, u_xlat1.xy);
    u_xlat1 = texture(_ScrollTex, u_xlat1.zw);
    u_xlat1.xyz = u_xlat1.xyz * u_xlat2.xyz;
    u_xlat2.xy = vs_TEXCOORD3.xy * _MainTex_ST.xy + _MainTex_ST.zw;
    u_xlat2 = texture(_MainTex, u_xlat2.xy);
    u_xlat2.xyz = u_xlat2.xyz * _Color.xyz;
    u_xlat31 = u_xlat2.w * _Color.w + -1.0;
    u_xlat31 = _EnableSimpleGlass * u_xlat31 + 1.0;
    u_xlat2.xyz = u_xlat2.xyz * _ExposureIBL.www;
    u_xlat2.xyz = vec3(u_xlat31) * u_xlat2.xyz;
    u_xlat3.xy = vs_TEXCOORD3.xy * _Illum_ST.xy + _Illum_ST.zw;
    u_xlat4 = texture(_GlowScrollMask, u_xlat3.xy);
    u_xlat3 = texture(_Illum, u_xlat3.xy);
    u_xlat3 = vec4(u_xlat31) * u_xlat3;
    u_xlat14.xyz = u_xlat4.xxx * _GlowScrollColor.xyz;
    u_xlat31 = u_xlat4.x * _OverlayStrength;
    u_xlat5.xyz = u_xlat1.xyz * u_xlat14.xyz + (-u_xlat2.xyz);
    u_xlat1.xyz = u_xlat1.xyz * u_xlat14.xyz;
    u_xlat4.xyz = vec3(u_xlat31) * u_xlat5.xyz + u_xlat2.xyz;
    u_xlat31 = u_xlat4.y + u_xlat4.x;
    u_xlat31 = u_xlat4.z + u_xlat31;
    u_xlat5.xyz = vec3(u_xlat31) * vec3(0.333333343, 0.333333343, 0.333333343) + (-u_xlat4.xyz);
    u_xlat4.xyz = vec3(vec3(_Gray, _Gray, _Gray)) * u_xlat5.xyz + u_xlat4.xyz;
    SV_Target0.xyz = u_xlat4.xyz + vec3(vec3(_Brightness, _Brightness, _Brightness));
    SV_Target0.w = 1.0;
    u_xlat31 = dot(vs_TEXCOORD5.xyz, vs_TEXCOORD5.xyz);
    u_xlat31 = inversesqrt(u_xlat31);
    u_xlat4.xyz = vec3(u_xlat31) * vs_TEXCOORD5.xyz;
    u_xlat5.xy = vs_TEXCOORD3.xy * _BumpMap_ST.xy + _BumpMap_ST.zw;
    u_xlat5 = texture(_BumpMap, u_xlat5.xy);
    u_xlat5.x = u_xlat5.w * u_xlat5.x;
    u_xlat5.xy = u_xlat5.xy * vec2(2.0, 2.0) + vec2(-1.0, -1.0);
    u_xlat31 = dot(u_xlat5.xy, u_xlat5.xy);
    u_xlat31 = min(u_xlat31, 1.0);
    u_xlat31 = (-u_xlat31) + 1.0;
    u_xlat5.z = sqrt(u_xlat31);
    u_xlat31 = dot(u_xlat5.xyz, u_xlat5.xyz);
    u_xlat31 = inversesqrt(u_xlat31);
    u_xlat5.xyz = vec3(u_xlat31) * u_xlat5.xyz;
    u_xlat31 = dot(u_xlat5.xyz, u_xlat4.xyz);
    u_xlat31 = abs(u_xlat31) * (-_Fresnel) + 1.25;
    u_xlat31 = clamp(u_xlat31, 0.0, 1.0);
    u_xlat32 = u_xlat31 * u_xlat31;
    u_xlat32 = u_xlat32 * u_xlat32;
    u_xlat31 = u_xlat31 * u_xlat32;
    u_xlat31 = u_xlat31 * _SpecInt;
    u_xlat4.xy = vs_TEXCOORD3.xy * _SpecTex_ST.xy + _SpecTex_ST.zw;
    u_xlat4 = texture(_SpecTex, u_xlat4.xy);
    u_xlat4.xyz = vec3(u_xlat31) * u_xlat4.xyz;
    u_xlat31 = (-u_xlat4.w) + 1.0;
    u_xlat6.xy = (-vec2(u_xlat31)) * vec2(u_xlat31) + vec2(1.0, 8.0);
    u_xlat31 = (-_Shininess) * u_xlat6.x + u_xlat6.y;
    u_xlat4.xyz = u_xlat4.xyz * _SpecColor.xyz;
    u_xlat4.xyz = u_xlat4.xyz * _ExposureIBL.www;
    u_xlat32 = (-u_xlat31) + 8.0;
    u_xlat32 = exp2(u_xlat32);
    u_xlat34 = u_xlat32 * 0.159154937 + 0.318309873;
    SV_Target1.w = u_xlat32 * 0.015625;
    u_xlat6.xyz = vec3(u_xlat34) * u_xlat4.xyz;
    SV_Target1.xyz = u_xlat6.xyz * vec3(0.125, 0.125, 0.125);
    u_xlat6.x = dot(vs_TEXCOORD0.xyz, u_xlat5.xyz);
    u_xlat6.y = dot(vs_TEXCOORD1.xyz, u_xlat5.xyz);
    u_xlat6.z = dot(vs_TEXCOORD2.xyz, u_xlat5.xyz);
    u_xlat32 = dot(u_xlat6.xyz, u_xlat6.xyz);
    u_xlat32 = inversesqrt(u_xlat32);
    u_xlat5.xyz = vec3(u_xlat32) * u_xlat6.xyz;
    SV_Target2.xyz = u_xlat5.xyz * vec3(0.5, 0.5, 0.5) + vec3(0.5, 0.5, 0.5);
    u_xlat32 = (-_Outdoors) + 1.0;
    u_xlat34 = (-_AffectedByDayNightCycle) + 1.0;
    u_xlat32 = u_xlat34 * 2.0 + u_xlat32;
    SV_Target2.w = u_xlat32 * 0.333333343;
    u_xlat6.xy = vec2(_GlowStrengthNight, _EmissionLMNight) + (-vec2(_GlowStrength, _EmissionLM));
    u_xlat26.xy = (-vec2(_UweLocalLightScalar, _UwePowerLoss)) + vec2(1.0, 1.0);
    u_xlat32 = u_xlat26.x * _AffectedByDayNightCycle;
    u_xlat6.xy = vec2(u_xlat32) * u_xlat6.xy + vec2(_GlowStrength, _EmissionLM);
    u_xlat32 = max(u_xlat32, 0.0);
    u_xlat32 = min(u_xlat32, _IBLreductionAtNight);
    u_xlat3.xyz = u_xlat3.xyz * _GlowColor.xyz;
    u_xlat3 = u_xlat3 * u_xlat6.xxxy;
    u_xlat6.xyz = u_xlat2.xyz * u_xlat3.www;
    u_xlat3.xyz = u_xlat3.xyz * _ExposureIBL.www + u_xlat6.xyz;
    u_xlat6.xyz = (-vs_TEXCOORD4.xyz) + _WorldSpaceCameraPos.xyz;
    u_xlat33 = dot(u_xlat6.xyz, u_xlat6.xyz);
    u_xlat33 = inversesqrt(u_xlat33);
    u_xlat6.xyz = vec3(u_xlat33) * u_xlat6.xyz;
    u_xlat33 = dot((-u_xlat6.xyz), u_xlat5.xyz);
    u_xlat33 = u_xlat33 + u_xlat33;
    u_xlat6.xyz = u_xlat5.xyz * (-vec3(u_xlat33)) + (-u_xlat6.xyz);
    u_xlat7.x = hlslcc_mtx4x4_SkyMatrix[0].z;
    u_xlat7.y = hlslcc_mtx4x4_SkyMatrix[1].z;
    u_xlat7.z = hlslcc_mtx4x4_SkyMatrix[2].z;
    u_xlat8.xyz = u_xlat6.zzz * u_xlat7.xyz;
    u_xlat7.xyz = u_xlat5.zzz * u_xlat7.xyz;
    u_xlat9.x = hlslcc_mtx4x4_SkyMatrix[0].y;
    u_xlat9.y = hlslcc_mtx4x4_SkyMatrix[1].y;
    u_xlat9.z = hlslcc_mtx4x4_SkyMatrix[2].y;
    u_xlat8.xyz = u_xlat9.xyz * u_xlat6.yyy + u_xlat8.xyz;
    u_xlat15.xyz = u_xlat9.xyz * u_xlat5.yyy + u_xlat7.xyz;
    u_xlat7.x = hlslcc_mtx4x4_SkyMatrix[0].x;
    u_xlat7.y = hlslcc_mtx4x4_SkyMatrix[1].x;
    u_xlat7.z = hlslcc_mtx4x4_SkyMatrix[2].x;
    u_xlat6.xyz = u_xlat7.xyz * u_xlat6.xxx + u_xlat8.xyz;
    u_xlat5.xyz = u_xlat7.xyz * u_xlat5.xxx + u_xlat15.xyz;
    u_xlat7 = textureLod(_SpecCubeIBL, u_xlat6.xyz, u_xlat31);
    u_xlat4.xyz = u_xlat4.xyz * u_xlat7.xyz;
    u_xlat6.xy = _ExposureIBL.xy * vec2(_UniformOcclusion.x, _UniformOcclusion.y);
    u_xlat6.xy = vec2(u_xlat32) * (-u_xlat6.xy) + u_xlat6.xy;
    u_xlat4.xyz = u_xlat4.xyz * u_xlat6.yyy;
    u_xlat3.xyz = u_xlat3.xyz * u_xlat26.yyy + u_xlat4.xyz;
    u_xlat31 = dot(u_xlat5.xyz, u_xlat5.xyz);
    u_xlat31 = max(u_xlat31, 0.00100000005);
    u_xlat31 = inversesqrt(u_xlat31);
    u_xlat4.xyz = vec3(u_xlat31) * u_xlat5.xyz;
    u_xlat5.xyz = _SH1.xyz * u_xlat4.yyy + _SH0.xyz;
    u_xlat5.xyz = _SH2.xyz * u_xlat4.zzz + u_xlat5.xyz;
    u_xlat5.xyz = _SH3.xyz * u_xlat4.xxx + u_xlat5.xyz;
    u_xlat16.xyz = u_xlat4.xzx * u_xlat4.yyz;
    u_xlat5.xyz = _SH4.xyz * u_xlat16.xxx + u_xlat5.xyz;
    u_xlat5.xyz = _SH5.xyz * u_xlat16.yyy + u_xlat5.xyz;
    u_xlat5.xyz = _SH7.xyz * u_xlat16.zzz + u_xlat5.xyz;
    u_xlat14.xy = u_xlat4.yz * u_xlat4.yz;
    u_xlat31 = u_xlat4.x * u_xlat4.x + (-u_xlat14.x);
    u_xlat32 = u_xlat14.y * 3.0 + -1.0;
    u_xlat4.xyz = _SH6.xyz * vec3(u_xlat32) + u_xlat5.xyz;
    u_xlat4.xyz = _SH8.xyz * vec3(u_xlat31) + u_xlat4.xyz;
    u_xlat4.xyz = u_xlat6.xxx * abs(u_xlat4.xyz);
    u_xlatb31 = 0.0>=_AffectedByDayNightCycle;
    u_xlat4.xyz = bool(u_xlatb31) ? u_xlat4.xyz : vec3(0.0, 0.0, 0.0);
    u_xlat2.xyz = u_xlat4.xyz * u_xlat2.xyz + u_xlat3.xyz;
    u_xlat0.xyz = u_xlat0.xyz * vec3(u_xlat30) + u_xlat2.xyz;
    u_xlat0.xyz = u_xlat1.xyz * vec3(_OverlayStrength) + u_xlat0.xyz;
    SV_Target3.xyz = exp2((-u_xlat0.xyz));
    SV_Target3.w = 1.0;
    return;
}

#endif
