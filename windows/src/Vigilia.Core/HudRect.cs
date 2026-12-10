using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Represents an axis-aligned 2D rectangle used for HUD panel layout geometry.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct HudRect(float X, float Y, float Width, float Height)
{
   private const float HalfFactor = 0.5f;
   private const float BothSidesMultiplier = 2f;

   /// <summary>
   /// Gets the right-edge X coordinate of the rectangle.
   /// </summary>
   public float Right => X + Width;

   /// <summary>
   /// Gets the bottom-edge Y coordinate of the rectangle.
   /// </summary>
   public float Bottom => Y + Height;

   /// <summary>
   /// Gets the horizontal midpoint of the rectangle.
   /// </summary>
   public float CenterX => X + (Width * HalfFactor);

   /// <summary>
   /// Gets the vertical midpoint of the rectangle.
   /// </summary>
   public float CenterY => Y + (Height * HalfFactor);

   /// <summary>
   /// Returns a copy of this rectangle shrunk inward on all four sides by the specified padding.
   /// </summary>
   /// <param name="padding">Inset distance in pixels applied to each edge.</param>
   /// <returns>A new inset <see cref="HudRect"/> with non-negative dimensions.</returns>
   public HudRect Inset(float padding)
   {
      float w = MathF.Max(0f, Width - (padding * BothSidesMultiplier));
      float h = MathF.Max(0f, Height - (padding * BothSidesMultiplier));
      return new HudRect(X + padding, Y + padding, w, h);
   }

   /// <summary>
   /// Returns a copy of this rectangle translated by the specified horizontal and vertical offsets.
   /// </summary>
   /// <param name="dx">Horizontal translation in pixels.</param>
   /// <param name="dy">Vertical translation in pixels.</param>
   /// <returns>A new translated <see cref="HudRect"/>.</returns>
   public HudRect Offset(float dx, float dy)
   {
      return new HudRect(X + dx, Y + dy, Width, Height);
   }
}
