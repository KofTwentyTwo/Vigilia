namespace Vigilia.Core;

public sealed record MetropolisSceneData(
   MetropolisMeshData StaticCityMesh,
   HighwayMeshData HighwayMesh,
   IReadOnlyList<MetropolisHeroSlot> HeroSlots,
   IReadOnlyList<MetropolisRoute> Routes,
   IReadOnlyList<PacketSeed> PacketFleet,
   IReadOnlyList<GodRaySpec> GodRays,
   IReadOnlyList<MistPlumeSpec> MistPlumes,
   int BackgroundBuildingCount);
