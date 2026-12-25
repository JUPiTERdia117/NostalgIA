// -----------------------------------------------------------------------------
// NostalgIA — Presentación (NostalgIA.Presentation)
// Archivo: FlickerLight.cs
// Propósito: tubos fluorescentes que fallan.
// -----------------------------------------------------------------------------

using UnityEngine;

namespace NostalgIA.Presentation.Environment
{
    /// <summary>Apaga y prende una luz y su tubo con ruido: casi siempre encendida, con ratos de falla.</summary>
    [DisallowMultipleComponent]
    public sealed class FlickerLight : MonoBehaviour
    {
        private static readonly int EmissionId = Shader.PropertyToID("_EmissionColor");

        [SerializeField] private Light target;
        [SerializeField] private Renderer tube;
        [SerializeField] private int tubeMaterialIndex = 1;
        [Tooltip("Qué tan seguido falla: 0 nunca, 1 casi siempre.")]
        [SerializeField, Range(0f, 1f)] private float unrest = 0.35f;

        private MaterialPropertyBlock block;
        private Color emission;
        private float intensity;
        private float seed;

        /// <summary>Configura la lámpara desde un constructor de editor.</summary>
        public void Configure(Light light, Renderer renderer, int materialIndex, float amount)
        {
            target = light;
            tube = renderer;
            tubeMaterialIndex = materialIndex;
            unrest = amount;
        }

        private void Awake()
        {
            block = new MaterialPropertyBlock();
            seed = transform.position.x * 3.1f + transform.position.z * 1.7f;
            if (target != null) intensity = target.intensity;
            if (tube != null) emission = tube.sharedMaterials[tubeMaterialIndex].GetColor(EmissionId);
        }

        private void Update()
        {
            // Un ruido lento decide si está en rato de falla y uno rápido hace el parpadeo.
            bool failing = Mathf.PerlinNoise(Time.time * 0.5f, seed) < unrest;
            float level = failing && Mathf.PerlinNoise(Time.time * 17f, seed + 9f) < 0.5f ? 0.08f : 1f;
            if (target != null) target.intensity = intensity * level;
            if (tube == null) return;
            block.SetColor(EmissionId, emission * level);
            tube.SetPropertyBlock(block, tubeMaterialIndex);
        }
    }
}
