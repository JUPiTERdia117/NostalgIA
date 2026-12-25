// NostalgIA — NOS/FogSea
// Mar de niebla debajo del nivel. Son planos horizontales encimados: cada uno dibuja ruido que se
// mueve y juntos parecen volumen. Donde la niebla toca una isla se desvanece poco a poco (compara su
// profundidad con la de la escena) para que no se vea un corte recto.
Shader "NOS/FogSea"
{
    Properties
    {
        _Color ("Color", Color) = (0.50, 0.41, 0.56, 1)
        _LightColor ("Crestas iluminadas", Color) = (0.85, 0.55, 0.66, 1)
        _Density ("Densidad", Range(0, 1)) = 0.8
        _Size ("Tamaño de los bancos (m)", Float) = 38
        _Speed ("Velocidad", Float) = 0.6
        _Soft ("Suavidad al tocar geometría (m)", Float) = 5
        _FadeEnd ("Distancia de desvanecimiento (m)", Float) = 260
    }
    SubShader
    {
        Tags { "RenderType" = "Transparent" "Queue" = "Transparent-50" "RenderPipeline" = "UniversalPipeline" }
        Blend SrcAlpha OneMinusSrcAlpha
        ZWrite Off Cull Off

        Pass
        {
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_instancing
            #include "../Include/NOS_Surface.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            CBUFFER_START(UnityPerMaterial)
                half4 _Color, _LightColor;
                float _Density, _Size, _Speed, _Soft, _FadeEnd;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; UNITY_VERTEX_INPUT_INSTANCE_ID };
            struct Varyings { float4 positionCS : SV_POSITION; float3 positionWS : TEXCOORD0; };
            Varyings Vert(Attributes input)
            {
                Varyings o;
                UNITY_SETUP_INSTANCE_ID(input);
                o.positionWS = TransformObjectToWorld(input.positionOS.xyz);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                return o;
            }

            half4 Frag(Varyings i) : SV_Target
            {
                float2 p = i.positionWS.xz / _Size + i.positionWS.y * 0.37;                 // Cada capa lee otra zona del ruido.
                float drift = _Time.y * _Speed / _Size;
                float n = SoftNoise(p + drift) * 0.5 + SoftNoise(p * 2.3 - drift * 1.7) * 0.32 + SoftNoise(p * 5.7 + drift * 2.2) * 0.18;

                float2 screen = i.positionCS.xy / _ScaledScreenParams.xy;
                float scene = LinearEyeDepth(SampleSceneDepth(screen), _ZBufferParams);
                float touch = saturate((scene - i.positionCS.w) / _Soft);

                float distanceXZ = distance(i.positionWS, _WorldSpaceCameraPos);
                half alpha = smoothstep(0.28, 0.72, n) * _Density * touch;
                alpha *= saturate(distanceXZ / 6.0);                                        // No tapa la cara al atravesarla.
                half far = smoothstep(_FadeEnd * 0.35, _FadeEnd, distanceXZ);
                half3 color = lerp(lerp(_Color.rgb, _LightColor.rgb, smoothstep(0.5, 0.85, n) * 0.55), _Color.rgb, far);
                return half4(color, saturate(lerp(alpha, touch, far)));
            }
            ENDHLSL
        }
    }
}
