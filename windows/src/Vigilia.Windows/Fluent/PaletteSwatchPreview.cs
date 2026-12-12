using System.Drawing.Drawing2D;
using System.Numerics;
using Vigilia.Core;

namespace Vigilia.Windows;

/// <summary>
/// Compact 3-dot color swatch preview displaying the active Vigilia hardware theme's primary, secondary, and alert hues.
/// </summary>
internal sealed class PaletteSwatchPreview : Control
{
   private const int SwatchWidth = 48;
   private const int SwatchHeight = 16;
   private const int DotDiameter = 12;
   private const int DotStep = 16;
   private const int DotTop = 2;
   private const float GammaInv = 1f / 2.2f;
   private const float MaxByteFloat = 255f;

   private readonly Win11ThemePalette _theme;
   private CyberdeckPalette _palette;

   /// <summary>
   /// Initializes a new <see cref="PaletteSwatchPreview"/>.
   /// </summary>
   public PaletteSwatchPreview(Win11ThemePalette theme, CyberdeckPalette initialPalette)
   {
      _theme = theme;
      _palette = initialPalette;
      SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer, true);
      Size = new Size(SwatchWidth, SwatchHeight);
      BackColor = theme.CardBack;
   }

   /// <summary>
   /// Updates the previewed hardware palette and triggers a repaint.
   /// </summary>
   public void SetPalette(CyberdeckPalette palette)
   {
      _palette = palette;
      Invalidate();
   }

   /// <inheritdoc />
   protected override void OnPaint(PaintEventArgs e)
   {
      Graphics g = e.Graphics;
      g.SmoothingMode = SmoothingMode.AntiAlias;
      g.Clear(_theme.CardBack);

      MetropolisThemeColors colors = _palette.ToMetropolisColors();
      Color[] dots =
      [
         LinearToSrgbColor(colors.Primary),
         LinearToSrgbColor(colors.Secondary),
         LinearToSrgbColor(colors.Crimson),
      ];

      using var borderPen = new Pen(_theme.CardBorder, 1f);
      for(int i = 0; i < dots.Length; i++)
      {
         int x = (i * DotStep) + 1;
         using var brush = new SolidBrush(dots[i]);
         g.FillEllipse(brush, x, DotTop, DotDiameter, DotDiameter);
         g.DrawEllipse(borderPen, x, DotTop, DotDiameter, DotDiameter);
      }
   }

   /// <summary>
   /// Converts a linear RGB vector into a display sRGB <see cref="Color"/>.
   /// </summary>
   private static Color LinearToSrgbColor(Vector3 linear)
   {
      static int ToByte(float c) => (int)MathF.Round(MathF.Pow(Math.Clamp(c, 0f, 1f), GammaInv) * MaxByteFloat);
      return Color.FromArgb(ToByte(linear.X), ToByte(linear.Y), ToByte(linear.Z));
   }
}
