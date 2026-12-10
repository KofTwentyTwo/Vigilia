using System.Text.Json.Serialization;

namespace Vigilia.Core;

public sealed record CompletedTask
{
   [JsonPropertyName("title")]
   public string Title { get; init; } = string.Empty;

   [JsonPropertyName("project")]
   public string Project { get; init; } = string.Empty;

   [JsonPropertyName("completedAt")]
   public string CompletedAt { get; init; } = string.Empty;
}
