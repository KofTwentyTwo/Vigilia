namespace Vigilia.Core;

public sealed record MetropolisMeshData(
   ReadOnlyMemory<MetropolisVertex> Vertices,
   ReadOnlyMemory<uint> Indices);
