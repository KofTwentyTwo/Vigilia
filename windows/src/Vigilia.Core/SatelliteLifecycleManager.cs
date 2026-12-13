using System.Globalization;
using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Manages organic, zero-pop birth, active subagent height gliding, re-awakening, 3-stage decay, and smooth parcel eviction
/// across the 7 fixed satellite water parcels surrounding the Metropolis citadels.
/// </summary>
public sealed class SatelliteLifecycleManager
{
   /// <summary>Total fixed satellite water parcels in the outer ring.</summary>
   public const int ParcelCount = 7;

   /// <summary>Duration in seconds for a new pavilion to rise with monumental architectural weight out of the ocean.</summary>
   public const float EmergeDurationSeconds = 16.0f;

   /// <summary>Duration in seconds for an evicted decayed tower to sink smoothly beneath the waves before replacement.</summary>
   public const float EvictSinkDurationSeconds = 12.0f;

   /// <summary>Live power-down duration in seconds (2 minutes).</summary>
   public const float LivePowerDownSeconds = 120.0f;

   /// <summary>Live weathering end mark in seconds (20 minutes).</summary>
   public const float LiveWeatherEndSeconds = 1200.0f;

   /// <summary>Live full decay duration in seconds before complete submersion (30 minutes).</summary>
   public const float LiveTotalDecaySeconds = 1800.0f;

   /// <summary>Live misty link evaporation window in seconds.</summary>
   public const float LiveLinkFadeSeconds = 15.0f;

   /// <summary>Demo Mode power-down duration in seconds (proportional slow cadence).</summary>
   public const float DemoPowerDownSeconds = 12.0f;

   /// <summary>Demo Mode weathering end mark in seconds.</summary>
   public const float DemoWeatherEndSeconds = 75.0f;

   /// <summary>Demo Mode full decay duration in seconds before complete submersion.</summary>
   public const float DemoTotalDecaySeconds = 120.0f;

   /// <summary>Demo Mode misty link evaporation window in seconds.</summary>
   public const float DemoLinkFadeSeconds = 6.0f;

   private const float BaseWorkloadHeight = 24.0f;
   private const float ParcelHeightParityStep = 2.5f;
   private const float BaseLlmHeight = 26.0f;
   private const float SubagentScaleStep = 0.14f;
   private const int MaxSubagentScaleCount = 4;
   private const float HeightScaleSmoothRate = 0.65f;
   private const float ReawakenSmoothRate = 0.45f;
   private const float SubmergedMarginY = 4.5f;
   private const float MinTiltRadians = 0.028f; // ~1.6 deg
   private const float TiltSpanRadians = 0.022f; // up to ~2.85 deg
   private const float TiltAzimuthStep = 1.93f;
   private const float TiltAzimuthOffset = 0.62f;
   private const float PowerDownResidualLight = 0.08f;
   private const float LinkCondenseStartElevation = 0.38f;
   private const float LinkCondenseEndElevation = 0.92f;
   private const float CalloutFadeStartElevation = 0.72f;
   private const float CalloutFadeEndElevation = 0.98f;
   private const float SurgeWakeVelocityGain = 11.0f;
   private const float SurgeWakeDecayRate = 0.9f;
   private const float ActiveLoadFactor = 0.56f;
   private const float LlmLoadFactor = 0.48f;
   private const float WorkloadSpireDelta = 7.0f;
   private const float WorkloadSlotRadius = 5.4f;
   private const float LlmSlotRadius = 5.6f;
   private const int RetiredHistoryCap = 64;
   private const float MaxFrameDtSeconds = 0.5f;
   private const string ThreadKeyPrefix = "thread:";
   private const string LlmServiceKey = "service:llm";

   private readonly SatelliteParcelState[] _parcels;
   private readonly Dictionary<string, string> _retiredCompletions = new(StringComparer.Ordinal);
   private readonly Dictionary<string, SatelliteEntityRequest> _activeRequestMap = new(StringComparer.Ordinal);
   private readonly List<SatelliteEntityRequest> _activeRequestOrder = new(ParcelCount);

