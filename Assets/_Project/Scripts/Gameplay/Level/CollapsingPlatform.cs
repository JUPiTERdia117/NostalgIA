// -----------------------------------------------------------------------------
// NostalgIA — Jugabilidad (NostalgIA.Gameplay)
// Archivo: CollapsingPlatform.cs
// Propósito: plataforma que tiembla al pisarla, se hunde en la niebla y regresa.
// -----------------------------------------------------------------------------

using NostalgIA.Core.Lifecycle;
using NostalgIA.Gameplay.Player;
using UnityEngine;

namespace NostalgIA.Gameplay.Level
{
    /// <summary>
    /// Columna rota de Otoño: aguanta un momento, avisa temblando y cae. Vuelve sola después de unos
    /// segundos, así que nunca deja al jugador sin camino.
    /// </summary>
    /// <remarks>
    /// Necesita un collider trigger encima de la superficie (detecta al jugador) y sus colliders sólidos
    /// en el mismo objeto o en sus hijos. Todo el objeto se mueve junto.
    /// </remarks>
    [DisallowMultipleComponent]
    public sealed class CollapsingPlatform : MonoBehaviour, IResettable
    {
        private enum Phase { Ready, Shaking, Falling, Gone, Returning }

        [Tooltip("Segundos que aguanta desde que el jugador la pisa.")]
        [SerializeField, Min(0.1f)] private float holdTime = 0.9f;
        [Tooltip("Amplitud del temblor, en metros.")]
        [SerializeField, Min(0f)] private float shake = 0.06f;
        [Tooltip("Metros que cae antes de desaparecer en la niebla.")]
        [SerializeField, Min(1f)] private float fallDepth = 18f;
        [Tooltip("Segundos abajo antes de regresar.")]
        [SerializeField, Min(0.5f)] private float returnDelay = 2.5f;
        [Tooltip("Segundos que tarda en volver a su lugar.")]
        [SerializeField, Min(0.2f)] private float returnTime = 1.2f;

        private Phase phase;
        private float timer;
        private float speed;
        private Vector3 home;
        private Quaternion homeRotation;

        /// <summary>Ajusta los tiempos desde un constructor de editor.</summary>
        public void Configure(float hold, float back)
        {
            holdTime = Mathf.Max(0.1f, hold);
            returnDelay = Mathf.Max(0.5f, back);
        }

        private void Awake()
        {
            home = transform.position;
            homeRotation = transform.rotation;
        }

        private void OnEnable() => ResettableRegistry.Register(this);

        private void OnDisable() => ResettableRegistry.Unregister(this);

        /// <summary>El jugador reapareció: vuelve de inmediato a su sitio.</summary>
        public void ResetState()
        {
            phase = Phase.Ready;
            transform.SetPositionAndRotation(home, homeRotation);
        }

        private void OnTriggerEnter(Collider other)
        {
            if (phase != Phase.Ready || !other.TryGetComponent(out PlayerMotor _)) return;
            phase = Phase.Shaking;
            timer = 0f;
        }

        private void Update()
        {
            if (phase == Phase.Ready) return;
            timer += Time.deltaTime;

            switch (phase)
            {
                case Phase.Shaking:
                    // El temblor crece: al principio apenas se nota y al final es evidente.
                    float strength = shake * Mathf.Clamp01(timer / holdTime);
                    transform.position = home + new Vector3(Mathf.Sin(timer * 61f), -0.5f, Mathf.Cos(timer * 47f)) * strength;
                    if (timer >= holdTime) Next(Phase.Falling);
                    break;

                case Phase.Falling:
                    speed += 14f * Time.deltaTime;
                    transform.position += Vector3.down * (speed * Time.deltaTime);
                    transform.Rotate(4f * Time.deltaTime, 0f, 3f * Time.deltaTime);
                    if (home.y - transform.position.y >= fallDepth) Next(Phase.Gone);
                    break;

                case Phase.Gone:
                    if (timer >= returnDelay) Next(Phase.Returning);
                    break;

                case Phase.Returning:
                    float u = Mathf.SmoothStep(0f, 1f, timer / returnTime);
                    transform.SetPositionAndRotation(home + Vector3.down * (fallDepth * (1f - u)), homeRotation);
                    if (timer >= returnTime) ResetState();
                    break;
            }
        }

        private void Next(Phase next)
        {
            phase = next;
            timer = 0f;
            speed = 0f;
        }
    }
}
