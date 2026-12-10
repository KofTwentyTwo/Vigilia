using System.Numerics;
using Xunit;

namespace Vigilia.Core.Tests;

public sealed class Metropolis3DTests
{
   [Fact]
   public void CatmullRomClosedLoopIsContinuousAcrossLoopBoundary()
   {
      CameraPose start = MetropolisCamera.GetPose(0.0f, MetropolisCameraMode.Flythrough);
      CameraPose end = MetropolisCamera.GetPose(MetropolisCamera.LoopSeconds, MetropolisCameraMode.Flythrough);
      CameraPose nearEnd = MetropolisCamera.GetPose(MetropolisCamera.LoopSeconds - 0.001f, MetropolisCameraMode.Flythrough);

      Assert.True(Vector3.Distance(start.Eye, end.Eye) < 0.001f);
      Assert.True(Vector3.Distance(start.Target, end.Target) < 0.001f);
      Assert.True(Vector3.Distance(start.Eye, nearEnd.Eye) < 0.25f);
   }

   [Fact]
   public void GetPoseSecondaryRoleUsesElevatedAerialOffset()
   {
      CameraPose primary = MetropolisCamera.GetPose(0.0f, MetropolisCameraMode.Flythrough, MonitorRole.Primary);
      CameraPose secondary = MetropolisCamera.GetPose(0.0f, MetropolisCameraMode.Flythrough, MonitorRole.Secondary);
      CameraPose canyon = MetropolisCamera.GetPose(5.0f, MetropolisCameraMode.CanyonDive, MonitorRole.Primary);

      Assert.True(Vector3.Distance(primary.Eye, secondary.Eye) > 35f);
      Assert.True(secondary.Eye.Y > 60f);
      Assert.InRange(canyon.Eye.Y, 18f, 36f);
      Assert.Equal(2.5f, MetropolisCamera.DefaultNearPlane);
   }

   [Fact]
   public void ProjectToScreenTargetProjectsToViewportCenterAndBehindCameraReturnsNull()
   {
      CameraPose pose = MetropolisCamera.GetPose(0.0f, MetropolisCameraMode.Flythrough);
      (_, _, Matrix4x4 vp, Matrix4x4 invVp) = MetropolisCamera.CreateViewProjection(pose, 16f / 9f);

      ProjectedPoint? targetProj = MetropolisCamera.ProjectToScreen(pose.Target, vp, 1280f, 720f);
      Vector3 behindCamera = pose.Eye + (Vector3.Normalize(pose.Eye - pose.Target) * 50f);
      ProjectedPoint? behindProj = MetropolisCamera.ProjectToScreen(behindCamera, vp, 1280f, 720f);

      Assert.NotNull(targetProj);
      Assert.InRange(targetProj.Value.X, 635f, 645f);
      Assert.InRange(targetProj.Value.Y, 355f, 365f);
      Assert.Null(behindProj);

      Matrix4x4 identityCheck = vp * invVp;
      Assert.InRange(identityCheck.M11, 0.99f, 1.01f);
      Assert.InRange(identityCheck.M44, 0.99f, 1.01f);
   }

   [Fact]
   public void BuildSceneContainsZeroVisualFillerAndZeroSolidHighways()
   {
      MetropolisSceneData scene = MetropolisSceneBuilder.BuildScene();

      Assert.Equal(0, scene.BackgroundBuildingCount);
      Assert.Equal(0, scene.StaticCityMesh.Vertices.Length);
      Assert.Equal(0, scene.HighwayMesh.StructureMesh.Vertices.Length);
      Assert.Empty(scene.Routes);
      Assert.Empty(scene.PacketFleet);
   }

