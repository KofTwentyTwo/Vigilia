namespace Vigilia.Core;

public sealed record HighwayMeshData(
   MetropolisMeshData StructureMesh,
   ReadOnlyMemory<HighwayRibbonVertex> RibbonVertices,
   ReadOnlyMemory<uint> RibbonIndices);
