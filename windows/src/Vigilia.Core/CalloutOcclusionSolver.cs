using System.Numerics;

namespace Vigilia.Core;

/// <summary>
/// Performs analytic 3D ray-box visibility checks so floating building callout labels are cleanly occluded
/// whenever their building rotates behind a closer skyscraper.
/// </summary>
public static class CalloutOcclusionSolver
{
   private const float MinRayLengthSq = 1e-4f;
   private const float MinHitT = 0.01f;
   private const float MaxHitT = 0.985f;
   private const float SpireProbeInsetY = 2.0f;
   private const float MidCrownRatio = 0.88f;
   private const float OccluderRadiusPadding = 0.92f;
   private const float SatelliteHalfExtent = 4.3f;
   private const float MinVisibleElevation = 0.15f;

   /// <summary>
   /// Determines whether the building at <paramref name="targetIndex"/> is occluded from <paramref name="cameraEye"/>
   /// by any closer skyscraper in <paramref name="bindings"/>.
   /// </summary>
   /// <param name="cameraEye">Current world-space camera eye position.</param>
   /// <param name="bindings">All active hero and satellite bindings in the scene.</param>
   /// <param name="targetIndex">Index into <paramref name="bindings"/> for the building being tested.</param>
   /// <returns><see langword="true"/> if another closer skyscraper blocks sight to the target building's crown and spire.</returns>
   public static bool IsBuildingOccluded(Vector3 cameraEye, IReadOnlyList<MetropolisHeroBinding> bindings, int targetIndex)
   {
      if(targetIndex < 0 || targetIndex >= bindings.Count)
      {
         return true;
      }

      MetropolisHeroBinding target = bindings[targetIndex];
      if(target.IsSatellite && target.LifecycleElevation < MinVisibleElevation)
      {
         return true;
      }

      float topY = target.EffectiveRoofHeight;
      float spireY = target.EffectiveSpireTop;
      var spireProbe = new Vector3(target.Slot.Position.X, MathF.Max(2.5f, spireY - SpireProbeInsetY), target.Slot.Position.Z);
      var crownProbe = new Vector3(target.Slot.Position.X, MathF.Max(2.5f, topY * MidCrownRatio), target.Slot.Position.Z);

      bool spireBlocked = IsRayBlockedByOtherBuilding(cameraEye, spireProbe, bindings, targetIndex);
      if(!spireBlocked)
      {
         return false;
      }

      return IsRayBlockedByOtherBuilding(cameraEye, crownProbe, bindings, targetIndex);
   }

   /// <summary>
   /// Tests whether the line segment from <paramref name="origin"/> to <paramref name="destination"/>
   /// intersects any occluding building bounding box other than <paramref name="excludeIndex"/>.
   /// </summary>
   private static bool IsRayBlockedByOtherBuilding(
      Vector3 origin,
      Vector3 destination,
      IReadOnlyList<MetropolisHeroBinding> bindings,
      int excludeIndex)
   {
      Vector3 dir = destination - origin;
      if(dir.LengthSquared() < MinRayLengthSq)
      {
         return false;
      }

      for(int i = 0; i < bindings.Count; i++)
      {
         if(i == excludeIndex)
         {
            continue;
         }

         MetropolisHeroBinding b = bindings[i];
         if(b.IsOffline || (b.IsSatellite && b.LifecycleElevation < MinVisibleElevation))
         {
            continue;
         }

         float roofY = b.EffectiveRoofHeight;
         if(roofY <= 1.0f)
         {
            continue;
         }

         float halfExtent = b.IsSatellite
            ? SatelliteHalfExtent
            : MathF.Max(4.5f, b.Slot.Radius * OccluderRadiusPadding);

         var minBox = new Vector3(b.Slot.Position.X - halfExtent, 0f, b.Slot.Position.Z - halfExtent);
         var maxBox = new Vector3(b.Slot.Position.X + halfExtent, roofY, b.Slot.Position.Z + halfExtent);
         if(IntersectsSegmentAabb(origin, dir, minBox, maxBox))
         {
            return true;
         }
      }

      return false;
   }

   /// <summary>
   /// Performs a branch-minimal slab intersection test between the segment <c>origin + t * dir</c> (<c>t in [0.01, 0.985]</c>) and an AABB.
   /// </summary>
   private static bool IntersectsSegmentAabb(Vector3 origin, Vector3 dir, Vector3 minBox, Vector3 maxBox)
   {
      float tMin = MinHitT;
      float tMax = MaxHitT;

      if(!ClipAxis(origin.X, dir.X, minBox.X, maxBox.X, ref tMin, ref tMax))
      {
         return false;
      }

      if(!ClipAxis(origin.Y, dir.Y, minBox.Y, maxBox.Y, ref tMin, ref tMax))
      {
         return false;
      }

      return ClipAxis(origin.Z, dir.Z, minBox.Z, maxBox.Z, ref tMin, ref tMax);
   }

   /// <summary>
   /// Clips the parametric ray interval <c>[tMin, tMax]</c> against a single axis slab.
   /// </summary>
   private static bool ClipAxis(float origin, float dir, float minBound, float maxBound, ref float tMin, ref float tMax)
   {
      if(MathF.Abs(dir) < 1e-6f)
      {
         return origin >= minBound && origin <= maxBound;
      }

      float invDir = 1f / dir;
      float t0 = (minBound - origin) * invDir;
      float t1 = (maxBound - origin) * invDir;
      if(t0 > t1)
      {
         (t0, t1) = (t1, t0);
      }

      tMin = MathF.Max(tMin, t0);
      tMax = MathF.Min(tMax, t1);
      return tMin <= tMax;
   }
}
