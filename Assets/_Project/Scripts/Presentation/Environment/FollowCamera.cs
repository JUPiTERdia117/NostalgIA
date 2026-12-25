// -----------------------------------------------------------------------------
// NostalgIA — Presentación (NostalgIA.Presentation)
// Archivo: FollowCamera.cs
// Propósito: partículas de ambiente que acompañan al jugador por todo el nivel.
// -----------------------------------------------------------------------------

using UnityEngine;

namespace NostalgIA.Presentation.Environment
{
    /// <summary>
    /// Mantiene un emisor alrededor de la cámara. Con partículas en espacio de mundo, un solo sistema
    /// pequeño llena un nivel completo.
    /// </summary>
    [DisallowMultipleComponent]
    public sealed class FollowCamera : MonoBehaviour
    {
        [SerializeField] private Vector3 offset = new Vector3(0f, 5f, 0f);

        private Transform view;

        private void LateUpdate()
        {
            if (view == null)
            {
                Camera main = Camera.main;
                if (main == null) return;
                view = main.transform;
            }
            transform.position = view.position + offset;
        }
    }
}
