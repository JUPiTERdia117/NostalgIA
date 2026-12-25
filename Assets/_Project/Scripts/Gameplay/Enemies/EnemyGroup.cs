// -----------------------------------------------------------------------------
// NostalgIA — Jugabilidad (NostalgIA.Gameplay)
// Archivo: EnemyGroup.cs
// Propósito: que los enemigos trabajen en equipo: se avisan, no se enciman y se
// turnan para atacar.
// -----------------------------------------------------------------------------

using System.Collections.Generic;
using UnityEngine;

namespace NostalgIA.Gameplay.Enemies
{
    /// <summary>Lo que un enemigo ofrece al grupo.</summary>
    public interface IGroupEnemy
    {
        /// <summary>Transform del enemigo.</summary>
        Transform Body { get; }

        /// <summary>Un compañero vio al jugador en <paramref name="playerPosition"/>.</summary>
        void HearAlarm(Vector3 playerPosition);
    }

    /// <summary>
    /// Registro de los enemigos activos. Tiene tres usos:
    /// <list type="bullet">
    /// <item><b>Alarma:</b> el que descubre al jugador avisa a los que están cerca.</item>
    /// <item><b>Separación:</b> cada uno se empuja un poco lejos de los demás para rodear en vez de amontonarse.</item>
    /// <item><b>Turnos:</b> solo unos cuantos pueden atacar a la vez y nunca en el mismo instante. Más enemigos presionan más, pero
    /// el jugador siempre tiene un hueco para reaccionar.</item>
    /// </list>
    /// </summary>
    public static class EnemyGroup
    {
        /// <summary>Ataques cuerpo a cuerpo que pueden ocurrir al mismo tiempo.</summary>
        private const int MaxAttackers = 2;

        /// <summary>Segundos mínimos entre el inicio de un ataque y el siguiente, de cualquier enemigo.</summary>
        private const float AttackGap = 1.1f;

        private static float nextAttackTime;

        private static readonly List<IGroupEnemy> Members = new List<IGroupEnemy>(16);
        private static readonly List<IGroupEnemy> Attackers = new List<IGroupEnemy>(4);

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        private static void Clear()
        {
            Members.Clear();
            Attackers.Clear();
            nextAttackTime = 0f;
        }

        /// <summary>Entra al grupo.</summary>
        public static void Join(IGroupEnemy enemy)
        {
            if (!Members.Contains(enemy)) Members.Add(enemy);
        }

        /// <summary>Sale del grupo y suelta su turno.</summary>
        public static void Leave(IGroupEnemy enemy)
        {
            Members.Remove(enemy);
            Attackers.Remove(enemy);
        }

        /// <summary>Avisa a los compañeros a menos de <paramref name="radius"/> metros.</summary>
        public static void RaiseAlarm(IGroupEnemy source, Vector3 playerPosition, float radius)
        {
            Vector3 origin = source.Body.position;
            for (int i = 0; i < Members.Count; i++)
            {
                if (Members[i] == source) continue;
                if ((Members[i].Body.position - origin).sqrMagnitude <= radius * radius) Members[i].HearAlarm(playerPosition);
            }
        }

        /// <summary>Pide turno para atacar. Devuelve <c>false</c> si ya hay demasiados atacando.</summary>
        public static bool TryBeginAttack(IGroupEnemy enemy)
        {
            if (Attackers.Contains(enemy)) return true;
            if (Attackers.Count >= MaxAttackers || !TryTakeTurn()) return false;
            Attackers.Add(enemy);
            return true;
        }

        /// <summary>
        /// Turno rápido, para disparos: solo exige que haya pasado <see cref="AttackGap"/> desde el
        /// último ataque de cualquiera. Así los golpes llegan de uno en uno y se pueden esquivar.
        /// </summary>
        public static bool TryTakeTurn()
        {
            if (Time.time < nextAttackTime) return false;
            nextAttackTime = Time.time + AttackGap;
            return true;
        }

        /// <summary>Devuelve el turno.</summary>
        public static void EndAttack(IGroupEnemy enemy) => Attackers.Remove(enemy);

        /// <summary>
        /// Dirección para alejarse de los compañeros a menos de <paramref name="radius"/> metros
        /// (0 si no hay ninguno; crece mientras más encimados estén).
        /// </summary>
        public static Vector3 Separation(IGroupEnemy enemy, float radius)
        {
            Vector3 push = Vector3.zero;
            Vector3 origin = enemy.Body.position;
            for (int i = 0; i < Members.Count; i++)
            {
                if (Members[i] == enemy) continue;
                Vector3 away = origin - Members[i].Body.position;
                float distance = away.magnitude;
                if (distance < 0.01f) push += enemy.Body.right;
                else if (distance < radius) push += away / distance * (1f - distance / radius);
            }
            return push;
        }
    }
}
