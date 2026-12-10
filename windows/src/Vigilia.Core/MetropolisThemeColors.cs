using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Holds the linear 3D scene colors and RGBA HUD accents derived from a cyberdeck palette.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct MetropolisThemeColors(
   Vector3 SkyZenith,
   Vector3 SkyHorizon,
   Vector3 FogColor,
   Vector3 GodRayColor,
   Vector3 Primary,
   Vector3 Bright,
   Vector3 Secondary,
   Vector3 Amber,
   Vector3 Crimson,
   Vector3 MetalBase,
   Vector3 FloorBase,
   RgbaColor HudPrimary,
   RgbaColor HudAccent,
   RgbaColor HudSecondary,
   RgbaColor HudAmber,
   RgbaColor HudCrimson,
   RgbaColor HudCode,
   RgbaColor HudLine);
