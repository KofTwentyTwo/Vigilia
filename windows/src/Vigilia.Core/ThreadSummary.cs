using System.Text.Json.Serialization;

namespace Vigilia.Core;

/// <summary>
/// Summarizes an active AI agent workstream tracked by the telemetry daemon.
/// </summary>
public sealed record ThreadSummary
{
   [JsonPropertyName("threadId")]
   public string ThreadId { get; init; } = string.Empty;

   [JsonPropertyName("title")]
   public string Title { get; init; } = string.Empty;

   [JsonPropertyName("project")]
   public string Project { get; init; } = string.Empty;

   [JsonPropertyName("branch")]
   public string? Branch { get; init; }

   [JsonPropertyName("status")]
   public string Status { get; init; } = "running";

   [JsonPropertyName("provider")]
   public string Provider { get; init; } = "agent";

   [JsonPropertyName("model")]
   public string? Model { get; init; }

   [JsonPropertyName("activeSubagents")]
   public int ActiveSubagents { get; init; }

   [JsonPropertyName("updatedAt")]
   public string UpdatedAt { get; init; } = string.Empty;
}
