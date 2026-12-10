using Xunit;

namespace Vigilia.Core.Tests;

public sealed class CyberdeckPaletteTests
{
   [Theory]
   [InlineData("gibson-cobalt", "gibson-cobalt", "IBM Cobalt")]
   [InlineData("cyberdeck-cyan", "gibson-cobalt", "IBM Cobalt")]
   [InlineData("s360-emerald", "s360-emerald", "S/360 Green")]
   [InlineData("terminal-emerald", "s360-emerald", "S/360 Green")]
   [InlineData("amber-crt", "amber-crt", "3279 Amber")]
   [InlineData("unknown-theme", "gibson-cobalt", "IBM Cobalt")]
   [InlineData(null, "gibson-cobalt", "IBM Cobalt")]
   public void ResolveMapsIdsAndLegacyAliases(string? input, string expectedId, string expectedName)
   {
      var resolved = CyberdeckPalette.Resolve(input);

      Assert.Equal(expectedId, resolved.Id);
      Assert.Equal(expectedName, resolved.Name);
   }

   [Fact]
   public void NextCyclesThroughAllThreeThemes()
   {
      CyberdeckPalette p0 = CyberdeckPalette.GibsonCobalt;
      CyberdeckPalette p1 = p0.Next();
      CyberdeckPalette p2 = p1.Next();
      CyberdeckPalette p3 = p2.Next();

      Assert.Equal(CyberdeckPalette.S360Emerald.Id, p1.Id);
      Assert.Equal(CyberdeckPalette.AmberCrt.Id, p2.Id);
      Assert.Equal(CyberdeckPalette.GibsonCobalt.Id, p3.Id);
      Assert.Equal(3, CyberdeckPalette.All.Count);
   }

   [Fact]
   public void WithLuminanceScalesForegroundAndPreservesBackground()
   {
      CyberdeckPalette basePal = CyberdeckPalette.GibsonCobalt;
      CyberdeckPalette dimmed = basePal.WithLuminance(CyberdeckPalette.NightWatchLuminanceMultiplier);

      Assert.Equal(0.55f, CyberdeckPalette.NightWatchLuminanceMultiplier, precision: 3);
      Assert.Equal(basePal.Background, dimmed.Background);
      Assert.Equal(basePal.TextPrimary.R * 0.55f, dimmed.TextPrimary.R, precision: 3);
      Assert.Equal(basePal.GlowAlpha * 0.55f, dimmed.GlowAlpha, precision: 3);
   }

   [Fact]
   public void ToMetropolisColorsProvidesDistinctPrimaryColorsPerTheme()
   {
      MetropolisThemeColors cobalt = CyberdeckPalette.GibsonCobalt.ToMetropolisColors();
      MetropolisThemeColors emerald = CyberdeckPalette.S360Emerald.ToMetropolisColors();
      MetropolisThemeColors amber = CyberdeckPalette.AmberCrt.ToMetropolisColors();

      Assert.True(cobalt.Primary.Z > cobalt.Primary.X);
      Assert.True(emerald.Primary.Y > emerald.Primary.X);
      Assert.True(amber.Primary.X > amber.Primary.Z);
      Assert.True(cobalt.SkyZenith.Length() < 0.05f);
   }
}
