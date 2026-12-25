// NostalgIA — NOS/GazeCone
// Haz de luz de la mirada de los bustos-televisión. Es un cono que se suma a la imagen:
// brilla en los bordes vistos de lado, se apaga hacia la punta y lleva líneas de barrido como la TV.
Shader "NOS/GazeCone"
{
    Properties
    {
        [HDR] _Color ("Color en calma", Color) = (0.25, 0.8, 1.0, 1)
        [HDR] _AlertColor ("Color en alerta", Color) = (2.2, 0.15, 0.3, 1)
        _Alert ("Alerta (0 a 1, la controla el juego)", Range(0, 1)) = 0
        _Strength ("Intensidad", Range(0, 1)) = 0.22
    }
    SubShader
    {
        Tags { "RenderType" = "Transparent" "Queue" = "Transparent" "RenderPipeline" = "UniversalPipeline" }
        Blend One One
        ZWrite Off Cull Off

        Pass
        {
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            CBUFFER_START(UnityPerMaterial)
                half4 _Color, _AlertColor;
                float _Alert, _Strength;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; float3 normalOS : NORMAL; };
            struct Varyings { float4 positionCS : SV_POSITION; float3 positionWS : TEXCOORD0; half3 normalWS : TEXCOORD1; float along : TEXCOORD2; };
            Varyings Vert(Attributes input)
            {
                Varyings o;
                o.positionWS = TransformObjectToWorld(input.positionOS.xyz);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.normalWS = TransformObjectToWorldNormal(input.normalOS);
                o.along = input.positionOS.z;                       // 0 en la pantalla, 1 al final (el cono mide 1 m y se escala).
                return o;
            }

            half4 Frag(Varyings i) : SV_Target
            {
                half facing = abs(dot(normalize(i.normalWS), GetWorldSpaceNormalizeViewDir(i.positionWS)));
                float scene = LinearEyeDepth(SampleSceneDepth(i.positionCS.xy / _ScaledScreenParams.xy), _ZBufferParams);
                half touch = saturate((scene - i.positionCS.w) / 0.8);          // Se funde con lo que toca.
                half fade = saturate(1.0 - i.along) * saturate(i.along * 8.0);
                half lines = 0.88 + 0.12 * sin(i.along * 60.0 - _Time.y * 7.0);
                half near = saturate(i.positionCS.w * 0.12);      // Dentro del haz casi no se ve: no estorba para apuntar.
                return half4(lerp(_Color.rgb, _AlertColor.rgb, _Alert) * facing * fade * lines * touch * near * _Strength * (1.0 + _Alert), 0);
            }
            ENDHLSL
        }
    }
}
