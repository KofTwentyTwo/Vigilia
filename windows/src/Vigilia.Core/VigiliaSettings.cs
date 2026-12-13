using System.Text.Json;

namespace Vigilia.Core;

/// <summary>
/// Persisted user configuration for the Vigilia screen saver and telemetry client.
/// </summary>
public sealed record VigiliaSettings
{
   /// <summary>Canonical config value for <see cref="HudDensityPreset.MissionControl"/>.</summary>
   public const string MissionControlDensityId = "mission_control";

   /// <summary>Canonical config value for <see cref="HudDensityPreset.Compact"/>.</summary>
   public const string CompactDensityId = "compact";

   /// <summary>Canonical config value for <see cref="HudDensityPreset.Cinematic"/>.</summary>
   public const string CinematicDensityId = "cinematic";

   /// <summary>Canonical config value for <see cref="HudDensityPreset.Pure3D"/>.</summary>
   public const string Pure3DDensityId = "pure_3d";

   /// <summary>Canonical config value for <see cref="MetropolisCameraMode.Flythrough"/>.</summary>
   public const string FlythroughCameraId = "flythrough";

   /// <summary>Canonical config value for <see cref="MetropolisCameraMode.GrandAerial"/>.</summary>
   public const string GrandAerialCameraId = "aerial";

   /// <summary>Canonical config value for <see cref="MetropolisCameraMode.CanyonDive"/>.</summary>
   public const string CanyonDiveCameraId = "canyon";

   /// <summary>Canonical config value for <see cref="MetropolisCameraMode.AerialSlowDrift"/>.</summary>
   public const string AerialDriftCameraId = "aerial_drift";

   /// <summary>Canonical config value for <see cref="MetropolisCameraMode.CoastalApproach"/>.</summary>
   public const string CoastalApproachCameraId = "coastal_approach";

   /// <summary>Canonical config value for <see cref="MetropolisCameraMode.AutoShowcase"/>.</summary>
   public const string AutoShowcaseCameraId = "auto_showcase";

   /// <summary>Minimum allowed camera speed multiplier.</summary>
   public const float MinCameraSpeed = 0.25f;

   /// <summary>Default camera speed multiplier.</summary>
   public const float DefaultCameraSpeed = 1.0f;

   /// <summary>Maximum allowed camera speed multiplier.</summary>
   public const float MaxCameraSpeed = 2.5f;

   private const int DefaultTargetFps = 60;
   private const int LowFpsThreshold = 35;
   private const int LowNormalizedFps = 30;
   private const int HighNormalizedFps = 60;

   private static readonly JsonSerializerOptions s_options = new()
   {
      WriteIndented = true,
      PropertyNameCaseInsensitive = true,
   };

   /// <summary>
   /// Gets the identifier of the active cyberdeck color palette.
   /// </summary>
   public string PaletteId { get; init; } = CyberdeckPalette.GibsonCobalt.Id;

   /// <summary>
   /// Gets the configured HUD telemetry density preset identifier (<c>mission_control</c>, <c>compact</c>, <c>cinematic</c>, or <c>pure_3d</c>).
   /// </summary>
   public string HudDensity { get; init; } = MissionControlDensityId;

   /// <summary>
   /// Gets a value indicating whether floating 3D hero building telemetry callouts are displayed.
   /// </summary>
   public bool ShowBuildingCallouts { get; init; } = true;

   /// <summary>
   /// Gets a value indicating whether the per-display live FPS and HDR/SDR readout is displayed in the top-right corner.
   /// </summary>
   public bool ShowFpsCounter { get; init; }

   /// <summary>
   /// Gets a value indicating whether the bright cloud-veiled Internet Moon and skyward optical uplink wisps are rendered.
   /// </summary>
   public bool ShowInternetMoon { get; init; } = true;

   /// <summary>
   /// Gets a value indicating whether sensitive project and task details should be redacted.
   /// </summary>
   public bool RedactedMode { get; init; }

   /// <summary>
   /// Gets the multi-monitor rendering mode (<c>role_aware</c> or <c>mirror</c>).
   /// </summary>
   public string MultiMonitorMode { get; init; } = "role_aware";

   /// <summary>
   /// Gets the base HTTP URL of the local Vigilia telemetry daemon.
   /// </summary>
   public string DaemonUrl { get; init; } = "http://127.0.0.1:19773";

   /// <summary>
   /// Gets the requested frame rate cap for screen saver rendering.
   /// </summary>
   public int TargetFps { get; init; } = DefaultTargetFps;

   /// <summary>
   /// Gets a value indicating whether deterministic demo telemetry should be used instead of live SSE data.
   /// </summary>
   public bool DemoMode { get; init; }

   /// <summary>
   /// Gets the persisted camera fly-around style identifier (<c>flythrough</c>, <c>aerial</c>, <c>canyon</c>,
   /// <c>aerial_drift</c>, <c>coastal_approach</c>, or <c>auto_showcase</c>).
   /// </summary>
   public string CameraStyle { get; init; } = FlythroughCameraId;

