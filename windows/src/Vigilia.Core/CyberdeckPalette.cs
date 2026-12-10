using System.Numerics;

namespace Vigilia.Core;

/// <summary>
/// Defines a named cyberdeck UI color palette and its companion 3D Metropolis lighting theme.
/// </summary>
public sealed record CyberdeckPalette(
   string Id,
   string Name,
   RgbaColor Background,
   RgbaColor PanelBackground,
   RgbaColor PanelBorder,
   RgbaColor GridLine,
   RgbaColor TextPrimary,
   RgbaColor TextSecondary,
   RgbaColor TextMuted,
   RgbaColor AccentPrimary,
   RgbaColor AccentSecondary,
   RgbaColor StatusActive,
   RgbaColor StatusWarn,
   RgbaColor StatusError,
   RgbaColor StatusOffline,
   float GlowAlpha)
{
   /// <summary>
   /// Luminance multiplier applied to UI palette colors during night watch mode.
   /// </summary>
   public const float NightWatchLuminanceMultiplier = 0.55f;

   private const float CobaltGlowAlpha = 0.28f;
   private const float EmeraldGlowAlpha = 0.30f;
   private const float AmberGlowAlpha = 0.32f;
   private const float HudCodeAlpha = 0.24f;
   private const float HudLineAlpha = 0.45f;

   private static readonly MetropolisThemeColors s_cobaltMetropolisColors = new(
      SkyZenith: new Vector3(0.003f, 0.006f, 0.013f),
      SkyHorizon: new Vector3(0.015f, 0.030f, 0.048f),
      FogColor: new Vector3(0.008f, 0.017f, 0.030f),
      GodRayColor: new Vector3(0.34f, 0.54f, 0.70f),
      Primary: new Vector3(0.04f, 0.78f, 1.00f),
      Bright: new Vector3(0.58f, 0.90f, 1.00f),
      Secondary: new Vector3(0.02f, 0.96f, 0.40f),
      Amber: new Vector3(1.00f, 0.52f, 0.04f),
      Crimson: new Vector3(1.00f, 0.07f, 0.02f),
      MetalBase: new Vector3(0.013f, 0.018f, 0.026f),
      FloorBase: new Vector3(0.004f, 0.007f, 0.012f),
      HudPrimary: RgbaColor.FromHex("#DFF5FF"),
      HudAccent: RgbaColor.FromHex("#38D8FF"),
      HudSecondary: RgbaColor.FromHex("#22F58A"),
      HudAmber: RgbaColor.FromHex("#FFAE28"),
      HudCrimson: RgbaColor.FromHex("#FF3C24"),
      HudCode: RgbaColor.FromHex("#A5D4EC", HudCodeAlpha),
      HudLine: RgbaColor.FromHex("#6EC3EB", HudLineAlpha));

   private static readonly MetropolisThemeColors s_emeraldMetropolisColors = new(
      SkyZenith: new Vector3(0.003f, 0.009f, 0.008f),
      SkyHorizon: new Vector3(0.012f, 0.036f, 0.026f),
      FogColor: new Vector3(0.006f, 0.020f, 0.014f),
      GodRayColor: new Vector3(0.24f, 0.68f, 0.46f),
      Primary: new Vector3(0.04f, 0.94f, 0.42f),
      Bright: new Vector3(0.62f, 1.00f, 0.80f),
      Secondary: new Vector3(0.06f, 0.84f, 1.00f),
      Amber: new Vector3(1.00f, 0.56f, 0.06f),
      Crimson: new Vector3(1.00f, 0.08f, 0.03f),
      MetalBase: new Vector3(0.012f, 0.020f, 0.016f),
      FloorBase: new Vector3(0.003f, 0.008f, 0.006f),
      HudPrimary: RgbaColor.FromHex("#D8FFE8"),
      HudAccent: RgbaColor.FromHex("#34FF94"),
      HudSecondary: RgbaColor.FromHex("#28E4FF"),
      HudAmber: RgbaColor.FromHex("#FFB430"),
      HudCrimson: RgbaColor.FromHex("#FF4028"),
      HudCode: RgbaColor.FromHex("#91E8B9", HudCodeAlpha),
      HudLine: RgbaColor.FromHex("#52E698", HudLineAlpha));

   private static readonly MetropolisThemeColors s_amberMetropolisColors = new(
      SkyZenith: new Vector3(0.008f, 0.004f, 0.002f),
      SkyHorizon: new Vector3(0.032f, 0.016f, 0.007f),
      FogColor: new Vector3(0.016f, 0.008f, 0.003f),
      GodRayColor: new Vector3(0.78f, 0.48f, 0.18f),
      Primary: new Vector3(1.00f, 0.54f, 0.05f),
      Bright: new Vector3(1.00f, 0.82f, 0.45f),
      Secondary: new Vector3(1.00f, 0.30f, 0.04f),
      Amber: new Vector3(1.00f, 0.72f, 0.14f),
      Crimson: new Vector3(1.00f, 0.07f, 0.02f),
      MetalBase: new Vector3(0.020f, 0.014f, 0.009f),
      FloorBase: new Vector3(0.008f, 0.005f, 0.003f),
      HudPrimary: RgbaColor.FromHex("#FFECD0"),
      HudAccent: RgbaColor.FromHex("#FFA834"),
      HudSecondary: RgbaColor.FromHex("#FF7024"),
      HudAmber: RgbaColor.FromHex("#FFD050"),
      HudCrimson: RgbaColor.FromHex("#FF3018"),
      HudCode: RgbaColor.FromHex("#F2C484", HudCodeAlpha),
      HudLine: RgbaColor.FromHex("#FFAC3E", HudLineAlpha));

   /// <summary>
   /// Gets the default IBM Cobalt blue-cyan cyberdeck palette.
   /// </summary>
   public static CyberdeckPalette GibsonCobalt { get; } = new(
      "gibson-cobalt",
      "IBM Cobalt",
      RgbaColor.FromHex("#03060C"),
      RgbaColor.FromHex("#0A111C"),
      RgbaColor.FromHex("#17324D"),
      RgbaColor.FromHex("#0E1A2B"),
      RgbaColor.FromHex("#DFF5FF"),
      RgbaColor.FromHex("#7B98B8"),
      RgbaColor.FromHex("#455E7A"),
      RgbaColor.FromHex("#38D8FF"),
      RgbaColor.FromHex("#22F58A"),
      RgbaColor.FromHex("#22F58A"),
      RgbaColor.FromHex("#FFAE28"),
      RgbaColor.FromHex("#FF3C24"),
      RgbaColor.FromHex("#475569"),
      CobaltGlowAlpha);

   /// <summary>
   /// Gets the phosphor-green System/360 terminal palette.
   /// </summary>
   public static CyberdeckPalette S360Emerald { get; } = new(
      "s360-emerald",
      "S/360 Green",
      RgbaColor.FromHex("#030908"),
      RgbaColor.FromHex("#07150D"),
      RgbaColor.FromHex("#144229"),
      RgbaColor.FromHex("#0B2114"),
      RgbaColor.FromHex("#D8FFE8"),
      RgbaColor.FromHex("#6BB88A"),
      RgbaColor.FromHex("#346649"),
      RgbaColor.FromHex("#34FF94"),
      RgbaColor.FromHex("#28E4FF"),
      RgbaColor.FromHex("#34FF94"),
      RgbaColor.FromHex("#FFB430"),
      RgbaColor.FromHex("#FF4028"),
      RgbaColor.FromHex("#375243"),
      EmeraldGlowAlpha);

   /// <summary>
   /// Gets the warm amber 3279 CRT terminal palette.
   /// </summary>
   public static CyberdeckPalette AmberCrt { get; } = new(
      "amber-crt",
      "3279 Amber",
      RgbaColor.FromHex("#080402"),
      RgbaColor.FromHex("#140D04"),
      RgbaColor.FromHex("#4A2E0B"),
      RgbaColor.FromHex("#1F1406"),
      RgbaColor.FromHex("#FFECD0"),
      RgbaColor.FromHex("#C4924A"),
      RgbaColor.FromHex("#704F22"),
      RgbaColor.FromHex("#FFA834"),
      RgbaColor.FromHex("#FF7024"),
      RgbaColor.FromHex("#FFD050"),
      RgbaColor.FromHex("#FF8A18"),
      RgbaColor.FromHex("#FF3018"),
      RgbaColor.FromHex("#59442B"),
      AmberGlowAlpha);

   /// <summary>
   /// Gets the legacy alias for <see cref="GibsonCobalt"/>.
   /// </summary>
   public static CyberdeckPalette CyberdeckCyan => GibsonCobalt;

   /// <summary>
   /// Gets the legacy alias for <see cref="S360Emerald"/>.
   /// </summary>
   public static CyberdeckPalette TerminalEmerald => S360Emerald;

   /// <summary>
   /// Gets the ordered list of all built-in cyberdeck palettes.
   /// </summary>
   public static IReadOnlyList<CyberdeckPalette> All { get; } =
   [
      GibsonCobalt,
      S360Emerald,
      AmberCrt,
   ];

   /// <summary>
   /// Resolves a palette identifier (including legacy aliases) to a built-in <see cref="CyberdeckPalette"/>.
   /// </summary>
   /// <param name="id">Palette identifier string, or <see langword="null"/> for the default palette.</param>
   /// <returns>The matching palette, or <see cref="GibsonCobalt"/> if unrecognized.</returns>
   public static CyberdeckPalette Resolve(string? id)
   {
      if(string.Equals(id, AmberCrt.Id, StringComparison.OrdinalIgnoreCase))
      {
         return AmberCrt;
      }

      if(string.Equals(id, S360Emerald.Id, StringComparison.OrdinalIgnoreCase)
         || string.Equals(id, "terminal-emerald", StringComparison.OrdinalIgnoreCase))
      {
         return S360Emerald;
      }

      if(string.Equals(id, GibsonCobalt.Id, StringComparison.OrdinalIgnoreCase)
         || string.Equals(id, "cyberdeck-cyan", StringComparison.OrdinalIgnoreCase))
      {
         return GibsonCobalt;
      }

      return GibsonCobalt;
   }

   /// <summary>
   /// Cycles to the next palette in the built-in rotation order.
   /// </summary>
   /// <returns>The next <see cref="CyberdeckPalette"/> in sequence.</returns>
   public CyberdeckPalette Next()
   {
      if(string.Equals(Id, GibsonCobalt.Id, StringComparison.OrdinalIgnoreCase))
      {
         return S360Emerald;
      }

      if(string.Equals(Id, S360Emerald.Id, StringComparison.OrdinalIgnoreCase))
      {
         return AmberCrt;
      }

      return GibsonCobalt;
   }

   /// <summary>
   /// Returns a copy of this palette with all foreground, panel, accent, and glow colors scaled by a luminance factor.
   /// </summary>
   /// <param name="factor">Luminance scale factor applied to non-background colors.</param>
   /// <returns>A luminance-adjusted <see cref="CyberdeckPalette"/>.</returns>
   public CyberdeckPalette WithLuminance(float factor)
   {
      return new CyberdeckPalette(
         Id,
         Name,
         Background,
         PanelBackground.Scaled(factor),
         PanelBorder.Scaled(factor),
         GridLine.Scaled(factor),
         TextPrimary.Scaled(factor),
         TextSecondary.Scaled(factor),
         TextMuted.Scaled(factor),
         AccentPrimary.Scaled(factor),
         AccentSecondary.Scaled(factor),
         StatusActive.Scaled(factor),
         StatusWarn.Scaled(factor),
         StatusError.Scaled(factor),
         StatusOffline.Scaled(factor),
         GlowAlpha * factor);
   }

   /// <summary>
   /// Converts this UI palette into its corresponding linear 3D Metropolis color theme.
   /// </summary>
   /// <returns>The matching <see cref="MetropolisThemeColors"/> value.</returns>
   public MetropolisThemeColors ToMetropolisColors()
   {
      if(string.Equals(Id, S360Emerald.Id, StringComparison.OrdinalIgnoreCase))
      {
         return s_emeraldMetropolisColors;
      }

      if(string.Equals(Id, AmberCrt.Id, StringComparison.OrdinalIgnoreCase))
      {
         return s_amberMetropolisColors;
      }

      return s_cobaltMetropolisColors;
   }
}
