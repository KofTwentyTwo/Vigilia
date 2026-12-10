using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Vigilia.Core;

public sealed record VigiliaSnapshot
{
   private static readonly JsonSerializerOptions s_jsonOptions = new()
   {
      PropertyNameCaseInsensitive = true,
   };

   [JsonPropertyName("schemaVersion")]
   public int SchemaVersion { get; init; } = 1;

   [JsonPropertyName("generatedAt")]
   public string GeneratedAt { get; init; } = string.Empty;

   [JsonPropertyName("mode")]
   public string Mode { get; init; } = "night_watch";

   [JsonPropertyName("redacted")]
   public bool Redacted { get; init; }

   [JsonPropertyName("demo")]
   public bool Demo { get; init; }

   [JsonPropertyName("localNode")]
   public NodeTelemetry LocalNode { get; init; } = new();

   [JsonPropertyName("peers")]
   public IReadOnlyList<NodeTelemetry> Peers { get; init; } = [];

   [JsonPropertyName("mission")]
   public MissionSpotlight Mission { get; init; } = new();

   [JsonPropertyName("opsStream")]
   public IReadOnlyList<OpsEvent> OpsStream { get; init; } = [];

   public bool IsNightWatch => string.Equals(Mode, "night_watch", StringComparison.OrdinalIgnoreCase);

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

   private static List<CompletedTask> RedactCompleted(IReadOnlyList<CompletedTask> completed)
   {
      var list = new List<CompletedTask>(completed.Count);
      for(int i = 0; i < completed.Count; i++)
      {
         list.Add(completed[i] with
         {
            Title = string.Format(CultureInfo.InvariantCulture, "Completed Task #{0:D2}", i + 1),
            Project = "WORKSPACE",
         });
      }

      return list;
   }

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

   private static string FormatRedactedNodeHeadline(int activeAgents)
   {
      return activeAgents > 0
         ? string.Format(CultureInfo.InvariantCulture, "ACTIVE · {0} agent(s) running [REDACTED]", activeAgents)
         : "STANDBY · Idle [REDACTED]";
   }
}
