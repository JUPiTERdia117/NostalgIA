// -----------------------------------------------------------------------------
// NostalgIA — Jugabilidad (NostalgIA.Gameplay)
// Archivo: PendulumMotion.cs
// Propósito: balanceo de péndulos y columpios.
// -----------------------------------------------------------------------------

using UnityEngine;

namespace NostalgIA.Gameplay.Level
{
    /// <summary>
    /// Gira de un lado a otro sobre un eje local: θ(t) = A·sin(2π·t / T + φ). Si el objeto tiene
    /// <see cref="Rigidbody"/> se mueve en física (péndulos que golpean); si no, solo es decorado.
    /// </summary>
    [DisallowMultipleComponent]
    public sealed class PendulumMotion : MonoBehaviour
    {
        [Tooltip("Eje de giro en espacio local.")]
        [SerializeField] private Vector3 axis = Vector3.forward;
        [Tooltip("Ángulo máximo hacia cada lado, en grados.")]
        [SerializeField, Range(0f, 90f)] private float amplitude = 50f;
        [Tooltip("Segundos de una ida y vuelta.")]
        [SerializeField, Min(0.3f)] private float period = 3.2f;
        [Tooltip("Desfase, de 0 a 1.")]
        [SerializeField, Range(0f, 1f)] private float phase;

        private Quaternion rest;
        private Rigidbody body;

        /// <summary>Configura el balanceo desde un constructor de editor.</summary>
        public void Configure(Vector3 newAxis, float degrees, float seconds, float newPhase)
        {
            axis = newAxis;
            amplitude = degrees;
            period = seconds;
            phase = newPhase;
        }

        private void Awake()
        {
            rest = transform.localRotation;
            body = GetComponent<Rigidbody>();
        }

        private Quaternion Pose()
        {
            float angle = amplitude * Mathf.Sin((Time.time / period + phase) * Mathf.PI * 2f);
            return rest * Quaternion.AngleAxis(angle, axis);
        }

        private void FixedUpdate()
        {
            if (body == null) return;
            Quaternion parent = transform.parent != null ? transform.parent.rotation : Quaternion.identity;
            body.MoveRotation(parent * Pose());
        }

        private void Update()
        {
            if (body == null) transform.localRotation = Pose();
        }
    }
}