   [Fact]
   public void BindHeroNodesEmitsOnlyRealFleetNodesAndActiveWorkloads()
   {
      VigiliaSnapshot snapshot = new()
      {
         LocalNode = new NodeTelemetry { Label = "Workstation", Status = "online", CpuPercent = 44f, GpuPercent = 52f, ActiveAgents = 3 },
         Peers =
         [
            new NodeTelemetry { Label = "Dark Horse", Status = "online", CpuPercent = 74f, GpuPercent = 89f, ActiveAgents = 2 },
            new NodeTelemetry { Label = "Grogu", Status = "t3_linked_no_telemetry" },
            new NodeTelemetry { Label = "Darth", Status = "offline" },
         ],
         Mission = new MissionSpotlight
         {
            Headline = "Live verification",
            HeadlineSource = "llm",
            ActiveThreads =
            [
               new ThreadSummary { ThreadId = "t1", Project = "Vigilia", Status = "running", ActiveSubagents = 2 },
            ],
         },
      };

      IReadOnlyList<MetropolisHeroBinding> bindings = MetropolisSceneBuilder.BindHeroNodes(snapshot, redacted: false, forceBottleneckSpike: false);
      MetropolisDynamicWorld world = MetropolisSceneBuilder.BuildDynamicWorld(bindings);

      // 1 local + 3 real peers + 1 active thread + 1 active local LLM service = 6 real buildings (zero filler!)
      Assert.Equal(6, bindings.Count);
      Assert.Equal(4, bindings.Count(b => !b.IsSatellite));
      Assert.Equal(2, bindings.Count(b => b.IsSatellite));

      Assert.False(bindings[0].IsBottlenecked);
      Assert.True(bindings[1].IsBottlenecked);
      Assert.Contains("BOTTLENECK", bindings[1].MetricsLine, StringComparison.Ordinal);
      Assert.False(bindings[2].IsOffline);
      Assert.Equal("NO TELEMETRY", bindings[2].MetricsLine);
      Assert.Equal("standby", bindings[2].Tone);
      Assert.True(bindings[3].IsOffline);
      Assert.Equal(1 << 3, MetropolisSceneBuilder.ComputeOfflineMask(bindings));

      Assert.Equal(0, world.ConnectionsMesh.StructureMesh.Vertices.Length);
      Assert.True(world.ConnectionsMesh.RibbonVertices.Length > 0);
      Assert.True(world.BuildingsMesh.Vertices.Length > 100);
      Assert.DoesNotContain(world.Routes, r => r.TargetSlotIndex == 3);

      bool hasLatticePart = false;
      foreach(MetropolisVertex v in world.BuildingsMesh.Vertices.Span)
      {
         if(v.Meta.Y > 3.5f && v.Meta.W > 3.5f)
         {
            hasLatticePart = true;
            break;
         }
      }

      Assert.True(hasLatticePart);
   }

   [Fact]
   public void UpdatePacketInstancesBottleneckCompressesLengthAndShiftsCrimson()
   {
      MetropolisThemeColors theme = CyberdeckPalette.GibsonCobalt.ToMetropolisColors();

      VigiliaSnapshot calmSnapshot = new()
      {
         LocalNode = new NodeTelemetry { Label = "WS", Status = "online", CpuPercent = 20f, GpuPercent = 20f },
         Peers =
         [
            new NodeTelemetry { Label = "DH", Status = "online", CpuPercent = 25f, GpuPercent = 30f },
            new NodeTelemetry { Label = "GR", Status = "online", CpuPercent = 25f, GpuPercent = 30f },
         ],
      };

      VigiliaSnapshot hotSnapshot = calmSnapshot with
      {
         Peers =
         [
            new NodeTelemetry { Label = "DH", Status = "online", CpuPercent = 78f, GpuPercent = 93f },
            new NodeTelemetry { Label = "GR", Status = "online", CpuPercent = 25f, GpuPercent = 30f },
         ],
      };

      IReadOnlyList<MetropolisHeroBinding> calmBindings = MetropolisSceneBuilder.BindHeroNodes(calmSnapshot, redacted: false, forceBottleneckSpike: false);
      IReadOnlyList<MetropolisHeroBinding> hotBindings = MetropolisSceneBuilder.BindHeroNodes(hotSnapshot, redacted: false, forceBottleneckSpike: false);
      MetropolisDynamicWorld world = MetropolisSceneBuilder.BuildDynamicWorld(hotBindings);

      var calmPackets = new PacketInstanceData[world.PacketFleet.Count];
      var hotPackets = new PacketInstanceData[world.PacketFleet.Count];

      MetropolisSceneBuilder.UpdatePacketInstances(calmPackets, world.PacketFleet, world.Routes, calmBindings, 5.0f, theme, spikeAmp: 0f, nightFactor: 0f);
      MetropolisSceneBuilder.UpdatePacketInstances(hotPackets, world.PacketFleet, world.Routes, hotBindings, 5.0f, theme, spikeAmp: 0f, nightFactor: 0f);

      int shortenedAndReddened = 0;
      for(int i = 0; i < world.PacketFleet.Count; i++)
      {
         PacketSeed pk = world.PacketFleet[i];
         if(world.Routes[pk.RouteIndex].TargetSlotIndex == 1 && pk.Direction > 0)
         {
            if(hotPackets[i].Size.X < calmPackets[i].Size.X && hotPackets[i].ColorAndBoost.X > calmPackets[i].ColorAndBoost.X)
            {
               shortenedAndReddened++;
            }
         }
      }

      Assert.True(shortenedAndReddened > 5);
   }

