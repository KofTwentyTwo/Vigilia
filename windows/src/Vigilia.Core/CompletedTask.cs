using System.Text.Json.Serialization;

namespace Vigilia.Core;

/// <summary>
/// Represents a recently completed agent task shown in the mission spotlight.
/// </summary>
public sealed record CompletedTask
{
   /// <summary>
   /// Optional T3 Code thread identifier used to keep decayed satellite buildings pinned to their original parcel.
   /// </summary>
   [JsonPropertyName("threadId")]
   public string? ThreadId { get; init; }

   /// <summary>
   /// Scrubbed task or thread title.
   /// </summary>
   [JsonPropertyName("title")]
   public string Title { get; init; } = string.Empty;

   /// <summary>
   /// Project repository display name.
   /// </summary>
   [JsonPropertyName("project")]
   public string Project { get; init; } = string.Empty;

   /// <summary>
   /// RFC 3339 UTC timestamp when the task completed.
   /// </summary>
   [JsonPropertyName("completedAt")]
   public string CompletedAt { get; init; } = string.Empty;
}
