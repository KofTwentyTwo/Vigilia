using System.Text.Json.Serialization;

namespace Vigilia.Core;

/// <summary>
/// Represents a single operations stream event emitted by an agent or toolchain action.
/// </summary>
public sealed record OpsEvent
{
   [JsonPropertyName("id")]
   public string Id { get; init; } = string.Empty;

   [JsonPropertyName("timestamp")]
   public string Timestamp { get; init; } = string.Empty;

   [JsonPropertyName("verb")]
   public string Verb { get; init; } = "TOOL";

   [JsonPropertyName("status")]
   public string Status { get; init; } = "ok";

   [JsonPropertyName("project")]
   public string Project { get; init; } = string.Empty;

   [JsonPropertyName("summary")]
   public string Summary { get; init; } = string.Empty;
}
