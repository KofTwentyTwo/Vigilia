namespace Vigilia.Core;

/// <summary>
/// Captures the instantaneous animated GPU and HUD lifecycle parameters for a single satellite water parcel.
/// </summary>
public sealed class SatelliteParcelState
{
   /// <summary>Gets the fixed parcel index (<c>0..6</c>) bound to a satellite anchor coordinate.</summary>
   public int ParcelIndex { get; init; }

   /// <summary>Gets or sets the stable entity key (<c>thread:&lt;id&gt;</c> or <c>service:llm</c>) currently occupying this parcel.</summary>
   public string EntityKey { get; set; } = string.Empty;

   /// <summary>Gets or sets the project or service name displayed when unredacted.</summary>
   public string ProjectName { get; set; } = string.Empty;

   /// <summary>Gets or sets a value indicating whether this parcel hosts the Local LLM service rather than a coding thread.</summary>
   public bool IsService { get; set; }

   /// <summary>Gets or sets the live active status text (e.g. <c>ACTIVE</c> or <c>QUEUED</c>).</summary>
   public string StatusText { get; set; } = "ACTIVE";

   /// <summary>Gets or sets the latest observed subagent count for this thread.</summary>
   public int ActiveSubagents { get; set; }

   /// <summary>Gets or sets the canonical base mesh height for this parcel (invariant across subagent scale changes).</summary>
   public float BaseHeight { get; set; } = 24f;

   /// <summary>Gets or sets the current organic lifecycle phase.</summary>
   public SatellitePhase Phase { get; set; } = SatellitePhase.Empty;

   /// <summary>Gets a value indicating whether this parcel currently hosts an emerging, active, decaying, or evicting pavilion.</summary>
   public bool IsOccupied => Phase != SatellitePhase.Empty;

   /// <summary>Gets or sets normalized emergence progress in <c>[0, 1]</c> (<c>0</c> = submerged below waves, <c>1</c> = full height).</summary>
   public float Elevation { get; set; }

   /// <summary>Gets or sets normalized interior illumination power level in <c>[0, 1]</c>.</summary>
   public float PowerLevel { get; set; }

   /// <summary>Gets or sets normalized weathering, rust, and upper-bay erosion intensity in <c>[0, 1]</c>.</summary>
   public float DecayFactor { get; set; }

   /// <summary>Gets or sets the smoothly interpolated vertical height multiplier driven by subagent count.</summary>
   public float HeightScale { get; set; } = 1f;

   /// <summary>Gets or sets the target vertical height multiplier derived from live subagents.</summary>
   public float TargetHeightScale { get; set; } = 1f;

   /// <summary>Gets or sets temporary whitewater ocean surge-wake intensity in <c>[0, 1]</c> while rising or sinking.</summary>
   public float SurgeWake { get; set; }

   /// <summary>Gets or sets the settling tilt angle around the world X axis in radians.</summary>
   public float TiltX { get; set; }

   /// <summary>Gets or sets the settling tilt angle around the world Z axis in radians.</summary>
   public float TiltZ { get; set; }

   /// <summary>Gets or sets the world-space vertical offset (negative when submerged or rising/sinking).</summary>
   public float SinkOffsetY { get; set; }

   /// <summary>Gets or sets the misty inter-building link opacity in <c>[0, 1]</c>.</summary>
   public float LinkOpacity { get; set; }

   /// <summary>Gets or sets the floating 3D callout opacity in <c>[0, 1]</c>.</summary>
   public float CalloutOpacity { get; set; }

   /// <summary>Gets or sets elapsed seconds since this parcel started emerging.</summary>
   public float EmergeElapsedSeconds { get; set; }

   /// <summary>Gets or sets elapsed seconds since this parcel's workload finished and entered decay.</summary>
   public float DecayAgeSeconds { get; set; }

   /// <summary>Gets or sets the source completion timestamp string when hydrated from <c>recentCompleted</c>.</summary>
   public string? CompletedAtStamp { get; set; }

   /// <summary>Gets or sets a pending replacement entity queued while an evicted decayed tower completes its ~12s sink.</summary>
   public SatelliteEntityRequest? PendingReplacement { get; set; }
}
