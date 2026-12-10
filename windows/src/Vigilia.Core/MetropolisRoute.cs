using System.Numerics;

namespace Vigilia.Core;

/// <summary>
/// Represents a pre-sampled 3D telemetry conduit route between Metropolis nodes or workloads.
/// </summary>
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
   private const float MaxSampleU = 0.99999f;
   private const float MinVectorLength = 1e-5f;

   /// <summary>
   /// Samples the interpolated position, forward tangent, and lateral right vector along the route.
   /// </summary>
   /// <param name="u">Normalized arc parameter in the [0, 1) range.</param>
   /// <returns>A tuple containing the world position, unit tangent, and unit right vector.</returns>
   public (Vector3 Position, Vector3 Tangent, Vector3 Right) Sample(float u)
   {
      float clamped = Math.Clamp(u, 0f, MaxSampleU);
      float f = clamped * (Positions.Count - 1);
      int idx = (int)MathF.Floor(f);
      float t = f - idx;
      int next = Math.Min(Positions.Count - 1, idx + 1);

      var pos = Vector3.Lerp(Positions[idx], Positions[next], t);
      Vector3 tan = NormalizeSafe(Vector3.Lerp(Tangents[idx], Tangents[next], t), Vector3.UnitZ);
      Vector3 right = NormalizeSafe(Vector3.Lerp(Rights[idx], Rights[next], t), Vector3.UnitX);
      return (pos, tan, right);
   }

   /// <summary>
   /// Normalizes a vector safely, returning a fallback unit vector when its length is near zero.
   /// </summary>
   /// <param name="value">Input vector to normalize.</param>
   /// <param name="fallback">Fallback vector used when <paramref name="value"/> is degenerate.</param>
   /// <returns>The normalized vector or <paramref name="fallback"/>.</returns>
   private static Vector3 NormalizeSafe(Vector3 value, Vector3 fallback)
   {
      float length = value.Length();
      return length > MinVectorLength ? value / length : fallback;
   }
}
