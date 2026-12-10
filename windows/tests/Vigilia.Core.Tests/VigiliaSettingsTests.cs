using Xunit;

namespace Vigilia.Core.Tests;

public sealed class VigiliaSettingsTests
{
   [Fact]
   public void DefaultsMatchApprovedSpec()
   {
      var settings = new VigiliaSettings();

      Assert.Equal("gibson-cobalt", settings.PaletteId);
      Assert.False(settings.RedactedMode);
      Assert.False(settings.IsMirrorMode);
      Assert.Equal(60, settings.NormalizedFps);
      Assert.Equal("http://127.0.0.1:19773", settings.DaemonUrl);
      Assert.False(settings.DemoMode);
   }

   [Fact]
   public void SaveAndLoadRoundTripsInTempDirectory()
   {
      string tempDir = Path.Combine(Path.GetTempPath(), "vigilia-tests-" + Guid.NewGuid().ToString("N"));
      try
      {
         var expected = new VigiliaSettings
         {
            PaletteId = CyberdeckPalette.AmberCrt.Id,
            RedactedMode = true,
            MultiMonitorMode = "mirror",
            DaemonUrl = "http://127.0.0.1:29999",
            TargetFps = 30,
            DemoMode = true,
         };

         expected.Save(tempDir);
         var loaded = VigiliaSettings.Load(tempDir);

         Assert.Equal(expected, loaded);
         Assert.True(loaded.IsMirrorMode);
         Assert.Equal(30, loaded.NormalizedFps);
      }
      finally
      {
         if(Directory.Exists(tempDir))
         {
            Directory.Delete(tempDir, recursive: true);
         }
      }
   }

   [Fact]
   public void LoadCorruptFileFallsBackToDefaults()
   {
      string tempDir = Path.Combine(Path.GetTempPath(), "vigilia-corrupt-" + Guid.NewGuid().ToString("N"));
      try
      {
         Directory.CreateDirectory(tempDir);
         File.WriteAllText(VigiliaSettings.ResolveSettingsPath(tempDir), "{broken-json");

         var loaded = VigiliaSettings.Load(tempDir);

         Assert.Equal(CyberdeckPalette.GibsonCobalt.Id, loaded.PaletteId);
         Assert.Equal(60, loaded.NormalizedFps);
      }
      finally
      {
         if(Directory.Exists(tempDir))
         {
            Directory.Delete(tempDir, recursive: true);
         }
      }
   }
}
