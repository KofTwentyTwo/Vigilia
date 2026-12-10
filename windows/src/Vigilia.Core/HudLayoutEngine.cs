namespace Vigilia.Core;

public static class HudLayoutEngine
{
   private const float MarginRatio = 0.024f;
   private const float GapRatio = 0.014f;

   public static (float OffsetX, float OffsetY) ComputeOledDrift(double elapsedSeconds, float maxPixels = 6.0f)
   {
      int step = (int)Math.Floor(Math.Max(0.0, elapsedSeconds) / 60.0);
      double angle = step * 1.15;
      float dx = MathF.Round((float)Math.Cos(angle) * maxPixels);
      float dy = MathF.Round((float)Math.Sin(angle) * maxPixels);
      return (dx, dy);
   }

   public static (float Left, float Top) ComputeRoamingOverlayOrigin(
      float viewportWidth,
      float viewportHeight,
      float overlayWidth,
      float overlayHeight,
      float margin,
      double elapsedSeconds)
   {
      float minX = margin;
      float maxX = MathF.Max(margin, viewportWidth - overlayWidth - margin);
      float minY = margin;
      float maxY = MathF.Max(margin, viewportHeight - overlayHeight - margin);

      double t = Math.Max(0.0, elapsedSeconds);
      // Slow incommensurate Lissajous orbit (~202s X, ~290s Y) starting at lower-left (0, 1)
      // and gliding continuously across all four quadrants to prevent OLED/LCD status burn-in.
      float normX = (float)(0.5 - (0.5 * Math.Cos(t * 0.031)));
      float normY = (float)(0.5 + (0.5 * Math.Cos(t * 0.0217)));

      float left = minX + ((maxX - minX) * normX);
      float top = minY + ((maxY - minY) * normY);
      return (left, top);
   }

   public static (float Left, float Top) ComputeRoamingOverlayOrigin(
      DisplaySpanViewport span,
      float overlayWidth,
      float overlayHeight,
      float margin,
      double elapsedSeconds)
   {
      (float relLeft, float relTop) = ComputeRoamingOverlayOrigin(
         span.RoamWidth,
         span.RoamHeight,
         overlayWidth,
         overlayHeight,
         margin,
         elapsedSeconds);
      return (span.RoamX + relLeft, span.RoamY + relTop);
   }

   public static PrimaryHudLayout ComputePrimary(float width, float height, double elapsedSeconds)
   {
      (float dx, float dy) = ComputeOledDrift(elapsedSeconds);
      float margin = Math.Clamp(MathF.Min(width, height) * MarginRatio, 12f, 36f);
      float gap = Math.Clamp(MathF.Min(width, height) * GapRatio, 8f, 18f);

      float usableW = MathF.Max(100f, width - (margin * 2f));
      float usableH = MathF.Max(100f, height - (margin * 2f));

      float headerH = Math.Clamp(usableH * 0.068f, 36f, 58f);
      float tickerH = Math.Clamp(usableH * 0.055f, 30f, 44f);
      float remainingH = MathF.Max(60f, usableH - headerH - tickerH - (gap * 3f));

      float fleetH = remainingH * 0.34f;
      float missionH = remainingH * 0.33f;
      float opsH = remainingH - fleetH - missionH;

      float y = margin;
      HudRect header = new HudRect(margin, y, usableW, headerH).Offset(dx, dy);
      y += headerH + gap;

      HudRect fleet = new HudRect(margin, y, usableW, fleetH).Offset(dx, dy);
      y += fleetH + gap;

      HudRect mission = new HudRect(margin, y, usableW, missionH).Offset(dx, dy);
      y += missionH + gap;

      HudRect ticker = new HudRect(margin, y, usableW, tickerH).Offset(dx, dy);
      y += tickerH + gap;

      HudRect ops = new HudRect(margin, y, usableW, opsH).Offset(dx, dy);
      return new PrimaryHudLayout(header, fleet, mission, ticker, ops);
   }

   public static SecondaryHudLayout ComputeSecondary(float width, float height, double elapsedSeconds)
   {
      (float dx, float dy) = ComputeOledDrift(elapsedSeconds);
      float margin = Math.Clamp(MathF.Min(width, height) * MarginRatio, 12f, 36f);
      float gap = Math.Clamp(MathF.Min(width, height) * GapRatio, 8f, 18f);

      float usableW = MathF.Max(100f, width - (margin * 2f));
      float usableH = MathF.Max(100f, height - (margin * 2f));
      float headerH = Math.Clamp(usableH * 0.068f, 36f, 58f);
      float bodyH = MathF.Max(60f, usableH - headerH - gap);

      float leftW = (usableW - gap) * 0.48f;
      float rightW = usableW - gap - leftW;

      HudRect header = new HudRect(margin, margin, usableW, headerH).Offset(dx, dy);
      HudRect fleetDeepDive = new HudRect(margin, margin + headerH + gap, leftW, bodyH).Offset(dx, dy);
      HudRect opsFull = new HudRect(margin + leftW + gap, margin + headerH + gap, rightW, bodyH).Offset(dx, dy);
      return new SecondaryHudLayout(header, fleetDeepDive, opsFull);
   }
}
