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
uniform 	vec4 _ProjectionParams;
uniform 	vec4 _ZBufferParams;
uniform 	float _UweAboveWaterFogStartDistance;
uniform 	float _Eclipse;
uniform 	vec3 _UweFogVsLightDirection;
uniform 	vec4 _UweFogLightColor;
uniform 	vec3 _UweTopAmbientColor;
uniform 	vec4 _UweVsWaterPlane;
uniform 	vec4 hlslcc_mtx4x4_UweCameraToVolumeMatrix[4];
uniform 	float _UweVolumeTextureSlices;
uniform 	float _UweExtinctionAndScatteringScale;
uniform 	float _UweSunAttenuationFactor;
uniform 	vec3 _UweFogMiePhaseConst;
uniform 	vec4 _SceneFogParams;
uniform 	vec3 _fParams;
uniform 	vec2 _colorCorrection;
uniform 	vec3 _betaR;
uniform 	vec3 _betaM;
uniform 	vec3 _miePhase_g;
uniform 	vec3 _mieConst;
uniform 	vec4 _NightZenithColor;
uniform 	vec3 _SkyMultiplier;
uniform 	vec4 _NightHorizonColor;
uniform 	float _UweFogHeightFallof;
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
vec3 u_xlat9;
vec3 u_xlat10;
bvec3 u_xlatb10;
vec3 u_xlat11;
vec3 u_xlat13;
bool u_xlatb13;
float u_xlat14;
bool u_xlatb14;
vec2 u_xlat15;
vec2 u_xlat25;
float u_xlat26;
bool u_xlatb26;
float u_xlat36;
float u_xlat37;
float u_xlat38;
void main()
{
    u_xlat0 = texture(_MainTex, vs_TEXCOORD0.xy);
    u_xlat1 = texture(_CameraDepthTexture, vs_TEXCOORD0.xy);
    u_xlat2 = texture(_CameraGBufferTexture2, vs_TEXCOORD0.xy);
    u_xlat36 = _ZBufferParams.x * u_xlat1.x + _ZBufferParams.y;
    u_xlat36 = float(1.0) / u_xlat36;
    u_xlat1.x = u_xlat2.w * 1.5;
    u_xlatb13 = u_xlat1.x>=(-u_xlat1.x);
    u_xlat1.x = fract(abs(u_xlat1.x));
    u_xlat1.x = (u_xlatb13) ? u_xlat1.x : (-u_xlat1.x);
    u_xlatb1 = u_xlat1.x<0.25;
    u_xlat13.xyz = vec3(u_xlat36) * vs_TEXCOORD1.xyz;
    u_xlat36 = dot(u_xlat13.xyz, u_xlat13.xyz);
    u_xlat36 = sqrt(u_xlat36);
    u_xlat13.xyz = u_xlat13.xyz / vec3(u_xlat36);
    u_xlat2.x = dot(u_xlat13.xyz, _UweVsWaterPlane.xyz);
    u_xlat14 = (-_UweVsWaterPlane.w) / u_xlat2.x;
    u_xlatb26 = 0.0<u_xlat14;
    u_xlat14 = min(u_xlat36, u_xlat14);
    u_xlat14 = (u_xlatb26) ? u_xlat14 : u_xlat36;
    u_xlat36 = u_xlat36 + (-u_xlat14);
    u_xlat3.xyz = u_xlat13.xyz * vec3(vec3(settingsSampleDistance, settingsSampleDistance, settingsSampleDistance));
    u_xlat4.xyz = u_xlat3.yyy * hlslcc_mtx4x4_UweCameraToVolumeMatrix[1].xyz;
    u_xlat3.xyw = hlslcc_mtx4x4_UweCameraToVolumeMatrix[0].xyz * u_xlat3.xxx + u_xlat4.xyz;
    u_xlat3.xyz = hlslcc_mtx4x4_UweCameraToVolumeMatrix[2].xyz * u_xlat3.zzz + u_xlat3.xyw;
    u_xlat3.xyz = u_xlat3.xyz + hlslcc_mtx4x4_UweCameraToVolumeMatrix[3].xyz;
    u_xlat3.xyz = clamp(u_xlat3.xyz, 0.0, 1.0);
    u_xlat4.y = float(1.0) / _UweVolumeTextureSlices;
    u_xlat26 = u_xlat3.y * _UweVolumeTextureSlices + -0.5;
    u_xlat38 = fract(u_xlat26);
    u_xlat26 = (-u_xlat38) + u_xlat26;
    u_xlat26 = u_xlat26 + u_xlat3.z;
    u_xlat3.w = u_xlat4.y * u_xlat26;
    u_xlat4.x = 0.0;
    u_xlat15.xy = u_xlat3.xw + u_xlat4.xy;
    u_xlat4 = textureLod(_UweExtinctionTexture, u_xlat3.xw, 0.0);
    u_xlat5 = textureLod(_UweExtinctionTexture, u_xlat15.xy, 0.0);
    u_xlat5 = (-u_xlat4) + u_xlat5;
    u_xlat4 = vec4(u_xlat38) * u_xlat5 + u_xlat4;
    u_xlat36 = u_xlat36 + (-u_xlat4.w);
    u_xlat36 = max(u_xlat36, 0.0);
    u_xlatb26 = 0.0<u_xlat36;
    if(u_xlatb26){
        u_xlat26 = max(u_xlat14, 0.0);
        u_xlat5 = textureLod(_UweScatteringTexture, u_xlat3.xw, 0.0);
        u_xlat6 = textureLod(_UweScatteringTexture, u_xlat15.xy, 0.0);
        u_xlat6 = (-u_xlat5) + u_xlat6;
        u_xlat5 = vec4(u_xlat38) * u_xlat6 + u_xlat5;
        u_xlat6 = textureLod(_UweEmissiveTexture, u_xlat3.xw, 0.0);
        u_xlat3 = textureLod(_UweEmissiveTexture, u_xlat15.xy, 0.0);
        u_xlat3.xyz = (-u_xlat6.xyz) + u_xlat3.xyz;
        u_xlat3.xyz = vec3(u_xlat38) * u_xlat3.xyz + u_xlat6.xyz;
        u_xlat5.xyz = u_xlat5.xyz * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale));
        u_xlat6.xyz = u_xlat4.xyz * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale));
        u_xlat26 = u_xlat4.w + u_xlat26;
        u_xlat7.xyz = u_xlat13.xyz * vec3(u_xlat26);
        u_xlat26 = dot(u_xlat13.xyz, (-_UweFogVsLightDirection.xyz));
        u_xlat26 = (-_UweFogMiePhaseConst.z) * u_xlat26 + _UweFogMiePhaseConst.y;
        u_xlat26 = log2(u_xlat26);
        u_xlat26 = u_xlat26 * -1.5;
        u_xlat26 = exp2(u_xlat26);
        u_xlat26 = u_xlat26 * _UweFogMiePhaseConst.x;
        u_xlat5.xyz = vec3(u_xlat26) * u_xlat5.xyz;
        u_xlat26 = dot(_UweFogVsLightDirection.xyz, _UweVsWaterPlane.xyz);
        u_xlat26 = max(u_xlat26, 9.99999975e-05);
        u_xlat8.xyz = _UweFogLightColor.xyz * _UweFogLightColor.www + _UweTopAmbientColor.xyz;
        u_xlat8.xyz = u_xlat5.www * u_xlat8.xyz;
        u_xlat9.xyz = u_xlat6.xyz * vec3(vec3(_UweSunAttenuationFactor, _UweSunAttenuationFactor, _UweSunAttenuationFactor));
        u_xlat10.xyz = u_xlat2.xxx * u_xlat9.xyz;
        u_xlat10.xyz = u_xlat10.xyz / vec3(u_xlat26);
        u_xlat4.xyz = (-u_xlat4.xyz) * vec3(vec3(_UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale, _UweExtinctionAndScatteringScale)) + u_xlat10.xyz;
        u_xlat38 = dot(u_xlat7.xyz, _UweVsWaterPlane.xyz);
        u_xlat38 = u_xlat38 + _UweVsWaterPlane.w;
        u_xlat7.xyz = vec3(u_xlat38) * u_xlat9.xyz;
        u_xlat7.xyz = u_xlat7.xyz / vec3(u_xlat26);
        u_xlat9.xyz = vec3(u_xlat36) * u_xlat4.xyz + u_xlat7.xyz;
        u_xlat9.xyz = u_xlat9.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat9.xyz = exp2(u_xlat9.xyz);
        u_xlatb10.xyz = equal(u_xlat4.xyzx, vec4(0.0, 0.0, 0.0, 0.0)).xyz;
        u_xlat11.xyz = vec3(u_xlat36) * u_xlat9.xyz;
        u_xlat7.xyz = u_xlat7.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat7.xyz = exp2(u_xlat7.xyz);
        u_xlat7.xyz = (-u_xlat7.xyz) + u_xlat9.xyz;
        u_xlat4.xyz = u_xlat7.xyz / u_xlat4.xyz;
        {
            vec4 hlslcc_movcTemp = u_xlat4;
            hlslcc_movcTemp.x = (u_xlatb10.x) ? u_xlat11.x : u_xlat4.x;
            hlslcc_movcTemp.y = (u_xlatb10.y) ? u_xlat11.y : u_xlat4.y;
            hlslcc_movcTemp.z = (u_xlatb10.z) ? u_xlat11.z : u_xlat4.z;
            u_xlat4 = hlslcc_movcTemp;
        }
        u_xlat5.xyz = u_xlat5.xyz * u_xlat8.xyz;
        u_xlat4.xyz = u_xlat4.xyz * u_xlat5.xyz;
        u_xlat4.xyz = max(u_xlat4.xyz, vec3(0.0, 0.0, 0.0));
        u_xlat5.xyz = (-vec3(u_xlat36)) * u_xlat6.xyz;
        u_xlat5.xyz = u_xlat5.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat5.xyz = exp2(u_xlat5.xyz);
        u_xlat7.xyz = vec3(u_xlat36) * (-u_xlat6.xyz);
        u_xlat7.xyz = u_xlat7.xyz * vec3(1.44269502, 1.44269502, 1.44269502);
        u_xlat7.xyz = exp2(u_xlat7.xyz);
        u_xlat7.xyz = (-u_xlat7.xyz) + vec3(1.0, 1.0, 1.0);
        u_xlat6.xyz = u_xlat7.xyz / u_xlat6.xyz;
        u_xlat3.xyz = u_xlat3.xyz * u_xlat6.xyz;
        u_xlat3.xyz = max(u_xlat3.xyz, vec3(0.0, 0.0, 0.0));
        u_xlat3.xyz = u_xlat3.xyz + u_xlat4.xyz;
        u_xlat3.xyz = u_xlat0.xyz * u_xlat5.xyz + u_xlat3.xyz;
    } else {
        u_xlat3.xyz = u_xlat0.xyz;
    }
    u_xlat36 = u_xlat14 + (-_UweAboveWaterFogStartDistance);
    u_xlat36 = max(u_xlat36, 0.0);
    u_xlatb14 = 0.0<u_xlat36;
    if(u_xlatb14){
        u_xlat36 = u_xlat36 * _ProjectionParams.w;
        u_xlat14 = u_xlat36 * 0.00999999978;
        u_xlat4.xyz = u_xlat13.xyz / vec3(u_xlat14);
        u_xlat26 = dot(u_xlat4.xyz, u_xlat4.xyz);
        u_xlat26 = inversesqrt(u_xlat26);
        u_xlat13.x = dot(u_xlat13.xyz, _UweFogVsLightDirection.xyz);
        u_xlat25.x = u_xlat4.y * u_xlat26 + _fParams.y;
        u_xlat37 = min(u_xlat14, _fParams.y);
        u_xlat25.x = u_xlat37 * u_xlat25.x;
        u_xlat25.x = max(u_xlat25.x, _fParams.y);
        u_xlat25.xy = vec2(8.0, 1.20000005) / u_xlat25.xx;
        u_xlat26 = (-_Eclipse) + 1.0;
        u_xlat25.xy = u_xlat25.xy * vec2(u_xlat26);
        u_xlat4.xyz = u_xlat25.xxx * _NightZenithColor.xyz;
        u_xlat5.xyz = (-_NightZenithColor.xyz) * u_xlat25.xxx + vec3(2.0, 2.0, 2.0);
        u_xlat4.xyz = u_xlat4.xyz * u_xlat5.xyz;
        u_xlat5.xyz = u_xlat25.yyy * _betaM.xyz;
        u_xlat5.xyz = _betaR.xyz * u_xlat25.xxx + u_xlat5.xyz;
        u_xlat5.xyz = u_xlat5.xyz * vec3(-1.44269502, -1.44269502, -1.44269502);
        u_xlat5.xyz = exp2(u_xlat5.xyz);
        u_xlat6.xyz = u_xlat4.xyz * u_xlat5.xyz;
        u_xlat7.xyz = (-u_xlat5.xyz) + vec3(1.0, 1.0, 1.0);
        u_xlat5.xyz = (-u_xlat5.xyz) * u_xlat4.xyz + u_xlat7.xyz;
        u_xlat5.xyz = _SkyMultiplier.xxx * u_xlat5.xyz + u_xlat6.xyz;
        u_xlat6.xyz = u_xlat25.yyy * u_xlat5.xyz;
        u_xlat6.xyz = u_xlat6.xyz / u_xlat5.xxx;
        u_xlat6.xyz = u_xlat6.xyz * _mieConst.xyz;
        u_xlat25.x = (-_miePhase_g.z) * u_xlat13.x + _miePhase_g.y;
        u_xlat25.x = log2(u_xlat25.x);
        u_xlat25.x = u_xlat25.x * -1.5;
        u_xlat25.x = exp2(u_xlat25.x);
        u_xlat25.x = u_xlat25.x * _miePhase_g.x;
        u_xlat37 = (-_fParams.z) + 1.0;
        u_xlat36 = u_xlat36 * 0.00999999978 + (-u_xlat37);
        u_xlat36 = clamp(u_xlat36, 0.0, 1.0);
        u_xlat37 = (-u_xlat36) + 1.0;
        u_xlat36 = _fParams.z * u_xlat37 + u_xlat36;
        u_xlat6.xyz = u_xlat25.xxx * u_xlat6.xyz;
        u_xlat6.xyz = vec3(u_xlat36) * u_xlat6.xyz;
        u_xlat5.xyz = u_xlat5.xyz * vec3(0.75, 0.75, 0.75) + u_xlat6.xyz;
        u_xlat36 = u_xlat13.x * u_xlat13.x + 1.0;
        u_xlat36 = u_xlat36 * _SkyMultiplier.y;
        u_xlat13.xyz = u_xlat4.xyz * _NightHorizonColor.xyz;
        u_xlat13.xyz = u_xlat5.xyz * vec3(u_xlat36) + u_xlat13.xyz;
        u_xlat13.xyz = u_xlat13.xyz * vec3(-1.44269502, -1.44269502, -1.44269502);
        u_xlat13.xyz = exp2(u_xlat13.xyz);
        u_xlat13.xyz = (-u_xlat13.xyz) + vec3(1.0, 1.0, 1.0);
        u_xlat13.xyz = u_xlat13.xyz * _colorCorrection.xxx;
        u_xlat13.xyz = log2(u_xlat13.xyz);
        u_xlat13.xyz = u_xlat13.xyz * _colorCorrection.yyy;
        u_xlat13.xyz = exp2(u_xlat13.xyz);
        u_xlat36 = u_xlat14 * _ProjectionParams.z + _fParams.x;
        u_xlat36 = max(u_xlat36, 0.0);
        u_xlat36 = u_xlat36 * _SceneFogParams.x;
        u_xlat36 = exp2((-u_xlat36));
        u_xlat36 = min(u_xlat36, 1.0);
        u_xlat2.x = u_xlat2.x * _UweFogHeightFallof;
        u_xlat2.x = clamp(u_xlat2.x, 0.0, 1.0);
        u_xlat14 = (-u_xlat36) + 1.0;
        u_xlat36 = u_xlat2.x * u_xlat14 + u_xlat36;
        u_xlat2.x = u_xlat13.y + u_xlat13.x;
        u_xlat2.x = u_xlat13.z + u_xlat2.x;
        u_xlat14 = _UweFogHeightFallof * 0.100000001;
        u_xlat14 = _SceneFogParams.x * 0.0500000007 + u_xlat14;
        u_xlat14 = clamp(u_xlat14, 0.0, 1.0);
        u_xlat2.xzw = u_xlat2.xxx * vec3(0.333333343, 0.333333343, 0.333333343) + (-u_xlat13.xyz);
        u_xlat13.xyz = vec3(u_xlat14) * u_xlat2.xzw + u_xlat13.xyz;
        u_xlat2.xyz = (-u_xlat13.xyz) + u_xlat3.xyz;
        u_xlat3.xyz = vec3(u_xlat36) * u_xlat2.xyz + u_xlat13.xyz;
    }
    u_xlat36 = (u_xlatb1) ? 0.0 : _CameraInside;
    u_xlat36 = u_xlat36 + _SpaceTransition;
    u_xlat36 = clamp(u_xlat36, 0.0, 1.0);
    u_xlat0.xyz = u_xlat0.xyz + (-u_xlat3.xyz);
    SV_Target0.xyz = vec3(u_xlat36) * u_xlat0.xyz + u_xlat3.xyz;
    SV_Target0.w = 1.0;
    return;
}

#endif
