using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Auto)]
public readonly record struct HudRect(float X, float Y, float Width, float Height)
{
   public float Right => X + Width;

   public float Bottom => Y + Height;

   public float CenterX => X + (Width * 0.5f);

   public float CenterY => Y + (Height * 0.5f);

   public HudRect Inset(float padding)
   {
      float w = MathF.Max(0f, Width - (padding * 2f));
      float h = MathF.Max(0f, Height - (padding * 2f));
      return new HudRect(X + padding, Y + padding, w, h);
   }

   public HudRect Offset(float dx, float dy)
   {
      return new HudRect(X + dx, Y + dy, Width, Height);
   }
}
