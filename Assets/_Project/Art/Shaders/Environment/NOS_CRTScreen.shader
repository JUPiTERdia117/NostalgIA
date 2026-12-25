// NostalgIA — NOS/CRTScreen
// Pantalla de monitor viejo, dibujada por completo en el shader (sin videos ni texturas).
// La usan los monitores del Tutorial y los bustos con cabeza de televisión de Otoño.
//   0 Código   · 1 Estática · 2 Ojo que sigue a la cámara · 3 Carita · 4 Barras de color · 5 Al azar
// Encima de cualquier imagen van las líneas del CRT, el brillo que baja y la curvatura del vidrio.
Shader "NOS/CRTScreen"
{
    Properties
    {
        [Enum(Codigo, 0, Estatica, 1, Ojo, 2, Carita, 3, Barras, 4, Al azar, 5)] _Mode ("Imagen", Float) = 5
        [HDR] _Tint ("Color de la imagen", Color) = (0.35, 0.75, 1.6, 1)
        [HDR] _AlertTint ("Color en alerta", Color) = (2.6, 0.15, 0.3, 1)
        _Alert ("Alerta (0 a 1, la controla el juego)", Range(0, 1)) = 0
        _Brightness ("Brillo", Range(0, 4)) = 1.4
        _Seed ("Variación", Float) = 0
    }
    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" "Queue" = "Geometry" }

        HLSLINCLUDE
        #pragma target 3.5
        #include "../Include/NOS_Surface.hlsl"
        CBUFFER_START(UnityPerMaterial)
            half4 _Tint, _AlertTint;
            float _Mode, _Alert, _Brightness, _Seed;
        CBUFFER_END
        ENDHLSL

        Pass
        {
            Name "Forward"
            Tags { "LightMode" = "UniversalForward" }
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_instancing
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Fog.hlsl"

            struct Attributes { float4 positionOS : POSITION; float2 uv : TEXCOORD0; UNITY_VERTEX_INPUT_INSTANCE_ID };
            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv : TEXCOORD0;
                float4 lookFog : TEXCOORD1;            // xy: hacia dónde está la cámara, z: niebla, w: número propio del objeto.
                float3 positionWS : TEXCOORD2;
            };

            Varyings Vert(Attributes input)
            {
                Varyings o;
                UNITY_SETUP_INSTANCE_ID(input);
                o.positionWS = TransformObjectToWorld(input.positionOS.xyz);
                o.positionCS = TransformWorldToHClip(o.positionWS);
                o.uv = input.uv;
                float3 toCamera = normalize(TransformWorldToObject(_WorldSpaceCameraPos));
                float3 origin = UNITY_MATRIX_M._m03_m13_m23;
                o.lookFog = float4(toCamera.xy, ComputeFogFactor(o.positionCS.z), CellValue(floor(origin.xz * 3.0) + floor(origin.y * 5.0) + _Seed));
                return o;
            }

            half Disc(float2 p, float radius) { return 1.0 - smoothstep(radius - 0.025, radius + 0.025, length(p)); }

            // Ojo: esclerótica con párpado que parpadea, iris con anillo y pupila que mira a la cámara.
            half3 Eye(float2 p, float2 look, float random, half3 tint)
            {
                float blinkTime = frac(_Time.y * 0.23 + random);
                float open = smoothstep(0.0, 0.03, abs(blinkTime - 0.5)) * lerp(0.62, 0.86, _Alert);
                float lid = open * (1.0 - p.x * p.x * 1.25);
                half white = smoothstep(0.0, 0.04, lid - abs(p.y));
                float2 q = p - clamp(look * 0.55, -0.42, 0.42);
                half iris = Disc(q, 0.42), pupil = Disc(q, lerp(0.2, 0.1, _Alert)), glint = Disc(q - float2(-0.13, 0.14), 0.06);
                half fibers = 0.6 + 0.4 * sin(atan2(q.y, q.x) * 18.0);
                half3 color = tint * 0.05 + white * (tint * 0.35 + iris * tint * fibers * 1.3);
                return lerp(color, 0.0, pupil * white) + glint * white * 1.5;
            }

            // Carita feliz de los noventa; en alerta la boca se voltea.
            half3 Face(float2 p, half3 tint)
            {
                p = floor(p * 14.0 + 0.5) / 14.0;                                   // Pixelada.
                half eyes = step(abs(abs(p.x) - 0.32), 0.09) * step(abs(p.y - 0.25), 0.16);
                float curve = lerp(p.x * p.x * 0.9 - 0.45, -p.x * p.x * 0.9 - 0.15, step(0.5, _Alert));
                half mouth = step(abs(p.y - curve), 0.08) * step(abs(p.x), 0.55);
                return tint * (0.12 + saturate(eyes + mouth));
            }

            half3 Bars(float2 uv)
            {
                float k = floor(uv.x * 7.0);
                return half3(fmod(k, 4.0) < 2.0, k < 4.0, fmod(k, 2.0) < 1.0) * 0.75;
            }

            half4 Frag(Varyings i) : SV_Target
            {
                float random = i.lookFog.w;
                // Vidrio curvo: la imagen se abomba y las esquinas quedan negras.
                float2 p = i.uv * 2.0 - 1.0;
                p *= 1.0 + 0.09 * dot(p.yx, p.yx);
                half inside = smoothstep(1.02, 0.96, max(abs(p.x), abs(p.y)));

                // Falla de señal: de vez en cuando una franja se corre hacia un lado.
                float tick = floor(_Time.y * 9.0) + random * 100.0;
                float band = floor(p.y * 9.0);
                p.x += step(0.985 - 0.12 * _Alert, CellValue(float2(band, tick))) * 0.35;
                float2 uv = p * 0.5 + 0.5;

                float mode = _Mode > 4.5 ? floor(random * 5.0) : _Mode;
                half3 tint = lerp(_Tint.rgb, _AlertTint.rgb, _Alert);
                half noise = CellValue(floor(uv * float2(120, 90)) + frac(_Time.y * 7.3) * 517.0);

                half3 color;
                if (mode < 0.5)
                {
                    float2 cell = floor(float2(uv.x * 26.0, uv.y * 14.0 + _Time.y * (1.0 + random * 2.0)));
                    float length01 = 0.25 + 0.65 * CellValue(float2(cell.y, random * 40.0));
                    color = tint * (0.06 + step(cell.x / 26.0, length01) * step(0.3, CellValue(cell)) * step(0.3, frac(uv.y * 14.0 + _Time.y * (1.0 + random * 2.0))));
                }
                else if (mode < 1.5) color = lerp(tint, 1.0, 0.5) * noise * 0.8;
                else if (mode < 2.5) color = Eye(p, i.lookFog.xy, random, tint);
                else if (mode < 3.5) color = Face(p, tint);
                else color = Bars(uv);

                float2 lines = i.uv * float2(1.0, 110.0);
                half scan = lerp(0.72 + 0.28 * sin(lines.y * TWO_PI), 0.86, saturate(fwidth(lines.y) * 2.0));   // De lejos, un promedio.
                half roll = 0.85 + 0.3 * smoothstep(0.75, 1.0, frac(i.uv.y + _Time.y * 0.22 + random));
                color = (color * scan * roll + noise * 0.035) * inside * _Brightness;
                color *= 0.94 + 0.06 * sin(_Time.y * 50.0);
                return half4(MixFog(color, InitializeInputDataFog(float4(i.positionWS, 1.0), i.lookFog.z)), 1);
            }
            ENDHLSL
        }
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode" = "DepthOnly" }
            ColorMask R
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_instancing
            struct Attributes { float4 positionOS : POSITION; UNITY_VERTEX_INPUT_INSTANCE_ID };
            float4 Vert(Attributes input) : SV_POSITION { UNITY_SETUP_INSTANCE_ID(input); return TransformObjectToHClip(input.positionOS.xyz); }
            half4 Frag() : SV_Target { return 0; }
            ENDHLSL
        }
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }
            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma multi_compile_instancing
            struct Attributes { float4 positionOS : POSITION; float3 normalOS : NORMAL; UNITY_VERTEX_INPUT_INSTANCE_ID };
            struct Varyings { float4 positionCS : SV_POSITION; float3 normalWS : TEXCOORD0; };
            Varyings Vert(Attributes input)
            {
                Varyings o;
                UNITY_SETUP_INSTANCE_ID(input);
                o.positionCS = TransformObjectToHClip(input.positionOS.xyz);
                o.normalWS = TransformObjectToWorldNormal(input.normalOS);
                return o;
            }
            half4 Frag(Varyings i) : SV_Target { return half4(normalize(i.normalWS), 0); }
            ENDHLSL
        }
    }
    FallBack "Hidden/Universal Render Pipeline/FallbackError"
}
