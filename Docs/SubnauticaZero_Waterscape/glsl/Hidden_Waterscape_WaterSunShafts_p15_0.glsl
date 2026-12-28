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
uniform 	vec4 _ProjectionParams;
uniform 	vec4 hlslcc_mtx4x4unity_CameraInvProjection[4];
uniform 	vec4 hlslcc_mtx4x4unity_WorldToShadow[16];
uniform 	vec4 hlslcc_mtx4x4unity_ObjectToWorld[4];
uniform 	vec4 hlslcc_mtx4x4unity_MatrixVP[4];
uniform 	vec4 hlslcc_mtx4x4_CameraToWorldMatrix[4];
uniform 	int _CascadeIndex;
in  vec4 in_POSITION0;
in  vec4 in_TEXCOORD0;
out vec2 vs_TEXCOORD0;
out vec3 vs_TEXCOORD1;
out vec4 vs_TEXCOORD2;
out vec4 vs_TEXCOORD3;
out vec4 vs_TEXCOORD4;
out vec4 vs_TEXCOORD5;
vec4 u_xlat0;
int u_xlati0;
vec4 u_xlat1;
vec4 u_xlat2;
vec4 u_xlat3;
vec4 u_xlat4;
void main()
{
    u_xlat0 = in_POSITION0.yyyy * hlslcc_mtx4x4unity_ObjectToWorld[1];
    u_xlat0 = hlslcc_mtx4x4unity_ObjectToWorld[0] * in_POSITION0.xxxx + u_xlat0;
    u_xlat0 = hlslcc_mtx4x4unity_ObjectToWorld[2] * in_POSITION0.zzzz + u_xlat0;
    u_xlat0 = u_xlat0 + hlslcc_mtx4x4unity_ObjectToWorld[3];
    u_xlat1 = u_xlat0.yyyy * hlslcc_mtx4x4unity_MatrixVP[1];
    u_xlat1 = hlslcc_mtx4x4unity_MatrixVP[0] * u_xlat0.xxxx + u_xlat1;
    u_xlat1 = hlslcc_mtx4x4unity_MatrixVP[2] * u_xlat0.zzzz + u_xlat1;
    u_xlat0 = hlslcc_mtx4x4unity_MatrixVP[3] * u_xlat0.wwww + u_xlat1;
    gl_Position = u_xlat0;
    vs_TEXCOORD0.xy = in_TEXCOORD0.xy;
    u_xlat0.y = u_xlat0.y * _ProjectionParams.x;
    u_xlat0 = u_xlat0 * _ProjectionParams.zzzz;
    u_xlat1.xyz = u_xlat0.yyy * hlslcc_mtx4x4unity_CameraInvProjection[1].xyz;
    u_xlat1.xyz = hlslcc_mtx4x4unity_CameraInvProjection[0].xyz * u_xlat0.xxx + u_xlat1.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4unity_CameraInvProjection[2].xyz * u_xlat0.zzz + u_xlat1.xyz;
    vs_TEXCOORD1.xyz = hlslcc_mtx4x4unity_CameraInvProjection[3].xyz * u_xlat0.www + u_xlat0.xyz;
    u_xlati0 = _CascadeIndex << 2;
    u_xlat1 = hlslcc_mtx4x4_CameraToWorldMatrix[0].yyyy * hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 1)];
    u_xlat1 = hlslcc_mtx4x4unity_WorldToShadow[u_xlati0] * hlslcc_mtx4x4_CameraToWorldMatrix[0].xxxx + u_xlat1;
    u_xlat1 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 2)] * hlslcc_mtx4x4_CameraToWorldMatrix[0].zzzz + u_xlat1;
    u_xlat1 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 3)] * hlslcc_mtx4x4_CameraToWorldMatrix[0].wwww + u_xlat1;
    vs_TEXCOORD2.x = u_xlat1.x;
    u_xlat2 = hlslcc_mtx4x4_CameraToWorldMatrix[1].yyyy * hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 1)];
    u_xlat2 = hlslcc_mtx4x4unity_WorldToShadow[u_xlati0] * hlslcc_mtx4x4_CameraToWorldMatrix[1].xxxx + u_xlat2;
    u_xlat2 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 2)] * hlslcc_mtx4x4_CameraToWorldMatrix[1].zzzz + u_xlat2;
    u_xlat2 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 3)] * hlslcc_mtx4x4_CameraToWorldMatrix[1].wwww + u_xlat2;
    vs_TEXCOORD2.y = u_xlat2.x;
    u_xlat3 = hlslcc_mtx4x4_CameraToWorldMatrix[2].yyyy * hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 1)];
    u_xlat3 = hlslcc_mtx4x4unity_WorldToShadow[u_xlati0] * hlslcc_mtx4x4_CameraToWorldMatrix[2].xxxx + u_xlat3;
    u_xlat3 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 2)] * hlslcc_mtx4x4_CameraToWorldMatrix[2].zzzz + u_xlat3;
    u_xlat3 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 3)] * hlslcc_mtx4x4_CameraToWorldMatrix[2].wwww + u_xlat3;
    vs_TEXCOORD2.z = u_xlat3.x;
    u_xlat4 = hlslcc_mtx4x4_CameraToWorldMatrix[3].yyyy * hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 1)];
    u_xlat4 = hlslcc_mtx4x4unity_WorldToShadow[u_xlati0] * hlslcc_mtx4x4_CameraToWorldMatrix[3].xxxx + u_xlat4;
    u_xlat4 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 2)] * hlslcc_mtx4x4_CameraToWorldMatrix[3].zzzz + u_xlat4;
    u_xlat0 = hlslcc_mtx4x4unity_WorldToShadow[(u_xlati0 + 3)] * hlslcc_mtx4x4_CameraToWorldMatrix[3].wwww + u_xlat4;
    vs_TEXCOORD2.w = u_xlat0.x;
    vs_TEXCOORD3.x = u_xlat1.y;
    vs_TEXCOORD3.y = u_xlat2.y;
    vs_TEXCOORD3.z = u_xlat3.y;
    vs_TEXCOORD3.w = u_xlat0.y;
    vs_TEXCOORD4.x = u_xlat1.z;
    vs_TEXCOORD5.x = u_xlat1.w;
    vs_TEXCOORD4.y = u_xlat2.z;
    vs_TEXCOORD5.y = u_xlat2.w;
    vs_TEXCOORD4.z = u_xlat3.z;
    vs_TEXCOORD5.z = u_xlat3.w;
    vs_TEXCOORD4.w = u_xlat0.z;
    vs_TEXCOORD5.w = u_xlat0.w;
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
uniform 	vec4 _ZBufferParams;
uniform 	vec3 _UweFogWsLightDirection;
uniform 	vec4 _UweFogLightColor;
uniform 	vec4 _UweVsWaterPlane;
uniform 	vec4 hlslcc_mtx4x4_UweCameraToVolumeMatrix[4];
uniform 	float _UweVolumeTextureSlices;
uniform 	float _UweExtinctionAndScatteringScale;
uniform 	float _UweSunAttenuationFactor;
uniform 	vec2 _UweColorCastFactor;
uniform 	vec3 _UweCausticsAmount;
uniform 	vec4 hlslcc_mtx4x4_CameraToCausticsMatrix[4];
uniform 	float _StartDistance;
uniform 	float _MaxDistance;
uniform 	float _ShaftsScale;
uniform 	float _Intensity;
uniform 	float _LightTraceStep;
UNITY_LOCATION(0) uniform  sampler2D _CameraDepthTexture;
UNITY_LOCATION(1) uniform  sampler2D _UweExtinctionTexture;
UNITY_LOCATION(2) uniform  sampler2D _UweScatteringTexture;
UNITY_LOCATION(3) uniform  sampler2D _CausticsTexture;
UNITY_LOCATION(4) uniform  sampler2D _UweSunShadowMap;
UNITY_LOCATION(5) uniform  sampler2DShadow hlslcc_zcmp_UweSunShadowMap;
in  vec2 vs_TEXCOORD0;
in  vec3 vs_TEXCOORD1;
in  vec4 vs_TEXCOORD2;
in  vec4 vs_TEXCOORD3;
in  vec4 vs_TEXCOORD4;
layout(location = 0) out vec4 SV_Target0;
vec4 u_xlat0;
vec3 u_xlat1;
vec4 u_xlat2;
vec4 u_xlat3;
vec4 u_xlat4;
vec3 u_xlat5;
vec3 u_xlat6;
vec3 u_xlat7;
vec4 u_xlat8;
vec3 u_xlat9;
vec3 u_xlat10;
vec3 u_xlat11;
vec2 u_xlat12;
float u_xlat20;
vec2 u_xlat21;
bool u_xlatb21;
float u_xlat30;
bool u_xlatb30;
float u_xlat33;
float u_xlat34;
float u_xlat35;
float u_xlat36;
bool u_xlatb36;
void main()
{
    u_xlat0 = texture(_CameraDepthTexture, vs_TEXCOORD0.xy);
    u_xlat0.x = _ZBufferParams.x * u_xlat0.x + _ZBufferParams.y;
    u_xlat0.x = float(1.0) / u_xlat0.x;
    u_xlat0.xyz = u_xlat0.xxx * vs_TEXCOORD1.xyz;
    u_xlat30 = dot(u_xlat0.xyz, u_xlat0.xyz);
    u_xlat30 = sqrt(u_xlat30);
    u_xlat0.xyz = u_xlat0.xyz / vec3(u_xlat30);
    u_xlat11.x = min(u_xlat30, _MaxDistance);
    u_xlat30 = dot(u_xlat0.xyz, _UweVsWaterPlane.xyz);
    u_xlatb21 = 0.0<_UweVsWaterPlane.w;
    if(u_xlatb21){
        u_xlatb21 = u_xlat30<0.0;
        if(u_xlatb21){
            u_xlat21.x = (-_UweVsWaterPlane.w) / u_xlat30;
            u_xlat1.x = max(u_xlat21.x, _StartDistance);
        } else {
            SV_Target0 = vec4(0.0, 0.0, 0.0, 0.0);
            return;
        }
    } else {
        u_xlat30 = (-_UweVsWaterPlane.w) / u_xlat30;
        u_xlatb21 = 0.0<u_xlat30;
        u_xlat30 = min(u_xlat30, u_xlat11.x);
        u_xlat11.x = (u_xlatb21) ? u_xlat30 : u_xlat11.x;
        u_xlat1.x = _StartDistance;
    }
    u_xlatb30 = u_xlat11.x<u_xlat1.x;
    if(u_xlatb30){
        SV_Target0 = vec4(0.0, 0.0, 0.0, 0.0);
        return;
    }
    u_xlat2.xyz = u_xlat0.xyz * vec3(_StartDistance);
    u_xlat3.xyz = u_xlat2.yyy * hlslcc_mtx4x4_UweCameraToVolumeMatrix[1].xyz;
    u_xlat2.xyw = hlslcc_mtx4x4_UweCameraToVolumeMatrix[0].xyz * u_xlat2.xxx + u_xlat3.xyz;
    u_xlat2.xyz = hlslcc_mtx4x4_UweCameraToVolumeMatrix[2].xyz * u_xlat2.zzz + u_xlat2.xyw;
    u_xlat2.xyz = u_xlat2.xyz + hlslcc_mtx4x4_UweCameraToVolumeMatrix[3].xyz;
    u_xlat2.xyz = clamp(u_xlat2.xyz, 0.0, 1.0);
    u_xlat3.y = float(1.0) / _UweVolumeTextureSlices;
    u_xlat30 = u_xlat2.y * _UweVolumeTextureSlices + -0.5;
    u_xlat21.x = fract(u_xlat30);
    u_xlat30 = u_xlat30 + (-u_xlat21.x);
    u_xlat30 = u_xlat30 + u_xlat2.z;
    u_xlat2.w = u_xlat3.y * u_xlat30;
    u_xlat3.x = 0.0;
    u_xlat12.xy = u_xlat2.xw + u_xlat3.xy;
    u_xlat3 = textureLod(_UweExtinctionTexture, u_xlat2.xw, 0.0);
    u_xlat4 = textureLod(_UweExtinctionTexture, u_xlat12.xy, 0.0);
    u_xlat4.xyz = (-u_xlat3.xyz) + u_xlat4.xyz;
    u_xlat3.xyz = u_xlat21.xxx * u_xlat4.xyz + u_xlat3.xyz;
    u_xlat4 = textureLod(_UweScatteringTexture, u_xlat2.xw, 0.0);
    u_xlat2 = textureLod(_UweScatteringTexture, u_xlat12.xy, 0.0);
    u_xlat2 = (-u_xlat4) + u_xlat2;
    u_xlat2 = u_xlat21.xxxx * u_xlat2 + u_xlat4;
    u_xlat2.xyz = u_xlat2.xyz * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale));
    u_xlat3.xyz = u_xlat3.xyz * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale));
    u_xlat4.xyz = u_xlat0.xyz * u_xlat1.xxx;
    u_xlat5.xyz = u_xlat0.yyy * hlslcc_mtx4x4_CameraToCausticsMatrix[1].xyz;
    u_xlat5.xyz = hlslcc_mtx4x4_CameraToCausticsMatrix[0].xyz * u_xlat0.xxx + u_xlat5.xyz;
    u_xlat5.xyz = hlslcc_mtx4x4_CameraToCausticsMatrix[2].xyz * u_xlat0.zzz + u_xlat5.xyz;
    u_xlat21.xy = u_xlat4.yy * hlslcc_mtx4x4_CameraToCausticsMatrix[1].xy;
    u_xlat21.xy = hlslcc_mtx4x4_CameraToCausticsMatrix[0].xy * u_xlat4.xx + u_xlat21.xy;
    u_xlat21.xy = hlslcc_mtx4x4_CameraToCausticsMatrix[2].xy * u_xlat4.zz + u_xlat21.xy;
    u_xlat21.xy = u_xlat21.xy + hlslcc_mtx4x4_CameraToCausticsMatrix[3].xy;
    u_xlat21.xy = u_xlat21.xy * vec2(vec2(_ShaftsScale, _ShaftsScale));
    u_xlat5.xy = u_xlat5.xy * vec2(vec2(_LightTraceStep, _LightTraceStep));
    u_xlat4.w = 1.0;
    u_xlat30 = dot(vs_TEXCOORD2, u_xlat4);
    u_xlat33 = dot(vs_TEXCOORD3, u_xlat4);
    u_xlat34 = dot(vs_TEXCOORD4, u_xlat4);
    u_xlat6.x = dot(vs_TEXCOORD2.xyz, u_xlat0.xyz);
    u_xlat6.y = dot(vs_TEXCOORD3.xyz, u_xlat0.xyz);
    u_xlat6.z = dot(vs_TEXCOORD4.xyz, u_xlat0.xyz);
    u_xlat0.x = float(1.0) / _UweFogWsLightDirection.y;
    u_xlat10.x = dot(_UweVsWaterPlane.xyz, u_xlat4.xyz);
    u_xlat10.x = u_xlat10.x + _UweVsWaterPlane.w;
    u_xlat0.x = u_xlat0.x * u_xlat10.x;
    u_xlat4.x = float(0.0);
    u_xlat4.y = float(0.0);
    u_xlat4.z = float(0.0);
    u_xlat10.xy = u_xlat21.xy;
    u_xlat7.x = u_xlat30;
    u_xlat7.y = u_xlat33;
    u_xlat7.z = u_xlat34;
    u_xlat35 = u_xlat1.x;
    while(true){
        u_xlatb36 = u_xlat35>=u_xlat11.x;
        if(u_xlatb36){break;}
        u_xlat8 = textureLod(_CausticsTexture, u_xlat10.xy, 0.0);
        vec3 txVec0 = vec3(u_xlat7.xy,u_xlat7.z);
        u_xlat36 = textureLod(hlslcc_zcmp_UweSunShadowMap, txVec0, 0.0);
        u_xlat8.xyz = vec3(u_xlat36) * u_xlat8.xyz;
        u_xlat9.xyz = u_xlat3.xyz * (-vec3(u_xlat35));
        u_xlat9.xyz = u_xlat9.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat9.xyz = exp2(u_xlat9.xyz);
        u_xlat4.xyz = u_xlat8.xyz * u_xlat9.xyz + u_xlat4.xyz;
        u_xlat10.xy = u_xlat5.xy * vec2(vec2(_ShaftsScale, _ShaftsScale)) + u_xlat10.xy;
        u_xlat7.xyz = u_xlat6.xyz * vec3(vec3(_LightTraceStep, _LightTraceStep, _LightTraceStep)) + u_xlat7.xyz;
        u_xlat35 = u_xlat35 + _LightTraceStep;
    }
    u_xlat10.x = u_xlat5.z + -1.0;
    u_xlat10.x = u_xlat10.x * -0.800000012;
    u_xlat10.x = clamp(u_xlat10.x, 0.0, 1.0);
    u_xlat20 = u_xlat10.x * -2.0 + 3.0;
    u_xlat10.x = u_xlat10.x * u_xlat10.x;
    u_xlat10.x = u_xlat10.x * u_xlat20;
    u_xlat11.xyz = _UweFogLightColor.xyz * vec3(vec3(_LightTraceStep, _LightTraceStep, _LightTraceStep));
    u_xlat10.xyz = u_xlat10.xxx * u_xlat11.xyz;
    u_xlat10.xyz = u_xlat2.xyz * u_xlat10.xyz;
    u_xlat10.xyz = u_xlat2.www * u_xlat10.xyz;
    u_xlat10.xyz = u_xlat10.xyz * _UweCausticsAmount.zzz;
    u_xlat10.xyz = u_xlat10.xyz * u_xlat4.xyz;
    u_xlat11.xyz = u_xlat3.xyz * vec3(vec3(_UweSunAttenuationFactor, _UweSunAttenuationFactor, _UweSunAttenuationFactor));
    u_xlat2.x = min(u_xlat11.y, u_xlat11.x);
    u_xlat2.x = min(u_xlat11.z, u_xlat2.x);
    u_xlat12.x = u_xlat0.x * _UweColorCastFactor.y;
    u_xlat1.x = (-u_xlat1.x) * _UweColorCastFactor.x + (-u_xlat12.x);
    u_xlat1.x = u_xlat1.x * 1.44269502;
    u_xlat1.x = exp2(u_xlat1.x);
    u_xlat2.xyz = (-u_xlat3.xyz) * vec3(vec3(_UweSunAttenuationFactor, _UweSunAttenuationFactor, _UweSunAttenuationFactor)) + u_xlat2.xxx;
    u_xlat1.xyz = u_xlat1.xxx * u_xlat2.xyz + u_xlat11.xyz;
    u_xlat1.xyz = (-u_xlat0.xxx) * u_xlat1.xyz;
    u_xlat1.xyz = u_xlat1.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
    u_xlat1.xyz = exp2(u_xlat1.xyz);
    u_xlat0.xyz = u_xlat10.xyz * u_xlat1.xyz;
    SV_Target0.xyz = u_xlat0.xyz * vec3(vec3(_Intensity, _Intensity, _Intensity));
    SV_Target0.w = 1.0;
    return;
}

#endif
