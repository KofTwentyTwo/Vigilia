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
   string EntityKind = "node")
{
   /// <summary>
   /// Gets a value indicating whether this binding represents a satellite workload or service pavilion.
   /// </summary>
   public bool IsSatellite =>
      string.Equals(EntityKind, "workload", StringComparison.Ordinal)
      || string.Equals(EntityKind, "service", StringComparison.Ordinal);
}
