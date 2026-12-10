using System.Numerics;

namespace Vigilia.Core;

public sealed record MetropolisRoute(
   string Name,
   bool IsConduit,
   float Width,
   int LaneType,
   int TargetSlotIndex,
   bool DefaultCongested,
   IReadOnlyList<Vector3> Positions,
   IReadOnlyList<Vector3> Tangents,
   IReadOnlyList<Vector3> Rights,
   float TotalLength)
{
   public (Vector3 Position, Vector3 Tangent, Vector3 Right) Sample(float u)
   {
      float clamped = Math.Clamp(u, 0f, 0.99999f);
      float f = clamped * (Positions.Count - 1);
      int idx = (int)MathF.Floor(f);
      float t = f - idx;
      int next = Math.Min(Positions.Count - 1, idx + 1);

      var pos = Vector3.Lerp(Positions[idx], Positions[next], t);
      Vector3 tan = NormalizeSafe(Vector3.Lerp(Tangents[idx], Tangents[next], t), Vector3.UnitZ);
      Vector3 right = NormalizeSafe(Vector3.Lerp(Rights[idx], Rights[next], t), Vector3.UnitX);
      return (pos, tan, right);
   }

   private static Vector3 NormalizeSafe(Vector3 value, Vector3 fallback)
   {
      float length = value.Length();
      return length > 1e-5f ? value / length : fallback;
   }
}
