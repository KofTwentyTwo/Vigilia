namespace Vigilia.Core;

/// <summary>
/// Computes OLED burn-in drift offsets, roaming overlay trajectories, and responsive HUD panel layouts.
/// </summary>
public static class HudLayoutEngine
{
   /// <summary>
   /// Default maximum pixel radius for periodic OLED pixel-shift drift.
   /// </summary>
   public const float DefaultOledDriftMaxPixels = 6.0f;

   private const float MarginRatio = 0.024f;
   private const float GapRatio = 0.014f;
   private const double OledDriftStepSeconds = 60.0;
   private const double OledDriftAngleStepRadians = 1.15;
   private const double LissajousCenterOffset = 0.5;
   private const double LissajousAmplitude = 0.5;
   private const double LissajousFrequencyX = 0.031;
   private const double LissajousFrequencyY = 0.0217;
   private const float MinMarginPixels = 12f;
   private const float MaxMarginPixels = 36f;
   private const float MinGapPixels = 8f;
   private const float MaxGapPixels = 18f;
   private const float MinUsableDimensionPixels = 100f;
   private const float MarginSidesCount = 2f;
   private const float HeaderHeightRatio = 0.068f;
   private const float MinHeaderHeightPixels = 36f;
   private const float MaxHeaderHeightPixels = 58f;
   private const float TickerHeightRatio = 0.055f;
   private const float MinTickerHeightPixels = 30f;
   private const float MaxTickerHeightPixels = 44f;
   private const float PrimaryReservedGapCount = 3f;
   private const float MinRemainingHeightPixels = 60f;
   private const float PrimaryFleetHeightRatio = 0.34f;
   private const float PrimaryMissionHeightRatio = 0.33f;
   private const float SecondaryLeftWidthRatio = 0.48f;

   /// <summary>
   /// Computes a slow stepped pixel offset to prevent static HUD elements from causing OLED burn-in.
   /// </summary>
   /// <param name="elapsedSeconds">Elapsed screen saver runtime in seconds.</param>
   /// <param name="maxPixels">Maximum drift radius in pixels.</param>
   /// <returns>The integer-rounded horizontal and vertical drift offset in pixels.</returns>
   public static (float OffsetX, float OffsetY) ComputeOledDrift(double elapsedSeconds, float maxPixels = DefaultOledDriftMaxPixels)
   {
      int step = (int)Math.Floor(Math.Max(0.0, elapsedSeconds) / OledDriftStepSeconds);
      double angle = step * OledDriftAngleStepRadians;
      float dx = MathF.Round((float)Math.Cos(angle) * maxPixels);
      float dy = MathF.Round((float)Math.Sin(angle) * maxPixels);
      return (dx, dy);
   }

   /// <summary>
   /// Computes the continuously drifting top-left origin for a roaming overlay inside a viewport.
   /// </summary>
   /// <param name="viewportWidth">Available viewport width in pixels.</param>
   /// <param name="viewportHeight">Available viewport height in pixels.</param>
   /// <param name="overlayWidth">Overlay bounding box width in pixels.</param>
   /// <param name="overlayHeight">Overlay bounding box height in pixels.</param>
   /// <param name="margin">Minimum inset margin from all four viewport edges.</param>
   /// <param name="elapsedSeconds">Elapsed screen saver runtime in seconds.</param>
   /// <returns>The clamped <c>(Left, Top)</c> origin in viewport pixels.</returns>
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
      float normX = (float)(LissajousCenterOffset - (LissajousAmplitude * Math.Cos(t * LissajousFrequencyX)));
      float normY = (float)(LissajousCenterOffset + (LissajousAmplitude * Math.Cos(t * LissajousFrequencyY)));

