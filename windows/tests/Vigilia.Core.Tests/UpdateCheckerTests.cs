using Xunit;

namespace Vigilia.Core.Tests;

public sealed class UpdateCheckerTests
{
   [Fact]
   public void CompareSemVerOrdersMajorMinorPatchAndPrereleaseCorrectly()
   {
      Assert.True(UpdateChecker.CompareSemVer("0.5.0", "0.4.0") > 0);
      Assert.True(UpdateChecker.CompareSemVer("v1.0.0", "0.9.9") > 0);
      Assert.Equal(0, UpdateChecker.CompareSemVer("v0.5.0", "0.5.0+abc123"));
      Assert.True(UpdateChecker.CompareSemVer("0.5.0", "0.5.0-rc.1") > 0);
      Assert.True(UpdateChecker.CompareSemVer("0.5.0-beta.1", "0.5.0-rc.1") < 0);
   }

   [Fact]
   public void EvaluateLatestReleaseJsonDetectsAvailableUpdateAndUpToDateStates()
   {
      const string ReleaseJson = """
         {
            "tag_name": "v0.6.0",
            "html_url": "https://git.kof22.com/KofTwentyTwo/Vigilia/releases/tag/v0.6.0"
         }
         """;

      UpdateCheckResult newer = UpdateChecker.EvaluateLatestReleaseJson("0.5.0", ReleaseJson);
      Assert.True(newer.Succeeded);
      Assert.True(newer.UpdateAvailable);
      Assert.Equal("0.5.0", newer.CurrentVersion);
      Assert.Equal("0.6.0", newer.LatestVersion);
      Assert.Equal("https://git.kof22.com/KofTwentyTwo/Vigilia/releases/tag/v0.6.0", newer.ReleaseUrl);

      UpdateCheckResult current = UpdateChecker.EvaluateLatestReleaseJson("0.6.0", ReleaseJson);
      Assert.True(current.Succeeded);
      Assert.False(current.UpdateAvailable);
      Assert.Contains("up to date", current.StatusMessage, StringComparison.OrdinalIgnoreCase);
   }
}