   /// <summary>
   /// Initializes a new <see cref="SatelliteLifecycleManager"/> with 7 vacant water parcels.
   /// </summary>
   public SatelliteLifecycleManager()
   {
      _parcels = new SatelliteParcelState[ParcelCount];
      for(int i = 0; i < ParcelCount; i++)
      {
         _parcels[i] = new SatelliteParcelState
         {
            ParcelIndex = i,
            BaseHeight = BaseWorkloadHeight + ((i % 2) * ParcelHeightParityStep),
         };
      }
   }

   /// <summary>
   /// Gets a read-only view of all 7 fixed satellite parcels.
   /// </summary>
   public IReadOnlyList<SatelliteParcelState> Parcels => _parcels;

   /// <summary>
   /// Advances all satellite parcel lifecycles by <paramref name="deltaSeconds"/> and reconciles against <paramref name="snapshot"/>.
   /// </summary>
   /// <param name="snapshot">Latest telemetry snapshot, or <see langword="null"/> when disconnected.</param>
   /// <param name="deltaSeconds">Elapsed frame time in seconds.</param>
   /// <param name="utcNow">Current UTC timestamp used to compute age of hydrated completed runs.</param>
   public void Update(VigiliaSnapshot? snapshot, float deltaSeconds, DateTimeOffset utcNow)
   {
      float dt = Math.Clamp(deltaSeconds, 0f, MaxFrameDtSeconds);
      bool isDemo = snapshot?.Demo ?? false;
      DecayTimings timings = isDemo
         ? new DecayTimings(DemoPowerDownSeconds, DemoWeatherEndSeconds, DemoTotalDecaySeconds, DemoLinkFadeSeconds)
         : new DecayTimings(LivePowerDownSeconds, LiveWeatherEndSeconds, LiveTotalDecaySeconds, LiveLinkFadeSeconds);

      CollectActiveRequests(snapshot);
      ReconcileActiveAndDecayingParcels(timings);
      AssignNewActiveRequests();
      HydrateRecentCompleted(snapshot, utcNow, timings);
      AdvanceParcelKinematics(dt, timings);
   }

   /// <summary>
   /// Appends Metropolis bindings for every currently surfaced, emerging, decaying, or evicting satellite parcel.
   /// </summary>
   /// <param name="destination">Target binding collection to append to.</param>
   /// <param name="redacted">Whether workspace names should be masked.</param>
   public void AppendParcelBindings(ICollection<MetropolisHeroBinding> destination, bool redacted)
   {
      IReadOnlyList<Vector3> anchors = MetropolisSceneBuilder.SatelliteAnchors;
      for(int i = 0; i < _parcels.Length && i < anchors.Count; i++)
      {
         SatelliteParcelState parcel = _parcels[i];
         if(parcel.Phase == SatellitePhase.Empty)
         {
            continue;
         }

         destination.Add(BuildParcelBinding(parcel, anchors[i], redacted));
      }
   }

   /// <summary>
   /// Extracts all currently active threads and optional Local LLM service from <paramref name="snapshot"/>.
   /// </summary>
   private void CollectActiveRequests(VigiliaSnapshot? snapshot)
   {
      _activeRequestMap.Clear();
      _activeRequestOrder.Clear();
      if(snapshot is null)
      {
         return;
      }

      IReadOnlyList<ThreadSummary> threads = snapshot.Mission.ActiveThreads;
      for(int i = 0; i < threads.Count && _activeRequestOrder.Count < ParcelCount; i++)
      {
         ThreadSummary thread = threads[i];
         string rawId = string.IsNullOrWhiteSpace(thread.ThreadId) ? string.Format(CultureInfo.InvariantCulture, "anon-{0}", i) : thread.ThreadId;
         string key = string.Concat(ThreadKeyPrefix, rawId);
         if(_activeRequestMap.ContainsKey(key))
         {
            continue;
         }

         string project = string.IsNullOrWhiteSpace(thread.Project) ? "TASK" : thread.Project.ToUpperInvariant();
         string status = string.Equals(thread.Status, "running", StringComparison.OrdinalIgnoreCase) ? "ACTIVE" : "QUEUED";
         var req = new SatelliteEntityRequest(key, project, status, Math.Max(0, thread.ActiveSubagents), IsService: false);
         _activeRequestMap[key] = req;
         _activeRequestOrder.Add(req);
      }

      if(string.Equals(snapshot.Mission.HeadlineSource, "llm", StringComparison.OrdinalIgnoreCase) && _activeRequestOrder.Count < ParcelCount)
      {
         var llmReq = new SatelliteEntityRequest(LlmServiceKey, "LOCAL LLM", "DIGEST ENGINE", 0, IsService: true);
         _activeRequestMap[LlmServiceKey] = llmReq;
         _activeRequestOrder.Add(llmReq);
      }
   }