      float left = minX + ((maxX - minX) * normX);
      float top = minY + ((maxY - minY) * normY);
      return (left, top);
   }

   /// <summary>
   /// Computes the virtual-canvas roaming overlay origin constrained to a multi-monitor safe roaming band.
   /// </summary>
   /// <param name="span">Multi-monitor viewport span defining the safe roaming band.</param>
   /// <param name="overlayWidth">Overlay bounding box width in pixels.</param>
   /// <param name="overlayHeight">Overlay bounding box height in pixels.</param>
   /// <param name="margin">Minimum inset margin from the roaming band edges.</param>
   /// <param name="elapsedSeconds">Elapsed screen saver runtime in seconds.</param>
   /// <returns>The virtual-canvas <c>(Left, Top)</c> origin in pixels.</returns>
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

   /// <summary>
   /// Computes the five-panel primary monitor HUD layout with OLED pixel-shift drift applied.
   /// </summary>
   /// <param name="width">Viewport width in pixels.</param>
   /// <param name="height">Viewport height in pixels.</param>
   /// <param name="elapsedSeconds">Elapsed screen saver runtime in seconds.</param>
   /// <returns>The computed <see cref="PrimaryHudLayout"/>.</returns>
   public static PrimaryHudLayout ComputePrimary(float width, float height, double elapsedSeconds)
   {
      (float dx, float dy) = ComputeOledDrift(elapsedSeconds);
      float minDim = MathF.Min(width, height);
      float margin = Math.Clamp(minDim * MarginRatio, MinMarginPixels, MaxMarginPixels);
      float gap = Math.Clamp(minDim * GapRatio, MinGapPixels, MaxGapPixels);

      float usableW = MathF.Max(MinUsableDimensionPixels, width - (margin * MarginSidesCount));
      float usableH = MathF.Max(MinUsableDimensionPixels, height - (margin * MarginSidesCount));

      float headerH = Math.Clamp(usableH * HeaderHeightRatio, MinHeaderHeightPixels, MaxHeaderHeightPixels);
      float tickerH = Math.Clamp(usableH * TickerHeightRatio, MinTickerHeightPixels, MaxTickerHeightPixels);
      float remainingH = MathF.Max(MinRemainingHeightPixels, usableH - headerH - tickerH - (gap * PrimaryReservedGapCount));

      float fleetH = remainingH * PrimaryFleetHeightRatio;
      float missionH = remainingH * PrimaryMissionHeightRatio;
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

   /// <summary>
   /// Computes the three-panel secondary monitor HUD layout with OLED pixel-shift drift applied.
   /// </summary>
   /// <param name="width">Viewport width in pixels.</param>
   /// <param name="height">Viewport height in pixels.</param>
   /// <param name="elapsedSeconds">Elapsed screen saver runtime in seconds.</param>
   /// <returns>The computed <see cref="SecondaryHudLayout"/>.</returns>
   public static SecondaryHudLayout ComputeSecondary(float width, float height, double elapsedSeconds)
   {
      (float dx, float dy) = ComputeOledDrift(elapsedSeconds);
      float minDim = MathF.Min(width, height);
      float margin = Math.Clamp(minDim * MarginRatio, MinMarginPixels, MaxMarginPixels);
      float gap = Math.Clamp(minDim * GapRatio, MinGapPixels, MaxGapPixels);

      float usableW = MathF.Max(MinUsableDimensionPixels, width - (margin * MarginSidesCount));
      float usableH = MathF.Max(MinUsableDimensionPixels, height - (margin * MarginSidesCount));
      float headerH = Math.Clamp(usableH * HeaderHeightRatio, MinHeaderHeightPixels, MaxHeaderHeightPixels);
      float bodyH = MathF.Max(MinRemainingHeightPixels, usableH - headerH - gap);

      float leftW = (usableW - gap) * SecondaryLeftWidthRatio;
      float rightW = usableW - gap - leftW;

      HudRect header = new HudRect(margin, margin, usableW, headerH).Offset(dx, dy);
      HudRect fleetDeepDive = new HudRect(margin, margin + headerH + gap, leftW, bodyH).Offset(dx, dy);
      HudRect opsFull = new HudRect(margin + leftW + gap, margin + headerH + gap, rightW, bodyH).Offset(dx, dy);
      return new SecondaryHudLayout(header, fleetDeepDive, opsFull);
   }
}
