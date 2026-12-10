namespace Vigilia.Core;

public sealed class WakeGuard
{
   private readonly double _graceSeconds;
   private readonly int _thresholdPixels;
   private int? _originX;
   private int? _originY;

   public WakeGuard(double graceSeconds = 0.5, int thresholdPixels = 8)
   {
      _graceSeconds = graceSeconds;
      _thresholdPixels = thresholdPixels;
   }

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

   public bool ShouldWakeOnInput(double elapsedSeconds)
   {
      return elapsedSeconds >= _graceSeconds;
   }
}
