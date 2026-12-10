using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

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
   public bool IsMultiMonitor => MonitorCount > 1;

   public Vector4 VirtualUvRect
   {
      get
      {
         float invW = 1.0f / MathF.Max(1.0f, VirtualWidth);
         float invH = 1.0f / MathF.Max(1.0f, VirtualHeight);
         return new Vector4(ScreenX * invW, ScreenY * invH, ScreenWidth * invW, ScreenHeight * invH);
      }
   }

   public static DisplaySpanViewport SingleScreen(float width, float height)
   {
      float safeW = MathF.Max(16.0f, width);
      float safeH = MathF.Max(16.0f, height);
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
      float maxX = currentScreen.X + MathF.Max(16f, currentScreen.Width);
      float maxY = currentScreen.Y + MathF.Max(16f, currentScreen.Height);

      foreach(DisplayRect s in screens)
      {
         minX = MathF.Min(minX, s.X);
         minY = MathF.Min(minY, s.Y);
         maxX = MathF.Max(maxX, s.X + MathF.Max(16f, s.Width));
         maxY = MathF.Max(maxY, s.Y + MathF.Max(16f, s.Height));
      }

      float virtualW = MathF.Max(16f, maxX - minX);
      float virtualH = MathF.Max(16f, maxY - minY);
      float refW = MathF.Max(16f, primaryScreen.Width);
      float refH = MathF.Max(16f, primaryScreen.Height);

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
         ScreenWidth: MathF.Max(16f, currentScreen.Width),
         ScreenHeight: MathF.Max(16f, currentScreen.Height),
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

   public static float ComputeCanvasZoomOutFactor(DisplaySpanViewport span)
   {
      float w = MathF.Max(16f, span.VirtualWidth);
      float h = MathF.Max(16f, span.VirtualHeight);
      float spanDiag = MathF.Sqrt((w * w) + (h * h));
      const float BaselineDiag = 2000.0f;
      float diagRatio = MathF.Max(1.0f, spanDiag / BaselineDiag);
      float aspectSpan = span.VirtualWidth / MathF.Max(1.0f, span.ReferenceHeight);
      float aspectBonus = 0.06f * MathF.Max(0.0f, aspectSpan - 1.78f);
      return Math.Clamp(1.0f + (0.24f * MathF.Log2(diagRatio)) + aspectBonus, 1.0f, 1.55f);
   }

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
      bool isVerticalStack = virtualH > (refH * 1.6f) && virtualW <= (refW * 1.25f);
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
         float relBottom = relTop + MathF.Max(16f, s.Height);
         sharedTop = MathF.Max(sharedTop, relTop);
         sharedBottom = MathF.Min(sharedBottom, relBottom);
         minScreenH = MathF.Min(minScreenH, MathF.Max(16f, s.Height));
      }

      float sharedH = sharedBottom - sharedTop;
      if(sharedH >= minScreenH * 0.60f)
      {
         return (0f, sharedTop, virtualW, sharedH);
      }

      return (0f, primaryRelY, virtualW, refH);
   }
}
