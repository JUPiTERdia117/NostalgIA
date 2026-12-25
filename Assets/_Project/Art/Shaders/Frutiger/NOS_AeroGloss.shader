// NostalgIA — NOS/AeroGloss
// Edificios de Verano: plástico y vidrio brillante de los años 2000 (Frutiger Aero).
//   · Degradado aqua en la base que se vuelve blanco hacia arriba.
//   · Luz de agua (cáusticas) que baila en la parte baja de las fachadas.
//   · Borde iridiscente al ver de lado y, en el vidrio, burbujas que suben por dentro.
Shader "NOS/AeroGloss"
{
    Properties
    {
        [MainTexture] _BaseMap ("Textura", 2D) = "white" {}
        [MainColor] _BaseColor ("Tinte", Color) = (1, 1, 1, 1)
        _Metallic ("Metálico", Range(0, 1)) = 0
        _Smoothness ("Pulido", Range(0, 1)) = 0.8
        _AquaColor ("Color aqua de la base", Color) = (0.55, 0.88, 0.95, 1)
        _AquaHeight ("Altura del degradado (m)", Float) = 26
        _CausticColor ("Luz de agua", Color) = (0.55, 0.95, 1, 1)
        _CausticStrength ("Fuerza de la luz de agua", Range(0, 2)) = 0.5
        _Iridescence ("Borde iridiscente", Range(0, 1)) = 0.35
        _Bubbles ("Burbujas (solo vidrio)", Range(0, 1)) = 0
        [Enum(UnityEngine.Rendering.CullMode)] _Cull ("Caras ocultas", Float) = 2
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }

        // Compartido por todos los pases: propiedades y aspecto de la superficie.
        HLSLINCLUDE
        #pragma target 3.5
        #include "../Include/NOS_Surface.hlsl"

        TEXTURE2D(_BaseMap); SAMPLER(sampler_BaseMap);
        CBUFFER_START(UnityPerMaterial)
            float4 _BaseMap_ST;
            half4 _BaseColor, _AquaColor, _CausticColor;
            half _Metallic, _Smoothness, _CausticStrength, _Iridescence, _Bubbles, _Cull;
            float _AquaHeight;
        CBUFFER_END

        // Burbujas detrás del vidrio: círculos en celdas que suben a distinta velocidad por columna.
        half RisingBubbles(float2 uv, float size)
        {
            float2 grid = uv / size;
            float column = floor(grid.x);
            grid.y -= _Time.y * (0.25 + 0.5 * CellValue(float2(column, 3.0)));
            float2 cell = floor(grid);
            float random = CellValue(cell + 11.0);
            float radius = 0.12 + 0.24 * random;
            float2 local = frac(grid) - 0.5;
            float d = length(local);
            float edge = max(fwidth(grid.x), 0.01);
            half ring = smoothstep(radius - 0.09 - edge, radius - 0.02, d) * (1.0 - smoothstep(radius - edge, radius + edge, d));
            half shine = 1.0 - smoothstep(0.0, radius * 0.35, length(local + radius * float2(0.35, -0.35)));
            return step(0.55, random) * saturate(ring + shine) * saturate(1.6 - edge * 4.0);
        }

        void NOS_Surface(NosPoint p, inout NosSurface s)
        {
            half3 base = SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, p.uv * _BaseMap_ST.xy + _BaseMap_ST.zw).rgb * _BaseColor.rgb;
            half3 n = abs(p.normalWS);
            bool isWall = n.y < max(n.x, n.z);
            float2 uv = isWall ? (n.x > n.z ? p.positionWS.zy : p.positionWS.xy) : p.positionWS.xz;

            half low = 1.0h - smoothstep(0.0, 1.0, p.positionWS.y / _AquaHeight);               // 1 abajo, 0 arriba.
            half3 color = base * lerp(half3(0.60, 0.66, 0.70), _AquaColor.rgb * 0.8h, low * 0.75h);   // No es blanco puro: el sol y el Bloom lo quemaban.

            half caustic = Caustics(uv * 0.55, _Time.y * 0.9) * (isWall ? low : 0.35h);
            half facing = saturate(dot(p.normalWS, p.viewWS));
            half rim = pow(1.0h - facing, 3.0h);
            half3 rainbow = 0.5h + 0.5h * cos(6.28318h * (facing * 1.3h + half3(0.0, 0.33, 0.67)) + p.positionWS.y * 0.12);

            s.albedo = lerp(color, color * (0.55h + rainbow), rim * _Iridescence);
            s.emission = _CausticColor.rgb * caustic * _CausticStrength * 0.6h + rainbow * rim * _Iridescence * 0.15h;
            if (_Bubbles > 0.0h)
                s.emission += _CausticColor.rgb * _Bubbles * (RisingBubbles(uv, 1.1) * 0.8h + RisingBubbles(uv + 5.3, 0.55) * 0.4h);
            s.metallic = _Metallic;
            s.smoothness = _Smoothness;
        }
        ENDHLSL

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }
            Cull [_Cull]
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
            Cull [_Cull] ColorMask 0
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
            Cull [_Cull] ColorMask R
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
            Cull [_Cull]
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
