// -----------------------------------------------------------------------------
// NostalgIA — Presentación (NostalgIA.Presentation)
// Archivo: WatcherBustVisuals.cs
// Propósito: pantalla y haz de luz de los bustos vigías.
// -----------------------------------------------------------------------------

using NostalgIA.Core.State;
using UnityEngine;

namespace NostalgIA.Presentation.Environment
{
    /// <summary>
    /// Pinta el estado de un <see cref="IAlertSource"/> (el busto que lo contiene): la pantalla y el haz pasan de azul a rojo según su
    /// alerta, y al romperse la pantalla queda en estática y el haz se apaga.
    /// </summary>
    [DisallowMultipleComponent]
    public sealed class WatcherBustVisuals : MonoBehaviour
    {
        private static readonly int AlertId = Shader.PropertyToID("_Alert");
        private static readonly int ModeId = Shader.PropertyToID("_Mode");
        private static readonly int BrightnessId = Shader.PropertyToID("_Brightness");

        [SerializeField] private Renderer screen;
        [SerializeField] private Renderer beam;
        [SerializeField] private Light glow;
        [SerializeField] private Color calmColor = new Color(0.35f, 0.8f, 1f);
        [SerializeField] private Color alertColor = new Color(1f, 0.15f, 0.25f);

        private IAlertSource bust;
        private MaterialPropertyBlock block;
        private float shown = -1f;
        private bool wasBroken;

        /// <summary>Configura las piezas desde un constructor de editor.</summary>
        public void Configure(Renderer newScreen, Renderer newBeam, Light newGlow)
        {
            screen = newScreen;
            beam = newBeam;
            glow = newGlow;
        }

        private void Awake()
        {
            block = new MaterialPropertyBlock();
            bust = GetComponentInParent<IAlertSource>();
        }

        private void LateUpdate()
        {
            if (bust == null || wasBroken) return;

            if (bust.IsBroken)
            {
                wasBroken = true;
                block.Clear();
                block.SetFloat(ModeId, 1f);          // Estática.
                block.SetFloat(BrightnessId, 0.25f);
                if (screen != null) screen.SetPropertyBlock(block);
                if (beam != null) beam.enabled = false;
                if (glow != null) glow.enabled = false;
                return;
            }

            float alert = bust.Alert;
            if (Mathf.Abs(alert - shown) < 0.01f) return;   // Solo se actualiza cuando cambia.
            shown = alert;
            block.SetFloat(AlertId, alert);
            if (screen != null) screen.SetPropertyBlock(block);
            if (beam != null) beam.SetPropertyBlock(block);
            if (glow != null) glow.color = Color.Lerp(calmColor, alertColor, alert);
        }
    }
}
