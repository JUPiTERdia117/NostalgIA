// NostalgIA — NOS/AeroGrass
// Pasto de Verano. Usa la misma textura de pasto de siempre y le suma, sin geometría extra:
//   · Ráfagas de viento: bandas claras que recorren las colinas.
//   · Variación de color a gran escala y una segunda lectura girada: la textura ya no se ve repetida.
//   · Margaritas dibujadas con matemáticas y un borde celeste (reflejo del cielo) al ver de lado.
Shader "NOS/AeroGrass"
{
    Properties
    {
        [MainTexture] _BaseMap ("Textura de pasto", 2D) = "white" {}
        [MainColor] _BaseColor ("Tinte", Color) = (1, 1, 1, 1)
        [Normal] _BumpMap ("Normales", 2D) = "bump" {}
        _BumpScale ("Fuerza de las normales", Float) = 1
        _DryColor ("Zonas soleadas", Color) = (1.25, 1.2, 0.55, 1)
        _LushColor ("Zonas húmedas", Color) = (0.55, 0.95, 0.75, 1)
        _MacroSize ("Tamaño de las zonas (m)", Float) = 22
        _WindColor ("Brillo de la ráfaga", Color) = (0.55, 0.85, 0.35, 1)
        _WindSpeed ("Velocidad del viento", Float) = 1.4
        _RimColor ("Borde de cielo", Color) = (0.35, 0.75, 0.9, 1)
        _Flowers ("Cantidad de margaritas", Range(0, 0.3)) = 0.09
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }

        // Compartido por todos los pases: propiedades y aspecto de la superficie.
        HLSLINCLUDE
        #pragma target 3.5
        #include "../Include/NOS_Surface.hlsl"

        TEXTURE2D(_BaseMap); SAMPLER(sampler_BaseMap);
        TEXTURE2D(_BumpMap); SAMPLER(sampler_BumpMap);
        CBUFFER_START(UnityPerMaterial)
            float4 _BaseMap_ST;
            half4 _BaseColor, _DryColor, _LushColor, _WindColor, _RimColor;
            float _BumpScale, _MacroSize, _WindSpeed, _Flowers;
        CBUFFER_END

        // Margaritas: el suelo se parte en celdas de 45 cm y en algunas crece una flor.
        half3 Daisies(float2 xz, half3 grass, float facing)
        {
            float2 grid = xz / 0.45;
            float pixel = max(fwidth(grid).x, fwidth(grid).y);
            float2 cell = floor(grid);
            float random = CellValue(cell);
            if (random > _Flowers) return grass;                                  // La mayoría de las celdas no tiene flor.
            float2 local = frac(grid) - 0.5 - 0.22 * (float2(CellValue(cell + 7.0), CellValue(cell + 31.0)) - 0.5);
            float radius = length(local);
            float petals = 0.17 + 0.05 * cos(atan2(local.y, local.x) * 7.0 + random * 40.0);   // 7 pétalos.
            float edge = max(pixel, 0.01);
            float flower = 1.0 - smoothstep(petals - edge, petals + edge, radius);
            float center = 1.0 - smoothstep(0.065 - edge, 0.065 + edge, radius);
            half3 color = lerp(half3(0.95, 0.97, 1.0), half3(1.0, 0.72, 0.1), center);
            return lerp(grass, color, flower * facing * saturate(1.5 - pixel * 3.0));           // De lejos se apagan: no parpadean.
        }

        void NOS_Surface(NosPoint p, inout NosSurface s)
        {
            float2 xz = p.positionWS.xz;
            float2 uv = p.uv * _BaseMap_ST.xy + _BaseMap_ST.zw;
            float zone = SoftNoise(xz / _MacroSize) * 0.65 + SoftNoise(xz / (_MacroSize * 0.31) + 17.0) * 0.35;

            // Dos lecturas de la textura (la segunda girada y más grande) mezcladas por zonas: rompe la repetición.
            float2 turned = float2(uv.x * 0.42 - uv.y * 0.31, uv.x * 0.31 + uv.y * 0.42);
            half3 grass = lerp(SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, uv).rgb,
                               SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, turned).rgb, smoothstep(0.35, 0.65, zone));
            half blade = saturate(dot(grass, half3(0.3, 0.6, 0.1)) * 2.2h);               // Qué tan clara es la hoja de pasto.
            half3 color = grass * _BaseColor.rgb * lerp(_LushColor.rgb, _DryColor.rgb, smoothstep(0.25, 0.75, zone));

            // Ráfaga: onda en la dirección del viento, deformada con ruido para que no sea una línea recta.
            float wave = dot(xz, float2(0.16, 0.09)) + SoftNoise(xz * 0.07) * 4.0 - _Time.y * _WindSpeed * 0.6;
            half gust = smoothstep(0.72, 1.0, sin(wave) * 0.5 + 0.5) * smoothstep(0.3, 0.7, SoftNoise(xz * 0.05 + _Time.y * 0.05));
            color += _WindColor.rgb * gust * blade * 0.22h;

            half facing = smoothstep(0.75, 0.95, p.normalWS.y);
            color = Daisies(xz, color, facing);

            half3 bump = UnpackNormalScale(SAMPLE_TEXTURE2D(_BumpMap, sampler_BumpMap, uv), _BumpScale);
            bump.xy += gust * 0.35h * half2(cos(wave * 5.0), sin(wave * 4.0));           // La ráfaga despeina las normales.
            s.normalWS = normalize(p.tangentWS * bump.x + p.bitangentWS * bump.y + p.normalWS * bump.z);

            half rim = pow(1.0h - saturate(dot(p.normalWS, p.viewWS)), 4.0h);
            s.albedo = color;
            s.emission = _RimColor.rgb * rim * (0.10h + 0.12h * gust);
            s.smoothness = 0.25h + 0.25h * gust;
            s.occlusion = lerp(0.65h, 1.0h, blade);
        }
        ENDHLSL

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }
            Cull Back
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
            Cull Back ColorMask 0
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
            Cull Back ColorMask R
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
            Cull Back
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
