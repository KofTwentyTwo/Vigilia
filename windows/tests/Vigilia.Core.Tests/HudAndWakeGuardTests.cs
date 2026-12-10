using System.Net;
using System.Text;
using Xunit;

namespace Vigilia.Core.Tests;

public sealed class HudAndWakeGuardTests
{
   [Fact]
   public void ComputeOledDriftStaysWithinMaxPixelBounds()
   {
      for(double t = 0; t < 600; t += 60)
      {
         (float dx, float dy) = HudLayoutEngine.ComputeOledDrift(t, maxPixels: 6.0f);
         Assert.InRange(dx, -6.0f, 6.0f);
         Assert.InRange(dy, -6.0f, 6.0f);
      }
   }

   [Fact]
   public void ComputePrimaryAndSecondaryProduceNonOverlappingRegions()
   {
      PrimaryHudLayout primary = HudLayoutEngine.ComputePrimary(1920f, 1080f, 0.0);
      SecondaryHudLayout secondary = HudLayoutEngine.ComputeSecondary(1920f, 1080f, 0.0);

      Assert.True(primary.Header.Width > 100f);
      Assert.True(primary.FleetTopologyBand.Y > primary.Header.Y);
      Assert.True(primary.OpsStream.Y > primary.MissionSpotlight.Y);
      Assert.True(secondary.OpsStreamFull.X > secondary.FleetDeepDive.X);
   }

   [Fact]
   public void WakeGuardRespectsGraceWindowAndPixelThreshold()
   {
      var guard = new WakeGuard(graceSeconds: 0.5, thresholdPixels: 8);

      Assert.False(guard.ShouldWakeOnInput(0.25));
      Assert.False(guard.ShouldWakeOnMouseMove(100, 100, 0.25));
      Assert.False(guard.ShouldWakeOnMouseMove(105, 104, 0.60));
      Assert.True(guard.ShouldWakeOnMouseMove(108, 100, 0.65));
      Assert.True(guard.ShouldWakeOnInput(0.50));
   }

   [Fact]
   public void DemoSnapshotGeneratorProducesFiveTotalNodesAndOpsStream()
   {
      VigiliaSnapshot snap = DemoSnapshotGenerator.Generate(tick: 12, redacted: false);

      Assert.True(snap.Demo);
      Assert.Equal("WORKSTATION", snap.LocalNode.Label);
      Assert.Equal(4, snap.Peers.Count);
      Assert.Equal(18, snap.OpsStream.Count);
      Assert.Equal(60, snap.LocalNode.Sparkline.Count);
   }

   [Theory]
   [InlineData("data: {\"mode\":\"active_ops\"}", "{\"mode\":\"active_ops\"}")]
   [InlineData("event: snapshot", null)]
   [InlineData(": keep-alive", null)]
   public void SseTelemetryClientExtractSseDataLineParsesDataPrefix(string raw, string? expected)
   {
      Assert.Equal(expected, SseTelemetryClient.ExtractSseDataLine(raw));
   }

   [Fact]
   public async Task SseTelemetryClientParsesIncomingSseStream()
   {
      const string SseBody = "event: snapshot\ndata: {\"schemaVersion\":1,\"mode\":\"active_ops\",\"localNode\":{\"id\":\"local\",\"label\":\"TESTBOX\",\"status\":\"online\",\"cpuPercent\":42}}\n\n";
      using var handler = new SingleResponseHandler(SseBody);
      using var client = new SseTelemetryClient("http://127.0.0.1:19773", redacted: false, demoMode: false, handler);
      client.Start();

      VigiliaSnapshot? received = null;
      TelemetryConnectionState state = TelemetryConnectionState.Reconnecting;
      for(int attempt = 0; attempt < 40; attempt++)
      {
         (received, state) = client.ReadCurrent();
         if(received is not null)
         {
            break;
         }

         await Task.Delay(25);
      }

      Assert.NotNull(received);
      Assert.Equal("TESTBOX", received.LocalNode.Label);
      Assert.True(state is TelemetryConnectionState.Connected or TelemetryConnectionState.Reconnecting);
   }

   [Fact]
   public void ComputeRoamingOverlayOriginVisitsAllQuadrantsWithinViewportBounds()
   {
      const float W = 1920f;
      const float H = 1080f;
      const float OverlayW = 1100f;
      const float OverlayH = 650f;
      const float Margin = 28f;

      (float startX, float startY) = HudLayoutEngine.ComputeRoamingOverlayOrigin(W, H, OverlayW, OverlayH, Margin, 0.0);
      Assert.InRange(startX, Margin - 0.1f, Margin + 0.1f);
      Assert.InRange(startY, H - OverlayH - Margin - 0.1f, H - OverlayH - Margin + 0.1f);

      float minSeenX = float.MaxValue;
      float maxSeenX = float.MinValue;
      float minSeenY = float.MaxValue;
      float maxSeenY = float.MinValue;
      for(int sec = 0; sec <= 400; sec += 5)
      {
         (float x, float y) = HudLayoutEngine.ComputeRoamingOverlayOrigin(W, H, OverlayW, OverlayH, Margin, sec);
         Assert.InRange(x, Margin - 0.1f, W - OverlayW - Margin + 0.1f);
         Assert.InRange(y, Margin - 0.1f, H - OverlayH - Margin + 0.1f);
         minSeenX = MathF.Min(minSeenX, x);
         maxSeenX = MathF.Max(maxSeenX, x);
         minSeenY = MathF.Min(minSeenY, y);
         maxSeenY = MathF.Max(maxSeenY, y);
      }

      Assert.True(maxSeenX - minSeenX > 650f);
      Assert.True(maxSeenY - minSeenY > 320f);
   }

   private sealed class SingleResponseHandler(string payload) : HttpMessageHandler
   {
      private int _calls;

      protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
      {
         if(Interlocked.Increment(ref _calls) > 1)
         {
            return Task.Delay(Timeout.InfiniteTimeSpan, cancellationToken)
               .ContinueWith(_ => new HttpResponseMessage(HttpStatusCode.ServiceUnavailable), TaskScheduler.Default);
         }

         var response = new HttpResponseMessage(HttpStatusCode.OK)
         {
            Content = new StringContent(payload, Encoding.UTF8, "text/event-stream"),
         };
         return Task.FromResult(response);
      }
   }
}
