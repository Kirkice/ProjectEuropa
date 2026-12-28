#ifdef VERTEX
#version 420
#extension GL_ARB_explicit_attrib_location : require
#extension GL_ARB_shading_language_420pack : require

in  vec4 in_POSITION0;
layout(location = 0) out vec2 vs_TEXCOORD0;
void main()
{
    gl_Position = in_POSITION0;
    vs_TEXCOORD0.x = in_POSITION0.x * 0.5 + 0.5;
    vs_TEXCOORD0.y = (-in_POSITION0.y) * 0.5 + 0.5;
    return;
}

#endif
#ifdef FRAGMENT
#version 420
#extension GL_ARB_explicit_attrib_location : require
#extension GL_ARB_shading_language_420pack : require
#ifdef GL_ARB_shader_storage_buffer_object
#extension GL_ARB_shader_storage_buffer_object : enable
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
uniform 	int _OutWidth;
uniform 	int _OutHeight;
uniform 	int _DxAddressOffset;
uniform 	int _DyAddressOffset;
uniform 	float _ChoppyScale;
 struct _InputDxyz_type {
	uint[2] value;
};

layout(std430, binding = 0) readonly buffer _InputDxyz {
	_InputDxyz_type _InputDxyz_buf[];
};
layout(location = 0) in  vec2 vs_TEXCOORD0;
layout(location = 0) out vec4 SV_Target0;
vec3 u_xlat0;
int u_xlati0;
uvec2 u_xlatu0;
float u_xlat1;
float u_xlat2;
ivec2 u_xlati2;
void main()
{
    u_xlat0.x = float(_OutWidth);
    u_xlat0.x = u_xlat0.x * vs_TEXCOORD0.x;
    u_xlat1 = float(_OutHeight);
    u_xlat0.y = u_xlat1 * vs_TEXCOORD0.y;
    u_xlatu0.xy = uvec2(u_xlat0.xy);
    u_xlati2.x = _OutWidth * int(u_xlatu0.y) + int(u_xlatu0.x);
    u_xlati0 = int(u_xlatu0.y) + int(u_xlatu0.x);
    u_xlati0 = int(uint(u_xlati0) & 1u);
    u_xlat0.x = (u_xlati0 != 0) ? -1.0 : 1.0;
    u_xlat1 = uintBitsToFloat(_InputDxyz_buf[u_xlati2.x].value[(0 >> 2) + 0]);
    u_xlati2.xy = u_xlati2.xx + ivec2(_DxAddressOffset, _DyAddressOffset);
    SV_Target0.y = u_xlat0.x * u_xlat1;
    u_xlat1 = uintBitsToFloat(_InputDxyz_buf[u_xlati2.x].value[(0 >> 2) + 0]);
    u_xlat2 = uintBitsToFloat(_InputDxyz_buf[u_xlati2.y].value[(0 >> 2) + 0]);
    u_xlat0.z = u_xlat0.x * u_xlat2;
    u_xlat0.x = u_xlat0.x * u_xlat1;
    SV_Target0.xz = u_xlat0.xz * vec2(vec2(_ChoppyScale, _ChoppyScale));
    SV_Target0.w = 0.0;
    return;
}

#endif
