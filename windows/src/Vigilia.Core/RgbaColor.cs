using System.Globalization;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Represents a normalized linear RGBA color value with channel components in the [0, 1] range.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct RgbaColor(float R, float G, float B, float A = 1.0f)
{
   private const int HexRgbLength = 6;
   private const int HexChannelDigits = 2;
   private const int HexGreenOffset = 2;
   private const int HexBlueOffset = 4;
   private const float MaxByteChannel = 255f;

   /// <summary>
   /// Returns a copy of this color with its RGB and alpha channels multiplied and clamped to [0, 1].
   /// </summary>
   /// <param name="factor">Multiplier applied to the red, green, and blue channels.</param>
   /// <param name="alphaScale">Multiplier applied to the alpha channel.</param>
   /// <returns>A scaled <see cref="RgbaColor"/> value.</returns>
   public RgbaColor Scaled(float factor, float alphaScale = 1.0f)
   {
      return new RgbaColor(
         Math.Clamp(R * factor, 0f, 1f),
         Math.Clamp(G * factor, 0f, 1f),
         Math.Clamp(B * factor, 0f, 1f),
         Math.Clamp(A * alphaScale, 0f, 1f));
   }

   /// <summary>
   /// Parses a 6-digit hexadecimal RGB string (with optional leading <c>#</c>) into an <see cref="RgbaColor"/>.
   /// </summary>
   /// <param name="hex">Six-digit hexadecimal RGB color string.</param>
   /// <param name="alpha">Normalized alpha channel in the [0, 1] range.</param>
   /// <returns>The parsed color, or black with the given alpha if the string length is invalid.</returns>
   public static RgbaColor FromHex(string hex, float alpha = 1.0f)
   {
      string clean = hex.Trim().TrimStart('#');
      if(clean.Length != HexRgbLength)
      {
         return new RgbaColor(0f, 0f, 0f, alpha);
      }

      byte r = byte.Parse(clean.AsSpan(0, HexChannelDigits), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
      byte g = byte.Parse(clean.AsSpan(HexGreenOffset, HexChannelDigits), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
      byte b = byte.Parse(clean.AsSpan(HexBlueOffset, HexChannelDigits), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
      return new RgbaColor(r / MaxByteChannel, g / MaxByteChannel, b / MaxByteChannel, Math.Clamp(alpha, 0f, 1f));
   }
}
