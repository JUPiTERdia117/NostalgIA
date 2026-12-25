using NostalgIA.Core;
using NostalgIA.Core.Events;
using NostalgIA.Gameplay.Enemies;
using NostalgIA.Gameplay.Player;
using NostalgIA.Gameplay.Tools;
using NostalgIA.Presentation.Audio;
using System.Collections;
using UnityEngine;

/// <summary>
/// Enemigo volador inspirado en las calaveras flotantes de Doom.
/// Flota en el aire, mantiene distancia con el jugador y le dispara proyectiles.
/// </summary>
/// <remarks>
/// Animaciones del Spam Mail (si el modelo tiene <see cref="EnemyAnimation"/>):
/// <b>Flying</b> en bucle siempre (capa base, mueve las alas) y <b>Shoot</b> al disparar en la capa
/// «Disparo», que solo afecta la lengüeta del sobre; por eso las alas no dejan de moverse.
/// Con animaciones, la vibración por escala al cargar el disparo se desactiva.
///
/// Comportamiento:
/// <list type="bullet">
/// <item>Vigila su zona; necesita ver u oír al jugador (<see cref="EnemySenses"/>).</item>
/// <item>Vuela en círculos a su alrededor, sin encimarse con otros correos ni atravesar paredes.</item>
/// <item>Solo dispara si tiene tiro limpio y apunta un poco adelante de donde va el jugador.</item>
/// <item>Si le avientan un objeto intenta esquivarlo (no siempre lo logra) y con poca vida dispara doble.</item>
/// <item>Si pierde de vista al jugador vuela a buscarlo donde lo vio por última vez.</item>
/// </list>
/// </remarks>
[RequireComponent(typeof(EnemyHealth))]
public class FlyingEnemyController : MonoBehaviour, IGroupEnemy
{
    [Header("Hover & Flight")]
    [SerializeField] private float hoverHeight = 3.5f;
    [SerializeField] private float bobSpeed = 2f;
    [SerializeField] private float bobAmount = 0.4f;
    [SerializeField] private float flySpeed = 3.0f;
    [SerializeField] private float rotationSpeed = 5f;

    [Header("Combat Distances")]
    [Tooltip("Distancia a partir de la cual detecta y ataca al jugador.")]
    [SerializeField] private float detectionRange = 24f;
    [Tooltip("Distancia deseada que intentará mantener respecto al jugador.")]
    [SerializeField] private float preferredDistance = 8f;
    [Tooltip("Distancia mínima; si el jugador se acerca más, el enemigo retrocede.")]
    [SerializeField] private float minDistance = 4f;

    [Header("Shooting")]
    [SerializeField] private GameObject projectilePrefab;
    [SerializeField] private Transform shootPoint;
    [SerializeField] private float fireRate = 3.0f;
    [SerializeField] private float chargeTime = 0.5f;
    [SerializeField] private int projectileDamage = 1;
    [SerializeField] private float projectileSpeed = 12f;

    [Header("Inteligencia")]
    [SerializeField] private EnemySenses senses = new EnemySenses();
    [Tooltip("Velocidad con la que rodea al jugador, en grados por segundo.")]
    [SerializeField] private float orbitSpeed = 22f;
    [Tooltip("Cuánto anticipa el movimiento del jugador al disparar (0 = apunta a donde está, 1 = tiro perfecto).")]
    [SerializeField, Range(0f, 1f)] private float aimLead = 0.6f;
    [Tooltip("Probabilidad de esquivar un objeto lanzado que viene hacia él.")]
    [SerializeField, Range(0f, 1f)] private float dodgeChance = 0.45f;
    [Tooltip("Velocidad del esquive, en m/s.")]
    [SerializeField] private float dodgeSpeed = 9f;
    [Tooltip("Radio en el que avisa a otros enemigos al ver al jugador, en m.")]
    [SerializeField, Min(0f)] private float alarmRadius = 14f;

