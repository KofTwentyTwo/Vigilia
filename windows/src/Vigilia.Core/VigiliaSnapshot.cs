using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Vigilia.Core;

/// <summary>
/// Represents a point-in-time fleet telemetry snapshot streamed from the Vigilia daemon.
/// </summary>
public sealed record VigiliaSnapshot
{
   /// <summary>
   /// Current telemetry snapshot schema version.
   /// </summary>
   public const int CurrentSchemaVersion = 1;

   private static readonly JsonSerializerOptions s_jsonOptions = new()
   {
      PropertyNameCaseInsensitive = true,
   };

   /// <summary>
   /// Gets the snapshot schema version number.
   /// </summary>
   [JsonPropertyName("schemaVersion")]
   public int SchemaVersion { get; init; } = CurrentSchemaVersion;

   /// <summary>
   /// Gets the ISO-8601 UTC timestamp when this snapshot was generated.
   /// </summary>
   [JsonPropertyName("generatedAt")]
   public string GeneratedAt { get; init; } = string.Empty;

   /// <summary>
   /// Gets the operational mode (<c>active_ops</c> or <c>night_watch</c>).
   /// </summary>
   [JsonPropertyName("mode")]
   public string Mode { get; init; } = "night_watch";

   /// <summary>
   /// Gets a value indicating whether sensitive identifiers in this snapshot have been redacted.
   /// </summary>
   [JsonPropertyName("redacted")]
   public bool Redacted { get; init; }

   /// <summary>
   /// Gets a value indicating whether this snapshot was synthesized in demo mode.
   /// </summary>
   [JsonPropertyName("demo")]
   public bool Demo { get; init; }

   /// <summary>
   /// Gets the telemetry payload for the local host machine.
   /// </summary>
   [JsonPropertyName("localNode")]
   public NodeTelemetry LocalNode { get; init; } = new();

   /// <summary>
   /// Gets the telemetry payloads for remote Tailscale or linked peer hosts.
   /// </summary>
   [JsonPropertyName("peers")]
   public IReadOnlyList<NodeTelemetry> Peers { get; init; } = [];

   /// <summary>
   /// Gets the current mission spotlight summary and active workstreams.
   /// </summary>
   [JsonPropertyName("mission")]
   public MissionSpotlight Mission { get; init; } = new();

   /// <summary>
   /// Gets the chronological list of recent operations stream events.
   /// </summary>
   [JsonPropertyName("opsStream")]
   public IReadOnlyList<OpsEvent> OpsStream { get; init; } = [];

   /// <summary>
   /// Gets a value indicating whether the snapshot is currently in low-luminance night watch mode.
   /// </summary>
   public bool IsNightWatch => string.Equals(Mode, "night_watch", StringComparison.OrdinalIgnoreCase);

   /// <summary>
   /// Attempts to deserialize a JSON payload into a <see cref="VigiliaSnapshot"/>.
   /// </summary>
   /// <param name="json">Raw JSON text representing a snapshot.</param>
   /// <returns>The parsed snapshot, or <see langword="null"/> if the input is blank or malformed.</returns>
   public static VigiliaSnapshot? TryParseJson(string json)
   {
      if(string.IsNullOrWhiteSpace(json))
      {
         return null;
      }

      try
      {
         return JsonSerializer.Deserialize<VigiliaSnapshot>(json, s_jsonOptions);
      }
      catch(JsonException)
      {
         return null;
      }
   }