   /// <summary>
   /// Re-awakens or updates parcels whose entities are active, and transitions finished parcels into decay.
   /// </summary>
   private void ReconcileActiveAndDecayingParcels(DecayTimings timings)
   {
      for(int i = 0; i < _parcels.Length; i++)
      {
         SatelliteParcelState parcel = _parcels[i];
         if(parcel.Phase == SatellitePhase.Empty)
         {
            continue;
         }

         if(parcel.Phase == SatellitePhase.Evicting)
         {
            if(parcel.PendingReplacement is not null && !_activeRequestMap.ContainsKey(parcel.PendingReplacement.EntityKey))
            {
               parcel.PendingReplacement = null;
            }

            continue;
         }

         if(_activeRequestMap.TryGetValue(parcel.EntityKey, out SatelliteEntityRequest? activeReq))
         {
            parcel.ProjectName = activeReq.ProjectName;
            parcel.StatusText = activeReq.StatusText;
            parcel.ActiveSubagents = activeReq.ActiveSubagents;
            parcel.TargetHeightScale = ComputeTargetHeightScale(activeReq.ActiveSubagents, activeReq.IsService);
            parcel.DecayAgeSeconds = 0f;
            parcel.CompletedAtStamp = null;

            if(parcel.Phase is SatellitePhase.PowerDown or SatellitePhase.Weathering or SatellitePhase.Submerging)
            {
               parcel.Phase = SatellitePhase.Active;
            }
         }
         else if(parcel.Phase is SatellitePhase.Emerging or SatellitePhase.Active)
         {
            parcel.Phase = SatellitePhase.PowerDown;
            parcel.DecayAgeSeconds = 0f;
            if(parcel.Elevation < 0.05f)
            {
               parcel.DecayAgeSeconds = timings.TotalDecaySeconds;
            }
         }
      }
   }

   /// <summary>
   /// Places newly arrived active threads/services into vacant parcels or initiates smooth eviction on the oldest decaying parcel.
   /// </summary>
   private void AssignNewActiveRequests()
   {
      for(int r = 0; r < _activeRequestOrder.Count; r++)
      {
         SatelliteEntityRequest req = _activeRequestOrder[r];
         if(FindParcelByEntityKey(req.EntityKey) is not null)
         {
            continue;
         }

         SatelliteParcelState? emptyParcel = FindFirstEmptyParcel();
         if(emptyParcel is not null)
         {
            StartEmergingParcel(emptyParcel, req);
            continue;
         }

         SatelliteParcelState? victim = FindOldestDecayingParcel();
         if(victim is not null)
         {
            victim.Phase = SatellitePhase.Evicting;
            victim.PendingReplacement = req;
            victim.LinkOpacity = 0f;
            victim.CalloutOpacity = 0f;
         }
      }
   }

   /// <summary>
   /// Hydrates recently completed threads from T3 SQLite timestamps so cold launches show mid-decay towers immediately.
   /// </summary>
   private void HydrateRecentCompleted(VigiliaSnapshot? snapshot, DateTimeOffset utcNow, DecayTimings timings)
   {
      if(snapshot is null)
      {
         return;
      }

      IReadOnlyList<CompletedTask> completed = snapshot.Mission.RecentCompleted;
      for(int i = 0; i < completed.Count; i++)
      {
         CompletedTask task = completed[i];
         if(!TryParseCompletedAgeSeconds(task.CompletedAt, utcNow, out float ageSeconds))
         {
            continue;
         }

         if(ageSeconds < 0f || ageSeconds >= timings.TotalDecaySeconds)
         {
            continue;
         }

         string rawId = !string.IsNullOrWhiteSpace(task.ThreadId) ? task.ThreadId : task.Title;
         string key = string.Concat(ThreadKeyPrefix, rawId);
         if(_activeRequestMap.ContainsKey(key) || FindParcelByEntityKey(key) is not null)
         {
            continue;
         }

         if(_retiredCompletions.TryGetValue(key, out string? retiredStamp) && string.Equals(retiredStamp, task.CompletedAt, StringComparison.Ordinal))
         {
            continue;
         }

         SatelliteParcelState? emptyParcel = FindFirstEmptyParcel();
         if(emptyParcel is null)
         {
            break;
         }

         HydrateParcelAtDecayAge(emptyParcel, key, task, ageSeconds, timings);
      }
   }

