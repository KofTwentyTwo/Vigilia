namespace Vigilia.Core;

/// <summary>
/// Binds a live fleet host, workload, or service telemetry entity to a Metropolis architectural slot.
/// </summary>
public sealed record MetropolisHeroBinding(
   MetropolisHeroSlot Slot,
   string DisplayName,
   string MetricsLine,
   string Tone,
   float LoadFactor,
   bool IsBottlenecked,
   bool IsOffline,
   int ActiveAgents,
   string EntityKind = "node",
   float CpuLoad = 0f,
   float GpuLoad = 0f,
   bool HasGpu = false,
   float RamLoad = 0f,
   float RamTotalGb = 0f,
   float NetLinkGbps = 0f,
   float NetActivity = 0f,
   float SsdTotalGb = 0f,
   float SsdUsedLoad = 0f,
   float SsdActivity = 0f,
   float HddTotalGb = 0f,
   float HddUsedLoad = 0f,
   float HddActivity = 0f,
   float RamActivity = 0f,
   float NetRxActivity = 0f,
   float NetTxActivity = 0f,
   bool IsStandby = false,
   int SatelliteParcelIndex = -1,
   float LifecycleElevation = 1f,
   float PowerLevel = 1f,
   float DecayFactor = 0f,
   float HeightScale = 1f,
   float SurgeWake = 0f,
   float TiltX = 0f,
   float TiltZ = 0f,
   float SinkOffsetY = 0f,
   float LinkOpacity = 1f,
   float CalloutOpacity = 1f,
   BuildingStyle Style = BuildingStyle.FlagshipCitadel)
{
   /// <summary>
   /// Gets a value indicating whether this binding represents a satellite workload or service pavilion.
   /// </summary>
   public bool IsSatellite =>
      string.Equals(EntityKind, "workload", StringComparison.Ordinal)
      || string.Equals(EntityKind, "service", StringComparison.Ordinal);

   /// <summary>
   /// Gets the live world-space roof height accounting for subagent height scaling and ocean emergence/sinking offset.
   /// </summary>
   public float EffectiveRoofHeight =>
      IsSatellite ? MathF.Max(0f, (Slot.Height * HeightScale) + SinkOffsetY) : Slot.Height;

   /// <summary>
   /// Gets the live world-space spire tip elevation used for 3D callout anchoring and ray occlusion testing.
   /// </summary>
   public float EffectiveSpireTop =>
      IsSatellite ? MathF.Max(0f, (Slot.SpireTop * HeightScale) + SinkOffsetY) : Slot.SpireTop;
}
