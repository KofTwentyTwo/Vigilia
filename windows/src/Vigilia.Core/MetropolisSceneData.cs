namespace Vigilia.Core;

/// <summary>
/// Aggregates static atmospheric effects, slot definitions, and mesh containers for the Metropolis scene.
/// </summary>
public sealed record MetropolisSceneData(
   MetropolisMeshData StaticCityMesh,
   HighwayMeshData HighwayMesh,
   IReadOnlyList<MetropolisHeroSlot> HeroSlots,
   IReadOnlyList<MetropolisRoute> Routes,
   IReadOnlyList<PacketSeed> PacketFleet,
   IReadOnlyList<GodRaySpec> GodRays,
   IReadOnlyList<MistPlumeSpec> MistPlumes,
   int BackgroundBuildingCount);
