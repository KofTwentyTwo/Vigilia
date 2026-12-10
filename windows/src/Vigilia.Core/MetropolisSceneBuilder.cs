using System.Globalization;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Text;

namespace Vigilia.Core;

public static class MetropolisSceneBuilder
{
   public const int PacketCount = 260;
   public const float BottleneckThresholdPercent = 85.0f;

   private static readonly MetropolisHeroSlot[] s_fleetSlots =
   [
      new(0, 1.0f, new Vector3(0f, 0f, 0f), 82f, 98f, 11.5f, "accent", "NODE-ALPHA"),
      new(1, 2.0f, new Vector3(-66f, 0f, -18f), 68f, 84f, 11.0f, "crimson", "NODE-DELTA"),
      new(2, 3.0f, new Vector3(64f, 0f, -16f), 64f, 80f, 9.0f, "secondary", "NODE-GAMMA"),
      new(3, 4.0f, new Vector3(16f, 0f, -72f), 62f, 75f, 10.5f, "amber", "NODE-BETA"),
      new(4, 5.0f, new Vector3(-48f, 0f, -68f), 58f, 70f, 8.5f, "offline", "NODE-OMEGA"),
      new(5, 3.0f, new Vector3(90f, 0f, -58f), 54f, 66f, 8.0f, "secondary", "NODE-EPSILON"),
      new(6, 4.0f, new Vector3(-92f, 0f, -54f), 54f, 66f, 8.0f, "amber", "NODE-ZETA"),
      new(7, 3.0f, new Vector3(-16f, 0f, -104f), 52f, 64f, 8.0f, "accent", "NODE-ETA"),
      new(8, 4.0f, new Vector3(54f, 0f, -96f), 52f, 64f, 8.0f, "secondary", "NODE-THETA"),
   ];

   private static readonly Vector3[] s_satelliteAnchors =
   [
      new(-30f, 0f, 16f),
      new(30f, 0f, 16f),
      new(-28f, 0f, -34f),
      new(28f, 0f, -34f),
      new(0f, 0f, -40f),
      new(38f, 0f, -8f),
      new(-38f, 0f, -6f),
   ];

   private static readonly GodRaySpec[] s_godRays =
   [
      new(new Vector3(-16f, 12f, -26f), 14f, 150f, -0.18f, 0.44f),
      new(new Vector3(-2f, 10f, -24f), 18f, 165f, 0.04f, 0.56f),
      new(new Vector3(14f, 14f, -22f), 15f, 170f, 0.24f, 0.50f),
      new(new Vector3(26f, 12f, -30f), 13f, 180f, 0.46f, 0.58f),
   ];

   public static IReadOnlyList<MetropolisHeroSlot> HeroSlots => s_fleetSlots;

   public static MetropolisSceneData BuildScene()
   {
      var emptyMesh = new MetropolisMeshData(ReadOnlyMemory<MetropolisVertex>.Empty, ReadOnlyMemory<uint>.Empty);
      var emptyHighways = new HighwayMeshData(emptyMesh, ReadOnlyMemory<HighwayRibbonVertex>.Empty, ReadOnlyMemory<uint>.Empty);
      IReadOnlyList<MistPlumeSpec> mistPlumes = BuildMistPlumes();

      // Zero visual-filler background buildings and zero fake highways: every 3D entity comes from live VigiliaSnapshot.
      return new MetropolisSceneData(
         emptyMesh,
         emptyHighways,
         s_fleetSlots,
         [],
         [],
         s_godRays,
         mistPlumes,
         BackgroundBuildingCount: 0);
   }

   public static IReadOnlyList<MetropolisHeroBinding> BindHeroNodes(
      VigiliaSnapshot? snapshot,
      bool redacted,
      bool forceBottleneckSpike)
   {
      var bindings = new List<MetropolisHeroBinding>(12);

      // 1. Real local host machine (always slot 0)
      NodeTelemetry? localNode = snapshot?.LocalNode;
      bindings.Add(BindLocalSlot(s_fleetSlots[0], localNode, redacted));

      // 2. Strictly real connected peers from snapshot.Peers (zero phantom/placeholder towers)
      IReadOnlyList<NodeTelemetry> peers = snapshot?.Peers ?? [];
      int maxPeers = Math.Min(peers.Count, s_fleetSlots.Length - 1);
      for(int i = 0; i < maxPeers; i++)
      {
         MetropolisHeroSlot slot = s_fleetSlots[i + 1];
         bindings.Add(BindPeerSlot(slot, peers[i], redacted, forceBottleneckSpike && i == 0));
      }

      // 3. Real active T3 Code workstreams / connected services (only when present in snapshot)
      if(snapshot is not null)
      {
         AppendRealSatelliteEntities(bindings, snapshot, redacted);
      }

      return bindings;
   }

   public static string ComputeTopologyKey(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      var sb = new StringBuilder(bindings.Count * 28);
      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         sb.Append(b.Slot.SlotIndex)
            .Append(':')
            .Append(b.EntityKind)
            .Append(':')
            .Append(b.IsOffline ? '0' : (string.Equals(b.Tone, "standby", StringComparison.Ordinal) ? 'S' : '1'))
            .Append(':')
            .Append((int)MathF.Round(b.Slot.Height * 10f))
            .Append(':')
            .Append((int)MathF.Round(b.Slot.Radius * 10f))
            .Append(':')
            .Append(b.ActiveAgents)
            .Append(';');
      }

