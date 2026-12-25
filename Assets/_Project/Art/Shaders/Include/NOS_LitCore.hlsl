// NostalgIA — base común de las superficies iluminadas (pasto, edificios y todo Otoño).
//
// Aquí vive lo repetitivo: vértices, luz horneada, sombras, niebla y los pases de profundidad.
// Cada shader solo escribe (en su HLSLINCLUDE, con los tipos de NOS_Surface.hlsl):
//   · NOS_Surface(p, s): de qué color y qué tan pulido es el punto `p`.
//   · NOS_Vertex(...)  : (opcional, con #define NOS_HAS_VERTEX) cómo se mueve el vértice.
// La iluminación final la calcula UniversalFragmentPBR, la misma función del Lit de Unity.
#ifndef NOS_LIT_CORE_INCLUDED
#define NOS_LIT_CORE_INCLUDED

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
#if defined(NOS_PASS_META)
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/MetaInput.hlsl"
#endif

struct Attributes
{
    float4 positionOS : POSITION;
    float3 normalOS : NORMAL;
    float4 tangentOS : TANGENT;
    float2 uv : TEXCOORD0;
    float2 lightmapUV : TEXCOORD1;
    float2 dynamicUV : TEXCOORD2;
    half4 color : COLOR;
    UNITY_VERTEX_INPUT_INSTANCE_ID
};

struct Varyings
{
    float4 positionCS : SV_POSITION;
    float3 positionWS : TEXCOORD0;
    float3 positionOS : TEXCOORD1;
    half3 normalWS : TEXCOORD2;
    half3 normalOS : TEXCOORD3;
    half4 tangentWS : TEXCOORD4;
    float3 uvFog : TEXCOORD5;      // xy: UV, z: niebla.
    half4 color : TEXCOORD6;
    DECLARE_LIGHTMAP_OR_SH(staticLightmapUV, vertexSH, 7);
#ifdef USE_APV_PROBE_OCCLUSION
    float4 probeOcclusion : TEXCOORD8;
#endif
    UNITY_VERTEX_INPUT_INSTANCE_ID
};

float3 _LightDirection;
float3 _LightPosition;

Varyings NosVert(Attributes input)
{
    Varyings o = (Varyings)0;
    UNITY_SETUP_INSTANCE_ID(input);
    UNITY_TRANSFER_INSTANCE_ID(input, o);

    float3 positionWS = TransformObjectToWorld(input.positionOS.xyz);
#if defined(NOS_HAS_VERTEX)
    NOS_Vertex(positionWS, input.color, input.uv);
#endif
    float3 scale = float3(length(UNITY_MATRIX_M._m00_m10_m20), length(UNITY_MATRIX_M._m01_m11_m21), length(UNITY_MATRIX_M._m02_m12_m22));

    o.positionWS = positionWS;
    o.positionOS = input.positionOS.xyz * scale;
    o.normalWS = TransformObjectToWorldNormal(input.normalOS);
    o.normalOS = input.normalOS;
    o.tangentWS = half4(TransformObjectToWorldDir(input.tangentOS.xyz), input.tangentOS.w * GetOddNegativeScale());
    o.color = input.color;
    o.positionCS = TransformWorldToHClip(positionWS);

#if defined(NOS_PASS_SHADOW)
    #if _CASTING_PUNCTUAL_LIGHT_SHADOW
    float3 lightDir = normalize(_LightPosition - positionWS);
    #else
    float3 lightDir = _LightDirection;
    #endif
    o.positionCS = ApplyShadowClamping(TransformWorldToHClip(ApplyShadowBias(positionWS, o.normalWS, lightDir)));
#elif defined(NOS_PASS_META)
    o.positionCS = UnityMetaVertexPosition(input.positionOS.xyz, input.lightmapUV, input.dynamicUV);
#elif defined(NOS_PASS_FORWARD)
    OUTPUT_LIGHTMAP_UV(input.lightmapUV, unity_LightmapST, o.staticLightmapUV);
    OUTPUT_SH4(positionWS, o.normalWS, GetWorldSpaceNormalizeViewDir(positionWS), o.vertexSH, o.probeOcclusion);
#endif
    o.uvFog = float3(input.uv, ComputeFogFactor(o.positionCS.z));
    return o;
}

