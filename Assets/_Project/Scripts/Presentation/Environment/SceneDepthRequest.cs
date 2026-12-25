// -----------------------------------------------------------------------------
// NostalgIA — Presentación (NostalgIA.Presentation)
// Archivo: SceneDepthRequest.cs
// Propósito: pedir la textura de profundidad solo en los niveles que la usan.
// -----------------------------------------------------------------------------

using UnityEngine;
using UnityEngine.Rendering.Universal;

namespace NostalgIA.Presentation.Environment
{
    /// <summary>
    /// La niebla, el agua y los haces de Otoño comparan su profundidad con la de la escena para fundirse
    /// con lo que tocan. Los presets de calidad no generan esa textura (cuesta en móvil), así que este
    /// componente la enciende en la cámara del jugador únicamente mientras el nivel está cargado.
    /// </summary>
    [DisallowMultipleComponent]
    public sealed class SceneDepthRequest : MonoBehaviour
    {
        private UniversalAdditionalCameraData view;
        private CameraOverrideOption previous;

        private void LateUpdate()
        {
            if (view != null) return;
            Camera main = Camera.main;
            if (main == null) return;
            view = main.GetUniversalAdditionalCameraData();
            previous = view.requiresDepthOption;
            view.requiresDepthOption = CameraOverrideOption.On;
        }

        private void OnDestroy()
        {
            if (view != null) view.requiresDepthOption = previous;
        }
    }
}
