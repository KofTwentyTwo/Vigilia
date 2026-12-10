using System.Text.Json.Serialization;

namespace Vigilia.Core;

/// <summary>
/// Represents live hardware, agent, and connectivity telemetry for a single fleet host.
/// </summary>
public sealed record NodeTelemetry
{
   [JsonPropertyName("id")]
   public string Id { get; init; } = string.Empty;

   [JsonPropertyName("label")]
   public string Label { get; init; } = string.Empty;

   [JsonPropertyName("tailscaleIp")]
   public string? TailscaleIp { get; init; }

   [JsonPropertyName("os")]
   public string Os { get; init; } = "unknown";

   [JsonPropertyName("isLocal")]
   public bool IsLocal { get; init; }

   [JsonPropertyName("source")]
   public string Source { get; init; } = "local";

   [JsonPropertyName("status")]
   public string Status { get; init; } = "offline";

   [JsonPropertyName("cpuPercent")]
   public float CpuPercent { get; init; }

   [JsonPropertyName("ramPercent")]
   public float RamPercent { get; init; }

   [JsonPropertyName("ramUsedGb")]
   public float RamUsedGb { get; init; }

   [JsonPropertyName("ramTotalGb")]
   public float RamTotalGb { get; init; }

   [JsonPropertyName("cpuCores")]
   public int? CpuCores { get; init; }

   [JsonPropertyName("gpuPercent")]
   public float? GpuPercent { get; init; }

   [JsonPropertyName("gpuVramGb")]
   public float? GpuVramGb { get; init; }

   [JsonPropertyName("activeAgents")]
   public int ActiveAgents { get; init; }

   [JsonPropertyName("latencyMs")]
   public int? LatencyMs { get; init; }

   [JsonPropertyName("sparkline")]
   public IReadOnlyList<float> Sparkline { get; init; } = [];

   [JsonPropertyName("warning")]
   public string? Warning { get; init; }

   [JsonPropertyName("headline")]
   public string? Headline { get; init; }

   [JsonPropertyName("activeProject")]
   public string? ActiveProject { get; init; }

   [JsonPropertyName("lastSeenAt")]
   public string? LastSeenAt { get; init; }
}
