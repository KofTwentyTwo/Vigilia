using Xunit;

namespace Vigilia.Core.Tests;

public sealed class VigiliaSnapshotTests
{
   [Fact]
   public void TryParseJsonValidSnapshotPopulatesFields()
   {
      const string Json = """
         {
           "schemaVersion": 1,
           "generatedAt": "2026-12-09T08:00:00Z",
           "mode": "active_ops",
           "redacted": false,
           "demo": false,
           "localNode": {
             "id": "local",
             "label": "WORKSTATION",
             "status": "online",
             "cpuPercent": 46.5,
             "gpuPercent": 58.2,
             "activeAgents": 3,
             "activeProject": "Vigilia",
             "headline": "Building D3D11"
           },
           "peers": [
             {
               "id": "peer-1",
               "label": "Dark Horse",
               "status": "online",
               "cpuPercent": 74.0,
               "gpuPercent": 89.0,
               "activeAgents": 2
             }
           ],
           "mission": {
             "headline": "Shipping Vigilia v1",
             "activeThreads": [
               { "threadId": "t1", "title": "Build Renderer", "project": "Vigilia", "branch": "feat/d3d11" }
             ],
             "recentCompleted": [
               { "title": "Schema v1", "project": "Vigilia", "completedAt": "2026-12-09T07:00:00Z" }
             ]
           },
           "opsStream": [
             { "id": "o1", "verb": "EDIT", "status": "ok", "project": "Vigilia", "summary": "MetropolisShaders.cs" }
           ]
         }
         """;

      var parsed = VigiliaSnapshot.TryParseJson(Json);

      Assert.NotNull(parsed);
      Assert.False(parsed.IsNightWatch);
      Assert.Equal("WORKSTATION", parsed.LocalNode.Label);
      Assert.Equal(46.5f, parsed.LocalNode.CpuPercent);
      Assert.Single(parsed.Peers);
      Assert.Equal("Dark Horse", parsed.Peers[0].Label);
      Assert.Single(parsed.Mission.ActiveThreads);
      Assert.Single(parsed.OpsStream);
   }

   [Theory]
   [InlineData("")]
   [InlineData("   ")]
   [InlineData("{not-json")]
   public void TryParseJsonInvalidInputReturnsNull(string input)
   {
      Assert.Null(VigiliaSnapshot.TryParseJson(input));
   }

   [Fact]
   public void WithRedactionMasksSensitiveFieldsAndIsIdempotent()
   {
      VigiliaSnapshot original = DemoSnapshotGenerator.Generate(tick: 4, redacted: false);

      VigiliaSnapshot redacted = original.WithRedaction();

      Assert.True(redacted.Redacted);
      Assert.Equal("WORKSPACE", redacted.LocalNode.ActiveProject);
      Assert.Contains("[REDACTED]", redacted.LocalNode.Headline, StringComparison.Ordinal);
      Assert.Contains("[REDACTED]", redacted.Mission.Headline, StringComparison.Ordinal);
      Assert.All(redacted.Mission.ActiveThreads, t =>
      {
         Assert.Equal("WORKSPACE", t.Project);
         Assert.Null(t.Branch);
         Assert.StartsWith("Active Task #", t.Title, StringComparison.Ordinal);
      });
      Assert.All(redacted.OpsStream, ev =>
      {
         Assert.Equal("SYS", ev.Project);
         Assert.Contains("[redacted]", ev.Summary, StringComparison.Ordinal);
      });
      Assert.Same(redacted, redacted.WithRedaction());
   }

   [Fact]
   public void IsNightWatchReturnsTrueOnlyForNightWatchMode()
   {
      var night = new VigiliaSnapshot { Mode = "night_watch" };
      var active = new VigiliaSnapshot { Mode = "active_ops" };

      Assert.True(night.IsNightWatch);
      Assert.False(active.IsNightWatch);
   }
}