    [Header("Audio")]
    [Tooltip("Sonido cuando el email dispara (Universfield - Arcade Shot).")]
    [SerializeField] private AudioClip shootClip;
    [SerializeField, Range(0f, 1f)] private float shootVolume = 0.85f;

    private PlayerHealth player;
    private EnemyHealth health;
    private AudioSource audioSource;
    private float nextFireTime;
    private bool isCharging;
    private Vector3 originalScale;
    private Vector3 spawnPosition;
    private EnemyAnimation anim;

    /// <summary>Capa del Animator donde está el disparo (encima del vuelo).</summary>
    private const int ShootLayer = 1;

    private readonly Collider[] threats = new Collider[6];
    private Vector3 velocity;
    private float orbitSide = 1f;
    private float nextOrbitChange;
    private float nextThreatCheck;
    private float dodgeUntil;
    private Vector3 dodgeDirection;
    private bool wasAware;

    /// <inheritdoc/>
    public Transform Body => transform;

    private void OnEnable() => EnemyGroup.Join(this);

    private void OnDisable() => EnemyGroup.Leave(this);

    /// <summary>Un compañero vio al jugador.</summary>
    public void HearAlarm(Vector3 playerPosition) => senses.Notice(playerPosition);

    private void Awake()
    {
        health = GetComponent<EnemyHealth>();
        originalScale = transform.localScale;
        spawnPosition = transform.position;
        anim = GetComponent<EnemyAnimation>();
        SetupAudioSource();
        FindPlayer();
        orbitSide = Random.value < 0.5f ? -1f : 1f;
        health.onTakeDamage.AddListener(_ => { if (player != null) senses.Notice(player.transform.position); });
    }

    private void SetupAudioSource()
    {
        if (!TryGetComponent(out audioSource))
        {
            audioSource = gameObject.AddComponent<AudioSource>();
        }
        audioSource.playOnAwake = false;
        audioSource.loop = false;
        audioSource.spatialBlend = 0.25f;
        audioSource.minDistance = 4f;
        audioSource.maxDistance = 35f;
        audioSource.rolloffMode = AudioRolloffMode.Linear;
        audioSource.outputAudioMixerGroup = GameAudio.Sfx;
    }

    private void Start()
    {
        if (player == null) FindPlayer();
        if (anim != null) anim.Play("Flying");   // Vuela en todo momento.
        nextFireTime = Time.time + Random.Range(1.5f, fireRate);
    }

    private void Update()
    {
        if (health != null && health.IsDead) return;

        if (player == null)
        {
            FindPlayer();
            return;
        }

        senses.Tick(transform, 0f, player, detectionRange);
        bool aware = senses.IsAware;
        if (aware && !wasAware)
        {
            // Lo acaba de descubrir: avisa a los demás y se toma un momento antes de disparar.
            EnemyGroup.RaiseAlarm(this, senses.LastKnownPosition, alarmRadius);
            nextFireTime = Mathf.Max(nextFireTime, Time.time + 0.8f);
        }
        wasAware = aware;

        LookForThreats();
        Fly(aware ? CombatPosition() : IdlePosition(), aware);

        if (aware && senses.CanSee && !isCharging && Time.time >= nextFireTime && EnemyGroup.TryTakeTurn()) StartCoroutine(ChargeAndShootRoutine());
    }

    private void FindPlayer()
    {
        GameObject playerObj = GameObject.FindGameObjectWithTag("Player");
        if (playerObj != null)
        {
            player = playerObj.GetComponent<PlayerHealth>();
        }
    }

    /// <summary>Sin jugador: da vueltas pequeñas alrededor de donde apareció.</summary>
    private Vector3 IdlePosition()
    {
        float angle = Time.time * 0.4f + spawnPosition.x;
        return spawnPosition + new Vector3(Mathf.Cos(angle), 0f, Mathf.Sin(angle)) * 1.8f;
    }

