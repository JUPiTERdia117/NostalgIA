// NostalgIA — NOS/DreamFoliage
// Copas de los árboles de Otoño. Los datos vienen pintados en los vértices desde Blender:
//   R = variación de color por hoja · G = sombra (0 adentro de la copa, 1 afuera) · A = cuánto la mueve el viento.
// Las hojas dejan pasar la luz: a contraluz del sol se encienden y sirven de guía entre la niebla.
Shader "NOS/DreamFoliage"
{
    Properties
    {
        _ColorA ("Hoja roja", Color) = (0.72, 0.16, 0.06, 1)
        _ColorB ("Hoja naranja", Color) = (0.95, 0.42, 0.07, 1)
        _ColorC ("Hoja dorada", Color) = (1.0, 0.72, 0.18, 1)
        _Translucency ("Luz que atraviesa", Range(0, 3)) = 1.2
        _SelfGlow ("Brillo propio (guía en la niebla)", Range(0, 1)) = 0.12
        _WindStrength ("Viento (m)", Range(0, 0.6)) = 0.14
        _WindSpeed ("Velocidad del viento", Float) = 1.3
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }

        // Compartido por todos los pases: propiedades y aspecto de la superficie.
        HLSLINCLUDE
        #pragma target 3.5
        #include "../Include/NOS_Surface.hlsl"
        #define NOS_HAS_VERTEX
        #define NOS_TRANSLUCENT
        CBUFFER_START(UnityPerMaterial)
            half4 _ColorA, _ColorB, _ColorC;
            half _Translucency, _SelfGlow;
            float _WindStrength, _WindSpeed;
        CBUFFER_END

        // Vaivén lento de toda la rama más un temblor rápido de cada hoja.
        void NOS_Vertex(inout float3 positionWS, half4 color, float2 uv)
        {
            float t = _Time.y * _WindSpeed;
            float sway = sin(t + dot(positionWS.xz, float2(0.35, 0.22)));
            float flutter = sin(t * 6.1 + dot(positionWS, float3(3.1, 4.7, 2.3)) + color.r * 20.0);
            positionWS += float3(sway, flutter * 0.35, sway * 0.6 + flutter * 0.25) * _WindStrength * color.a;
        }

        void NOS_Surface(NosPoint p, inout NosSurface s)
        {
            float tree = CellValue(floor(UNITY_MATRIX_M._m03_m23 * 0.7));                 // Cada árbol tiende a un tono.
            float t = saturate(p.color.r * 0.75 + tree * 0.35);
            half3 leaf = t < 0.5 ? lerp(_ColorA.rgb, _ColorB.rgb, t * 2.0) : lerp(_ColorB.rgb, _ColorC.rgb, t * 2.0 - 1.0);
            s.albedo = leaf * lerp(0.45h, 1.0h, p.color.g);
            s.translucency = leaf * _Translucency * p.color.g;
            s.emission = leaf * _SelfGlow * p.color.g;
            s.occlusion = lerp(0.4h, 1.0h, p.color.g);
            s.smoothness = 0.15;
        }
        ENDHLSL

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }
            Cull Off
            HLSLPROGRAM
            #pragma vertex NosVert
            #pragma fragment NosFrag
            #include_with_pragmas "../Include/NOS_LitKeywords.hlsl"
            #define NOS_PASS_FORWARD
            #include "../Include/NOS_LitCore.hlsl"
            ENDHLSL
        }
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }
            Cull Off ColorMask 0
            HLSLPROGRAM
            #pragma vertex NosVert
            #pragma fragment NosFragDepth
            #pragma multi_compile_instancing
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW
            #define NOS_PASS_SHADOW
            #include "../Include/NOS_LitCore.hlsl"
            ENDHLSL
        }
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode" = "DepthOnly" }
            Cull Off ColorMask R
            HLSLPROGRAM
            #pragma vertex NosVert
            #pragma fragment NosFragDepth
            #pragma multi_compile_instancing
            #define NOS_PASS_DEPTH
            #include "../Include/NOS_LitCore.hlsl"
            ENDHLSL
        }
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }
            Cull Off
            HLSLPROGRAM
            #pragma vertex NosVert
            #pragma fragment NosFragNormals
            #pragma multi_compile_instancing
            #pragma multi_compile_fragment _ _GBUFFER_NORMALS_OCT
            #define NOS_PASS_NORMALS
            #include "../Include/NOS_LitCore.hlsl"
            ENDHLSL
        }
        Pass
        {
            Name "Meta"
            Tags { "LightMode" = "Meta" }
            Cull Off
            HLSLPROGRAM
            #pragma vertex NosVert
            #pragma fragment NosFragMeta
            #define NOS_PASS_META
            #include "../Include/NOS_LitCore.hlsl"
            ENDHLSL
        }
    }
    FallBack "Hidden/Universal Render Pipeline/FallbackError"
}
