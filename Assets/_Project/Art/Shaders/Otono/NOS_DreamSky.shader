// NostalgIA — NOS/DreamSky
// Cielo de Otoño: atardecer vaporwave ahogado en niebla.
//   · Sol gigante con franjas que se van abriendo hacia abajo (símbolo del vaporwave), casi apagado.
//   · Dos bancos de nubes lentas y un resplandor magenta alrededor del sol.
//   · Estrellas de cuatro puntas muy tenues arriba. El horizonte termina en el color de la niebla:
//     así el nivel y el cielo se funden y no se ve dónde acaba el mundo.
Shader "NOS/DreamSky"
{
    Properties
    {
        _ZenithColor ("Cénit", Color) = (0.10, 0.08, 0.20, 1)
        _MidColor ("Medio", Color) = (0.36, 0.22, 0.42, 1)
        _FogColor ("Horizonte (igual a la niebla)", Color) = (0.46, 0.38, 0.52, 1)
        [HDR] _SunTop ("Sol arriba", Color) = (1.7, 1.15, 0.65, 1)
        [HDR] _SunBottom ("Sol abajo", Color) = (1.6, 0.35, 0.75, 1)
        _SunDirection ("Dirección del sol", Vector) = (0.12, 0.17, 1, 0)
        _SunSize ("Tamaño del sol (radio)", Range(0.05, 0.6)) = 0.27
        _CloudColor ("Nubes", Color) = (0.62, 0.42, 0.58, 1)
        _CloudAmount ("Cantidad de nubes", Range(0, 1)) = 0.6
        _Stars ("Estrellas", Range(0, 2)) = 0.7
    }
    SubShader
    {
        Tags { "Queue" = "Background" "RenderType" = "Background" "PreviewType" = "Skybox" "RenderPipeline" = "UniversalPipeline" }
        Cull Off ZWrite Off

        Pass
        {
            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #include "../Include/NOS_Surface.hlsl"
            CBUFFER_START(UnityPerMaterial)
                half4 _ZenithColor, _MidColor, _FogColor, _SunTop, _SunBottom, _CloudColor;
                float4 _SunDirection;
                float _SunSize, _CloudAmount, _Stars;
            CBUFFER_END

            struct Varyings { float4 positionCS : SV_POSITION; float3 dir : TEXCOORD0; };
            Varyings Vert(float4 positionOS : POSITION)
            {
                Varyings o;
                o.positionCS = TransformObjectToHClip(positionOS.xyz);
                o.dir = positionOS.xyz;
                return o;
            }

            // Capa de nubes estiradas en horizontal; `height` es la altura del plano donde viven.
            half Clouds(float3 dir, float height, float speed)
            {
                float2 p = dir.xz / (dir.y + height);
                float n = SoftNoise(p * float2(1.4, 3.0) + _Time.y * speed) * 0.55 + SoftNoise(p * float2(3.1, 7.0) - _Time.y * speed * 1.6) * 0.3
                        + SoftNoise(p * float2(7.0, 15.0)) * 0.15;
                return smoothstep(0.95 - _CloudAmount * 0.6, 1.0 - _CloudAmount * 0.25, n);
            }

            half4 Frag(Varyings i) : SV_Target
            {
                float3 dir = normalize(i.dir);
                float up = saturate(dir.y);
                half3 color = lerp(_FogColor.rgb, _MidColor.rgb, smoothstep(0.02, 0.28, up));
                color = lerp(color, _ZenithColor.rgb, smoothstep(0.25, 0.85, up));

                // Ejes del disco del sol para poder dibujarlo en 2D.
                float3 sun = normalize(_SunDirection.xyz);
                float3 right = normalize(cross(float3(0, 1, 0), sun)), top = cross(sun, right);
                float2 disc = float2(dot(dir, right), dot(dir, top)) / _SunSize;
                float front = step(0.0, dot(dir, sun));
                float radius = length(disc);
                float edge = fwidth(radius) + 0.004;

                float gap = 0.04 + 0.20 * saturate(0.35 - disc.y);                          // Las franjas se abren hacia abajo.
                float stripe = frac(disc.y * 5.5 - _Time.y * 0.05);
                half cut = disc.y < 0.35 ? smoothstep(gap, gap + 0.08, stripe) : 1.0;
                half mask = (1.0 - smoothstep(1.0 - edge, 1.0 + edge, radius)) * front;
                half3 sunColor = lerp(_SunBottom.rgb, _SunTop.rgb, saturate(disc.y * 0.5 + 0.5));
                half haze = smoothstep(-0.02, 0.22, dir.y);                                 // La niebla se come la parte baja.
                color += _SunBottom.rgb * front * exp(-radius * 1.35) * 0.34;               // Resplandor.
                color = lerp(color, sunColor, mask * cut * lerp(0.25, 0.92, haze));

                if (dir.y > 0.0)
                {
                    half low = Clouds(dir, 0.16, 0.010), high = Clouds(dir, 0.5, 0.006);
                    half3 lit = _CloudColor.rgb * (0.75 + 0.9 * front * exp(-radius * 0.9));
                    color = lerp(color, lit, high * 0.35 * smoothstep(0.05, 0.3, dir.y));
                    color = lerp(color, lit * 0.8, low * 0.6 * smoothstep(0.0, 0.12, dir.y));

                    // Estrellas: una cruz fina en algunas celdas del cielo.
                    float2 sky = dir.xz / (dir.y + 0.6) * 22.0;
                    float2 cell = floor(sky), q = abs(frac(sky) - 0.5);
                    float random = CellValue(cell + 100.0);
                    float cross4 = max(exp(-q.x * 60.0 - q.y * 9.0), exp(-q.y * 60.0 - q.x * 9.0));
                    color += step(0.955, random) * cross4 * _Stars * smoothstep(0.3, 0.7, dir.y) * (1.0 - mask) * (0.6 + 0.4 * sin(_Time.y * 1.5 + random * 90.0));
                }
                return half4(color, 1);
            }
            ENDHLSL
        }
    }
}