   /// <summary>
   /// Advances elevation, height glide, power level, weathering, settling tilt, wake foam, and opacity for all parcels.
   /// </summary>
   private void AdvanceParcelKinematics(float dt, DecayTimings timings)
   {
      for(int i = 0; i < _parcels.Length; i++)
      {
         SatelliteParcelState parcel = _parcels[i];
         if(parcel.Phase == SatellitePhase.Empty)
         {
            continue;
         }

         float prevElevation = parcel.Elevation;
         float scaleAlpha = dt > 0f ? 1f - MathF.Exp(-dt * HeightScaleSmoothRate) : 0f;
         parcel.HeightScale += (parcel.TargetHeightScale - parcel.HeightScale) * scaleAlpha;

         switch(parcel.Phase)
         {
            case SatellitePhase.Emerging:
               StepEmerging(parcel, dt);
               break;
            case SatellitePhase.Active:
               StepActiveOrReawakening(parcel, dt);
               break;
            case SatellitePhase.PowerDown:
            case SatellitePhase.Weathering:
            case SatellitePhase.Submerging:
               StepDecaying(parcel, dt, timings);
               break;
            case SatellitePhase.Evicting:
               StepEvicting(parcel, dt);
               break;
         }

         if(parcel.Phase == SatellitePhase.Empty)
         {
            continue;
         }

         UpdateDerivedKinematics(parcel, prevElevation, dt);
      }
   }

   /// <summary>
   /// Advances a newly born parcel through its monumental 16s quintic ease-in-out ocean emergence curve.
   /// </summary>
   private static void StepEmerging(SatelliteParcelState parcel, float dt)
   {
      parcel.EmergeElapsedSeconds += dt;
      float t = Math.Clamp(parcel.EmergeElapsedSeconds / EmergeDurationSeconds, 0f, 1f);
      parcel.Elevation = t * t * t * ((t * ((6f * t) - 15f)) + 10f);
      parcel.PowerLevel = SmoothStep(0.14f, 0.96f, t);
      parcel.DecayFactor = 0f;
      parcel.TiltX = 0f;
      parcel.TiltZ = 0f;
      parcel.LinkOpacity = SmoothStep(LinkCondenseStartElevation, LinkCondenseEndElevation, parcel.Elevation);
      parcel.CalloutOpacity = SmoothStep(CalloutFadeStartElevation, CalloutFadeEndElevation, parcel.Elevation);

      if(t >= 1f)
      {
         parcel.Phase = SatellitePhase.Active;
         parcel.Elevation = 1f;
         parcel.PowerLevel = 1f;
         parcel.LinkOpacity = 1f;
         parcel.CalloutOpacity = 1f;
      }
   }

   /// <summary>
   /// Smoothly straightens, clears weathering, powers back on, and lifts a re-awakening or active parcel to full height.
   /// </summary>
   private static void StepActiveOrReawakening(SatelliteParcelState parcel, float dt)
   {
      float alpha = dt > 0f ? 1f - MathF.Exp(-dt * ReawakenSmoothRate) : 1f;
      parcel.Elevation += (1f - parcel.Elevation) * alpha;
      parcel.PowerLevel += (1f - parcel.PowerLevel) * alpha;
      parcel.DecayFactor += (0f - parcel.DecayFactor) * alpha;
      parcel.TiltX += (0f - parcel.TiltX) * alpha;
      parcel.TiltZ += (0f - parcel.TiltZ) * alpha;
      parcel.LinkOpacity += (1f - parcel.LinkOpacity) * alpha;
      parcel.CalloutOpacity += (1f - parcel.CalloutOpacity) * alpha;
   }

   /// <summary>
   /// Advances a finished parcel through Power-Down, Weathering/Erosion, and Tilted Submersion until vacant.
   /// </summary>
   private void StepDecaying(SatelliteParcelState parcel, float dt, DecayTimings timings)
   {
      parcel.DecayAgeSeconds += dt;
      ApplyDecayCurve(parcel, timings);

      if(parcel.DecayAgeSeconds >= timings.TotalDecaySeconds || parcel.Elevation <= 0.001f)
      {
         RecordRetiredCompletion(parcel);
         ResetParcelToEmpty(parcel);
      }
   }

