using System.Text.Json.Serialization;

namespace Vigilia.Core;

/// <summary>
/// Represents a recently completed agent task shown in the mission spotlight.
/// </summary>
public sealed record CompletedTask
{
   [JsonPropertyName("title")]
   public string Title { get; init; } = string.Empty;

   [JsonPropertyName("project")]
   public string Project { get; init; } = string.Empty;

   [JsonPropertyName("completedAt")]
   public string CompletedAt { get; init; } = string.Empty;
}
