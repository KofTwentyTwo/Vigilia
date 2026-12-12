namespace Vigilia.Core;

/// <summary>
/// Identifies the camera trajectory preset used to orbit or traverse the Metropolis scene.
/// </summary>
public enum MetropolisCameraMode
{
   /// <summary>Sweeping cinematic city flythrough orbit around the skyline.</summary>
   Flythrough = 0,

   /// <summary>Elevated panoramic 360-degree aerial orbit overlooking the full harbor.</summary>
   GrandAerial = 1,

   /// <summary>Low-altitude urban canyon traversal weaving close between glass towers.</summary>
   CanyonDive = 2,

   /// <summary>Apple TV Aerial-inspired ultra-smooth slow telephoto drift parallel to the waterfront skyline.</summary>
   AerialSlowDrift = 3,

   /// <summary>Apple TV Aerial-inspired low-over-water coastal ocean approach gliding toward the illuminated skyline.</summary>
   CoastalApproach = 4,

   /// <summary>Automatically cross-blends smoothly across all cinematic camera paths every 45 seconds.</summary>
   AutoShowcase = 5,
}
