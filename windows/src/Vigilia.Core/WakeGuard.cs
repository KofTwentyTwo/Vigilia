namespace Vigilia.Core;

/// <summary>
/// Filters incidental pointer jitter and startup input before dismissing the screen saver.
/// </summary>
public sealed class WakeGuard
{
   /// <summary>
   /// Default startup grace window in seconds during which input does not dismiss the screen saver.
   /// </summary>
   public const double DefaultGraceSeconds = 0.5;

   /// <summary>
   /// Default mouse movement distance in pixels required to wake the screen saver after the grace period.
   /// </summary>
   public const int DefaultThresholdPixels = 8;

   private readonly double _graceSeconds;
   private readonly int _thresholdPixels;
   private int? _originX;
   private int? _originY;

   /// <summary>
   /// Initializes a new <see cref="WakeGuard"/> with the specified startup grace period and motion threshold.
   /// </summary>
   /// <param name="graceSeconds">Seconds after launch during which wake events are suppressed.</param>
   /// <param name="thresholdPixels">Minimum pointer displacement along either axis required to wake.</param>
   public WakeGuard(double graceSeconds = DefaultGraceSeconds, int thresholdPixels = DefaultThresholdPixels)
   {
      _graceSeconds = graceSeconds;
      _thresholdPixels = thresholdPixels;
   }

   /// <summary>
   /// Evaluates whether a mouse move event should dismiss the screen saver.
   /// </summary>
   /// <param name="x">Current pointer X coordinate in screen pixels.</param>
   /// <param name="y">Current pointer Y coordinate in screen pixels.</param>
   /// <param name="elapsedSeconds">Elapsed time in seconds since the screen saver launched.</param>
   /// <returns><see langword="true"/> if the pointer moved past the threshold after the grace period; otherwise, <see langword="false"/>.</returns>
   public bool ShouldWakeOnMouseMove(int x, int y, double elapsedSeconds)
   {
      if(elapsedSeconds < _graceSeconds)
      {
         _originX = x;
         _originY = y;
         return false;
      }

      if(_originX is null || _originY is null)
      {
         _originX = x;
         _originY = y;
         return false;
      }

      int dx = Math.Abs(x - _originX.Value);
      int dy = Math.Abs(y - _originY.Value);
      return dx >= _thresholdPixels || dy >= _thresholdPixels;
   }

   /// <summary>
   /// Evaluates whether a discrete key or click input event should dismiss the screen saver.
   /// </summary>
   /// <param name="elapsedSeconds">Elapsed time in seconds since the screen saver launched.</param>
   /// <returns><see langword="true"/> if the startup grace period has elapsed; otherwise, <see langword="false"/>.</returns>
   public bool ShouldWakeOnInput(double elapsedSeconds)
   {
      return elapsedSeconds >= _graceSeconds;
   }
}
