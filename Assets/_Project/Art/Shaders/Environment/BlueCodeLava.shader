// NostalgIA — Lava de código (Tutorial)
// Piso letal: una alberca azul con código de terminal que baja, una capa de código
// tenue detrás (más lenta, parece más lejana) y líneas de barrido tipo monitor CRT.
// La capa de atrás está hundida de verdad: se desplaza según el ángulo desde el que la miras.
// Debajo corre una corriente pixelada de «magma» con vetas calientes que late. El magma y la
// profundidad se encienden en cada material (el menú usa este mismo shader sin ellos).
// Es Unlit: el brillo del código lo multiplica _GlowIntensity y el Bloom hace el resto.

Shader "Tutorial/BlueCodeLava"
{
    Properties
    {
        _BaseColor ("Pool Blue Color", Color) = (0.02, 0.25, 0.95, 1.0)
        _DeepColor ("Deep Blue Vignette", Color) = (0.01, 0.12, 0.65, 1.0)
        _CodeColor ("Code Text Color", Color) = (0.92, 0.97, 1.0, 1.0)
        _GlowIntensity ("Code Glow Intensity", Range(0.5, 5.0)) = 2.0
        _ScrollSpeed ("Scroll Speed (Down)", Float) = 1.6
        _WorldScale ("Code Scale (World Units)", Float) = 5
        [HDR] _HotColor ("Vetas calientes", Color) = (3.0, 1.1, 0.12, 1)
        _HotStrength ("Fuerza de las vetas (0 = sin magma)", Range(0, 2)) = 0
        _FlowSize ("Tamaño de la corriente (m)", Float) = 5
        _Depth ("Profundidad de la capa de atrás (m)", Range(0, 3)) = 0
    }

    SubShader
    {
        Tags { "RenderType" = "Opaque" "Queue" = "Geometry" "RenderPipeline" = "UniversalPipeline" }

        Pass
        {
            Tags { "LightMode" = "UniversalForward" }
            Cull Off   // Se ve por las dos caras.

            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                float4 _BaseColor;
                float4 _DeepColor;
                float4 _CodeColor;
                float _GlowIntensity;
                float _ScrollSpeed;
                float _WorldScale;
                float4 _HotColor;
                float _HotStrength, _FlowSize, _Depth;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; float3 normalOS : NORMAL; float2 uv : TEXCOORD0; };
            struct Varyings   { float4 positionCS : SV_POSITION; float2 uv : TEXCOORD0; float3 positionWS : TEXCOORD1; float3 normalWS : TEXCOORD2; };

            // 16 caracteres de 5×5 píxeles; cada uno guardado en los 25 bits de un entero.
            static const uint GLYPHS[16] =
            {
                0x0E8B52E, 0x04C421F, 0x1F09C2F, 0x1F0985F,  // 0 1 2 3
                0x1F87C1F, 0x0E8FE31, 0x0F8420F, 0x1E8FA5E,  // E A C B
                0x0E8422E, 0x1040100, 0x1151151, 0x1F87221,  // ( ; / P
                0x1F1111F, 0x0F8383E, 0x1F21084, 0x0000840   // D S T .
            };

            // Número de 0 a 1, siempre el mismo para la misma celda: decide qué carácter va y cuánto
            // mide cada línea. Es una fórmula aritmética (Interleaved Gradient Noise), no un hash.
            float CellValue(float2 cell) { return frac(52.9829189 * frac(dot(cell, float2(0.06711056, 0.00583715)))); }

            // 1 si el punto `local` (0 a 1 dentro de la celda) cae en un píxel encendido del carácter.
            // La celda se parte en 7×7 y el carácter ocupa el 5×5 del centro (el borde separa letras).
            float Glyph(uint id, float2 local)
            {
                int2 g = int2(floor(local * 7.0)) - 1;
                if (any(g < 0) || any(g > 4)) return 0;
                return (GLYPHS[id & 15] >> ((4 - g.y) * 5 + (4 - g.x))) & 1;
            }

            // Ruido suave de 0 a 1 entre las cuatro esquinas de la celda.
            float SoftNoise(float2 p)
            {
                float2 i = floor(p), f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                float4 h = frac(sin(float4(dot(i, float2(127.1, 311.7)), dot(i + float2(1, 0), float2(127.1, 311.7)),
                                           dot(i + float2(0, 1), float2(127.1, 311.7)), dot(i + 1.0, float2(127.1, 311.7)))) * 43758.5453);
                return lerp(lerp(h.x, h.y, f.x), lerp(h.z, h.w, f.x), f.y);
            }

            // Cuánto cambia la UV al hundirse `depth` metros siguiendo la mirada (parallax).
            // Con las derivadas de pantalla se obtiene hacia dónde crece U y V en el mundo.
            float2 ParallaxOffset(float3 positionWS, float3 normalWS, float2 uv, float depth)
            {
                float3 view = normalize(_WorldSpaceCameraPos - positionWS);
                float3 dpx = ddx(positionWS), dpy = ddy(positionWS);
                float2 dux = ddx(uv), duy = ddy(uv);
                float3 a = cross(dpy, normalWS), b = cross(normalWS, dpx);
                float area = dot(dpx, a);
                float3 gradU = (a * dux.x + b * duy.x) / area, gradV = (a * dux.y + b * duy.y) / area;
                float3 sink = -view / max(abs(dot(view, normalWS)), 0.25) * depth;
                return float2(dot(gradU, sink), dot(gradV, sink));
            }

            Varyings Vert(Attributes input)
            {
                Varyings output;
                output.positionWS = TransformObjectToWorld(input.positionOS.xyz);
                output.normalWS = TransformObjectToWorldNormal(input.normalOS);
                output.positionCS = TransformWorldToHClip(output.positionWS);
                output.uv = input.uv;
                return output;
            }

            half4 Frag(Varyings input) : SV_Target
            {
                float scroll = _Time.y * _ScrollSpeed;
                float2 grid = input.uv * _WorldScale * float2(28.0, 56.0);   // Una celda = un carácter.

                // Capa de enfrente: renglones de código que bajan.
                float2 p = grid + float2(0.0, scroll * 8.0);
                float2 cell = floor(p);
                float col = fmod(abs(cell.x), 36.0);                                              // Cada renglón mide 36 columnas.
                float row = CellValue(float2(cell.y, 1.0));                                       // Algunas filas quedan vacías.
                float indent = 9.0 + 4.0 * floor(3.0 * CellValue(float2(floor(cell.y / 5.0), 2.0))); // Sangría compartida por 5 filas.
                float lineEnd = indent + floor(18.0 * CellValue(float2(cell.y, 3.0)));            // Largo de la línea.
                bool isText = (col >= 1.0 && col <= 5.0 && row > 0.25)                             // Número de línea.
                           || (col >= indent && col <= lineEnd && row > 0.12);                    // Código.
                float r = CellValue(cell);
                float front = (isText && r > 0.16) ? Glyph(uint(r * 64.0), frac(p)) : 0.0;

                // Capa de atrás: pocos caracteres, tenues y más lentos (da profundidad).
                float2 sunk = ParallaxOffset(input.positionWS, normalize(input.normalWS), input.uv, _Depth) * _WorldScale * float2(28.0, 56.0);
                float2 q = grid + sunk + float2(3.5, scroll * 4.5);
                float rb = CellValue(floor(q) + 19.0);
                float back = (rb > 0.72 && CellValue(float2(floor(q.y), 4.0)) > 0.4) ? 0.22 * Glyph(uint(rb * 32.0), frac(q)) : 0.0;

                // Fondo: líneas de barrido de monitor y un pulso lento.
                float2 w = input.uv * _WorldScale * 10.0;
                float scanLines = 0.93 + 0.07 * sin((w.y * 80.0 + scroll * 20.0) * PI);
                float pulse = 0.88 + 0.12 * sin(_Time.y * 2.5 + w.x * 0.8);

                float3 color = lerp(_DeepColor.rgb, _BaseColor.rgb, scanLines * pulse);

                // Corriente: ruido en bloques de 25 cm (pixelado, como todo el nivel) con vetas donde vale ~0,5.
                float2 flow = (floor(input.positionWS.xz * 4.0) + 0.5) / (4.0 * _FlowSize);
                float stream = SoftNoise(flow + float2(0.0, _Time.y * 0.12) + SoftNoise(flow * 1.7 - _Time.y * 0.08) * 1.5);
                float vein = pow(saturate(1.0 - abs(stream - 0.5) * 7.0), 2.0) * (0.75 + 0.25 * sin(_Time.y * 1.7 + stream * 9.0));
                color *= lerp(1.0, 0.55 + 0.75 * stream, saturate(_HotStrength * 2.0));  // Zonas frías más oscuras.
                color += _HotColor.rgb * vein * _HotStrength * 0.35;

                color = lerp(color, _CodeColor.rgb * 0.65, back);
                color = lerp(color, _CodeColor.rgb * _GlowIntensity, front);
                return half4(color, 1.0);
            }
            ENDHLSL
        }
    }
    FallBack "Universal Render Pipeline/Unlit"
}
