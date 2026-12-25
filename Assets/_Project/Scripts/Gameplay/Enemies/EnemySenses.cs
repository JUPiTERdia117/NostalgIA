// -----------------------------------------------------------------------------
// NostalgIA — Jugabilidad (NostalgIA.Gameplay)
// Archivo: EnemySenses.cs
// Propósito: los sentidos de un enemigo: vista con obstáculos, oído y memoria.
// -----------------------------------------------------------------------------

using NostalgIA.Core;
using NostalgIA.Gameplay.Player;
using UnityEngine;

namespace NostalgIA.Gameplay.Enemies
{
    /// <summary>
    /// Lo que un enemigo sabe del jugador. Antes bastaba con estar cerca para ser detectado, incluso
    /// a través de una pared; ahora hay que verlo u oírlo, y si se esconde el enemigo recuerda dónde
    /// lo vio por última vez.
    /// </summary>
    /// <remarks>
    /// Es una clase serializable: cada controlador la tiene como campo y se ajusta desde el Inspector.
    /// La línea de vista usa un rayo cada <see cref="CheckInterval"/> segundos, no cada frame.
    /// </remarks>
    [System.Serializable]
    public sealed class EnemySenses
    {
        private const float CheckInterval = 0.12f;
        private static readonly RaycastHit[] Hits = new RaycastHit[8];

        [Tooltip("Ángulo total de visión, en grados. Una vez alerta, ve hacia todos lados.")]
        [SerializeField, Range(30f, 360f)] private float viewAngle = 200f;
        [Tooltip("Distancia a la que oye al jugador aunque no lo vea, en m (se reduce a la mitad si va agachado o quieto).")]
        [SerializeField, Min(0f)] private float hearingRange = 7f;
        [Tooltip("Segundos que sigue buscándolo después de perderlo de vista.")]
        [SerializeField, Min(0f)] private float memory = 5f;

        private float nextCheck;
        private float lastSeenTime = -999f;
        private PlayerHealth target;
        private PlayerMotor motor;

        /// <summary>Lo ve en este momento, sin nada en medio.</summary>
        public bool CanSee { get; private set; }

        /// <summary>Lo ve o todavía recuerda dónde estaba.</summary>
        public bool IsAware => target != null && !target.IsDead && Time.time - lastSeenTime <= memory;

        /// <summary>Último lugar donde lo vio u oyó.</summary>
        public Vector3 LastKnownPosition { get; private set; }

        /// <summary>Velocidad del jugador, para anticipar hacia dónde va.</summary>
        public Vector3 PlayerVelocity => motor != null ? motor.Velocity : Vector3.zero;

        /// <summary>Revisa los sentidos. Se llama cada frame; el rayo solo sale cada cierto tiempo.</summary>
        /// <param name="self">Enemigo que mira.</param>
        /// <param name="eyeHeight">Altura de los ojos sobre el pivote, en m.</param>
        /// <param name="player">Jugador.</param>
        /// <param name="range">Alcance de la vista, en m.</param>
        public void Tick(Transform self, float eyeHeight, PlayerHealth player, float range)
        {
            if (player != target)
            {
                target = player;
                motor = player != null ? player.GetComponent<PlayerMotor>() : null;
            }
            if (target == null || target.IsDead) { CanSee = false; return; }
            if (Time.time < nextCheck) return;
            // Un poco de azar para que no revisen todos en el mismo frame.
            nextCheck = Time.time + CheckInterval * Random.Range(0.8f, 1.2f);

            Vector3 eye = self.position + Vector3.up * eyeHeight;
            Vector3 body = target.transform.position + Vector3.up * 1.1f;
            Vector3 toPlayer = body - eye;
            float distance = toPlayer.magnitude;

            bool moving = motor != null && motor.HorizontalSpeed > 2.5f;
            bool heard = distance <= hearingRange * (moving ? 1f : 0.5f);
            bool inAngle = IsAware || Vector3.Angle(self.forward, toPlayer) <= viewAngle * 0.5f;

            CanSee = distance <= range && inAngle && HasLineOfSight(eye, body);
            if (CanSee || heard) Notice(target.transform.position);
        }

        /// <summary>Se entera de dónde está el jugador (lo vio, lo oyó, le dolió o le avisó un compañero).</summary>
        public void Notice(Vector3 position)
        {
            LastKnownPosition = position;
            lastSeenTime = Time.time;
        }

        /// <summary>Lo olvida de inmediato.</summary>
        public void Forget()
        {
            lastSeenTime = -999f;
            CanSee = false;
        }

        /// <summary>
        /// Dónde estará el jugador dentro de <paramref name="seconds"/> si sigue igual. La componente
        /// vertical se ignora: al saltar, la predicción apuntaría al cielo.
        /// </summary>
        public Vector3 Predict(float seconds)
        {
            Vector3 velocity = PlayerVelocity;
            velocity.y = 0f;
            return (target != null ? target.transform.position : LastKnownPosition) + velocity * seconds;
        }

        /// <summary>No hay geometría sólida entre dos puntos. Los demás enemigos no tapan la vista.</summary>
        public static bool HasLineOfSight(Vector3 from, Vector3 to)
        {
            Vector3 direction = to - from;
            float distance = direction.magnitude;
            if (distance < 0.01f) return true;
            int count = Physics.RaycastNonAlloc(from, direction / distance, Hits, distance, Layers.Masks.SolidGeometry, QueryTriggerInteraction.Ignore);
            for (int i = 0; i < count; i++)
            {
                Collider hit = Hits[i].collider;
                Transform owner = hit.attachedRigidbody != null ? hit.attachedRigidbody.transform : hit.transform;
                if (!owner.CompareTag(Tags.Enemy) && !owner.CompareTag(Tags.Player)) return false;
            }
            return true;
        }

        /// <summary>Hay piso debajo de un punto (para no perseguir ni saltar hacia el vacío).</summary>
        public static bool HasGround(Vector3 point, float depth = 3f)
        {
            int count = Physics.RaycastNonAlloc(point + Vector3.up * 0.6f, Vector3.down, Hits, depth + 0.6f, Layers.Masks.SolidGeometry, QueryTriggerInteraction.Ignore);
            for (int i = 0; i < count; i++)
            {
                Collider hit = Hits[i].collider;
                Transform owner = hit.attachedRigidbody != null ? hit.attachedRigidbody.transform : hit.transform;
                if (!owner.CompareTag(Tags.Enemy) && !owner.CompareTag(Tags.Player)) return true;
            }
            return false;
        }
    }
}
