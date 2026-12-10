namespace Vigilia.Core;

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
   public bool IsSatellite =>
      string.Equals(EntityKind, "workload", StringComparison.Ordinal)
      || string.Equals(EntityKind, "service", StringComparison.Ordinal);
}