   [Fact]
   public void BindHeroNodesScalesBuildingHeightAndFootprintByMachineResources()
   {
      VigiliaSnapshot snapshot = new()
      {
         LocalNode = new NodeTelemetry { Label = "Workstation", Status = "online", CpuPercent = 40f, RamTotalGb = 64f, CpuCores = 16, GpuPercent = 45f, GpuVramGb = 16f },
         Peers =
         [
            new NodeTelemetry { Label = "Heavy Rig", Status = "online", CpuPercent = 55f, RamTotalGb = 128f, CpuCores = 32, GpuPercent = 60f, GpuVramGb = 96f },
            new NodeTelemetry { Label = "Compact Node", Status = "online", CpuPercent = 20f, RamTotalGb = 16f, CpuCores = 8 },
            new NodeTelemetry { Label = "No Spec Peer", Status = "t3_linked_no_telemetry" },
         ],
      };

      IReadOnlyList<MetropolisHeroBinding> bindings = MetropolisSceneBuilder.BindHeroNodes(snapshot, redacted: false, forceBottleneckSpike: false);
      Assert.True(bindings[1].Slot.Height > bindings[0].Slot.Height + 12f);
      Assert.True(bindings[0].Slot.Height > bindings[2].Slot.Height + 12f);
      Assert.True(bindings[1].Slot.Radius > bindings[0].Slot.Radius + 1.5f);
      Assert.True(bindings[0].Slot.Radius > bindings[2].Slot.Radius + 1.5f);
      Assert.True(bindings[3].Slot.Height < bindings[0].Slot.Height - 15f);

      MetropolisDynamicWorld world = MetropolisSceneBuilder.BuildDynamicWorld(bindings);
      float heavyMaxY = 0f;
      float compactMaxY = 0f;
      foreach(MetropolisVertex v in world.BuildingsMesh.Vertices.Span)
      {
         if(MathF.Abs(v.Meta.X - 2f) < 0.25f)
         {
            heavyMaxY = MathF.Max(heavyMaxY, v.Position.Y);
         }
         else if(MathF.Abs(v.Meta.X - 3f) < 0.25f)
         {
            compactMaxY = MathF.Max(compactMaxY, v.Position.Y);
         }
      }

      Assert.True(heavyMaxY > compactMaxY + 30f);
   }

   [Fact]
   public void PanoramicOffAxisProjectionIsSeamlessAcrossMultiMonitorBezel()
   {
      // Mixed portrait + landscape triple-monitor wall (matches Grogu's 3-display layout in top-down space)
      var left = new DisplayRect(0f, 0f, 1440f, 2560f);
      var center = new DisplayRect(1440f, 494f, 3008f, 1692f);
      var right = new DisplayRect(4448f, 27f, 1440f, 2560f);
      DisplayRect[] screens = [left, center, right];

      var leftSpan = DisplaySpanViewport.FromScreens(screens, center, left);
      var centerSpan = DisplaySpanViewport.FromScreens(screens, center, center);
      var rightSpan = DisplaySpanViewport.FromScreens(screens, center, right);

      CameraPose cam = MetropolisCamera.ApplyCanvasZoomOut(
         MetropolisCamera.GetPose(4.0f, MetropolisCameraMode.Flythrough),
         centerSpan);

      (_, _, Matrix4x4 vpLeft, _) = MetropolisCamera.CreateViewProjection(cam, leftSpan);
      (_, _, Matrix4x4 vpCenter, _) = MetropolisCamera.CreateViewProjection(cam, centerSpan);
      (_, _, Matrix4x4 vpRight, _) = MetropolisCamera.CreateViewProjection(cam, rightSpan);

      // Any 3D point in front of the camera must map to the exact same virtual canvas coordinate across all 3 projections
      var samplePoint = new Vector3(-28f, 42f, -12f);
      ProjectedPoint? pLeft = MetropolisCamera.ProjectToScreen(samplePoint, vpLeft, leftSpan.ScreenWidth, leftSpan.ScreenHeight);
      ProjectedPoint? pCenter = MetropolisCamera.ProjectToScreen(samplePoint, vpCenter, centerSpan.ScreenWidth, centerSpan.ScreenHeight);
      ProjectedPoint? pRight = MetropolisCamera.ProjectToScreen(samplePoint, vpRight, rightSpan.ScreenWidth, rightSpan.ScreenHeight);

      Assert.NotNull(pLeft);
      Assert.NotNull(pCenter);
      Assert.NotNull(pRight);

      float virtualXFromLeft = leftSpan.ScreenX + pLeft.Value.X;
      float virtualXFromCenter = centerSpan.ScreenX + pCenter.Value.X;
      float virtualXFromRight = rightSpan.ScreenX + pRight.Value.X;
      float virtualYFromLeft = leftSpan.ScreenY + pLeft.Value.Y;
      float virtualYFromCenter = centerSpan.ScreenY + pCenter.Value.Y;
      float virtualYFromRight = rightSpan.ScreenY + pRight.Value.Y;

      Assert.InRange(MathF.Abs(virtualXFromLeft - virtualXFromCenter), 0f, 0.25f);
      Assert.InRange(MathF.Abs(virtualXFromRight - virtualXFromCenter), 0f, 0.25f);
      Assert.InRange(MathF.Abs(virtualYFromLeft - virtualYFromCenter), 0f, 0.25f);
      Assert.InRange(MathF.Abs(virtualYFromRight - virtualYFromCenter), 0f, 0.25f);
   }

