using System.Text.Json.Serialization;

namespace Vigilia.Core;

public sealed record MissionSpotlight
{
   [JsonPropertyName("headline")]
   public string Headline { get; init; } = string.Empty;

   [JsonPropertyName("headlineSource")]
   public string HeadlineSource { get; init; } = "standby";

   [JsonPropertyName("idleSeconds")]
   public long IdleSeconds { get; init; }

   [JsonPropertyName("activeThreads")]
   public IReadOnlyList<ThreadSummary> ActiveThreads { get; init; } = [];

   [JsonPropertyName("recentCompleted")]
   public IReadOnlyList<CompletedTask> RecentCompleted { get; init; } = [];
}
