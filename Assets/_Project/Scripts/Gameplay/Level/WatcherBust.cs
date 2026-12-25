// -----------------------------------------------------------------------------
// NostalgIA — Jugabilidad (NostalgIA.Gameplay)
// Archivo: WatcherBust.cs
// Propósito: busto con cabeza de televisión que vigila una zona con su mirada.
// -----------------------------------------------------------------------------

using NostalgIA.Core.Damage;
using NostalgIA.Core.Events;
using NostalgIA.Core.Lifecycle;
using NostalgIA.Core.State;
using NostalgIA.Gameplay.Enemies;
using NostalgIA.Gameplay.Player;
using UnityEngine;

namespace NostalgIA.Gameplay.Level
{
    /// <summary>
    /// Peligro propio de Otoño. La cabeza barre de lado a lado; si la mirada alcanza al jugador, lo sigue
    /// y la pantalla se pone roja. Quien se queda a la vista pierde un corazón. Las columnas tapan la
    /// mirada y un objeto lanzado a la cabeza rompe la pantalla para siempre.
    /// </summary>
    /// <remarks>
    /// La parte visual (color de la pantalla y del haz) vive en <c>WatcherBustVisuals</c>, que solo lee
    /// <see cref="Alert"/> e <see cref="IsBroken"/>.
    /// </remarks>
    [DisallowMultipleComponent]
    public sealed class WatcherBust : MonoBehaviour, IImpactReceiver, IResettable, IAlertSource
    {
        [Header("Piezas")]
        [Tooltip("Cabeza que gira (su frente es +Z).")]
        [SerializeField] private Transform head;
        [Tooltip("Objeto que se destruye al romper la pantalla. Lo usa DefeatUnlockController para abrir la salida.")]
        [SerializeField] private GameObject core;

        [Header("Mirada")]
        [Tooltip("Alcance de la mirada, en m.")]
        [SerializeField, Min(2f)] private float range = 20f;
        [Tooltip("Medio ángulo del cono, en grados.")]
        [SerializeField, Range(4f, 40f)] private float halfAngle = 13f;
        [Tooltip("Cuánto barre hacia cada lado, en grados.")]
        [SerializeField, Range(0f, 170f)] private float sweep = 55f;
        [Tooltip("Segundos de una ida y vuelta.")]
        [SerializeField, Min(1f)] private float sweepPeriod = 7f;
        [Tooltip("Desfase del barrido, de 0 a 1.")]
        [SerializeField, Range(0f, 1f)] private float phase;
        [Tooltip("Inclinación hacia abajo mientras barre, en grados.")]
        [SerializeField] private float pitch = 10f;
        [Tooltip("Velocidad con la que sigue al jugador, en grados por segundo. Corriendo de lado se le puede ganar.")]
        [SerializeField, Min(5f)] private float trackSpeed = 42f;

        [Header("Daño")]
        [Tooltip("Segundos seguidos a la vista antes de perder un corazón.")]
        [SerializeField, Min(0.3f)] private float exposureTime = 1.8f;
        [Tooltip("Fuerza mínima del golpe que rompe la pantalla, en newtons.")]
        [SerializeField, Min(0f)] private float breakForce = 40f;

        /// <summary>Después de un golpe, todos los bustos parpadean estos segundos: da tiempo de cubrirse.</summary>
        private const float SharedRest = 3.5f;

        // Compartido entre todos los bustos, para que varios no quiten corazones uno tras otro.
        private static float restUntil;

        private PlayerHealth player;
        private Quaternion restRotation;
        private float exposure;

        /// <summary>De 0 (tranquilo) a 1 (a punto de hacer daño).</summary>
        public float Alert => Mathf.Clamp01(exposure / exposureTime);

        /// <summary>La pantalla ya se rompió.</summary>
        public bool IsBroken { get; private set; }

        /// <summary>Alcance de la mirada, en m.</summary>
        public float Range => range;

        /// <summary>Medio ángulo del cono, en grados.</summary>
        public float HalfAngle => halfAngle;

        /// <summary>Configura el busto desde un constructor de editor.</summary>
        public void Configure(Transform newHead, GameObject newCore, float newRange, float newSweep, float period, float newPhase, float newPitch)
        {
            head = newHead;
            core = newCore;
            range = newRange;
            sweep = newSweep;
            sweepPeriod = period;
            phase = newPhase;
            pitch = newPitch;
        }

        /// <summary>Limpia el descanso al entrar a Play (el proyecto puede no recargar el dominio).</summary>
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        private static void ResetShared() => restUntil = 0f;

        private void Awake() => restRotation = transform.rotation;

        private void OnEnable() => ResettableRegistry.Register(this);

        private void OnDisable() => ResettableRegistry.Unregister(this);

        /// <summary>Al reaparecer se tranquiliza. Si ya estaba roto, sigue roto: el avance no se pierde.</summary>
        public void ResetState() => exposure = 0f;

        private void Update()
        {
            if (IsBroken || head == null) return;
            if (player == null) player = FindPlayer();

            bool sees = player != null && !player.IsDead && Sees(player.transform.position + Vector3.up * 1.2f);
            exposure = sees && Time.time >= restUntil ? exposure + Time.deltaTime : Mathf.MoveTowards(exposure, 0f, Time.deltaTime * 0.8f);

            Quaternion goal;
            if (sees) goal = Quaternion.LookRotation(player.transform.position + Vector3.up * 1.2f - head.position);
            else
            {
                // Barrido senoidal: se detiene un instante en cada extremo, como si pensara.
                float angle = Mathf.Sin((Time.time / sweepPeriod + phase) * Mathf.PI * 2f) * sweep;
                goal = restRotation * Quaternion.Euler(pitch, angle, 0f);
            }
            head.rotation = Quaternion.RotateTowards(head.rotation, goal, trackSpeed * Time.deltaTime);

            if (exposure >= exposureTime)
            {
                exposure = 0f;
                restUntil = Time.time + SharedRest;
                player.TakeDamage(DamageInfo.Normal(1, head.position));
            }
        }

        /// <summary>El punto está dentro del cono y nada lo tapa.</summary>
        private bool Sees(Vector3 point)
        {
            Vector3 toPoint = point - head.position;
            if (toPoint.sqrMagnitude > range * range || Vector3.Angle(head.forward, toPoint) > halfAngle) return false;
            // El rayo empieza delante de la pantalla para no chocar con el propio busto.
            return EnemySenses.HasLineOfSight(head.position + toPoint.normalized * 0.9f, point);
        }

        /// <summary>Un objeto lanzado le pegó.</summary>
        public void ReceiveImpact(Vector3 point, float force)
        {
            if (IsBroken || force < breakForce) return;
            // Solo cuenta si fue a la cabeza; el pedestal es de piedra.
            if (head != null && point.y < head.position.y - 0.9f) return;

            IsBroken = true;
            exposure = 0f;
            if (head != null) head.rotation = Quaternion.AngleAxis(24f, head.right) * head.rotation;   // La cabeza cuelga.
            EventBus<BreakableDestroyed>.Raise(new BreakableDestroyed(point, 12, null, 0.8f));
            if (core != null) Destroy(core);
        }

        private static PlayerHealth FindPlayer()
        {
            GameObject found = GameObject.FindGameObjectWithTag("Player");
            return found != null ? found.GetComponent<PlayerHealth>() : null;
        }
    }
}
