// NostalgIA — tipos y utilidades que comparten los shaders de superficie.
#ifndef NOS_SURFACE_INCLUDED
#define NOS_SURFACE_INCLUDED

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

// Lo que un shader sabe del píxel que está pintando.
struct NosPoint
{
    float3 positionWS;   // Posición en el mundo (m).
    float3 positionOS;   // Posición en el objeto, ya con su escala (m): para piezas que se mueven.
    half3 normalWS;      // Hacia dónde mira la cara.
    half3 normalOS;
    half3 viewWS;        // Dirección hacia la cámara.
    half3 tangentWS;
    half3 bitangentWS;
    float2 uv;
    half4 color;         // Color de vértice (lo pinté en Blender: sombra, variación, viento).
};

// Lo que el shader responde.
struct NosSurface
{
    half3 albedo;
    half3 normalWS;
    half3 emission;
    half3 translucency;  // Luz que atraviesa (hojas a contraluz).
    half metallic;
    half smoothness;
    half occlusion;
};


// Número de 0 a 1, siempre el mismo para la misma celda (Interleaved Gradient Noise).
float CellValue(float2 cell) { return frac(52.9829189 * frac(dot(cell, float2(0.06711056, 0.00583715)))); }

// Ruido suave de 0 a 1: mezcla el valor de las cuatro esquinas de la celda.
float SoftNoise(float2 p)
{
    float2 i = floor(p), f = frac(p);
    f = f * f * (3.0 - 2.0 * f);
    float4 h = frac(sin(float4(dot(i, float2(127.1, 311.7)), dot(i + float2(1, 0), float2(127.1, 311.7)),
                               dot(i + float2(0, 1), float2(127.1, 311.7)), dot(i + 1.0, float2(127.1, 311.7)))) * 43758.5453);
    return lerp(lerp(h.x, h.y, f.x), lerp(h.z, h.w, f.x), f.y);
}

// Luz de agua (cáusticas): dos ondas que se cruzan y dejan líneas brillantes donde coinciden.
half Caustics(float2 p, float time)
{
    float2 q = p + 0.35 * float2(sin(p.y * 1.7 + time), cos(p.x * 1.9 - time * 0.8));
    float a = abs(sin(q.x * 1.6 + sin(q.y * 1.3 + time * 0.7)) + sin(q.y * 1.7 - time * 0.5 + sin(q.x * 1.1)));
    return saturate(pow(saturate(1.0 - a * 0.55), 5.0) * 1.6);
}
#endif
