using System.Text.Json;

namespace Vigilia.Core;

/// <summary>
/// Persisted user configuration for the Vigilia screen saver and telemetry client.
/// </summary>
public sealed record VigiliaSettings
{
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
   /// Gets a value indicating whether multi-monitor rendering mirrors the primary view on all screens.
   /// </summary>
   public bool IsMirrorMode => string.Equals(MultiMonitorMode, "mirror", StringComparison.OrdinalIgnoreCase);

   /// <summary>
   /// Gets the effective frame rate bucket normalized to either 30 FPS or 60 FPS.
   /// </summary>
   public int NormalizedFps => TargetFps <= LowFpsThreshold ? LowNormalizedFps : HighNormalizedFps;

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