   [Fact]
   public void AdaptiveCanvasZoomOutPullsCameraBackForLargerAndMultiMonitorDisplays()
   {
      var laptop = DisplaySpanViewport.SingleScreen(1440f, 900f);
      var fullHd = DisplaySpanViewport.SingleScreen(1920f, 1080f);
      var fourK = DisplaySpanViewport.SingleScreen(3840f, 2160f);

      var left = new DisplayRect(0f, 0f, 1440f, 2560f);
      var center = new DisplayRect(1440f, 494f, 3008f, 1692f);
      var right = new DisplayRect(4448f, 27f, 1440f, 2560f);
      var tripleWall = DisplaySpanViewport.FromScreens([left, center, right], center, center);

      float zLaptop = DisplaySpanViewport.ComputeCanvasZoomOutFactor(laptop);
      float zFullHd = DisplaySpanViewport.ComputeCanvasZoomOutFactor(fullHd);
      float zFourK = DisplaySpanViewport.ComputeCanvasZoomOutFactor(fourK);
      float zTriple = DisplaySpanViewport.ComputeCanvasZoomOutFactor(tripleWall);

      Assert.Equal(1.0f, zLaptop);
      Assert.True(zFullHd > zLaptop);
      Assert.True(zFourK > zFullHd);
      Assert.True(zTriple > zFourK);
      Assert.InRange(zTriple, 1.35f, 1.55f);

      CameraPose basePose = MetropolisCamera.GetPose(2.0f, MetropolisCameraMode.Flythrough);
      CameraPose zoomedPose = MetropolisCamera.ApplyCanvasZoomOut(basePose, tripleWall);
      float baseDist = Vector3.Distance(basePose.Eye, basePose.Target);
      float zoomedDist = Vector3.Distance(zoomedPose.Eye, zoomedPose.Target);
      Assert.InRange(zoomedDist / baseDist, zTriple - 0.001f, zTriple + 0.001f);
   }

   [Fact]
   public void UnifiedRoamingOverlayStaysInsideSharedVisibleBandAcrossMixedDisplays()
   {
      var left = new DisplayRect(0f, 0f, 1440f, 2560f);
      var center = new DisplayRect(1440f, 494f, 3008f, 1692f);
      var right = new DisplayRect(4448f, 27f, 1440f, 2560f);
      var span = DisplaySpanViewport.FromScreens([left, center, right], center, center);

      float overlayW = 1400f;
      float overlayH = 900f;
      float margin = 32f;

      bool visitsLeft = false;
      bool visitsCenter = false;
      bool visitsRight = false;

      for(double t = 0.0; t <= 360.0; t += 10.0)
      {
         (float x, float y) = HudLayoutEngine.ComputeRoamingOverlayOrigin(span, overlayW, overlayH, margin, t);
         Assert.InRange(x, span.RoamX + margin - 0.5f, span.RoamX + span.RoamWidth - overlayW - margin + 0.5f);
         Assert.InRange(y, span.RoamY + margin - 0.5f, span.RoamY + span.RoamHeight - overlayH - margin + 0.5f);

         // Because RoamY..RoamY+RoamHeight is the intersection of all 3 monitors, y is always visible on center!
         Assert.InRange(y, center.Y, center.Y + center.Height - overlayH);

         if(x < 1200f)
         {
            visitsLeft = true;
         }

         if(x >= 1440f && x < 3400f)
         {
            visitsCenter = true;
         }

         if(x + overlayW > 4600f)
         {
            visitsRight = true;
         }
      }

      Assert.True(visitsLeft && visitsCenter && visitsRight);
   }
}
