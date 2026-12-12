namespace Vigilia.Core;

/// <summary>
/// Describes a live active workload thread or Local LLM service requesting a satellite water parcel.
/// </summary>
public sealed record SatelliteEntityRequest(
   string EntityKey,
   string ProjectName,
   string StatusText,
   int ActiveSubagents,
   bool IsService);