    /// <summary>Punto del círculo alrededor del jugador al que quiere llegar.</summary>
    private Vector3 CombatPosition()
    {
        // Sin verlo, va a donde lo vio por última vez, un poco más alto para asomarse.
        if (!senses.CanSee) return senses.LastKnownPosition + Vector3.up * (hoverHeight + 1.5f);

        if (Time.time >= nextOrbitChange)
        {
            nextOrbitChange = Time.time + Random.Range(2.5f, 5f);
            orbitSide = -orbitSide;
        }

        Vector3 center = player.transform.position;
        Vector3 fromPlayer = transform.position - center;
        fromPlayer.y = 0f;
        if (fromPlayer.sqrMagnitude < 0.01f) fromPlayer = transform.right;
        float distance = fromPlayer.magnitude;
        // Mantiene su distancia preferida; si el jugador se acerca demasiado, retrocede más.
        float radius = distance < minDistance ? preferredDistance * 1.3f : preferredDistance;
        // Mientras carga el disparo casi no se mueve: es el momento para pegarle.
        float step = isCharging ? 0f : orbitSpeed * orbitSide;
        Vector3 ring = Quaternion.Euler(0f, step, 0f) * (fromPlayer / distance) * radius;
        return center + ring + Vector3.up * hoverHeight;
    }

    /// <summary>
    /// Vuela con inercia hacia un punto: frena al llegar, se separa de otros enemigos y, si hay una
    /// pared en el camino, resbala sobre ella.
    /// </summary>
    private void Fly(Vector3 goal, bool fast)
    {
        goal.y += Mathf.Sin(Time.time * bobSpeed + spawnPosition.z) * bobAmount;
        Vector3 desired = Vector3.ClampMagnitude(goal - transform.position, 1f) * (fast ? flySpeed * 1.6f : flySpeed * 0.6f);
        desired += EnemyGroup.Separation(this, 3.5f) * flySpeed;
        if (Time.time < dodgeUntil) desired = dodgeDirection * dodgeSpeed;

        velocity = Vector3.Lerp(velocity, desired, 1f - Mathf.Exp(-(Time.time < dodgeUntil ? 14f : 3.5f) * Time.deltaTime));
        float distance = velocity.magnitude * Time.deltaTime;
        if (distance > 0.0001f && Physics.SphereCast(transform.position, 0.5f, velocity.normalized, out RaycastHit wall, distance + 0.35f,
                                                     Layers.Masks.SolidGeometry, QueryTriggerInteraction.Ignore)
            && !wall.collider.transform.IsChildOf(transform))
        {
            velocity = Vector3.ProjectOnPlane(velocity, wall.normal);
        }
        transform.position += velocity * Time.deltaTime;

        // Voltea hacia el jugador o hacia donde vuela.
        Vector3 look = fast ? (senses.CanSee ? player.transform.position : senses.LastKnownPosition) + Vector3.up - transform.position : Vector3.ProjectOnPlane(velocity, Vector3.up);
        if (look.sqrMagnitude > 0.01f)
            transform.rotation = Quaternion.Slerp(transform.rotation, Quaternion.LookRotation(look), rotationSpeed * Time.deltaTime);
    }

    /// <summary>Busca objetos lanzados que vengan hacia él y decide si los esquiva.</summary>
    private void LookForThreats()
    {
        if (Time.time < nextThreatCheck) return;
        nextThreatCheck = Time.time + 0.08f;

        int count = Physics.OverlapSphereNonAlloc(transform.position, 9f, threats, Layers.Masks.Absorbable | Layers.Masks.PlayerProjectile, QueryTriggerInteraction.Ignore);
        for (int i = 0; i < count; i++)
        {
            Rigidbody body = threats[i].attachedRigidbody;
            if (body == null || !body.TryGetComponent(out Absorbable thrown) || !thrown.IsThrown) continue;
            Vector3 toMe = transform.position - body.position;
            if (body.linearVelocity.sqrMagnitude < 25f || Vector3.Angle(body.linearVelocity, toMe) > 14f) continue;

            nextThreatCheck = Time.time + 1.4f;                  // Decide una sola vez por objeto.
            if (isCharging || Random.value > dodgeChance) return;   // Cargando el disparo no puede esquivar.
            Vector3 side = Vector3.Cross(body.linearVelocity, Vector3.up).normalized * (Random.value < 0.5f ? -1f : 1f);
            dodgeDirection = (side + Vector3.up * 0.35f).normalized;
            dodgeUntil = Time.time + 0.3f;
            return;
        }
    }

