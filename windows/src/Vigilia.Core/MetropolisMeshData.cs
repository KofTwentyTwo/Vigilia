namespace Vigilia.Core;

/// <summary>
/// Stores indexed triangle mesh buffers for Metropolis architectural geometry.
/// </summary>
public sealed record MetropolisMeshData(
   ReadOnlyMemory<MetropolisVertex> Vertices,
   ReadOnlyMemory<uint> Indices);