   /// <summary>
   /// Accelerates an evicted decayed tower into a smooth ~3s sink, then triggers the queued replacement's ocean surge.
   /// </summary>
   private void StepEvicting(SatelliteParcelState parcel, float dt)
   {
      float step = dt / EvictSinkDurationSeconds;
      parcel.Elevation = MathF.Max(0f, parcel.Elevation - step);
      parcel.PowerLevel = MathF.Max(0f, parcel.PowerLevel - (step * 2f));
      parcel.LinkOpacity = 0f;
      parcel.CalloutOpacity = 0f;

      if(parcel.Elevation <= 0.001f)
      {
         SatelliteEntityRequest? nextReq = parcel.PendingReplacement;
         RecordRetiredCompletion(parcel);
         ResetParcelToEmpty(parcel);
         if(nextReq is not null)
         {
            StartEmergingParcel(parcel, nextReq);
         }
      }
   }

   /// <summary>
   /// Maps a parcel's <see cref="SatelliteParcelState.DecayAgeSeconds"/> deterministically onto phase, power, weathering, tilt, and elevation.
   /// </summary>
   private static void ApplyDecayCurve(SatelliteParcelState parcel, DecayTimings timings)
   {
      float age = MathF.Max(0f, parcel.DecayAgeSeconds);
      parcel.LinkOpacity = 1f - SmoothStep(0f, timings.LinkFadeSeconds, age);

      if(age < timings.PowerDownSeconds)
      {
         parcel.Phase = SatellitePhase.PowerDown;
         float p = age / timings.PowerDownSeconds;
         parcel.Elevation = 1f;
         parcel.PowerLevel = 1f - ((1f - PowerDownResidualLight) * SmoothStep(0f, 1f, p));
         parcel.DecayFactor = 0.12f * p;
         parcel.TiltX = 0f;
         parcel.TiltZ = 0f;
         parcel.CalloutOpacity = (1f - SmoothStep(0.35f, 1.0f, p)) * 0.72f;
         return;
      }

      parcel.CalloutOpacity = 0f;
      if(age < timings.WeatherEndSeconds)
      {
         parcel.Phase = SatellitePhase.Weathering;
         float w = (age - timings.PowerDownSeconds) / MathF.Max(1f, timings.WeatherEndSeconds - timings.PowerDownSeconds);
         parcel.Elevation = 1f;
         parcel.PowerLevel = PowerDownResidualLight * (1f - SmoothStep(0f, 0.45f, w));
         parcel.DecayFactor = 0.12f + (0.88f * SmoothStep(0f, 1f, w));
         ApplyDeterministicTilt(parcel, SmoothStep(0.75f, 1.0f, w) * 0.25f);
         return;
      }

      parcel.Phase = SatellitePhase.Submerging;
      float s = Math.Clamp((age - timings.WeatherEndSeconds) / MathF.Max(1f, timings.TotalDecaySeconds - timings.WeatherEndSeconds), 0f, 1f);
      parcel.PowerLevel = 0f;
      parcel.DecayFactor = 1f;
      parcel.Elevation = 1f - SmoothStep(0f, 1f, s);
      ApplyDeterministicTilt(parcel, 0.25f + (0.75f * SmoothStep(0f, 0.75f, s)));
   }

   /// <summary>
   /// Computes world-space <see cref="SatelliteParcelState.SinkOffsetY"/> and dynamic <see cref="SatelliteParcelState.SurgeWake"/> from elevation velocity.
   /// </summary>
   private static void UpdateDerivedKinematics(SatelliteParcelState parcel, float prevElevation, float dt)
   {
      float fullHeight = (parcel.BaseHeight * parcel.HeightScale) + SubmergedMarginY;
      parcel.SinkOffsetY = -(1f - parcel.Elevation) * fullHeight;

      if(dt > 1e-4f)
      {
         float velocity = MathF.Abs(parcel.Elevation - prevElevation) / dt;
         float motionBoil = parcel.Phase is SatellitePhase.Emerging or SatellitePhase.Submerging or SatellitePhase.Evicting
            ? 0.28f + (MathF.Sin(parcel.Elevation * MathF.PI) * 0.58f)
            : 0f;
         float targetWake = Math.Clamp(MathF.Max(velocity * SurgeWakeVelocityGain, motionBoil), 0f, 1f);
         if(targetWake > parcel.SurgeWake)
         {
            parcel.SurgeWake = targetWake;
         }
         else
         {
            parcel.SurgeWake = MathF.Max(motionBoil, parcel.SurgeWake - (dt * SurgeWakeDecayRate));
         }
      }
      else if(parcel.Phase is SatellitePhase.Emerging or SatellitePhase.Submerging or SatellitePhase.Evicting)
      {
         parcel.SurgeWake = 0.28f + (MathF.Sin(parcel.Elevation * MathF.PI) * 0.58f);
      }
   }

