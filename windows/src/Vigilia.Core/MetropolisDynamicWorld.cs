namespace Vigilia.Core;

/// <summary>
/// Contains the live-topology meshes, connection routes, and packet seeds built from a snapshot.
/// </summary>
public sealed record MetropolisDynamicWorld(
   string TopologyKey,
   MetropolisMeshData BuildingsMesh,
   HighwayMeshData ConnectionsMesh,
   IReadOnlyList<MetropolisRoute> Routes,
   IReadOnlyList<PacketSeed> PacketFleet);
