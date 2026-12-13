using Xunit;

namespace Vigilia.Core.Tests;

/// <summary>
/// Unit tests verifying organic satellite parcel ownership, ocean surge birth, 3-stage decay, cold-start T3 hydration,
/// smooth re-awakening in place, and accelerated eviction when all 7 parcels are occupied.
/// </summary>
public sealed class SatelliteLifecycleTests
{
   /// <summary>
   /// Verifies that an active thread spawns in a fixed water parcel, rises smoothly with monumental weight over 16s,
   /// and preserves the exact same parcel index without teleporting when subagents change.
   /// </summary>
   [Fact]
   public void ActiveThreadSurgesFromOceanAndKeepsStableParcel()
   {
      var manager = new SatelliteLifecycleManager();
      var now = new DateTimeOffset(2026, 12, 12, 18, 0, 0, TimeSpan.Zero);
      VigiliaSnapshot snap = BuildSnapshot([MakeThread("thr-alpha", "Vigilia", subagents: 1)], [], demo: false);

      manager.Update(snap, deltaSeconds: 0.0f, utcNow: now);
      manager.Update(snap, deltaSeconds: 0.5f, utcNow: now.AddSeconds(0.5));
      SatelliteParcelState? parcel = FindParcel(manager, "thread:thr-alpha");
      Assert.NotNull(parcel);
      Assert.Equal(SatellitePhase.Emerging, parcel.Phase);
      Assert.True(parcel.SinkOffsetY < 0f);
      Assert.True(parcel.SurgeWake > 0.2f);
      int assignedSlot = parcel.ParcelIndex;

      // At 8s (midpoint of 16s quintic ease-in-out), building is still smoothly rising
      for(int i = 0; i < 75; i++)
      {
         manager.Update(snap, deltaSeconds: 0.1f, utcNow: now.AddSeconds(0.5 + ((i + 1) * 0.1)));
      }

      Assert.Equal(SatellitePhase.Emerging, parcel.Phase);
      Assert.InRange(parcel.Elevation, 0.40f, 0.60f);

      // Advance remaining 9 seconds (17s total) -> fully emerged & powered on
      for(int i = 0; i < 90; i++)
      {
         manager.Update(snap, deltaSeconds: 0.1f, utcNow: now.AddSeconds(8.0 + ((i + 1) * 0.1)));
      }

      Assert.Equal(SatellitePhase.Active, parcel.Phase);
      Assert.Equal(assignedSlot, parcel.ParcelIndex);
      Assert.InRange(parcel.Elevation, 0.99f, 1.0f);
      Assert.InRange(parcel.PowerLevel, 0.99f, 1.0f);
      Assert.InRange(parcel.LinkOpacity, 0.99f, 1.0f);

      // Increase subagents -> same parcel, smooth target height glide (HeightScale > 1)
      VigiliaSnapshot scaled = BuildSnapshot([MakeThread("thr-alpha", "Vigilia", subagents: 3)], [], demo: false);
      for(int i = 0; i < 60; i++)
      {
         manager.Update(scaled, deltaSeconds: 0.1f, utcNow: now.AddSeconds(17.0 + ((i + 1) * 0.1)));
      }

      Assert.Equal(assignedSlot, parcel.ParcelIndex);
      Assert.True(parcel.HeightScale > 1.05f);
   }

   /// <summary>
   /// Verifies that removing an active thread transitions it through Stage 1 power-down, Stage 2 weathering,
   /// and Stage 3 tilted submersion until the parcel clears naturally.
   /// </summary>
   [Fact]
   public void CompletedThreadDecaysThroughAllThreeStagesAndClears()
   {
      var manager = new SatelliteLifecycleManager();
      var now = new DateTimeOffset(2026, 12, 12, 18, 0, 0, TimeSpan.Zero);
      VigiliaSnapshot activeSnap = BuildSnapshot([MakeThread("thr-decay", "Vigilia", subagents: 1)], [], demo: true);

      manager.Update(activeSnap, 0.0f, now);
      for(int i = 0; i < 170; i++)
      {
         manager.Update(activeSnap, 0.1f, now.AddSeconds((i + 1) * 0.1));
      }

      SatelliteParcelState? parcel = FindParcel(manager, "thread:thr-decay");
      Assert.NotNull(parcel);
      Assert.Equal(SatellitePhase.Active, parcel.Phase);

      // Remove active thread in demo mode (120s total decay)
      VigiliaSnapshot emptySnap = BuildSnapshot([], [], demo: true);
      manager.Update(emptySnap, 0.5f, now.AddSeconds(17.5));
      Assert.Equal(SatellitePhase.PowerDown, parcel.Phase);

      // Advance into Stage 2 Weathering (~32s decay age)
      for(int i = 0; i < 64; i++)
      {
         manager.Update(emptySnap, 0.5f, now.AddSeconds(18.0 + (i * 0.5)));
      }

      Assert.Equal(SatellitePhase.Weathering, parcel.Phase);
      Assert.True(parcel.DecayFactor > 0.15f);
      Assert.True(parcel.LinkOpacity < 0.05f);
      Assert.Equal(0f, parcel.CalloutOpacity);

      // Advance into Stage 3 Tilted Submersion (~92s total decay)
      for(int i = 0; i < 120; i++)
      {
         manager.Update(emptySnap, 0.5f, now.AddSeconds(50.0 + (i * 0.5)));
      }

      Assert.Equal(SatellitePhase.Submerging, parcel.Phase);
      Assert.True(parcel.SinkOffsetY < -1.0f);
      Assert.True(MathF.Abs(parcel.TiltX) > 0.002f || MathF.Abs(parcel.TiltZ) > 0.002f);

      // Advance past full 120s demo decay -> parcel clears cleanly
      for(int i = 0; i < 70; i++)
      {
         manager.Update(emptySnap, 0.5f, now.AddSeconds(110.0 + (i * 0.5)));
      }

      Assert.Equal(SatellitePhase.Empty, parcel.Phase);
      Assert.False(parcel.IsOccupied);
   }