   /// <summary>
   /// Computes deterministic small-angle settling tilt components along X and Z for a sinking parcel.
   /// </summary>
   private static void ApplyDeterministicTilt(SatelliteParcelState parcel, float tiltProgress)
   {
      float maxAngle = MinTiltRadians + (((parcel.ParcelIndex * 37) % 10) / 10f * TiltSpanRadians);
      float azimuth = (parcel.ParcelIndex * TiltAzimuthStep) + TiltAzimuthOffset;
      float angle = maxAngle * Math.Clamp(tiltProgress, 0f, 1f);
      parcel.TiltX = MathF.Cos(azimuth) * angle;
      parcel.TiltZ = MathF.Sin(azimuth) * angle;
   }

   /// <summary>
   /// Initializes a vacant parcel for ocean surge emergence of <paramref name="req"/>.
   /// </summary>
   private static void StartEmergingParcel(SatelliteParcelState parcel, SatelliteEntityRequest req)
   {
      parcel.EntityKey = req.EntityKey;
      parcel.ProjectName = req.ProjectName;
      parcel.StatusText = req.StatusText;
      parcel.ActiveSubagents = req.ActiveSubagents;
      parcel.IsService = req.IsService;
      parcel.BaseHeight = req.IsService ? BaseLlmHeight : BaseWorkloadHeight + ((parcel.ParcelIndex % 2) * ParcelHeightParityStep);
      parcel.TargetHeightScale = ComputeTargetHeightScale(req.ActiveSubagents, req.IsService);
      parcel.HeightScale = parcel.TargetHeightScale;
      parcel.Phase = SatellitePhase.Emerging;
      parcel.Elevation = 0f;
      parcel.PowerLevel = 0f;
      parcel.DecayFactor = 0f;
      parcel.SurgeWake = 0.85f;
      parcel.TiltX = 0f;
      parcel.TiltZ = 0f;
      parcel.LinkOpacity = 0f;
      parcel.CalloutOpacity = 0f;
      parcel.EmergeElapsedSeconds = 0f;
      parcel.DecayAgeSeconds = 0f;
      parcel.CompletedAtStamp = null;
      parcel.PendingReplacement = null;
      parcel.SinkOffsetY = -((parcel.BaseHeight * parcel.HeightScale) + SubmergedMarginY);
   }

   /// <summary>
   /// Hydrates a vacant parcel directly into its mid-decay visual state matching <paramref name="ageSeconds"/>.
   /// </summary>
   private static void HydrateParcelAtDecayAge(
      SatelliteParcelState parcel,
      string entityKey,
      CompletedTask task,
      float ageSeconds,
      DecayTimings timings)
   {
      parcel.EntityKey = entityKey;
      parcel.ProjectName = string.IsNullOrWhiteSpace(task.Project) ? "TASK" : task.Project.ToUpperInvariant();
      parcel.StatusText = "DONE";
      parcel.ActiveSubagents = 0;
      parcel.IsService = false;
      parcel.BaseHeight = BaseWorkloadHeight + ((parcel.ParcelIndex % 2) * ParcelHeightParityStep);
      parcel.TargetHeightScale = 1f;
      parcel.HeightScale = 1f;
      parcel.DecayAgeSeconds = ageSeconds;
      parcel.CompletedAtStamp = task.CompletedAt;
      parcel.PendingReplacement = null;
      ApplyDecayCurve(parcel, timings);
      float fullHeight = (parcel.BaseHeight * parcel.HeightScale) + SubmergedMarginY;
      parcel.SinkOffsetY = -(1f - parcel.Elevation) * fullHeight;
      parcel.SurgeWake = parcel.Phase == SatellitePhase.Submerging ? MathF.Sin(parcel.Elevation * MathF.PI) * 0.65f : 0f;
   }

