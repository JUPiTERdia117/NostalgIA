// NostalgIA — NOS/DreamSurface
// Pisos, muros y piedra de Otoño: lugares conocidos pero equivocados. Un solo shader con 5 patrones:
//   0 Damero · 1 Tapiz con rayas y rombos · 2 Azulejo de alberca · 3 Piedra vieja · 4 Liso
// Como en el Tutorial, el patrón sale de la posición (no hay texturas ni UVs). Encima se agregan
// manchas de humedad, hojas secas en lo que mira hacia arriba y celdas «equivocadas» que fallan.
Shader "NOS/DreamSurface"
{
    Properties
    {
        [Enum(Damero, 0, Tapiz, 1, Azulejo, 2, Piedra, 3, Liso, 4)] _Pattern ("Patrón", Float) = 0
        _ColorA ("Color A", Color) = (0.85, 0.8, 0.86, 1)
        _ColorB ("Color B", Color) = (0.16, 0.12, 0.2, 1)
        _JointColor ("Color de juntas o rayas", Color) = (0.3, 0.27, 0.36, 1)
        _CellSize ("Tamaño de la celda (m)", Float) = 1
        _Smoothness ("Pulido", Range(0, 1)) = 0.6
        _Stains ("Humedad y desgaste", Range(0, 1)) = 0.45
        _Leaves ("Hojas secas (caras hacia arriba)", Range(0, 1)) = 0
        _LeafColorA ("Hoja 1", Color) = (0.9, 0.33, 0.08, 1)
        _LeafColorB ("Hoja 2", Color) = (0.95, 0.62, 0.12, 1)
        [HDR] _GlitchColor ("Celdas que fallan", Color) = (0.25, 1.4, 1.5, 1)
        _Glitch ("Cantidad de fallas", Range(0, 1)) = 0
        [Toggle] _ObjectSpace ("El patrón viaja con el objeto (piezas móviles)", Float) = 0
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }

        // Compartido por todos los pases: propiedades y aspecto de la superficie.
        HLSLINCLUDE
        #pragma target 3.5
        #include "../Include/NOS_Surface.hlsl"
        CBUFFER_START(UnityPerMaterial)
            half4 _ColorA, _ColorB, _JointColor, _LeafColorA, _LeafColorB, _GlitchColor;
            float _Pattern, _CellSize, _ObjectSpace;
            half _Smoothness, _Stains, _Leaves, _Glitch;
        CBUFFER_END

        // Hojas sobre el piso: una por celda, girada y corrida al azar. Devuelve color y cobertura.
        half4 FallenLeaves(float2 xz, float size, float seed, half amount)
        {
            float2 grid = xz / size;
            float2 cell = floor(grid);
            float random = CellValue(cell + seed);
            float angle = CellValue(cell + seed + 41.0) * TWO_PI;
            float2 q = frac(grid) - 0.5 - 0.3 * (float2(CellValue(cell + seed + 9.0), CellValue(cell + seed + 23.0)) - 0.5);
            q = float2(q.x * cos(angle) - q.y * sin(angle), q.x * sin(angle) + q.y * cos(angle));
            float width = 0.15 * sqrt(saturate(1.0 - q.x * q.x / 0.09)) * (1.0 + 0.35 * cos(q.x * 34.0));   // Silueta con picos.
            float edge = max(max(fwidth(grid.x), fwidth(grid.y)), 0.01);
            half mask = (1.0 - smoothstep(width - edge, width + edge, abs(q.y))) * step(abs(q.x), 0.3) * step(random, amount);
            half vein = 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.025 + edge, abs(q.y)));
            half3 color = lerp(_LeafColorA.rgb, _LeafColorB.rgb, CellValue(cell + seed + 3.0)) * vein * (0.6 + 0.5 * random);
            return half4(color, mask * saturate(1.7 - edge * 3.5));
        }

        void NOS_Surface(NosPoint p, inout NosSurface s)
        {
            bool local = _ObjectSpace > 0.5;
            float3 pos = local ? p.positionOS : p.positionWS;
            half3 n = abs(local ? p.normalOS : p.normalWS);
            bool isWall = n.y < max(n.x, n.z);
            float2 uv = isWall ? (n.x > n.z ? pos.zy : pos.xy) : pos.xz;

            float2 grid = uv / _CellSize;
            float2 cell = floor(grid), inside = frac(grid);
            float2 pixel = max(fwidth(grid), 1e-4);
            float2 border = min(inside, 1.0 - inside);                                 // Distancia a la orilla de la celda.
            float blur = saturate(1.6 - max(pixel.x, pixel.y) * 2.2);                   // 0 cuando la celda es más chica que un píxel.
            float random = CellValue(cell);

            half3 color = _ColorA.rgb;
            half joint = 0, smoothness = _Smoothness;
            half3 bump = 0;

            if (_Pattern < 0.5)                                                         // Damero
            {
                float2 wave = saturate((abs(frac(grid * 0.5) - 0.5) - 0.25) / pixel + 0.5);
                half checker = lerp(0.5, abs(wave.x - wave.y), blur);
                color = lerp(_ColorB.rgb, _ColorA.rgb, checker) * (0.9 + 0.2 * random);
                joint = (1.0 - smoothstep(0.008, 0.008 + pixel.x * 1.5, min(border.x, border.y))) * blur * 0.6;
            }
            else if (_Pattern < 1.5)                                                    // Tapiz: rayas anchas y rombos.
            {
                half stripe = smoothstep(0.22, 0.22 + pixel.x * 2.0, abs(inside.x - 0.5));
                color = lerp(_ColorA.rgb, _ColorB.rgb, lerp(0.55, stripe, blur));
                float2 d = abs(float2(inside.x - 0.5, frac(grid.y * 0.8) - 0.5));
                float rhombus = d.x * 1.9 + d.y;
                joint = smoothstep(0.05 + pixel.x * 3.0, 0.05, abs(rhombus - 0.2)) * blur * 0.7;
                smoothness *= 0.35;
            }
            else if (_Pattern < 2.5)                                                    // Azulejo de alberca
            {
                float edge = min(border.x, border.y);
                joint = (1.0 - smoothstep(0.03, 0.03 + pixel.x * 1.5, edge)) * blur;
                color = lerp(_ColorA.rgb, _ColorB.rgb, step(0.86, random) * 0.8 + 0.12 * random);
                bump.xy = (inside - 0.5) * smoothstep(0.12, 0.0, edge) * 0.5 * blur;     // Orillas redondeadas.
                smoothness *= 1.0 - 0.6 * joint;
            }
            else if (_Pattern < 3.5)                                                    // Piedra
            {
                float rough = SoftNoise(uv * 1.3) * 0.6 + SoftNoise(uv * 4.1) * 0.3 + SoftNoise(uv * 11.0) * 0.1;
                color = lerp(_ColorB.rgb, _ColorA.rgb, smoothstep(0.25, 0.75, rough));
                joint = smoothstep(0.035, 0.0, abs(SoftNoise(uv * 0.9 + 31.0) - 0.5)) * 0.55;    // Grietas.
                smoothness *= 0.4 + 0.6 * rough;
            }
            color = lerp(color, _JointColor.rgb, joint);

            // Humedad: manchas que en los muros escurren hacia abajo y dejan el piso más brillante (mojado).
            float2 drip = isWall ? float2(uv.x * 0.9, uv.y * 0.18) : uv * 0.45;
            half damp = smoothstep(0.45, 0.8, SoftNoise(drip) * 0.65 + SoftNoise(drip * 3.3 + 5.0) * 0.35) * _Stains;
            color *= 1.0 - 0.5 * damp;
            if (!isWall) smoothness = lerp(smoothness, 0.94, damp * 0.8);

            // Celda equivocada: por momentos deja de ser material y se ve como un hueco en la simulación.
            float beat = floor(_Time.y * 2.5 + random * 9.0);
            half fail = step(1.0 - 0.06 * _Glitch, CellValue(cell + 19.0)) * step(0.45, CellValue(float2(beat, random * 50.0)));
            half3 emission = _GlitchColor.rgb * fail * (0.35 + 0.65 * step(0.5, frac(inside.y * 9.0 - _Time.y * 2.0))) * blur;

            half up = smoothstep(0.7, 0.9, p.normalWS.y);
            if (_Leaves > 0.0h && up > 0.0h)
            {
                half patch = smoothstep(0.3, 0.75, SoftNoise(pos.xz * 0.22 + 3.0));        // Se amontonan por zonas.
                half4 a = FallenLeaves(pos.xz, 0.42, 0.0, _Leaves * (0.25 + 0.75 * patch));
                half4 b = FallenLeaves(pos.xz + 0.21, 0.31, 60.0, _Leaves * (0.15 + 0.85 * patch));
                color = lerp(lerp(color, b.rgb * 0.75, b.a * up), a.rgb, a.a * up);
                half cover = max(a.a, b.a) * up;
                smoothness = lerp(smoothness, 0.2, cover);
                emission *= 1.0 - cover;
            }

            s.albedo = color;
            s.emission = emission;
            s.smoothness = smoothness;
            s.normalWS = isWall ? p.normalWS : normalize(p.normalWS + half3(bump.x, 0, bump.y));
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
