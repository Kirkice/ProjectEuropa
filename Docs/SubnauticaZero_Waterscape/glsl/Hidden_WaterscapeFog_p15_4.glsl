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
uniform 	vec4 hlslcc_mtx4x4unity_ObjectToWorld[4];
uniform 	vec4 hlslcc_mtx4x4unity_MatrixVP[4];
in  vec4 in_POSITION0;
in  vec4 in_TEXCOORD0;
out vec2 vs_TEXCOORD0;
out vec3 vs_TEXCOORD1;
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
    u_xlat0 = hlslcc_mtx4x4unity_MatrixVP[3] * u_xlat0.wwww + u_xlat1;
    gl_Position = u_xlat0;
    vs_TEXCOORD0.xy = in_TEXCOORD0.xy;
    u_xlat0.y = u_xlat0.y * _ProjectionParams.x;
    u_xlat0 = u_xlat0 * _ProjectionParams.zzzz;
    u_xlat1.xyz = u_xlat0.yyy * hlslcc_mtx4x4unity_CameraInvProjection[1].xyz;
    u_xlat1.xyz = hlslcc_mtx4x4unity_CameraInvProjection[0].xyz * u_xlat0.xxx + u_xlat1.xyz;
    u_xlat0.xyz = hlslcc_mtx4x4unity_CameraInvProjection[2].xyz * u_xlat0.zzz + u_xlat1.xyz;
    vs_TEXCOORD1.xyz = hlslcc_mtx4x4unity_CameraInvProjection[3].xyz * u_xlat0.www + u_xlat0.xyz;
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
uniform 	vec3 _UweFogVsLightDirection;
uniform 	vec4 _UweFogLightColor;
uniform 	vec3 _UweTopAmbientColor;
uniform 	vec4 _UweVsWaterPlane;
uniform 	vec4 hlslcc_mtx4x4_UweCameraToVolumeMatrix[4];
uniform 	float _UweVolumeTextureSlices;
uniform 	float _UweExtinctionAndScatteringScale;
uniform 	float _UweSunAttenuationFactor;
uniform 	vec3 _UweFogMiePhaseConst;
uniform 	float settingsSampleDistance;
uniform 	float _CameraInside;
uniform 	float _SpaceTransition;
UNITY_LOCATION(0) uniform  sampler2D _MainTex;
UNITY_LOCATION(1) uniform  sampler2D _CameraDepthTexture;
UNITY_LOCATION(2) uniform  sampler2D _CameraGBufferTexture2;
UNITY_LOCATION(3) uniform  sampler2D _UweExtinctionTexture;
UNITY_LOCATION(4) uniform  sampler2D _UweScatteringTexture;
UNITY_LOCATION(5) uniform  sampler2D _UweEmissiveTexture;
in  vec2 vs_TEXCOORD0;
in  vec3 vs_TEXCOORD1;
layout(location = 0) out vec4 SV_Target0;
vec4 u_xlat0;
vec4 u_xlat1;
bool u_xlatb1;
vec4 u_xlat2;
vec4 u_xlat3;
vec4 u_xlat4;
vec4 u_xlat5;
vec4 u_xlat6;
vec3 u_xlat7;
vec3 u_xlat8;
bvec3 u_xlatb8;
vec3 u_xlat9;
vec3 u_xlat11;
bool u_xlatb11;
vec3 u_xlat12;
vec2 u_xlat13;
float u_xlat22;
bool u_xlatb22;
float u_xlat30;
float u_xlat32;
float u_xlat33;
void main()
{
    u_xlat0 = texture(_MainTex, vs_TEXCOORD0.xy);
    u_xlat1 = texture(_CameraDepthTexture, vs_TEXCOORD0.xy);
    u_xlat2 = texture(_CameraGBufferTexture2, vs_TEXCOORD0.xy);
    u_xlat30 = _ZBufferParams.x * u_xlat1.x + _ZBufferParams.y;
    u_xlat30 = float(1.0) / u_xlat30;
    u_xlat1.x = u_xlat2.w * 1.5;
    u_xlatb11 = u_xlat1.x>=(-u_xlat1.x);
    u_xlat1.x = fract(abs(u_xlat1.x));
    u_xlat1.x = (u_xlatb11) ? u_xlat1.x : (-u_xlat1.x);
    u_xlatb1 = u_xlat1.x<0.25;
    u_xlat11.xyz = vec3(u_xlat30) * vs_TEXCOORD1.xyz;
    u_xlat30 = dot(u_xlat11.xyz, u_xlat11.xyz);
    u_xlat30 = sqrt(u_xlat30);
    u_xlat11.xyz = u_xlat11.xyz / vec3(u_xlat30);
    u_xlat2.x = dot(u_xlat11.xyz, _UweVsWaterPlane.xyz);
    u_xlat12.x = (-_UweVsWaterPlane.w) / u_xlat2.x;
    u_xlatb22 = 0.0<u_xlat12.x;
    u_xlat12.x = min(u_xlat30, u_xlat12.x);
    u_xlat12.x = (u_xlatb22) ? u_xlat12.x : u_xlat30;
    u_xlat30 = u_xlat30 + (-u_xlat12.x);
    u_xlat3.xyz = u_xlat11.xyz * vec3(vec3(settingsSampleDistance, settingsSampleDistance, settingsSampleDistance));
    u_xlat4.xyz = u_xlat3.yyy * hlslcc_mtx4x4_UweCameraToVolumeMatrix[1].xyz;
    u_xlat3.xyw = hlslcc_mtx4x4_UweCameraToVolumeMatrix[0].xyz * u_xlat3.xxx + u_xlat4.xyz;
    u_xlat3.xyz = hlslcc_mtx4x4_UweCameraToVolumeMatrix[2].xyz * u_xlat3.zzz + u_xlat3.xyw;
    u_xlat3.xyz = u_xlat3.xyz + hlslcc_mtx4x4_UweCameraToVolumeMatrix[3].xyz;
    u_xlat3.xyz = clamp(u_xlat3.xyz, 0.0, 1.0);
    u_xlat4.y = float(1.0) / _UweVolumeTextureSlices;
    u_xlat22 = u_xlat3.y * _UweVolumeTextureSlices + -0.5;
    u_xlat32 = fract(u_xlat22);
    u_xlat22 = (-u_xlat32) + u_xlat22;
    u_xlat22 = u_xlat22 + u_xlat3.z;
    u_xlat3.w = u_xlat4.y * u_xlat22;
    u_xlat4.x = 0.0;
    u_xlat13.xy = u_xlat3.xw + u_xlat4.xy;
    u_xlat4 = textureLod(_UweExtinctionTexture, u_xlat3.xw, 0.0);
    u_xlat5 = textureLod(_UweExtinctionTexture, u_xlat13.xy, 0.0);
    u_xlat5 = (-u_xlat4) + u_xlat5;
    u_xlat4 = vec4(u_xlat32) * u_xlat5 + u_xlat4;
    u_xlat30 = u_xlat30 + (-u_xlat4.w);
    u_xlat30 = max(u_xlat30, 0.0);
    u_xlatb22 = 0.0<u_xlat30;
    if(u_xlatb22){
        u_xlat12.x = max(u_xlat12.x, 0.0);
        u_xlat5 = textureLod(_UweScatteringTexture, u_xlat3.xw, 0.0);
        u_xlat6 = textureLod(_UweScatteringTexture, u_xlat13.xy, 0.0);
        u_xlat6 = (-u_xlat5) + u_xlat6;
        u_xlat5 = vec4(u_xlat32) * u_xlat6 + u_xlat5;
        u_xlat6 = textureLod(_UweEmissiveTexture, u_xlat3.xw, 0.0);
        u_xlat3 = textureLod(_UweEmissiveTexture, u_xlat13.xy, 0.0);
        u_xlat3.xyz = (-u_xlat6.xyz) + u_xlat3.xyz;
        u_xlat3.xyz = vec3(u_xlat32) * u_xlat3.xyz + u_xlat6.xyz;
        u_xlat5.xyz = u_xlat5.xyz * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale));
        u_xlat6.xyz = u_xlat4.xyz * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale));
        u_xlat12.x = u_xlat4.w + u_xlat12.x;
        u_xlat12.xyz = u_xlat11.xyz * u_xlat12.xxx;
        u_xlat11.x = dot(u_xlat11.xyz, (-_UweFogVsLightDirection.xyz));
        u_xlat11.x = (-_UweFogMiePhaseConst.z) * u_xlat11.x + _UweFogMiePhaseConst.y;
        u_xlat11.x = log2(u_xlat11.x);
        u_xlat11.x = u_xlat11.x * -1.5;
        u_xlat11.x = exp2(u_xlat11.x);
        u_xlat11.x = u_xlat11.x * _UweFogMiePhaseConst.x;
        u_xlat11.xyz = u_xlat11.xxx * u_xlat5.xyz;
        u_xlat33 = dot(_UweFogVsLightDirection.xyz, _UweVsWaterPlane.xyz);
        u_xlat33 = max(u_xlat33, 9.99999975e-05);
        u_xlat5.xyz = _UweFogLightColor.xyz * _UweFogLightColor.www + _UweTopAmbientColor.xyz;
        u_xlat5.xyz = u_xlat5.www * u_xlat5.xyz;
        u_xlat7.xyz = u_xlat6.xyz * vec3(vec3(_UweSunAttenuationFactor, _UweSunAttenuationFactor, _UweSunAttenuationFactor));
        u_xlat8.xyz = u_xlat2.xxx * u_xlat7.xyz;
        u_xlat8.xyz = u_xlat8.xyz / vec3(u_xlat33);
        u_xlat4.xyz = (-u_xlat4.xyz) * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale)) + u_xlat8.xyz;
        u_xlat2.x = dot(u_xlat12.xyz, _UweVsWaterPlane.xyz);
        u_xlat2.x = u_xlat2.x + _UweVsWaterPlane.w;
        u_xlat2.xyz = u_xlat2.xxx * u_xlat7.xyz;
        u_xlat2.xyz = u_xlat2.xyz / vec3(u_xlat33);
        u_xlat7.xyz = vec3(u_xlat30) * u_xlat4.xyz + u_xlat2.xyz;
        u_xlat7.xyz = u_xlat7.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat7.xyz = exp2(u_xlat7.xyz);
        u_xlatb8.xyz = equal(u_xlat4.xyzx, vec4(0.0, 0.0, 0.0, 0.0)).xyz;
        u_xlat9.xyz = vec3(u_xlat30) * u_xlat7.xyz;
        u_xlat2.xyz = u_xlat2.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat2.xyz = exp2(u_xlat2.xyz);
        u_xlat2.xyz = (-u_xlat2.xyz) + u_xlat7.xyz;
        u_xlat2.xyz = u_xlat2.xyz / u_xlat4.xyz;
        {
            vec4 hlslcc_movcTemp = u_xlat2;
            hlslcc_movcTemp.x = (u_xlatb8.x) ? u_xlat9.x : u_xlat2.x;
            hlslcc_movcTemp.y = (u_xlatb8.y) ? u_xlat9.y : u_xlat2.y;
            hlslcc_movcTemp.z = (u_xlatb8.z) ? u_xlat9.z : u_xlat2.z;
            u_xlat2 = hlslcc_movcTemp;
        }
        u_xlat11.xyz = u_xlat11.xyz * u_xlat5.xyz;
        u_xlat11.xyz = u_xlat2.xyz * u_xlat11.xyz;
        u_xlat11.xyz = max(u_xlat11.xyz, vec3(0.0, 0.0, 0.0));
        u_xlat2.xyz = (-vec3(u_xlat30)) * u_xlat6.xyz;
        u_xlat2.xyz = u_xlat2.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat2.xyz = exp2(u_xlat2.xyz);
        u_xlat4.xyz = vec3(u_xlat30) * (-u_xlat6.xyz);
        u_xlat4.xyz = u_xlat4.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat4.xyz = exp2(u_xlat4.xyz);
        u_xlat4.xyz = (-u_xlat4.xyz) + vec3(1.0, 1.0, 1.0);
        u_xlat4.xyz = u_xlat4.xyz / u_xlat6.xyz;
        u_xlat3.xyz = u_xlat3.xyz * u_xlat4.xyz;
        u_xlat3.xyz = max(u_xlat3.xyz, vec3(0.0, 0.0, 0.0));
        u_xlat11.xyz = u_xlat11.xyz + u_xlat3.xyz;
        u_xlat11.xyz = u_xlat0.xyz * u_xlat2.xyz + u_xlat11.xyz;
    } else {
        u_xlat11.xyz = u_xlat0.xyz;
    }
    u_xlat30 = (u_xlatb1) ? 0.0 : _CameraInside;
    u_xlat30 = u_xlat30 + _SpaceTransition;
    u_xlat30 = clamp(u_xlat30, 0.0, 1.0);
    u_xlat0.xyz = u_xlat0.xyz + (-u_xlat11.xyz);
    SV_Target0.xyz = vec3(u_xlat30) * u_xlat0.xyz + u_xlat11.xyz;
    SV_Target0.w = 1.0;
    return;
}

#endif