   /// <summary>
   /// Builds a <see cref="MetropolisHeroBinding"/> snapshot carrying this parcel's live GPU and HUD lifecycle parameters.
   /// </summary>
   private static MetropolisHeroBinding BuildParcelBinding(SatelliteParcelState parcel, Vector3 anchorPos, bool redacted)
   {
      int slotId = MetropolisSceneBuilder.WorkloadSlotIdBase + parcel.ParcelIndex;
      string redactedName = parcel.IsService
         ? "SVC-LLM"
         : string.Format(CultureInfo.InvariantCulture, "WORK-{0:D2}", parcel.ParcelIndex + 1);
      string tone = parcel.IsService ? "amber" : "accent";
      var slot = new MetropolisHeroSlot(
         slotId,
         RoleId: 0f,
         anchorPos,
         parcel.BaseHeight,
         parcel.BaseHeight + WorkloadSpireDelta,
         parcel.IsService ? LlmSlotRadius : WorkloadSlotRadius,
         tone,
         redactedName);

      string label = redacted ? redactedName : parcel.ProjectName;
      string metrics = FormatParcelMetrics(parcel);
      float loadFactor = parcel.IsService ? LlmLoadFactor : ActiveLoadFactor * parcel.PowerLevel;
      string entityKind = parcel.IsService ? "service" : "workload";

      return new MetropolisHeroBinding(
         slot,
         label,
         metrics,
         tone,
         loadFactor,
         IsBottlenecked: false,
         IsOffline: false,
         parcel.ActiveSubagents,
         entityKind,
         SatelliteParcelIndex: parcel.ParcelIndex,
         LifecycleElevation: parcel.Elevation,
         PowerLevel: parcel.PowerLevel,
         DecayFactor: parcel.DecayFactor,
         HeightScale: parcel.HeightScale,
         SurgeWake: parcel.SurgeWake,
         TiltX: parcel.TiltX,
         TiltZ: parcel.TiltZ,
         SinkOffsetY: parcel.SinkOffsetY,
         LinkOpacity: parcel.LinkOpacity,
         CalloutOpacity: parcel.CalloutOpacity);
   }

   /// <summary>
   /// Formats the floating 3D callout metrics line reflecting active subagents or recent completion age.
   /// </summary>
   private static string FormatParcelMetrics(SatelliteParcelState parcel)
   {
      if(parcel.Phase is SatellitePhase.PowerDown or SatellitePhase.Weathering or SatellitePhase.Submerging or SatellitePhase.Evicting)
      {
         int mins = Math.Max(1, (int)MathF.Ceiling(parcel.DecayAgeSeconds / 60f));
         return string.Format(CultureInfo.InvariantCulture, "DONE · {0}M", mins);
      }

      if(parcel.IsService)
      {
         return "DIGEST ENGINE";
      }

      return parcel.ActiveSubagents > 0
         ? string.Format(CultureInfo.InvariantCulture, "{0} SUB · {1}", parcel.ActiveSubagents, parcel.StatusText)
         : parcel.StatusText;
   }

   /// <summary>
   /// Computes the target smooth height multiplier for a satellite parcel from its active subagent count.
   /// </summary>
   private static float ComputeTargetHeightScale(int subagents, bool isService)
   {
      if(isService)
      {
         return 1f;
      }

      int clamped = Math.Clamp(subagents, 0, MaxSubagentScaleCount);
      return 1f + (clamped * SubagentScaleStep);
   }

   /// <summary>
   /// Finds an occupied or pending parcel matching <paramref name="entityKey"/>.
   /// </summary>
   private SatelliteParcelState? FindParcelByEntityKey(string entityKey)
   {
      for(int i = 0; i < _parcels.Length; i++)
      {
         SatelliteParcelState p = _parcels[i];
         if(p.Phase != SatellitePhase.Empty && string.Equals(p.EntityKey, entityKey, StringComparison.Ordinal))
         {
            return p;
         }

         if(p.PendingReplacement is not null && string.Equals(p.PendingReplacement.EntityKey, entityKey, StringComparison.Ordinal))
         {
            return p;
         }
      }

      return null;
   }