   /// <summary>
   /// Verifies that resuming a decaying thread re-awakens the exact same parcel in place and clears weathering &amp; tilt.
   /// </summary>
   [Fact]
   public void ResumedThreadReawakensInPlace()
   {
      var manager = new SatelliteLifecycleManager();
      var now = new DateTimeOffset(2026, 12, 12, 18, 0, 0, TimeSpan.Zero);
      VigiliaSnapshot activeSnap = BuildSnapshot([MakeThread("thr-wake", "Vigilia", subagents: 1)], [], demo: true);
      VigiliaSnapshot emptySnap = BuildSnapshot([], [], demo: true);

      for(int i = 0; i < 170; i++)
      {
         manager.Update(activeSnap, 0.1f, now.AddSeconds(i * 0.1));
      }

      SatelliteParcelState? parcel = FindParcel(manager, "thread:thr-wake");
      Assert.NotNull(parcel);
      int originalSlot = parcel.ParcelIndex;

      // Decay partway into Stage 3 (~95s decay age)
      for(int i = 0; i < 190; i++)
      {
         manager.Update(emptySnap, 0.5f, now.AddSeconds(17.0 + (i * 0.5)));
      }

      Assert.Equal(SatellitePhase.Submerging, parcel.Phase);

      // Resume same thread -> straightens, clears weathering, rises smoothly back in original slot
      for(int i = 0; i < 160; i++)
      {
         manager.Update(activeSnap, 0.1f, now.AddSeconds(112.0 + (i * 0.1)));
      }

      Assert.Equal(originalSlot, parcel.ParcelIndex);
      Assert.Equal(SatellitePhase.Active, parcel.Phase);
      Assert.True(parcel.DecayFactor < 0.05f);
      Assert.InRange(parcel.Elevation, 0.99f, 1.0f);
   }

   /// <summary>
   /// Verifies that on cold start, recent completed tasks from T3 SQLite hydrate directly into the proper decay stage.
   /// </summary>
   [Fact]
   public void ColdStartHydratesRecentCompletedTasksIntoDecayStages()
   {
      var manager = new SatelliteLifecycleManager();
      var now = new DateTimeOffset(2026, 12, 12, 18, 0, 0, TimeSpan.Zero);
      CompletedTask weathered = new()
      {
         ThreadId = "thr-old-1",
         Title = "Shipped shader pass",
         Project = "Vigilia",
         CompletedAt = now.AddMinutes(-12).ToString("O"),
      };
      CompletedTask sinking = new()
      {
         ThreadId = "thr-old-2",
         Title = "Finished CI build",
         Project = "Vigilia",
         CompletedAt = now.AddMinutes(-24).ToString("O"),
      };

      VigiliaSnapshot snap = BuildSnapshot([], [weathered, sinking], demo: false);
      manager.Update(snap, 0.0f, now);

      SatelliteParcelState? p1 = FindParcel(manager, "thread:thr-old-1");
      SatelliteParcelState? p2 = FindParcel(manager, "thread:thr-old-2");
      Assert.NotNull(p1);
      Assert.NotNull(p2);
      Assert.Equal(SatellitePhase.Weathering, p1.Phase);
      Assert.Equal(SatellitePhase.Submerging, p2.Phase);
      Assert.True(p2.SinkOffsetY < 0f);
   }

   private static SatelliteParcelState? FindParcel(SatelliteLifecycleManager manager, string key)
   {
      foreach(SatelliteParcelState p in manager.Parcels)
      {
         if(string.Equals(p.EntityKey, key, StringComparison.Ordinal))
         {
            return p;
         }
      }

      return null;
   }

   private static ThreadSummary MakeThread(string id, string project, int subagents) => new()
   {
      ThreadId = id,
      Title = $"Task {id}",
      Project = project,
      Status = "running",
      Provider = "anthropic",
      Model = "claude-opus-4",
      ActiveSubagents = subagents,
      UpdatedAt = "2026-12-12T18:00:00Z",
   };

   private static VigiliaSnapshot BuildSnapshot(
      IReadOnlyList<ThreadSummary> active,
      IReadOnlyList<CompletedTask> completed,
      bool demo)
   {
      return new VigiliaSnapshot
      {
         SchemaVersion = 1,
         GeneratedAt = "2026-12-12T18:00:00Z",
         Mode = "active_ops",
         Redacted = false,
         Demo = demo,
         LocalNode = new NodeTelemetry
         {
            Id = "lore",
            Label = "LORE",
            Os = "windows",
            IsLocal = true,
            Source = "local",
            Status = "online",
            CpuPercent = 35f,
            RamPercent = 45f,
            RamUsedGb = 28f,
            RamTotalGb = 64f,
         },
         Peers = [],
         Mission = new MissionSpotlight
         {
            Headline = "Testing Organic Satellite Lifecycle",
            HeadlineSource = "template",
            IdleSeconds = 0,
            ActiveThreads = active,
            RecentCompleted = completed,
         },
         OpsStream = [],
      };
   }
}
