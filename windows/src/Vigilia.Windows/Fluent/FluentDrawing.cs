using System.Drawing.Drawing2D;

namespace Vigilia.Windows;

/// <summary>
/// Shared GDI+ rounded-rectangle path helpers for crisp Windows 11 Fluent controls.
/// </summary>
internal static class FluentDrawing
{
   private const int DiameterMultiplier = 2;
   private const float ArcSweepDegrees = 90f;
   private const float TopLeftStartAngle = 180f;
   private const float TopRightStartAngle = 270f;
   private const float BottomRightStartAngle = 0f;
   private const float BottomLeftStartAngle = 90f;

   /// <summary>
   /// Builds a closed rounded-rectangle <see cref="GraphicsPath"/> inside <paramref name="bounds"/>.
   /// </summary>
   public static GraphicsPath CreateRoundedRect(Rectangle bounds, int radius)
   {
      int d = Math.Max(1, Math.Min(radius * DiameterMultiplier, Math.Min(bounds.Width, bounds.Height)));
      var path = new GraphicsPath();
      path.AddArc(bounds.X, bounds.Y, d, d, TopLeftStartAngle, ArcSweepDegrees);
      path.AddArc(bounds.Right - d, bounds.Y, d, d, TopRightStartAngle, ArcSweepDegrees);
      path.AddArc(bounds.Right - d, bounds.Bottom - d, d, d, BottomRightStartAngle, ArcSweepDegrees);
      path.AddArc(bounds.X, bounds.Bottom - d, d, d, BottomLeftStartAngle, ArcSweepDegrees);
      path.CloseFigure();
      return path;
   }
}
