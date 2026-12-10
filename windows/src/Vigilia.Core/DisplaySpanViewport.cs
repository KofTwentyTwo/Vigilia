using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Describes a single physical monitor's sub-viewport within a unified multi-monitor virtual canvas.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct DisplaySpanViewport(
   float ScreenX,
   float ScreenY,
   float ScreenWidth,
   float ScreenHeight,
   float VirtualWidth,
   float VirtualHeight,
   float ReferenceWidth,
   float ReferenceHeight,
   float RoamX,
   float RoamY,
   float RoamWidth,
   float RoamHeight,
   int MonitorCount)
{
   private const float MinDimensionPixels = 16.0f;
   private const float MinDivisorPixels = 1.0f;
   private const float ZoomOutBaselineDiagonalPixels = 2000.0f;
   private const float ZoomOutAspectBonusWeight = 0.06f;
   private const float ZoomOutBaselineAspectRatio = 1.78f;
   private const float ZoomOutDiagonalLogWeight = 0.24f;
   private const float ZoomOutMinFactor = 1.0f;
   private const float ZoomOutMaxFactor = 1.55f;
   private const float VerticalStackHeightRatio = 1.6f;
   private const float VerticalStackWidthRatio = 1.25f;
   private const float SharedBandMinHeightRatio = 0.60f;

   /// <summary>
   /// Gets a value indicating whether the virtual desktop spans more than one physical monitor.
   /// </summary>
   public bool IsMultiMonitor => MonitorCount > 1;

   /// <summary>
   /// Gets the normalized UV sub-rectangle (<c>x, y, width, height</c>) of this monitor within the virtual canvas.
   /// </summary>
   public Vector4 VirtualUvRect
   {
      get
      {
         float invW = 1.0f / MathF.Max(MinDivisorPixels, VirtualWidth);
         float invH = 1.0f / MathF.Max(MinDivisorPixels, VirtualHeight);
         return new Vector4(ScreenX * invW, ScreenY * invH, ScreenWidth * invW, ScreenHeight * invH);
      }
   }

   /// <summary>
   /// Creates a single-monitor viewport matching the specified screen dimensions.
   /// </summary>
   /// <param name="width">Monitor width in pixels.</param>
   /// <param name="height">Monitor height in pixels.</param>
   /// <returns>A single-screen <see cref="DisplaySpanViewport"/>.</returns>
   public static DisplaySpanViewport SingleScreen(float width, float height)
   {
      float safeW = MathF.Max(MinDimensionPixels, width);
      float safeH = MathF.Max(MinDimensionPixels, height);
      return new DisplaySpanViewport(
         ScreenX: 0f,
         ScreenY: 0f,
         ScreenWidth: safeW,
         ScreenHeight: safeH,
         VirtualWidth: safeW,
         VirtualHeight: safeH,
         ReferenceWidth: safeW,
         ReferenceHeight: safeH,
         RoamX: 0f,
         RoamY: 0f,
         RoamWidth: safeW,
         RoamHeight: safeH,
         MonitorCount: 1);
   }

   /// <summary>
   /// Computes the unified virtual canvas bounds and safe HUD roaming band for a set of displays.
   /// </summary>
   /// <param name="screens">All attached physical monitor rectangles in virtual desktop coordinates.</param>
   /// <param name="primaryScreen">Rectangle of the primary monitor used as the reference scale.</param>
   /// <param name="currentScreen">Rectangle of the specific monitor represented by the returned viewport.</param>
   /// <returns>A configured <see cref="DisplaySpanViewport"/> for <paramref name="currentScreen"/>.</returns>
   public static DisplaySpanViewport FromScreens(
      IReadOnlyList<DisplayRect> screens,
      DisplayRect primaryScreen,
      DisplayRect currentScreen)
   {
      if(screens.Count <= 1)
      {
         return SingleScreen(currentScreen.Width, currentScreen.Height);
      }

      float minX = currentScreen.X;
      float minY = currentScreen.Y;
      float maxX = currentScreen.X + MathF.Max(MinDimensionPixels, currentScreen.Width);
      float maxY = currentScreen.Y + MathF.Max(MinDimensionPixels, currentScreen.Height);

      foreach(DisplayRect s in screens)
      {
         minX = MathF.Min(minX, s.X);
         minY = MathF.Min(minY, s.Y);
         maxX = MathF.Max(maxX, s.X + MathF.Max(MinDimensionPixels, s.Width));
         maxY = MathF.Max(maxY, s.Y + MathF.Max(MinDimensionPixels, s.Height));
      }

      float virtualW = MathF.Max(MinDimensionPixels, maxX - minX);
      float virtualH = MathF.Max(MinDimensionPixels, maxY - minY);
      float refW = MathF.Max(MinDimensionPixels, primaryScreen.Width);
      float refH = MathF.Max(MinDimensionPixels, primaryScreen.Height);

      (float roamX, float roamY, float roamW, float roamH) = ComputeSafeRoamingBand(
         screens,
         primaryScreen,
         minX,
         minY,
         virtualW,
         virtualH,
         refW,
         refH);

      return new DisplaySpanViewport(
         ScreenX: currentScreen.X - minX,
         ScreenY: currentScreen.Y - minY,
         ScreenWidth: MathF.Max(MinDimensionPixels, currentScreen.Width),
         ScreenHeight: MathF.Max(MinDimensionPixels, currentScreen.Height),
         VirtualWidth: virtualW,
         VirtualHeight: virtualH,
         ReferenceWidth: refW,
         ReferenceHeight: refH,
         RoamX: roamX,
         RoamY: roamY,
         RoamWidth: roamW,
         RoamHeight: roamH,
         MonitorCount: screens.Count);
   }

   /// <summary>
   /// Computes a camera pull-back multiplier that keeps wide or multi-monitor canvases well-framed.
   /// </summary>
   /// <param name="span">Display span viewport describing the virtual desktop dimensions.</param>
   /// <returns>A zoom-out multiplier clamped between 1.0 and 1.55.</returns>
   public static float ComputeCanvasZoomOutFactor(DisplaySpanViewport span)
   {
      float w = MathF.Max(MinDimensionPixels, span.VirtualWidth);
      float h = MathF.Max(MinDimensionPixels, span.VirtualHeight);
      float spanDiag = MathF.Sqrt((w * w) + (h * h));
      float diagRatio = MathF.Max(1.0f, spanDiag / ZoomOutBaselineDiagonalPixels);
      float aspectSpan = span.VirtualWidth / MathF.Max(MinDivisorPixels, span.ReferenceHeight);
      float aspectBonus = ZoomOutAspectBonusWeight * MathF.Max(0.0f, aspectSpan - ZoomOutBaselineAspectRatio);
      return Math.Clamp(1.0f + (ZoomOutDiagonalLogWeight * MathF.Log2(diagRatio)) + aspectBonus, ZoomOutMinFactor, ZoomOutMaxFactor);
   }

   /// <summary>
   /// Determines a continuous rectangular band across attached monitors where roaming overlays stay visible.
   /// </summary>
   /// <param name="screens">All attached physical monitor rectangles.</param>
   /// <param name="primaryScreen">Primary monitor rectangle.</param>
   /// <param name="minX">Minimum X coordinate across all displays.</param>
   /// <param name="minY">Minimum Y coordinate across all displays.</param>
   /// <param name="virtualW">Total virtual desktop width in pixels.</param>
   /// <param name="virtualH">Total virtual desktop height in pixels.</param>
   /// <param name="refW">Reference primary monitor width in pixels.</param>
   /// <param name="refH">Reference primary monitor height in pixels.</param>
   /// <returns>The safe roaming rectangle in virtual-canvas-relative coordinates.</returns>
   private static (float X, float Y, float Width, float Height) ComputeSafeRoamingBand(
      IReadOnlyList<DisplayRect> screens,
      DisplayRect primaryScreen,
      float minX,
      float minY,
      float virtualW,
      float virtualH,
      float refW,
      float refH)
   {
      float primaryRelX = primaryScreen.X - minX;
      float primaryRelY = primaryScreen.Y - minY;
      bool isVerticalStack = virtualH > (refH * VerticalStackHeightRatio) && virtualW <= (refW * VerticalStackWidthRatio);
      if(isVerticalStack)
      {
         return (primaryRelX, 0f, refW, virtualH);
      }

      float sharedTop = 0f;
      float sharedBottom = virtualH;
      float minScreenH = float.MaxValue;
      foreach(DisplayRect s in screens)
      {
         float relTop = s.Y - minY;
         float relBottom = relTop + MathF.Max(MinDimensionPixels, s.Height);
         sharedTop = MathF.Max(sharedTop, relTop);
         sharedBottom = MathF.Min(sharedBottom, relBottom);
         minScreenH = MathF.Min(minScreenH, MathF.Max(MinDimensionPixels, s.Height));
      }

      float sharedH = sharedBottom - sharedTop;
      if(sharedH >= minScreenH * SharedBandMinHeightRatio)
      {
         return (0f, sharedTop, virtualW, sharedH);
      }

      return (0f, primaryRelY, virtualW, refH);
   }
}
