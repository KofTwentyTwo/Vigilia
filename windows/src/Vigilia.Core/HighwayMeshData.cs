namespace Vigilia.Core;

/// <summary>
/// Holds structural and translucent ribbon geometry for Metropolis inter-node connections.
/// </summary>
public sealed record HighwayMeshData(
   MetropolisMeshData StructureMesh,
   ReadOnlyMemory<HighwayRibbonVertex> RibbonVertices,
   ReadOnlyMemory<uint> RibbonIndices);
