namespace Vigilia.Core;

public sealed record MetropolisDynamicWorld(
   string TopologyKey,
   MetropolisMeshData BuildingsMesh,
   HighwayMeshData ConnectionsMesh,
   IReadOnlyList<MetropolisRoute> Routes,
   IReadOnlyList<PacketSeed> PacketFleet);
