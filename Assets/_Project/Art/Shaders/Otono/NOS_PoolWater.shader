// NostalgIA — NOS/PoolWater
// Agua quieta de la alberca liminal: casi un espejo.
//   · Ondas pequeñas que deforman el reflejo (Reflection Probe) y el fondo.
//   · De frente se ve el azulejo; de lado refleja (Fresnel). Cáusticas y espuma donde toca las paredes.
Shader "NOS/PoolWater"
{
    Properties
    {
        _ShallowColor ("Agua baja", Color) = (0.35, 0.75, 0.78, 0.35)
        _DeepColor ("Agua profunda", Color) = (0.10, 0.22, 0.36, 0.9)
        _DepthRange ("Metros hasta el tono profundo", Float) = 2.2
        _RippleSize ("Tamaño de las ondas (m)", Float) = 1.6
        _RippleStrength ("Fuerza de las ondas", Range(0, 0.4)) = 0.06
        [HDR] _CausticColor ("Luz de agua", Color) = (0.5, 1.1, 1.1, 1)
        [HDR] _GlowColor ("Destello del cielo", Color) = (1.2, 0.45, 0.75, 1)
    }
    SubShader
    {
        Tags { "RenderType" = "Transparent" "Queue" = "Transparent-20" "RenderPipeline" = "UniversalPipeline" }
        Blend SrcAlpha OneMinusSrcAlpha
        ZWrite Off

        Pass
        {
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_fragment _ _REFLECTION_PROBE_BLENDING
            #pragma multi_compile_fragment _ _REFLECTION_PROBE_BOX_PROJECTION
            #pragma multi_compile_fragment _ _REFLECTION_PROBE_ATLAS
            #pragma multi_compile _ _CLUSTER_LIGHT_LOOP
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Fog.hlsl"
            #include "../Include/NOS_Surface.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            CBUFFER_START(UnityPerMaterial)
                half4 _ShallowColor, _DeepColor, _CausticColor, _GlowColor;
                float _DepthRange, _RippleSize, _RippleStrength;
            CBUFFER_END

            struct Varyings { float4 positionCS : SV_POSITION; float3 positionWS : TEXCOORD0; float fog : TEXCOORD1; };
            Varyings Vert(float4 positionOS : POSITION)
            {
                Varyings o;
                o.positionWS = TransformObjectToWorld(positionOS.xyz);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.fog = ComputeFogFactor(o.positionCS.z);
                return o;
            }

            float Height(float2 p) { return SoftNoise(p + _Time.y * 0.35) + 0.5 * SoftNoise(p * 2.3 - _Time.y * 0.5); }

            half4 Frag(Varyings i) : SV_Target
            {
                float2 p = i.positionWS.xz / _RippleSize;
                float h = Height(p);
                float2 slope = float2(Height(p + float2(0.12, 0)) - h, Height(p + float2(0, 0.12)) - h) / 0.12;
                half3 normal = normalize(half3(-slope.x * _RippleStrength, 1, -slope.y * _RippleStrength));
                half3 view = GetWorldSpaceNormalizeViewDir(i.positionWS);

                float2 screen = i.positionCS.xy / _ScaledScreenParams.xy;
                float depth = max(LinearEyeDepth(SampleSceneDepth(screen), _ZBufferParams) - i.positionCS.w, 0.0);
                half deep = saturate(depth / _DepthRange);

                half fresnel = 0.04 + 0.96 * pow(1.0 - saturate(dot(normal, view)), 4.0);
                half3 mirror = GlossyEnvironmentReflection(reflect(-view, normal), i.positionWS, 0.05h, 1.0h, screen);
                half4 water = lerp(_ShallowColor, _DeepColor, deep);
                half caustic = Caustics(i.positionWS.xz * 0.9, _Time.y) * (1.0 - deep);
                half foam = smoothstep(0.14, 0.0, depth) * step(0.35, SoftNoise(i.positionWS.xz * 6.0 + _Time.y * 0.4));

                Light sun = GetMainLight();
                half glint = pow(saturate(dot(normalize(sun.direction + view), normal)), 220.0);
                half3 color = lerp(water.rgb, mirror, fresnel) + _CausticColor.rgb * caustic * 0.28 + _GlowColor.rgb * glint + foam * 0.35;
                half alpha = saturate(max(water.a, fresnel) + caustic * 0.2 + foam * 0.5 + glint);
                return half4(MixFog(color, InitializeInputDataFog(float4(i.positionWS, 1.0), i.fog)), alpha);
            }
            ENDHLSL
        }
    }
}