    private IEnumerator ChargeAndShootRoutine()
    {
        isCharging = true;
        bool animated = anim != null && anim.IsAnimated;

        // La lengüeta se abre mientras carga y el proyectil sale al terminar la carga.
        if (animated) anim.Play("Shoot", ShootLayer, true);

        // Animación de carga: vibración y aumento de tamaño (solo sin animaciones)
        float elapsed = 0f;
        while (elapsed < chargeTime)
        {
            if (health != null && health.IsDead) yield break;
            elapsed += Time.deltaTime;
            float t = elapsed / chargeTime;
            if (!animated) transform.localScale = Vector3.Lerp(originalScale, originalScale * 1.25f, t) + Random.insideUnitSphere * 0.03f;
            yield return null;
        }

        transform.localScale = originalScale;

        // Dispara si sigue en rango; con la mitad de la vida o menos, dos veces seguidas.
        int shots = health != null && health.CurrentHealth * 2 <= health.MaxHealth ? 2 : 1;
        for (int i = 0; i < shots; i++)
        {
            if (health != null && health.IsDead) yield break;
            if (player != null && !player.IsDead && Vector3.Distance(transform.position, player.transform.position) <= detectionRange * 1.2f) Shoot();
            if (i + 1 < shots) yield return new WaitForSeconds(0.28f);
        }

        nextFireTime = Time.time + fireRate;
        isCharging = false;
    }

    [ContextMenu("Test Shoot")]
    public void Shoot()
    {
        Vector3 origin = shootPoint != null ? shootPoint.position : transform.position + transform.forward * 0.8f;
        Vector3 target = player != null ? player.transform.position + Vector3.up * 1f : origin + transform.forward * 10f;
        // Tiempo que tarda el proyectil en llegar: apunta hacia donde el jugador estará.
        if (player != null) target += Vector3.ProjectOnPlane(senses.PlayerVelocity, Vector3.up) * (Vector3.Distance(origin, target) / Mathf.Max(1f, projectileSpeed) * aimLead);
        Vector3 direction = (target - origin).normalized;

        if (projectilePrefab != null)
        {
            GameObject projObj = Instantiate(projectilePrefab, origin, Quaternion.LookRotation(direction));
            EnemyProjectile proj = projObj.GetComponent<EnemyProjectile>();
            if (proj != null)
            {
                proj.Initialize(direction, projectileDamage, projectileSpeed);
            }
        }
        else
        {
            // Proyectil de respaldo si no hay prefab asignado
            GameObject sphere = GameObject.CreatePrimitive(PrimitiveType.Sphere);
            sphere.name = "EnemyFireball";
            sphere.transform.position = origin;
            sphere.transform.localScale = Vector3.one * 0.5f;

            var rend = sphere.GetComponent<Renderer>();
            if (rend != null)
            {
                rend.material.color = new Color(1f, 0.3f, 0f);
            }

            SphereCollider col = sphere.GetComponent<SphereCollider>();
            if (col != null) col.isTrigger = true;

            EnemyProjectile proj = sphere.AddComponent<EnemyProjectile>();
            proj.Initialize(direction, projectileDamage, projectileSpeed);
        }

        bool playedLocally = false;
        if (shootClip != null && audioSource != null)
        {
            audioSource.PlayOneShot(shootClip, shootVolume);
            playedLocally = true;
        }
        EventBus<EnemyAttacked>.Raise(new EnemyAttacked(EnemyKind.SpamMail, origin, playedLocally));

        Debug.Log($"[FlyingEnemyController] ¡Calavera flotante disparó un proyectil hacia el jugador!");
    }
}