   /// <summary>
   /// Returns the first vacant water parcel, or <see langword="null"/> if all 7 parcels are occupied.
   /// </summary>
   private SatelliteParcelState? FindFirstEmptyParcel()
   {
      for(int i = 0; i < _parcels.Length; i++)
      {
         if(_parcels[i].Phase == SatellitePhase.Empty)
         {
            return _parcels[i];
         }
      }

      return null;
   }

   /// <summary>
   /// Finds the oldest decaying parcel eligible for smooth eviction when all parcels are full.
   /// </summary>
   private SatelliteParcelState? FindOldestDecayingParcel()
   {
      SatelliteParcelState? oldest = null;
      for(int i = 0; i < _parcels.Length; i++)
      {
         SatelliteParcelState p = _parcels[i];
         if(p.Phase is SatellitePhase.PowerDown or SatellitePhase.Weathering or SatellitePhase.Submerging)
         {
            if(oldest is null || p.DecayAgeSeconds > oldest.DecayAgeSeconds)
            {
               oldest = p;
            }
         }
      }

      return oldest;
   }

   /// <summary>
   /// Records a retired completion timestamp so a submerged ruin is not immediately re-hydrated from stale snapshot history.
   /// </summary>
   private void RecordRetiredCompletion(SatelliteParcelState parcel)
   {
      if(string.IsNullOrEmpty(parcel.EntityKey) || string.IsNullOrEmpty(parcel.CompletedAtStamp))
      {
         return;
      }

      if(_retiredCompletions.Count >= RetiredHistoryCap)
      {
         _retiredCompletions.Clear();
      }

      _retiredCompletions[parcel.EntityKey] = parcel.CompletedAtStamp;
   }

   /// <summary>
   /// Resets a parcel back to the vacant open-ocean state.
   /// </summary>
   private static void ResetParcelToEmpty(SatelliteParcelState parcel)
   {
      parcel.EntityKey = string.Empty;
      parcel.ProjectName = string.Empty;
      parcel.StatusText = "ACTIVE";
      parcel.ActiveSubagents = 0;
      parcel.IsService = false;
      parcel.Phase = SatellitePhase.Empty;
      parcel.Elevation = 0f;
      parcel.PowerLevel = 0f;
      parcel.DecayFactor = 0f;
      parcel.HeightScale = 1f;
      parcel.TargetHeightScale = 1f;
      parcel.SurgeWake = 0f;
      parcel.TiltX = 0f;
      parcel.TiltZ = 0f;
      parcel.SinkOffsetY = 0f;
      parcel.LinkOpacity = 0f;
      parcel.CalloutOpacity = 0f;
      parcel.EmergeElapsedSeconds = 0f;
      parcel.DecayAgeSeconds = 0f;
      parcel.CompletedAtStamp = null;
      parcel.PendingReplacement = null;
   }

   /// <summary>
   /// Parses an RFC 3339 completion timestamp and returns elapsed seconds relative to <paramref name="utcNow"/>.
   /// </summary>
   private static bool TryParseCompletedAgeSeconds(string? timestamp, DateTimeOffset utcNow, out float ageSeconds)
   {
      ageSeconds = 0f;
      if(string.IsNullOrWhiteSpace(timestamp))
      {
         return false;
      }

      if(!DateTimeOffset.TryParse(timestamp, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal, out DateTimeOffset parsed))
      {
         return false;
      }

      ageSeconds = (float)(utcNow - parsed).TotalSeconds;
      return true;
   }

   /// <summary>
   /// Evaluates a standard cubic Hermite smoothstep between <paramref name="edge0"/> and <paramref name="edge1"/>.
   /// </summary>
   private static float SmoothStep(float edge0, float edge1, float x)
   {
      float span = edge1 - edge0;
      if(MathF.Abs(span) < 1e-5f)
      {
         return x >= edge1 ? 1f : 0f;
      }

      float t = Math.Clamp((x - edge0) / span, 0f, 1f);
      return t * t * (3f - (2f * t));
   }

   /// <summary>
   /// Holds live or accelerated demo decay phase timing thresholds.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct DecayTimings(
      float PowerDownSeconds,
      float WeatherEndSeconds,
      float TotalDecaySeconds,
      float LinkFadeSeconds);
}
