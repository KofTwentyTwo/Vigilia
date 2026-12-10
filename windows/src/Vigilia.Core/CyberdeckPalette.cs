using System.Numerics;

namespace Vigilia.Core;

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
   public const float NightWatchLuminanceMultiplier = 0.55f;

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
      0.28f);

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
      0.30f);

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
      0.32f);

   public static CyberdeckPalette CyberdeckCyan => GibsonCobalt;

   public static CyberdeckPalette TerminalEmerald => S360Emerald;

   public static IReadOnlyList<CyberdeckPalette> All { get; } =
   [
      GibsonCobalt,
      S360Emerald,
      AmberCrt,
   ];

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

   public MetropolisThemeColors ToMetropolisColors()
   {
      if(string.Equals(Id, S360Emerald.Id, StringComparison.OrdinalIgnoreCase))
      {
         return CreateEmeraldMetropolisColors();
      }

      if(string.Equals(Id, AmberCrt.Id, StringComparison.OrdinalIgnoreCase))
      {
         return CreateAmberMetropolisColors();
      }

      return CreateCobaltMetropolisColors();
   }

   private static MetropolisThemeColors CreateCobaltMetropolisColors() => new(
      new Vector3(0.003f, 0.006f, 0.013f),
      new Vector3(0.015f, 0.030f, 0.048f),
      new Vector3(0.008f, 0.017f, 0.030f),
      new Vector3(0.34f, 0.54f, 0.70f),
      new Vector3(0.04f, 0.78f, 1.00f),
      new Vector3(0.58f, 0.90f, 1.00f),
      new Vector3(0.02f, 0.96f, 0.40f),
      new Vector3(1.00f, 0.52f, 0.04f),
      new Vector3(1.00f, 0.07f, 0.02f),
      new Vector3(0.013f, 0.018f, 0.026f),
      new Vector3(0.004f, 0.007f, 0.012f),
      RgbaColor.FromHex("#DFF5FF"),
      RgbaColor.FromHex("#38D8FF"),
      RgbaColor.FromHex("#22F58A"),
      RgbaColor.FromHex("#FFAE28"),
      RgbaColor.FromHex("#FF3C24"),
      new RgbaColor(165f / 255f, 212f / 255f, 236f / 255f, 0.24f),
      new RgbaColor(110f / 255f, 195f / 255f, 235f / 255f, 0.45f));

   private static MetropolisThemeColors CreateEmeraldMetropolisColors() => new(
      new Vector3(0.003f, 0.009f, 0.008f),
      new Vector3(0.012f, 0.036f, 0.026f),
      new Vector3(0.006f, 0.020f, 0.014f),
      new Vector3(0.24f, 0.68f, 0.46f),
      new Vector3(0.04f, 0.94f, 0.42f),
      new Vector3(0.62f, 1.00f, 0.80f),
      new Vector3(0.06f, 0.84f, 1.00f),
      new Vector3(1.00f, 0.56f, 0.06f),
      new Vector3(1.00f, 0.08f, 0.03f),
      new Vector3(0.012f, 0.020f, 0.016f),
      new Vector3(0.003f, 0.008f, 0.006f),
      RgbaColor.FromHex("#D8FFE8"),
      RgbaColor.FromHex("#34FF94"),
      RgbaColor.FromHex("#28E4FF"),
      RgbaColor.FromHex("#FFB430"),
      RgbaColor.FromHex("#FF4028"),
      new RgbaColor(145f / 255f, 232f / 255f, 185f / 255f, 0.24f),
      new RgbaColor(82f / 255f, 230f / 255f, 152f / 255f, 0.45f));

   private static MetropolisThemeColors CreateAmberMetropolisColors() => new(
      new Vector3(0.008f, 0.004f, 0.002f),
      new Vector3(0.032f, 0.016f, 0.007f),
      new Vector3(0.016f, 0.008f, 0.003f),
      new Vector3(0.78f, 0.48f, 0.18f),
      new Vector3(1.00f, 0.54f, 0.05f),
      new Vector3(1.00f, 0.82f, 0.45f),
      new Vector3(1.00f, 0.30f, 0.04f),
      new Vector3(1.00f, 0.72f, 0.14f),
      new Vector3(1.00f, 0.07f, 0.02f),
      new Vector3(0.020f, 0.014f, 0.009f),
      new Vector3(0.008f, 0.005f, 0.003f),
      RgbaColor.FromHex("#FFECD0"),
      RgbaColor.FromHex("#FFA834"),
      RgbaColor.FromHex("#FF7024"),
      RgbaColor.FromHex("#FFD050"),
      RgbaColor.FromHex("#FF3018"),
      new RgbaColor(242f / 255f, 196f / 255f, 132f / 255f, 0.24f),
      new RgbaColor(255f / 255f, 172f / 255f, 62f / 255f, 0.45f));
}