NosPoint NosMakePoint(Varyings i, bool front)
{
    NosPoint p;
    p.positionWS = i.positionWS;
    p.positionOS = i.positionOS;
    half side = front ? 1.0h : -1.0h;                 // Las caras de atrás (hojas) usan la normal volteada.
    p.normalWS = normalize(i.normalWS) * side;
    p.normalOS = normalize(i.normalOS) * side;
    p.viewWS = GetWorldSpaceNormalizeViewDir(i.positionWS);
    p.tangentWS = i.tangentWS.xyz;
    p.bitangentWS = cross(p.normalWS, p.tangentWS) * i.tangentWS.w;
    p.uv = i.uvFog.xy;
    p.color = i.color;
    return p;
}

NosSurface NosEvaluate(NosPoint p)
{
    NosSurface s;
    s.albedo = 0.5; s.normalWS = p.normalWS; s.emission = 0; s.translucency = 0;
    s.metallic = 0; s.smoothness = 0.3; s.occlusion = 1;
    NOS_Surface(p, s);
    return s;
}

#if defined(NOS_PASS_FORWARD)
half4 NosFrag(Varyings i, bool front : SV_IsFrontFace) : SV_Target
{
    UNITY_SETUP_INSTANCE_ID(i);
    NosPoint p = NosMakePoint(i, front);
    NosSurface s = NosEvaluate(p);

    InputData d = (InputData)0;
    d.positionWS = p.positionWS;
    d.positionCS = i.positionCS;
    d.normalWS = normalize(s.normalWS);
    d.viewDirectionWS = p.viewWS;
    d.shadowCoord = TransformWorldToShadowCoord(p.positionWS);
    d.normalizedScreenSpaceUV = GetNormalizedScreenSpaceUV(i.positionCS);
    d.fogCoord = InitializeInputDataFog(float4(p.positionWS, 1.0), i.uvFog.z);
#if !defined(LIGHTMAP_ON) && (defined(PROBE_VOLUMES_L1) || defined(PROBE_VOLUMES_L2))
    d.bakedGI = SAMPLE_GI(i.vertexSH, GetAbsolutePositionWS(p.positionWS), d.normalWS, p.viewWS, i.positionCS.xy, i.probeOcclusion, d.shadowMask);
#else
    d.bakedGI = SAMPLE_GI(i.staticLightmapUV, i.vertexSH, d.normalWS);
    d.shadowMask = SAMPLE_SHADOWMASK(i.staticLightmapUV);
#endif

    SurfaceData surface = (SurfaceData)0;
    surface.albedo = s.albedo;
    surface.metallic = s.metallic;
    surface.smoothness = s.smoothness;
    surface.normalTS = half3(0, 0, 1);
    surface.emission = s.emission;
    surface.occlusion = s.occlusion;
    surface.alpha = 1;
    half3 color = UniversalFragmentPBR(d, surface).rgb;

#if defined(NOS_TRANSLUCENT)
    // Luz a contraluz: brilla cuando miro hacia el sol a través de la hoja.
    Light sun = GetMainLight(d.shadowCoord);
    half through = pow(saturate(dot(-p.viewWS, sun.direction)), 3.0h) * 0.8h + saturate(dot(-d.normalWS, sun.direction)) * 0.5h;
    color += s.translucency * sun.color * through * sun.shadowAttenuation;
#endif
    return half4(MixFog(color, d.fogCoord), 1);
}
#endif

#if defined(NOS_PASS_SHADOW) || defined(NOS_PASS_DEPTH)
half4 NosFragDepth(Varyings i) : SV_Target { return i.positionCS.z; }
#endif

#if defined(NOS_PASS_NORMALS)
half4 NosFragNormals(Varyings i, bool front : SV_IsFrontFace) : SV_Target
{
    float3 n = normalize(i.normalWS) * (front ? 1.0 : -1.0);
#if defined(_GBUFFER_NORMALS_OCT)
    return half4(PackFloat2To888(saturate(PackNormalOctQuadEncode(n) * 0.5 + 0.5)), 0);
#else
    return half4(n, 0);
#endif
}
#endif

#if defined(NOS_PASS_META)
// Pase que usa el horneado de luces: le dice cuánto color y cuánta luz propia rebota cada superficie.
half4 NosFragMeta(Varyings i) : SV_Target
{
    NosSurface s = NosEvaluate(NosMakePoint(i, true));
    MetaInput m = (MetaInput)0;
    m.Albedo = s.albedo;
    m.Emission = s.emission;
    return MetaFragment(m);
}
#endif
#endif
