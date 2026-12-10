using System.Globalization;
using Xunit;

namespace Vigilia.Core.Tests;

public sealed class ScreenSaverLaunchOptionsTests
{
   [Fact]
   public void ParseFullscreenFlagSetsFullscreenMode()
   {
      var opts = ScreenSaverLaunchOptions.Parse(["/s"]);

      Assert.Equal(LaunchMode.Fullscreen, opts.Mode);
      Assert.Equal(0, opts.PreviewParentHwnd);
      Assert.False(opts.ForceDemo);
   }

   [Fact]
   public void ParseConfigureFlagSetsConfigureMode()
   {
      var opts = ScreenSaverLaunchOptions.Parse(["/c:65536"]);

      Assert.Equal(LaunchMode.Configure, opts.Mode);
   }

   [Theory]
   [InlineData("/p:1234", 1234L)]
   [InlineData("/p", 5678L)]
   public void ParsePreviewFlagsExtractsParentHwnd(string flag, long expectedHwnd)
   {
      string[] args = flag.Contains(':', StringComparison.Ordinal)
         ? [flag]
         : [flag, expectedHwnd.ToString(CultureInfo.InvariantCulture)];

      var opts = ScreenSaverLaunchOptions.Parse(args);

      Assert.Equal(LaunchMode.Preview, opts.Mode);
      Assert.Equal((nint)expectedHwnd, opts.PreviewParentHwnd);
   }

   [Fact]
   public void ParseWindowedDevOptionsPopulatesAllOverrides()
   {
      var opts = ScreenSaverLaunchOptions.Parse(
         ["--windowed", "--demo", "--redacted", "--role", "secondary", "--palette", "s360-emerald"]);

      Assert.Equal(LaunchMode.Windowed, opts.Mode);
      Assert.True(opts.ForceDemo);
      Assert.True(opts.ForceRedacted);
      Assert.Equal(MonitorRole.Secondary, opts.WindowedRole);
      Assert.Equal("s360-emerald", opts.PaletteOverride);
   }

   [Fact]
   public void ParseCaptureAndCameraOptionsPopulatesOverrides()
   {
      var opts = ScreenSaverLaunchOptions.Parse(
         ["--demo", "--capture", "out.png", "--camera", "canyon", "--width", "2560", "--height", "1080"]);

      Assert.True(opts.ForceDemo);
      Assert.Equal("out.png", opts.CapturePath);
      Assert.Equal(MetropolisCameraMode.CanyonDive, opts.CameraOverride);
      Assert.Equal(2560, opts.CaptureWidth);
      Assert.Equal(1080, opts.CaptureHeight);
   }
}