   /// <summary>
   /// Gets the persisted camera motion speed multiplier in <c>[0.25, 2.5]</c>.
   /// </summary>
   public float CameraSpeed { get; init; } = DefaultCameraSpeed;

   /// <summary>
   /// Gets the parsed <see cref="HudDensityPreset"/> resolved from <see cref="HudDensity"/>.
   /// </summary>
   public HudDensityPreset ResolvedHudDensity => ParseHudDensity(HudDensity);

   /// <summary>
   /// Gets the parsed <see cref="MetropolisCameraMode"/> resolved from <see cref="CameraStyle"/>.
   /// </summary>
   public MetropolisCameraMode ResolvedCameraMode => ParseCameraStyle(CameraStyle);

   /// <summary>
   /// Gets the clamped camera speed multiplier safe for monotonic camera clock integration.
   /// </summary>
   public float NormalizedCameraSpeed => SanitizeCameraSpeed(CameraSpeed);

   /// <summary>
   /// Gets a value indicating whether multi-monitor rendering mirrors the primary view on all screens.
   /// </summary>
   public bool IsMirrorMode => string.Equals(MultiMonitorMode, "mirror", StringComparison.OrdinalIgnoreCase);

   /// <summary>
   /// Gets the effective frame rate bucket normalized to either 30 FPS or 60 FPS (Native VSync).
   /// </summary>
   public int NormalizedFps => TargetFps <= LowFpsThreshold ? LowNormalizedFps : HighNormalizedFps;

   /// <summary>
   /// Parses a persisted HUD density identifier into a <see cref="HudDensityPreset"/>, defaulting to <see cref="HudDensityPreset.MissionControl"/>.
   /// </summary>
   public static HudDensityPreset ParseHudDensity(string? raw)
   {
      if(string.IsNullOrWhiteSpace(raw))
      {
         return HudDensityPreset.MissionControl;
      }

      return raw.Trim().ToLowerInvariant() switch
      {
         CompactDensityId => HudDensityPreset.Compact,
         CinematicDensityId => HudDensityPreset.Cinematic,
         Pure3DDensityId => HudDensityPreset.Pure3D,
         _ => HudDensityPreset.MissionControl,
      };
   }

   /// <summary>
   /// Converts a <see cref="HudDensityPreset"/> into its canonical persisted configuration string.
   /// </summary>
   public static string ToConfigValue(HudDensityPreset preset)
   {
      return preset switch
      {
         HudDensityPreset.Compact => CompactDensityId,
         HudDensityPreset.Cinematic => CinematicDensityId,
         HudDensityPreset.Pure3D => Pure3DDensityId,
         _ => MissionControlDensityId,
      };
   }

   /// <summary>
   /// Advances a <see cref="HudDensityPreset"/> to the next mode in the interactive <c>H</c> hotkey cycle.
   /// </summary>
   public static HudDensityPreset NextHudDensity(HudDensityPreset preset)
   {
      return preset switch
      {
         HudDensityPreset.MissionControl => HudDensityPreset.Compact,
         HudDensityPreset.Compact => HudDensityPreset.Cinematic,
         HudDensityPreset.Cinematic => HudDensityPreset.Pure3D,
         _ => HudDensityPreset.MissionControl,
      };
   }

   /// <summary>
   /// Returns a short uppercase tag describing <paramref name="preset"/> for the interactive windowed hotkey legend.
   /// </summary>
   public static string FormatHudDensityTag(HudDensityPreset preset)
   {
      return preset switch
      {
         HudDensityPreset.Compact => "COMPACT",
         HudDensityPreset.Cinematic => "CINEMATIC",
         HudDensityPreset.Pure3D => "PURE 3D",
         _ => "MISSION",
      };
   }

   /// <summary>
   /// Parses a persisted camera style identifier into a <see cref="MetropolisCameraMode"/>, defaulting to <see cref="MetropolisCameraMode.Flythrough"/>.
   /// </summary>
   public static MetropolisCameraMode ParseCameraStyle(string? raw)
   {
      if(string.IsNullOrWhiteSpace(raw))
      {
         return MetropolisCameraMode.Flythrough;
      }

      return raw.Trim().ToLowerInvariant() switch
      {
         GrandAerialCameraId or "grandaerial" => MetropolisCameraMode.GrandAerial,
         CanyonDiveCameraId or "canyondive" => MetropolisCameraMode.CanyonDive,
         AerialDriftCameraId or "aerialslowdrift" or "drift" => MetropolisCameraMode.AerialSlowDrift,
         CoastalApproachCameraId or "coastalapproach" or "coastal" => MetropolisCameraMode.CoastalApproach,
         AutoShowcaseCameraId or "autoshowcase" or "showcase" or "auto" => MetropolisCameraMode.AutoShowcase,
         _ => MetropolisCameraMode.Flythrough,
      };
   }

