// -----------------------------------------------------------------------------
// NostalgIA — Jugabilidad (NostalgIA.Gameplay)
// Archivo: LoopDoor.cs
// Propósito: puerta equivocada del pasillo sin fin: regresa al jugador al inicio.
// -----------------------------------------------------------------------------

using NostalgIA.Core.Events;
using NostalgIA.Gameplay.Player;
using UnityEngine;

namespace NostalgIA.Gameplay.Level
{
    /// <summary>
    /// Al cruzarla, el jugador aparece en otro lugar conservando su velocidad y hacia dónde miraba, como
    /// si el pasillo se conectara consigo mismo.
    /// </summary>
    [RequireComponent(typeof(Collider))]
    public sealed class LoopDoor : MonoBehaviour
    {
        [Tooltip("Lugar donde aparece el jugador. Su frente (+Z) corresponde al sentido en que se cruza esta puerta.")]
        [SerializeField] private Transform destination;
        [Tooltip("Mensajes del HUD; cambia uno por cada vuelta.")]
        [SerializeField] private string[] messages = new string[0];

        private int laps;

        /// <summary>Configura la puerta desde un constructor de editor.</summary>
        public void Configure(Transform target, string[] lines)
        {
            destination = target;
            messages = lines;
        }

        private void Awake() => GetComponent<Collider>().isTrigger = true;

        private void OnTriggerEnter(Collider other)
        {
            if (destination == null || !other.TryGetComponent(out PlayerMotor motor)) return;

            // Giro entre la puerta y su destino: se aplica igual a la posición, la mirada y la velocidad.
            Quaternion turn = destination.rotation * Quaternion.Inverse(transform.rotation);
            Vector3 local = Vector3.ProjectOnPlane(other.transform.position - transform.position, transform.forward);
            local.y = 0f;
            Vector3 velocity = turn * motor.RawVelocity;
            motor.Teleport(destination.position + turn * local, turn * other.transform.rotation);
            motor.SetVelocity(velocity);

            if (messages.Length > 0)
                EventBus<HudMessageRequested>.Raise(new HudMessageRequested(messages[Mathf.Min(laps, messages.Length - 1)]));
            laps++;
        }
    }
}
