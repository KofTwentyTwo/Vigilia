using System.Text.Json;

namespace Vigilia.Core;

public sealed record VigiliaSettings
{
   private static readonly JsonSerializerOptions s_options = new()
   {
      WriteIndented = true,
      PropertyNameCaseInsensitive = true,
   };

   public string PaletteId { get; init; } = CyberdeckPalette.GibsonCobalt.Id;

   public bool RedactedMode { get; init; }

   public string MultiMonitorMode { get; init; } = "role_aware";

   public string DaemonUrl { get; init; } = "http://127.0.0.1:19773";

   public int TargetFps { get; init; } = 60;

   public bool DemoMode { get; init; }

   public bool IsMirrorMode => string.Equals(MultiMonitorMode, "mirror", StringComparison.OrdinalIgnoreCase);

   public int NormalizedFps => TargetFps <= 35 ? 30 : 60;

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
