// -----------------------------------------------------------------------------
// NostalgIA — Presentación (NostalgIA.Presentation)
// Archivo: DreamFloat.cs
// Propósito: objetos de decorado que flotan y giran muy despacio.
// -----------------------------------------------------------------------------

using UnityEngine;

namespace NostalgIA.Presentation.Environment
{
    /// <summary>Flotación lenta para puertas, sillas y ventanas perdidas en la niebla. Solo decorado.</summary>
    [DisallowMultipleComponent]
    public sealed class DreamFloat : MonoBehaviour
    {
        [SerializeField, Min(0f)] private float height = 0.5f;
        [SerializeField, Min(0.5f)] private float period = 9f;
        [SerializeField] private Vector3 degreesPerSecond = new Vector3(0f, 3f, 0f);

        private Vector3 home;
        private float seed;

        /// <summary>Configura la flotación desde un constructor de editor.</summary>
        public void Configure(float newHeight, float newPeriod, Vector3 spin)
        {
            height = newHeight;
            period = newPeriod;
            degreesPerSecond = spin;
        }

        private void Awake()
        {
            home = transform.position;
            seed = home.x * 0.37f + home.z * 0.21f;
        }

        private void Update()
        {
            transform.position = home + Vector3.up * (Mathf.Sin(Time.time / period * Mathf.PI * 2f + seed) * height);
            transform.Rotate(degreesPerSecond * Time.deltaTime, Space.Self);
        }
    }
}
