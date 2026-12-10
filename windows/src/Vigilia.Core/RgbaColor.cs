using System.Globalization;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Auto)]
public readonly record struct RgbaColor(float R, float G, float B, float A = 1.0f)
{
   public RgbaColor Scaled(float factor, float alphaScale = 1.0f)
   {
      return new RgbaColor(
         Math.Clamp(R * factor, 0f, 1f),
         Math.Clamp(G * factor, 0f, 1f),
         Math.Clamp(B * factor, 0f, 1f),
         Math.Clamp(A * alphaScale, 0f, 1f));
   }

   public static RgbaColor FromHex(string hex, float alpha = 1.0f)
   {
      string clean = hex.Trim().TrimStart('#');
      if(clean.Length != 6)
      {
         return new RgbaColor(0f, 0f, 0f, alpha);
      }

      byte r = byte.Parse(clean.AsSpan(0, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
      byte g = byte.Parse(clean.AsSpan(2, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
      byte b = byte.Parse(clean.AsSpan(4, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
      return new RgbaColor(r / 255f, g / 255f, b / 255f, Math.Clamp(alpha, 0f, 1f));
   }
}