   /// <summary>
   /// Returns a copy of this snapshot with workspace names, branches, and event summaries replaced by redacted placeholders.
   /// </summary>
   /// <returns>A redacted <see cref="VigiliaSnapshot"/> instance.</returns>
   public VigiliaSnapshot WithRedaction()
   {
      if(Redacted)
      {
         return this;
      }

      List<NodeTelemetry> redactedPeers = RedactPeers(Peers);
      List<ThreadSummary> redactedThreads = RedactThreads(Mission.ActiveThreads);
      List<CompletedTask> redactedDone = RedactCompleted(Mission.RecentCompleted);
      List<OpsEvent> redactedOps = RedactOps(OpsStream);

      string headline = redactedThreads.Count > 0
         ? string.Format(CultureInfo.InvariantCulture, "ACTIVE OPS · {0} agent stream(s) in progress [REDACTED]", redactedThreads.Count)
         : "NIGHT WATCH · Fleet standing by [REDACTED]";

      return this with
      {
         Redacted = true,
         LocalNode = LocalNode with
         {
            ActiveProject = LocalNode.ActiveProject is null ? null : "WORKSPACE",
            Headline = FormatRedactedNodeHeadline(LocalNode.ActiveAgents),
         },
         Peers = redactedPeers,
         Mission = Mission with
         {
            Headline = headline,
            HeadlineSource = "template",
            ActiveThreads = redactedThreads,
            RecentCompleted = redactedDone,
         },
         OpsStream = redactedOps,
      };
   }

   /// <summary>
   /// Redacts project and headline fields for each peer telemetry record.
   /// </summary>
   /// <param name="peers">Original peer telemetry list.</param>
   /// <returns>A new list containing redacted peer records.</returns>
   private static List<NodeTelemetry> RedactPeers(IReadOnlyList<NodeTelemetry> peers)
   {
      var list = new List<NodeTelemetry>(peers.Count);
      foreach(NodeTelemetry peer in peers)
      {
         list.Add(peer with
         {
            ActiveProject = peer.ActiveProject is null ? null : "WORKSPACE",
            Headline = peer.Headline is null ? null : FormatRedactedNodeHeadline(peer.ActiveAgents),
         });
      }

      return list;
   }

   /// <summary>
   /// Redacts titles, projects, and branches for all active agent threads.
   /// </summary>
   /// <param name="threads">Original active thread summaries.</param>
   /// <returns>A new list containing redacted thread summaries.</returns>
   private static List<ThreadSummary> RedactThreads(IReadOnlyList<ThreadSummary> threads)
   {
      var list = new List<ThreadSummary>(threads.Count);
      for(int i = 0; i < threads.Count; i++)
      {
         list.Add(threads[i] with
         {
            Title = string.Format(CultureInfo.InvariantCulture, "Active Task #{0:D2}", i + 1),
            Project = "WORKSPACE",
            Branch = null,
         });
      }

      return list;
   }

   /// <summary>
   /// Redacts titles and projects for recently completed tasks.
   /// </summary>
   /// <param name="completed">Original completed task list.</param>
   /// <returns>A new list containing redacted completed tasks.</returns>
   private static List<CompletedTask> RedactCompleted(IReadOnlyList<CompletedTask> completed)
   {
      var list = new List<CompletedTask>(completed.Count);
      for(int i = 0; i < completed.Count; i++)
      {
         list.Add(completed[i] with
         {
            ThreadId = string.Format(CultureInfo.InvariantCulture, "completed-{0:D2}", i + 1),
            Title = string.Format(CultureInfo.InvariantCulture, "Completed Task #{0:D2}", i + 1),
            Project = "WORKSPACE",
         });
      }

      return list;
   }

   /// <summary>
   /// Redacts project names and summary text for operations stream events.
   /// </summary>
   /// <param name="ops">Original operations events.</param>
   /// <returns>A new list containing redacted operations events.</returns>
   private static List<OpsEvent> RedactOps(IReadOnlyList<OpsEvent> ops)
   {
      var list = new List<OpsEvent>(ops.Count);
      foreach(OpsEvent ev in ops)
      {
         list.Add(ev with
         {
            Project = "SYS",
            Summary = string.Concat(ev.Verb, " operation [redacted]"),
         });
      }

      return list;
   }

   /// <summary>
   /// Formats a generic redacted status headline based on a host's active agent count.
   /// </summary>
   /// <param name="activeAgents">Number of active agents running on the host.</param>
   /// <returns>A sanitized node headline string.</returns>
   private static string FormatRedactedNodeHeadline(int activeAgents)
   {
      return activeAgents > 0
         ? string.Format(CultureInfo.InvariantCulture, "ACTIVE · {0} agent(s) running [REDACTED]", activeAgents)
         : "STANDBY · Idle [REDACTED]";
   }
}