      return sb.ToString();
   }

   public static (float HeightScale, float FootprintScale) ComputeHardwareScale(NodeTelemetry? node)
   {
      if(node is null)
      {
         return (0.62f, 0.78f);
      }

      bool hasSpecs = node.RamTotalGb > 1.0f || node.CpuCores is > 0 || node.GpuVramGb is > 0.5f;
      if(!hasSpecs)
      {
         return (0.62f, 0.78f);
      }

      float ramGb = Math.Clamp(node.RamTotalGb > 1.0f ? node.RamTotalGb : 32.0f, 4.0f, 1024.0f);
      float ramNorm = (MathF.Log2(ramGb) - MathF.Log2(64.0f)) / 2.0f;

      float cpuNorm = node.CpuCores is int cores && cores > 0
         ? (MathF.Log2(Math.Clamp(cores, 2, 256)) - MathF.Log2(16.0f)) / 2.0f
         : ramNorm * 0.6f;

      float gpuNorm = node.GpuVramGb is float vram && vram > 0.5f
         ? ((MathF.Log2(Math.Clamp(vram, 2.0f, 256.0f)) - MathF.Log2(16.0f)) / 2.5f) + 0.12f
         : (node.GpuPercent.HasValue ? 0.10f : -0.35f);

      float capacityScore = (ramNorm * 0.44f) + (cpuNorm * 0.34f) + (gpuNorm * 0.22f);
      float heightScale = Math.Clamp(1.0f + (capacityScore * 0.52f), 0.52f, 1.55f);
      float footprintScale = Math.Clamp(1.0f + (ramNorm * 0.20f) + (cpuNorm * 0.12f) + (gpuNorm * 0.08f), 0.68f, 1.38f);
      return (heightScale, footprintScale);
   }

   public static int ComputeOfflineMask(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      int mask = 0;
      for(int i = 0; i < bindings.Count && i < 31; i++)
      {
         if(bindings[i].IsOffline)
         {
            mask |= 1 << i;
         }
      }

      return mask;
   }

   public static MetropolisMeshData BuildHeroTowersMesh(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      var mb = new MeshAccumulator();
      for(int i = 0; i < bindings.Count; i++)
      {
         AddEntityBuilding(mb, bindings[i], i);
      }

      return mb.ToMeshData();
   }

   public static MetropolisDynamicWorld BuildDynamicWorld(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      string key = ComputeTopologyKey(bindings);
      MetropolisMeshData buildingsMesh = BuildHeroTowersMesh(bindings);
      IReadOnlyList<MetropolisRoute> routes = BuildRealConnectionRoutes(bindings);
      HighwayMeshData connectionsMesh = BuildTransparentConnectionMeshes(routes);
      IReadOnlyList<PacketSeed> packets = BuildPacketFleet(routes);
      return new MetropolisDynamicWorld(key, buildingsMesh, connectionsMesh, routes, packets);
   }

   public static void UpdatePacketInstances(
      Span<PacketInstanceData> destination,
      IReadOnlyList<PacketSeed> fleet,
      IReadOnlyList<MetropolisRoute> routes,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float elapsedSeconds,
      MetropolisThemeColors colors,
      float spikeAmp,
      float nightFactor)
   {
      if(fleet.Count == 0 || routes.Count == 0)
      {
         return;
      }

      float speedMul = (0.88f + (spikeAmp * 0.45f)) * (1.0f - (nightFactor * 0.25f));
      int count = Math.Min(destination.Length, fleet.Count);

      for(int i = 0; i < count; i++)
      {
         destination[i] = BuildPacketInstance(fleet[i], routes, heroBindings, elapsedSeconds, colors, spikeAmp, nightFactor, speedMul);
      }
   }

   public static Matrix4x4 CreateHorizontalRingMatrix(float cx, float cy, float cz, float radius, float tiltX, float tiltZ)
   {
      float cosX = MathF.Cos(tiltX);
      float sinX = MathF.Sin(tiltX);
      float cosZ = MathF.Cos(tiltZ);
      float sinZ = MathF.Sin(tiltZ);

      Vector3 axisX = new Vector3(cosZ, sinZ, 0f) * radius;
      Vector3 axisY = new Vector3(-sinZ * sinX, cosZ * sinX, cosX) * radius;
      var axisZ = new Vector3(sinZ * cosX, -cosZ * cosX, sinX);

      return new Matrix4x4(
         axisX.X, axisX.Y, axisX.Z, 0f,
         axisY.X, axisY.Y, axisY.Z, 0f,
         axisZ.X, axisZ.Y, axisZ.Z, 0f,
         cx, cy, cz, 1f);
   }

   public static Matrix4x4 CreateBillboardMatrix(Vector3 pos, Vector3 camPos, float width, float height)
   {
      Vector3 toCam = NormalizeSafe(camPos - pos, Vector3.UnitZ);
      Vector3 right = NormalizeSafe(Vector3.Cross(Vector3.UnitY, toCam), Vector3.UnitX);
      var up = Vector3.Cross(toCam, right);

      Vector3 rx = right * width;
      Vector3 uy = up * height;

      return new Matrix4x4(
         rx.X, rx.Y, rx.Z, 0f,
         uy.X, uy.Y, uy.Z, 0f,
         toCam.X, toCam.Y, toCam.Z, 0f,
         pos.X, pos.Y, pos.Z, 1f);
   }

   public static Matrix4x4 CreateGodRayMatrix(GodRaySpec ray, Vector3 camPos)
   {
      Vector3 axis = NormalizeSafe(new Vector3(ray.LeanX, 1.0f, 0.08f), Vector3.UnitY);
      Vector3 toCam = NormalizeSafe(camPos - ray.BasePosition, Vector3.UnitZ);
      Vector3 right = NormalizeSafe(Vector3.Cross(axis, toCam), Vector3.UnitX);
      Vector3 fwd = NormalizeSafe(Vector3.Cross(right, axis), Vector3.UnitZ);
      Vector3 center = ray.BasePosition + (axis * (ray.Height * 0.5f));

      Vector3 rx = right * ray.Width;
      Vector3 ay = axis * (ray.Height * 0.5f);

      return new Matrix4x4(
         rx.X, rx.Y, rx.Z, 0f,
         ay.X, ay.Y, ay.Z, 0f,
         fwd.X, fwd.Y, fwd.Z, 0f,
         center.X, center.Y, center.Z, 1f);
   }

   private static MetropolisHeroSlot ScaleSlotForHardware(MetropolisHeroSlot baseSlot, NodeTelemetry? node)
   {
      (float heightScale, float footprintScale) = ComputeHardwareScale(node);
      float scaledHeight = MathF.Round(62.0f * heightScale * 10f) / 10f;
      float scaledRadius = MathF.Round(9.5f * footprintScale * 10f) / 10f;
      float spireDelta = MathF.Max(8.0f, 13.5f * heightScale);
      return baseSlot with
      {
         Height = scaledHeight,
         SpireTop = scaledHeight + spireDelta,
         Radius = scaledRadius,
      };
   }

   private static MetropolisHeroBinding BindLocalSlot(MetropolisHeroSlot baseSlot, NodeTelemetry? node, bool redacted)
   {
      MetropolisHeroSlot slot = ScaleSlotForHardware(baseSlot, node);
      if(node is null)
      {
         return new MetropolisHeroBinding(slot, redacted ? slot.RedactedName : "LOCAL HOST", "STANDBY", "standby", 0f, false, false, 0, "local");
      }

      string rawName = string.IsNullOrWhiteSpace(node.Label) ? slot.RedactedName : node.Label.ToUpperInvariant();
      string displayName = redacted ? slot.RedactedName : rawName;
      float cpu = Math.Clamp(node.CpuPercent, 0f, 100f);
      float? gpu = node.GpuPercent is float g ? Math.Clamp(g, 0f, 100f) : null;
      bool isBottlenecked = cpu >= BottleneckThresholdPercent || (gpu ?? 0f) >= BottleneckThresholdPercent;
      float loadFactor = MathF.Max(cpu, gpu ?? cpu) / 100f;
      string metricsLine = FormatNodeMetrics(cpu, gpu, node.ActiveAgents, isBottlenecked);
      string tone = isBottlenecked ? "crimson" : slot.DefaultTone;
      return new MetropolisHeroBinding(slot, displayName, metricsLine, tone, loadFactor, isBottlenecked, false, node.ActiveAgents, "local");
   }

   private static MetropolisHeroBinding BindPeerSlot(
      MetropolisHeroSlot baseSlot,
      NodeTelemetry node,
      bool redacted,
      bool forceBottleneck)
   {
      MetropolisHeroSlot slot = ScaleSlotForHardware(baseSlot, node);
      string rawName = string.IsNullOrWhiteSpace(node.Label) ? slot.RedactedName : node.Label.ToUpperInvariant();
      string displayName = redacted ? slot.RedactedName : rawName;

      if(string.Equals(node.Status, "offline", StringComparison.OrdinalIgnoreCase))
      {
         return new MetropolisHeroBinding(slot, displayName, "OFFLINE", "offline", 0f, false, true, 0, "peer");
      }

      if(string.Equals(node.Status, "t3_linked_no_telemetry", StringComparison.OrdinalIgnoreCase))
      {
         return new MetropolisHeroBinding(slot, displayName, "NO TELEMETRY", "standby", 0f, false, false, 0, "peer");
      }

      float cpu = Math.Clamp(node.CpuPercent, 0f, 100f);
      float? gpu = node.GpuPercent is float g ? Math.Clamp(g, 0f, 100f) : null;
      if(forceBottleneck)
      {
         cpu = MathF.Max(cpu, 86f);
         gpu = MathF.Max(gpu ?? 88f, 94f);
      }

      bool isBottlenecked = cpu >= BottleneckThresholdPercent || (gpu ?? 0f) >= BottleneckThresholdPercent;
      float loadFactor = MathF.Max(cpu, gpu ?? cpu) / 100f;
      string metricsLine = FormatNodeMetrics(cpu, gpu, node.ActiveAgents, isBottlenecked);
      string tone = isBottlenecked ? "crimson" : slot.DefaultTone;
      return new MetropolisHeroBinding(slot, displayName, metricsLine, tone, loadFactor, isBottlenecked, false, node.ActiveAgents, "peer");
   }

   private static void AppendRealSatelliteEntities(
      List<MetropolisHeroBinding> bindings,
      VigiliaSnapshot snapshot,
      bool redacted)
   {
      int satIdx = 0;
      IReadOnlyList<ThreadSummary> threads = snapshot.Mission.ActiveThreads;
      int maxThreads = Math.Min(threads.Count, s_satelliteAnchors.Length - 1);

      for(int i = 0; i < maxThreads; i++)
      {
         ThreadSummary thread = threads[i];
         Vector3 pos = s_satelliteAnchors[satIdx];
         float subBoost = Math.Clamp(thread.ActiveSubagents, 0, 4) * 3.2f;
         float height = 22.0f + subBoost + ((i % 2) * 2.5f);
         int slotId = 100 + satIdx;
         var slot = new MetropolisHeroSlot(slotId, 0.0f, pos, height, height + 7.5f, 5.5f, "accent", string.Format(CultureInfo.InvariantCulture, "WORK-{0:D2}", satIdx + 1));

         string proj = string.IsNullOrWhiteSpace(thread.Project) ? "TASK" : thread.Project.ToUpperInvariant();
         string label = redacted
            ? slot.RedactedName
            : (maxThreads > 1 ? string.Format(CultureInfo.InvariantCulture, "{0} #{1}", proj, i + 1) : proj);
         string status = string.Equals(thread.Status, "running", StringComparison.OrdinalIgnoreCase) ? "ACTIVE" : "QUEUED";
         string metrics = thread.ActiveSubagents > 0
            ? string.Format(CultureInfo.InvariantCulture, "{0} SUB · {1}", thread.ActiveSubagents, status)
            : status;

         bindings.Add(new MetropolisHeroBinding(slot, label, metrics, "accent", 0.55f, false, false, thread.ActiveSubagents, "workload"));
         satIdx++;
      }

      if(string.Equals(snapshot.Mission.HeadlineSource, "llm", StringComparison.OrdinalIgnoreCase)
         && satIdx < s_satelliteAnchors.Length)
      {
         Vector3 llmPos = s_satelliteAnchors[satIdx];
         var llmSlot = new MetropolisHeroSlot(120, 0.0f, llmPos, 26.0f, 33.5f, 5.8f, "amber", "LLM-SVC");
         string llmLabel = redacted ? "SVC-LLM" : "LOCAL LLM";
         bindings.Add(new MetropolisHeroBinding(llmSlot, llmLabel, "DIGEST ENGINE", "amber", 0.45f, false, false, 0, "service"));
      }
   }

   private static string FormatNodeMetrics(float cpu, float? gpu, int activeAgents, bool isBottlenecked)
   {
      int cpuInt = (int)MathF.Round(cpu);
      string core = gpu is float gpuVal
         ? string.Format(CultureInfo.InvariantCulture, "{0}% CPU · {1}% GPU", cpuInt, (int)MathF.Round(gpuVal))
         : string.Format(CultureInfo.InvariantCulture, "{0}% CPU", cpuInt);

      if(isBottlenecked)
      {
         return string.Concat(core, " · BOTTLENECK");
      }

      if(activeAgents > 0)
      {
         return string.Format(CultureInfo.InvariantCulture, "{0} · {1} AGT", core, activeAgents);
      }

      return core;
   }

   private static void AddEntityBuilding(MeshAccumulator mb, MetropolisHeroBinding binding, int entityOrder)
   {
      MetropolisHeroSlot slot = binding.Slot;
      if(binding.IsSatellite)
      {
         AddWorkloadPavilion(mb, slot, binding.ActiveAgents, entityOrder + 40);
         return;
      }

      float ws = Math.Clamp(slot.Radius / 9.5f, 0.65f, 1.45f);
      if(binding.IsOffline)
      {
         AddSteelLatticeTower(mb, slot.SlotIndex + 1, slot.RoleId, slot.Position.X, slot.Position.Z, slot.Height, ws);
         return;
      }

      AddActiveFleetCitadel(mb, slot, ws);
   }

   private static void AddActiveFleetCitadel(MeshAccumulator mb, MetropolisHeroSlot slot, float ws)
   {
      float cx = slot.Position.X;
      float cz = slot.Position.Z;
      float id = slot.SlotIndex + 1;
      float role = slot.RoleId;
      float h0 = slot.Height;

      if(slot.SlotIndex == 0)
      {
         AddWorkstationCitadel(mb, id, role, cx, cz, h0, ws);
      }
      else if(slot.SlotIndex == 1)
      {
         AddComputeMonolith(mb, id, role, cx, cz, h0, ws);
      }
      else if(slot.SlotIndex == 2)
      {
         AddCrystallineSpire(mb, id, role, cx, cz, h0, ws);
      }
      else if(slot.SlotIndex == 3)
      {
         AddGatewayFortress(mb, id, role, cx, cz, h0, ws);
      }
      else
      {
         AddOuterRimTower(mb, id, role, cx, cz, h0, ws);
      }
   }

   private static void AddWorkloadPavilion(MeshAccumulator mb, MetropolisHeroSlot slot, int subagents, int bldId)
   {
      // Sleek architectural smoked-glass compute pavilion representing a real active T3 thread or connected service
      float cx = slot.Position.X;
      float cz = slot.Position.Z;
      float h = slot.Height;
      float lowerH = h * 0.56f;
      float mechH = 1.6f;
      float upperY = lowerH + mechH;
      float upperH = MathF.Max(4.0f, h - upperY);

      mb.AddBox(cx, 0f, cz, 8.6f, lowerH, 8.6f, bldId, 0f, h, 0f, 1f);
      mb.AddBox(cx, lowerH, cz, 8.0f, mechH, 8.0f, bldId, 0f, h, 5f, 1f);
      mb.AddBox(cx, upperY, cz, 7.0f, upperH, 7.0f, bldId, 0f, h, 0f, 1f);
      AddProudCornerPilasters(mb, cx, cz, 4.3f, 4.3f, 0f, lowerH, 0.56f, bldId, 0f, h);
      AddProudCornerPilasters(mb, cx, cz, 3.5f, 3.5f, upperY, upperH, 0.44f, bldId, 0f, h);

      // Rooftop mechanical core + spire scaled by real active subagents
      mb.AddBox(cx, h, cz, 3.6f, 2.2f, 3.6f, bldId, 0f, h, 5f, 1f);
      mb.AddBox(cx, h + 2.2f, cz, 0.16f, 5.2f, 0.16f, bldId, 0f, h, 2f, 2f);

      int antennaPods = Math.Min(subagents, 3);
      for(int a = 0; a < antennaPods; a++)
      {
         float ang = (a / (float)Math.Max(1, antennaPods)) * MathF.PI * 2f;
         mb.AddBox(cx + (MathF.Cos(ang) * 2.2f), h, cz + (MathF.Sin(ang) * 2.2f), 0.14f, 3.8f + (a * 0.7f), 0.14f, bldId, 0f, h, 2f, 2f);
      }
   }

   private static void AddWorkstationCitadel(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / 82.5f;
      mb.AddBox(cx, 0f, cz, 16.0f * ws, 14.0f * hs, 16.0f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 14.0f * hs, cz, 16.6f * ws, 0.8f * hs, 16.6f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx, 14.8f * hs, cz, 12.8f * ws, 31.2f * hs, 12.8f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 46.0f * hs, cz, 12.0f * ws, 2.4f * hs, 12.0f * ws, id, role, h0, 5f, 1f);
      mb.AddBox(cx, 48.4f * hs, cz, 12.6f * ws, 0.7f * hs, 12.6f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx, 49.1f * hs, cz, 10.2f * ws, 17.4f * hs, 10.2f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 66.5f * hs, cz, 9.4f * ws, 2.0f * hs, 9.4f * ws, id, role, h0, 5f, 1f);
      mb.AddBox(cx, 68.5f * hs, cz, 8.0f * ws, 9.5f * hs, 8.0f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 78.0f * hs, cz, 5.8f * ws, 4.5f * hs, 5.8f * ws, id, role, h0, 1f, 1f);

      AddProudCornerPilasters(mb, cx, cz, 8.0f * ws, 8.0f * ws, 0f, 14.0f * hs, 1.15f * ws, id, role, h0);
      AddProudCornerPilasters(mb, cx, cz, 6.4f * ws, 6.4f * ws, 14.8f * hs, 31.2f * hs, 0.98f * ws, id, role, h0);
      AddProudCornerPilasters(mb, cx, cz, 5.1f * ws, 5.1f * ws, 49.1f * hs, 17.4f * hs, 0.78f * ws, id, role, h0);

      float[] coveOffsets = [-2.5f * ws, 2.5f * ws];
      float coveFace = (6.4f * ws) + 0.16f;
      foreach(float off in coveOffsets)
      {
         mb.AddBox(cx + off, 15.2f * hs, cz + coveFace, 0.20f, 30.4f * hs, 0.22f, id, role, h0, 3f, 1f);
         mb.AddBox(cx + off, 15.2f * hs, cz - coveFace, 0.20f, 30.4f * hs, 0.22f, id, role, h0, 3f, 1f);
         mb.AddBox(cx + coveFace, 15.2f * hs, cz + off, 0.22f, 30.4f * hs, 0.20f, id, role, h0, 3f, 1f);
         mb.AddBox(cx - coveFace, 15.2f * hs, cz + off, 0.22f, 30.4f * hs, 0.20f, id, role, h0, 3f, 1f);
      }

      mb.AddBox(cx, h0, cz, 2.2f * ws, 2.6f * hs, 2.2f * ws, id, role, h0, 5f, 1f);
      mb.AddBox(cx - (1.6f * ws), h0, cz + (0.5f * ws), 0.22f, 13.5f * hs, 0.22f, id, role, h0, 2f, 2f);
      mb.AddBox(cx + (1.7f * ws), h0, cz - (0.5f * ws), 0.18f, 10.2f * hs, 0.18f, id, role, h0, 2f, 2f);
   }

   private static void AddComputeMonolith(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / 68.0f;
      mb.AddTaperedBox(cx, 0f, cz, 16.0f * ws, 16.0f * ws, 13.6f * ws, 13.6f * ws, 18.0f * hs, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 18.0f * hs, cz, 14.0f * ws, 1.2f * hs, 14.0f * ws, id, role, h0, 1f, 1f);
      mb.AddTaperedBox(cx, 19.2f * hs, cz, 13.4f * ws, 13.4f * ws, 11.4f * ws, 11.4f * ws, 33.3f * hs, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 52.5f * hs, cz, 11.0f * ws, 2.2f * hs, 11.0f * ws, id, role, h0, 5f, 1f);
      mb.AddBox(cx, 54.7f * hs, cz, 12.0f * ws, 0.8f * hs, 12.0f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx, 55.5f * hs, cz, 11.2f * ws, 8.0f * hs, 11.2f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 63.5f * hs, cz, 8.6f * ws, 4.5f * hs, 8.6f * ws, id, role, h0, 1f, 1f);

      AddProudCornerPilasters(mb, cx, cz, 5.6f * ws, 5.6f * ws, 55.5f * hs, 8.0f * hs, 0.78f * ws, id, role, h0);
      mb.AddBox(cx - (1.8f * ws), h0, cz + (0.7f * ws), 0.22f, 13.5f * hs, 0.22f, id, role, h0, 2f, 2f);
      mb.AddBox(cx + (2.0f * ws), h0, cz - (0.9f * ws), 0.18f, 9.6f * hs, 0.18f, id, role, h0, 2f, 2f);
   }

   private static void AddCrystallineSpire(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / 64.5f;
      mb.AddTaperedBox(cx, 0f, cz, 14.8f * ws, 14.8f * ws, 12.0f * ws, 12.0f * ws, 22.0f * hs, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 22.0f * hs, cz, 12.4f * ws, 0.8f * hs, 12.4f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx, 22.8f * hs, cz, 11.6f * ws, 28.7f * hs, 11.6f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 51.5f * hs, cz, 10.6f * ws, 1.9f * hs, 10.6f * ws, id, role, h0, 5f, 1f);
      mb.AddBox(cx, 53.4f * hs, cz, 9.4f * ws, 8.1f * hs, 9.4f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 61.5f * hs, cz, 6.4f * ws, 3.0f * hs, 6.4f * ws, id, role, h0, 1f, 1f);

      AddProudCornerPilasters(mb, cx, cz, 5.8f * ws, 5.8f * ws, 22.8f * hs, 28.7f * hs, 0.88f * ws, id, role, h0);
      mb.AddBox(cx, h0, cz, 0.22f, 13.5f * hs, 0.22f, id, role, h0, 2f, 2f);
   }

   private static void AddGatewayFortress(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / 62.2f;
      mb.AddBox(cx, 0f, cz, 16.4f * ws, 16.0f * hs, 12.2f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 16.0f * hs, cz, 16.8f * ws, 0.7f * hs, 12.6f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx - (5.0f * ws), 16.7f * hs, cz, 5.4f * ws, 41.3f * hs, 9.8f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 16.7f * hs, cz, 4.4f * ws, 41.3f * hs, 8.2f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx + (5.0f * ws), 16.7f * hs, cz, 5.4f * ws, 41.3f * hs, 9.8f * ws, id, role, h0, 0f, 1f);

      mb.AddBox(cx, 58.0f * hs, cz, 12.8f * ws, 4.2f * hs, 8.4f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx - (1.3f * ws), h0, cz, 0.22f, 12.8f * hs, 0.22f, id, role, h0, 2f, 2f);
      mb.AddBox(cx + (1.7f * ws), h0, cz, 0.18f, 9.0f * hs, 0.18f, id, role, h0, 2f, 2f);
   }

   private static void AddOuterRimTower(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / 64.0f;
      mb.AddTaperedBox(cx, 0f, cz, 14.4f * ws, 14.4f * ws, 11.4f * ws, 11.4f * ws, 26.0f * hs, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 26.0f * hs, cz, 11.8f * ws, 0.7f * hs, 11.8f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx, 26.7f * hs, cz, 10.6f * ws, 28.6f * hs, 10.6f * ws, id, role, h0, 0f, 1f);
      mb.AddBox(cx, 55.3f * hs, cz, 7.4f * ws, 8.7f * hs, 7.4f * ws, id, role, h0, 1f, 1f);
      mb.AddBox(cx, h0, cz, 0.20f, 11.0f * hs, 0.20f, id, role, h0, 2f, 2f);
   }

   private static void AddSteelLatticeTower(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / 64.0f;
      mb.AddBox(cx, 0f, cz, 12.0f * ws, 2.5f * hs, 12.0f * ws, id, role, h0, 4f, 4f);

      (float Y, float R)[] levels =
      [
         (2.5f * hs, 5.5f * ws),
         (12.5f * hs, 4.3f * ws),
         (23.0f * hs, 3.2f * ws),
         (33.5f * hs, 2.4f * ws),
         (44.0f * hs, 1.75f * ws),
         (53.0f * hs, 1.3f * ws),
         (60.0f * hs, 0.95f * ws),
         (64.0f * hs, 0.65f * ws),
      ];

      for(int i = 0; i < levels.Length - 1; i++)
      {
         Vector3[] a = GetLatticeCorners(cx, cz, levels[i].Y, levels[i].R);
         Vector3[] b = GetLatticeCorners(cx, cz, levels[i + 1].Y, levels[i + 1].R);
         float legR = MathF.Max(0.16f, (0.36f - (i * 0.025f)) * ws);
         float braceR = MathF.Max(0.10f, (0.21f - (i * 0.012f)) * ws);

         for(int c = 0; c < 4; c++)
         {
            int nc = (c + 1) % 4;
            mb.AddBeam(a[c], b[c], legR, id, role, h0, 4f);
            mb.AddBeam(b[c], b[nc], braceR, id, role, h0, 4f);
            mb.AddBeam(a[c], b[nc], braceR * 0.85f, id, role, h0, 4f);
            mb.AddBeam(a[nc], b[c], braceR * 0.85f, id, role, h0, 4f);
         }
      }

      mb.AddBox(cx, 53.0f * hs, cz, 5.2f * ws, 0.65f * hs, 5.2f * ws, id, role, h0, 4f, 4f);
      mb.AddBox(cx, 59.4f * hs, cz, 7.2f * ws, 0.55f * hs, 1.5f * ws, id, role, h0, 4f, 4f);
      mb.AddBox(cx, 60.1f * hs, cz, 1.5f * ws, 0.55f * hs, 7.2f * ws, id, role, h0, 4f, 4f);
      mb.AddBox(cx, h0, cz, 0.34f, 3.2f * hs, 0.34f, id, role, h0, 4f, 4f);
   }

   private static Vector3[] GetLatticeCorners(float cx, float cz, float y, float r) =>
   [
      new(cx - r, y, cz - r),
      new(cx + r, y, cz - r),
      new(cx + r, y, cz + r),
      new(cx - r, y, cz + r),
   ];

   private static void AddProudCornerPilasters(
      MeshAccumulator mb,
      float cx,
      float cz,
      float wallHalfW,
      float wallHalfD,
      float y0,
      float height,
      float size,
      float bldId,
      float role,
      float towerH)
   {
      if(height <= 0.1f)
      {
         return;
      }

      float px = wallHalfW + (size * 0.5f) + 0.04f;
      float pz = wallHalfD + (size * 0.5f) + 0.04f;
      mb.AddBox(cx - px, y0, cz - pz, size, height, size, bldId, role, towerH, 1f, 1f);
      mb.AddBox(cx + px, y0, cz - pz, size, height, size, bldId, role, towerH, 1f, 1f);
      mb.AddBox(cx - px, y0, cz + pz, size, height, size, bldId, role, towerH, 1f, 1f);
      mb.AddBox(cx + px, y0, cz + pz, size, height, size, bldId, role, towerH, 1f, 1f);
   }

   private static List<MetropolisRoute> BuildRealConnectionRoutes(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      var routes = new List<MetropolisRoute>(bindings.Count * 2);
      if(bindings.Count <= 1)
      {
         return routes;
      }

      MetropolisHeroBinding local = bindings[0];
      var activePeers = new List<(int Index, MetropolisHeroBinding Binding)>();

      for(int i = 1; i < bindings.Count; i++)
      {
         MetropolisHeroBinding target = bindings[i];
         if(target.IsOffline)
         {
            continue;
         }

         if(target.IsSatellite)
         {
            routes.Add(SampleConnectionArc(
               string.Format(CultureInfo.InvariantCulture, "link-sat-{0}", target.Slot.SlotIndex),
               local.Slot,
               target.Slot,
               startY: MathF.Min(local.Slot.Height * 0.48f, 15.0f + ((i % 3) * 3.0f)),
               endY: target.Slot.Height * 0.68f,
               archHeight: 5.5f,
               width: 1.05f,
               laneType: ResolveConnectionLaneType(target),
               targetSlotIndex: i,
               defaultCongested: false,
               isConduit: false));
         }
         else
         {
            activePeers.Add((i, target));
            AppendPeerConnectionRoutes(routes, local, target, i);
         }
      }

      AppendPeerMeshRoutes(routes, activePeers);
      return routes;
   }

   private static void AppendPeerConnectionRoutes(
      List<MetropolisRoute> routes,
      MetropolisHeroBinding local,
      MetropolisHeroBinding target,
      int bindingIndex)
   {
      bool isStandby = string.Equals(target.Tone, "standby", StringComparison.Ordinal);
      int laneType = ResolveConnectionLaneType(target);
      bool congested = target.IsBottlenecked || target.Slot.SlotIndex == 1;

      routes.Add(SampleConnectionArc(
         string.Format(CultureInfo.InvariantCulture, "link-peer-{0}-a", target.Slot.SlotIndex),
         local.Slot,
         target.Slot,
         startY: local.Slot.Height * 0.58f,
         endY: target.Slot.Height * 0.62f,
         archHeight: 11.5f,
         width: isStandby ? 1.00f : 1.45f,
         laneType: laneType,
         targetSlotIndex: bindingIndex,
         defaultCongested: congested,
         isConduit: true));

      if(!isStandby)
      {
         routes.Add(SampleConnectionArc(
            string.Format(CultureInfo.InvariantCulture, "link-peer-{0}-b", target.Slot.SlotIndex),
            local.Slot,
            target.Slot,
            startY: local.Slot.Height * 0.36f,
            endY: target.Slot.Height * 0.38f,
            archHeight: 6.0f,
            width: 1.25f,
            laneType: laneType,
            targetSlotIndex: bindingIndex,
            defaultCongested: congested,
            isConduit: false));
      }
   }

   private static void AppendPeerMeshRoutes(
      List<MetropolisRoute> routes,
      List<(int Index, MetropolisHeroBinding Binding)> activePeers)
   {
      for(int p = 0; p + 1 < activePeers.Count; p++)
      {
         (int _, MetropolisHeroBinding a) = activePeers[p];
         (int bIdx, MetropolisHeroBinding b) = activePeers[p + 1];
         if(string.Equals(a.Tone, "standby", StringComparison.Ordinal) || string.Equals(b.Tone, "standby", StringComparison.Ordinal))
         {
            continue;
         }

         routes.Add(SampleConnectionArc(
            string.Format(CultureInfo.InvariantCulture, "link-mesh-{0}-{1}", a.Slot.SlotIndex, b.Slot.SlotIndex),
            a.Slot,
            b.Slot,
            startY: a.Slot.Height * 0.50f,
            endY: b.Slot.Height * 0.50f,
            archHeight: 10.0f,
            width: 1.15f,
            laneType: ResolveConnectionLaneType(b),
            targetSlotIndex: bIdx,
            defaultCongested: a.IsBottlenecked || b.IsBottlenecked,
            isConduit: true));
      }
   }

   private static int ResolveConnectionLaneType(MetropolisHeroBinding target)
   {
      if(target.IsBottlenecked || string.Equals(target.Tone, "crimson", StringComparison.Ordinal) || string.Equals(target.Tone, "amber", StringComparison.Ordinal))
      {
         return 2;
      }

      if(string.Equals(target.Tone, "secondary", StringComparison.Ordinal))
      {
         return 1;
      }

      return 0;
   }

   private static MetropolisRoute SampleConnectionArc(
      string name,
      MetropolisHeroSlot fromSlot,
      MetropolisHeroSlot toSlot,
      float startY,
      float endY,
      float archHeight,
      float width,
      int laneType,
      int targetSlotIndex,
      bool defaultCongested,
      bool isConduit)
   {
      Vector3 delta = new(toSlot.Position.X - fromSlot.Position.X, 0f, toSlot.Position.Z - fromSlot.Position.Z);
      Vector3 dir = NormalizeSafe(delta, Vector3.UnitX);
      Vector3 p0 = new(fromSlot.Position.X + (dir.X * (fromSlot.Radius * 0.85f)), startY, fromSlot.Position.Z + (dir.Z * (fromSlot.Radius * 0.85f)));
      Vector3 p3 = new(toSlot.Position.X - (dir.X * (toSlot.Radius * 0.85f)), endY, toSlot.Position.Z - (dir.Z * (toSlot.Radius * 0.85f)));
      float span = Vector3.Distance(p0, p3);
      Vector3 lift = new(0f, archHeight, 0f);
      Vector3 p1 = p0 + (dir * (span * 0.28f)) + lift;
      Vector3 p2 = p3 - (dir * (span * 0.28f)) + lift;

      const int Segs = 64;
      var positions = new Vector3[Segs + 1];
      var tangents = new Vector3[Segs + 1];
      var rights = new Vector3[Segs + 1];
      float totalLen = 0f;

      for(int i = 0; i <= Segs; i++)
      {
         float u = (float)i / Segs;
         Vector3 p = EvaluateCubicBezier(p0, p1, p2, p3, u);
         Vector3 t = NormalizeSafe(EvaluateCubicBezierTangent(p0, p1, p2, p3, u), dir);
         Vector3 r = NormalizeSafe(Vector3.Cross(t, Vector3.UnitY), Vector3.UnitX);

         positions[i] = p;
         tangents[i] = t;
         rights[i] = r;
         if(i > 0)
         {
            totalLen += Vector3.Distance(p, positions[i - 1]);
         }
      }

      return new MetropolisRoute(name, isConduit, width, laneType, targetSlotIndex, defaultCongested, positions, tangents, rights, totalLen);
   }

   private static HighwayMeshData BuildTransparentConnectionMeshes(IReadOnlyList<MetropolisRoute> routes)
   {
      // ZERO solid/opaque highway decks or structural chassis! Pure gossamer crossed translucent ribbons only.
      var emptyStruct = new MetropolisMeshData(ReadOnlyMemory<MetropolisVertex>.Empty, ReadOnlyMemory<uint>.Empty);
      var ribVerts = new List<HighwayRibbonVertex>(routes.Count * 260);
      var ribIdx = new List<uint>(routes.Count * 780);

      foreach(MetropolisRoute route in routes)
      {
         float halfW = route.Width * 0.5f;
         AddGossamerRibbonPlane(ribVerts, ribIdx, route, halfW, angle: 0f);
         AddGossamerRibbonPlane(ribVerts, ribIdx, route, halfW * 0.82f, angle: MathF.PI * 0.5f);
      }

      return new HighwayMeshData(emptyStruct, ribVerts.ToArray(), ribIdx.ToArray());
   }

   private static void AddGossamerRibbonPlane(
      List<HighwayRibbonVertex> ribVerts,
      List<uint> ribIdx,
      MetropolisRoute route,
      float halfWidth,
      float angle)
   {
      int segs = route.Positions.Count - 1;
      float congestedFlag = route.DefaultCongested ? 1.0f : 0.0f;
      float isConduitFlag = route.IsConduit ? 1.0f : 0.0f;
      float ca = MathF.Cos(angle);
      float sa = MathF.Sin(angle);
      uint baseV = (uint)ribVerts.Count;
      float accDist = 0f;

      for(int i = 0; i <= segs; i++)
      {
         if(i > 0)
         {
            accDist += Vector3.Distance(route.Positions[i], route.Positions[i - 1]);
         }

         float u = (float)i / segs;
         Vector3 p = route.Positions[i];
         Vector3 t = route.Tangents[i];
         Vector3 r = route.Rights[i];
         Vector3 up = NormalizeSafe(Vector3.Cross(r, t), Vector3.UnitY);

         float taper = 0.45f + (0.55f * Smoothstep(0f, 0.14f, u) * Smoothstep(1f, 0.86f, u));
         Vector3 axis = ((r * ca) + (up * sa)) * (halfWidth * taper);

         ribVerts.Add(new HighwayRibbonVertex(p - axis, new Vector2(0f, accDist), u, route.LaneType, congestedFlag, isConduitFlag));
         ribVerts.Add(new HighwayRibbonVertex(p + axis, new Vector2(1f, accDist), u, route.LaneType, congestedFlag, isConduitFlag));
      }

      for(uint i = 0; i < (uint)segs; i++)
      {
         uint a = baseV + (i * 2u);
         ribIdx.Add(a);
         ribIdx.Add(a + 1u);
         ribIdx.Add(a + 3u);
         ribIdx.Add(a);
         ribIdx.Add(a + 3u);
         ribIdx.Add(a + 2u);
      }
   }

   private static List<PacketSeed> BuildPacketFleet(IReadOnlyList<MetropolisRoute> routes)
   {
      if(routes.Count == 0)
      {
         return [];
      }

      var rand = new Mulberry32(990042u);
      int desiredCount = Math.Min(PacketCount, routes.Count * 28);
      var fleet = new List<PacketSeed>(desiredCount);

      for(int i = 0; i < desiredCount; i++)
      {
         int rIdx = i % routes.Count;
         MetropolisRoute rt = routes[rIdx];
         int dir = rt.DefaultCongested ? (rand.NextFloat() < 0.82f ? 1 : -1) : ((i % 3) == 0 ? -1 : 1);
         float lateralSpread = (rand.NextFloat() - 0.5f) * rt.Width * 0.45f;
         float yDrift = (rand.NextFloat() - 0.5f) * 0.35f;

         fleet.Add(new PacketSeed(
            rIdx,
            lateralSpread,
            dir,
            rand.NextFloat(),
            (0.042f + (rand.NextFloat() * 0.045f)) * (95f / MathF.Max(35f, rt.TotalLength)),
            4.2f + (rand.NextFloat() * 4.0f),
            0.14f + (rand.NextFloat() * 0.08f),
            rt.LaneType == 2 ? (dir > 0 ? 2 : 4) : (rt.LaneType == 1 ? 1 : 0),
            yDrift,
            0.62f + (rand.NextFloat() * 0.42f)));
      }

      return fleet;
   }

   private static PacketInstanceData BuildPacketInstance(
      PacketSeed pk,
      IReadOnlyList<MetropolisRoute> routes,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float elapsedSeconds,
      MetropolisThemeColors colors,
      float spikeAmp,
      float nightFactor,
      float speedMul)
   {
      MetropolisRoute route = routes[pk.RouteIndex];
      bool targetBottlenecked = IsRouteCongested(route, heroBindings, spikeAmp);

      float rawU = (pk.Phase + (elapsedSeconds * pk.Speed * pk.Direction * speedMul)) % 1.0f;
      if(rawU < 0f)
      {
         rawU += 1.0f;
      }

      float u = rawU;
      float congestion = 0.0f;
      float lenScale = 1.0f;
      if(targetBottlenecked && pk.Direction > 0 && rawU > 0.48f)
      {
         float k = (rawU - 0.48f) / 0.52f;
         float exponent = 1.75f + (spikeAmp * 0.6f);
         u = 0.48f + (0.52f * (1.0f - MathF.Pow(1.0f - k, exponent)));
         congestion = MathF.Min(1.0f, MathF.Pow(k, 0.85f) * (1.0f + (spikeAmp * 0.40f)));
         lenScale = MathF.Max(0.48f, 1.0f - (congestion * 0.42f));
      }

      float travelU = 0.04f + (u * 0.92f);
      (Vector3 p, Vector3 tan, Vector3 right) = route.Sample(travelU);
      float taper = Smoothstep(0.04f, 0.16f, travelU) * Smoothstep(0.96f, 0.84f, travelU);
      var worldPos = new Vector3(
         p.X + (right.X * pk.LaneOffset * taper),
         p.Y + (pk.YLift * taper),
         p.Z + (right.Z * pk.LaneOffset * taper));

      Vector3 baseColor = ResolvePacketColor(pk.ColorType, colors);
      if(congestion > 0.01f)
      {
         var crimsonTarget = new Vector3(colors.Crimson.X * 1.25f, colors.Crimson.Y * 0.85f, colors.Crimson.Z * 0.48f);
         baseColor = Vector3.Lerp(baseColor, crimsonTarget, congestion);
      }

      float boost = pk.Brightness * taper * (0.85f + (spikeAmp * 0.25f) + (congestion * 0.45f)) * (1.0f - (nightFactor * 0.22f));
      return new PacketInstanceData(
         worldPos,
         tan * pk.Direction,
         new Vector2(pk.Length * lenScale, pk.Width * (1.0f + (congestion * 0.18f))),
         new Vector4(baseColor, boost));
   }

   private static bool IsRouteCongested(MetropolisRoute route, IReadOnlyList<MetropolisHeroBinding> bindings, float spikeAmp)
   {
      if(route.TargetSlotIndex >= 0 && route.TargetSlotIndex < bindings.Count && bindings[route.TargetSlotIndex].IsBottlenecked)
      {
         return true;
      }

      return route.DefaultCongested && spikeAmp > 0.25f;
   }

   private static Vector3 ResolvePacketColor(int colorType, MetropolisThemeColors colors) => colorType switch
   {
      0 => colors.Primary,
      1 => colors.Secondary,
      2 => colors.Amber,
      3 => colors.Bright,
      _ => colors.Crimson,
   };

   private static List<MistPlumeSpec> BuildMistPlumes()
   {
      var rand = new Mulberry32(44112u);
      var list = new List<MistPlumeSpec>(22)
      {
         new(new Vector3(-66f, 9f, -18f), 38f, "crimson", 0.0f),
         new(new Vector3(0f, 8f, -6f), 34f, "bright", 4.11f),
         new(new Vector3(64f, 8f, -16f), 34f, "secondary", 8.22f),
         new(new Vector3(16f, 10f, -72f), 38f, "fog", 10.96f),
      };

      for(int i = 0; i < 18; i++)
      {
         float angle = rand.NextFloat() * MathF.PI * 2f;
         float dist = 48f + (rand.NextFloat() * 96f);
         list.Add(new MistPlumeSpec(
            new Vector3(MathF.Cos(angle) * dist, 6f + (rand.NextFloat() * 5f), (MathF.Sin(angle) * dist) - 24f),
            26f + (rand.NextFloat() * 18f),
            "fog",
            20f + (i * 2.13f)));
      }

      return list;
   }

   private static Vector3 EvaluateCubicBezier(Vector3 p0, Vector3 p1, Vector3 p2, Vector3 p3, float u)
   {
      float inv = 1f - u;
      float inv2 = inv * inv;
      float u2 = u * u;
      return (inv2 * inv * p0) + (3f * inv2 * u * p1) + (3f * inv * u2 * p2) + (u2 * u * p3);
   }

   private static Vector3 EvaluateCubicBezierTangent(Vector3 p0, Vector3 p1, Vector3 p2, Vector3 p3, float u)
   {
      float inv = 1f - u;
      return (3f * inv * inv * (p1 - p0)) + (6f * inv * u * (p2 - p1)) + (3f * u * u * (p3 - p2));
   }

   private static float Smoothstep(float edge0, float edge1, float x)
   {
      float t = Math.Clamp((x - edge0) / MathF.Max(1e-5f, edge1 - edge0), 0f, 1f);
      return t * t * (3f - (2f * t));
   }

   private static Vector3 NormalizeSafe(Vector3 value, Vector3 fallback)
   {
      float len = value.Length();
      return len > 1e-5f ? value / len : fallback;
   }

   [StructLayout(LayoutKind.Auto)]
   private struct Mulberry32
   {
      private uint _state;

      public Mulberry32(uint seed)
      {
         _state = seed;
      }

      public float NextFloat()
      {
         unchecked
         {
            _state += 0x6D2B79F5u;
            uint t = (_state ^ (_state >> 15)) * (1u | _state);
            t = (t + ((t ^ (t >> 7)) * (61u | t))) ^ t;
            return (t ^ (t >> 14)) / 4294967296.0f;
         }
      }
   }

   private sealed class MeshAccumulator
   {
      private readonly List<MetropolisVertex> _vertices = new(4096);
      private readonly List<uint> _indices = new(8192);

      public void AddQuad(
         Vector3 p0,
         Vector3 p1,
         Vector3 p2,
         Vector3 p3,
         Vector3 normal,
         float u0,
         float v0,
         float u1,
         float v1,
         float bldId,
         float role,
         float towerH,
         float partType)
      {
         uint baseIndex = (uint)_vertices.Count;
         var meta = new Vector4(bldId, role, towerH, partType);
         _vertices.Add(new MetropolisVertex(p0, normal, new Vector2(u0, v0), meta));
         _vertices.Add(new MetropolisVertex(p1, normal, new Vector2(u1, v0), meta));
         _vertices.Add(new MetropolisVertex(p2, normal, new Vector2(u1, v1), meta));
         _vertices.Add(new MetropolisVertex(p3, normal, new Vector2(u0, v1), meta));

         _indices.Add(baseIndex);
         _indices.Add(baseIndex + 1u);
         _indices.Add(baseIndex + 2u);
         _indices.Add(baseIndex);
         _indices.Add(baseIndex + 2u);
         _indices.Add(baseIndex + 3u);
      }

      public void AddBox(
         float cx,
         float y0,
         float cz,
         float w,
         float h,
         float d,
         float bldId,
         float role,
         float towerH,
         float partType,
         float roofType)
      {
         AddTaperedBox(cx, y0, cz, w, d, w, d, h, bldId, role, towerH, partType, roofType);
      }

      public void AddTaperedBox(
         float cx,
         float y0,
         float cz,
         float w0,
         float d0,
         float w1,
         float d1,
         float h,
         float bldId,
         float role,
         float towerH,
         float partType,
         float roofType)
      {
         float hw0 = w0 * 0.5f;
         float hd0 = d0 * 0.5f;
         float hw1 = w1 * 0.5f;
         float hd1 = d1 * 0.5f;
         float y1 = y0 + h;

         Vector3 nF = NormalizeSafe(new Vector3(0f, hd0 - hd1, h), Vector3.UnitZ);
         Vector3 nB = NormalizeSafe(new Vector3(0f, hd0 - hd1, -h), -Vector3.UnitZ);
         Vector3 nR = NormalizeSafe(new Vector3(h, hw0 - hw1, 0f), Vector3.UnitX);
         Vector3 nL = NormalizeSafe(new Vector3(-h, hw0 - hw1, 0f), -Vector3.UnitX);

         AddQuad(new(cx - hw0, y0, cz + hd0), new(cx + hw0, y0, cz + hd0), new(cx + hw1, y1, cz + hd1), new(cx - hw1, y1, cz + hd1), nF, 0f, y0, w0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx + hw0, y0, cz - hd0), new(cx - hw0, y0, cz - hd0), new(cx - hw1, y1, cz - hd1), new(cx + hw1, y1, cz - hd1), nB, 0f, y0, w0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx + hw0, y0, cz + hd0), new(cx + hw0, y0, cz - hd0), new(cx + hw1, y1, cz - hd1), new(cx + hw1, y1, cz + hd1), nR, 0f, y0, d0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx - hw0, y0, cz - hd0), new(cx - hw0, y0, cz + hd0), new(cx - hw1, y1, cz + hd1), new(cx - hw1, y1, cz - hd1), nL, 0f, y0, d0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx - hw1, y1, cz + hd1), new(cx + hw1, y1, cz + hd1), new(cx + hw1, y1, cz - hd1), new(cx - hw1, y1, cz - hd1), Vector3.UnitY, 0f, 0f, w1, d1, bldId, role, towerH, roofType);
      }

      public void AddBeam(Vector3 a, Vector3 b, float r, float bldId, float role, float towerH, float partType)
      {
         Vector3 dir = b - a;
         float len = dir.Length();
         if(len < 1e-4f)
         {
            return;
         }

         Vector3 t = dir / len;
         Vector3 up = MathF.Abs(t.Y) > 0.92f ? Vector3.UnitX : Vector3.UnitY;
         Vector3 u = NormalizeSafe(Vector3.Cross(up, t), Vector3.UnitX) * r;
         Vector3 v = NormalizeSafe(Vector3.Cross(t, u), Vector3.UnitZ) * r;

         Vector3[] ca = [a + u + v, a - u + v, a - u - v, a + u - v];
         Vector3[] cb = [b + u + v, b - u + v, b - u - v, b + u - v];
         Vector3[] ns =
         [
            NormalizeSafe(v, Vector3.UnitZ),
            NormalizeSafe(-u, -Vector3.UnitX),
            NormalizeSafe(-v, -Vector3.UnitZ),
            NormalizeSafe(u, Vector3.UnitX),
         ];

         for(int i = 0; i < 4; i++)
         {
            int j = (i + 1) % 4;
            AddQuad(ca[i], ca[j], cb[j], cb[i], ns[i], 0f, 0f, r * 2f, len, bldId, role, towerH, partType);
         }
      }

      public MetropolisMeshData ToMeshData() => new(_vertices.ToArray(), _indices.ToArray());
   }
}