   /// <summary>
   /// Converts a <see cref="MetropolisCameraMode"/> into its canonical persisted configuration string.
   /// </summary>
   public static string ToConfigValue(MetropolisCameraMode mode)
   {
      return mode switch
      {
         MetropolisCameraMode.GrandAerial => GrandAerialCameraId,
         MetropolisCameraMode.CanyonDive => CanyonDiveCameraId,
         MetropolisCameraMode.AerialSlowDrift => AerialDriftCameraId,
         MetropolisCameraMode.CoastalApproach => CoastalApproachCameraId,
         MetropolisCameraMode.AutoShowcase => AutoShowcaseCameraId,
         _ => FlythroughCameraId,
      };
   }

   /// <summary>
   /// Returns a human-readable display name for <paramref name="mode"/> suitable for Settings UI and title bars.
   /// </summary>
   public static string FormatCameraModeName(MetropolisCameraMode mode)
   {
      return mode switch
      {
         MetropolisCameraMode.GrandAerial => "Grand Aerial Orbit",
         MetropolisCameraMode.CanyonDive => "Canyon Dive",
         MetropolisCameraMode.AerialSlowDrift => "Aerial Slow Drift (Apple TV)",
         MetropolisCameraMode.CoastalApproach => "Coastal Ocean Approach (Apple TV)",
         MetropolisCameraMode.AutoShowcase => "Auto Showcase (All Styles)",
         _ => "Metropolis Flythrough",
      };
   }

   /// <summary>
   /// Returns a concise uppercase tag describing <paramref name="mode"/> for title bars and HUD legends.
   /// </summary>
   public static string FormatCameraModeTag(MetropolisCameraMode mode)
   {
      return mode switch
      {
         MetropolisCameraMode.GrandAerial => "AERIAL",
         MetropolisCameraMode.CanyonDive => "CANYON",
         MetropolisCameraMode.AerialSlowDrift => "AERIAL DRIFT",
         MetropolisCameraMode.CoastalApproach => "COASTAL",
         MetropolisCameraMode.AutoShowcase => "SHOWCASE",
         _ => "FLYTHROUGH",
      };
   }

   /// <summary>
   /// Clamps a user-configured camera speed multiplier into <c>[0.25, 2.5]</c>.
   /// </summary>
   public static float SanitizeCameraSpeed(float raw)
   {
      if(!float.IsFinite(raw) || raw <= 0f)
      {
         return DefaultCameraSpeed;
      }

      return Math.Clamp(raw, MinCameraSpeed, MaxCameraSpeed);
   }

   /// <summary>
   /// Resolves the full file system path to the persisted <c>settings.json</c> file.
   /// </summary>
   /// <param name="overrideDataDir">Optional directory override used instead of environment or LocalAppData paths.</param>
   /// <returns>The resolved absolute settings file path.</returns>
   public static string ResolveSettingsPath(string? overrideDataDir = null)
   {
      string? dataDir = overrideDataDir ?? Environment.GetEnvironmentVariable("VIGILIA_DATA_DIR");
      if(string.IsNullOrWhiteSpace(dataDir))
      {
         string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
         dataDir = Path.Combine(localAppData, "Vigilia");
      }

      return Path.Combine(dataDir, "settings.json");
   }

   /// <summary>
   /// Loads persisted settings from disk, falling back to default values if the file is missing or unreadable.
   /// </summary>
   /// <param name="overrideDataDir">Optional directory override for the settings file location.</param>
   /// <returns>The loaded <see cref="VigiliaSettings"/> instance, or defaults on failure.</returns>
   public static VigiliaSettings Load(string? overrideDataDir = null)
   {
      string path = ResolveSettingsPath(overrideDataDir);
      if(!File.Exists(path))
      {
         return new VigiliaSettings();
      }

      try
      {
         string raw = File.ReadAllText(path);
         VigiliaSettings? parsed = JsonSerializer.Deserialize<VigiliaSettings>(raw, s_options);
         return parsed ?? new VigiliaSettings();
      }
      catch(Exception ex) when(ex is IOException or JsonException or UnauthorizedAccessException)
      {
         return new VigiliaSettings();
      }
   }

   /// <summary>
   /// Serializes and writes the current settings to disk, creating the parent directory if needed.
   /// </summary>
   /// <param name="overrideDataDir">Optional directory override for the settings file location.</param>
   public void Save(string? overrideDataDir = null)
   {
      string path = ResolveSettingsPath(overrideDataDir);
      string? dir = Path.GetDirectoryName(path);
      if(!string.IsNullOrEmpty(dir))
      {
         Directory.CreateDirectory(dir);
      }

      string json = JsonSerializer.Serialize(this, s_options);
      File.WriteAllText(path, json);
   }
}
