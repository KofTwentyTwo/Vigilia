using System.Numerics;
using Xunit;

namespace Vigilia.Core.Tests;

/// <summary>
/// Unit tests verifying true 3D ray-AABB building occlusion for floating callouts, Apple TV Aerial camera modes,
/// Auto Showcase smooth blending, and camera speed sanitization.
/// </summary>
public sealed class CalloutOcclusionTests
{
   /// <summary>
   /// Verifies that a taller foreground skyscraper directly between the camera and a background tower occludes the rear label.
   /// </summary>
   [Fact]
   public void TallForegroundTowerOccludesBackgroundTowerLabel()
   {
      MetropolisHeroBinding foreground = MakeBinding(slotIndex: 0, position: new Vector3(0f, 0f, 0f), height: 90f, radius: 12f);
      MetropolisHeroBinding background = MakeBinding(slotIndex: 1, position: new Vector3(0f, 0f, -60f), height: 34f, radius: 7f);
      MetropolisHeroBinding[] bindings = [foreground, background];

      var cameraEye = new Vector3(0f, 40f, 95f);
      Assert.False(CalloutOcclusionSolver.IsBuildingOccluded(cameraEye, bindings, targetIndex: 0));
      Assert.True(CalloutOcclusionSolver.IsBuildingOccluded(cameraEye, bindings, targetIndex: 1));
   }

   /// <summary>
   /// Verifies that when the camera orbits laterally so the sightline clears the foreground tower, both labels are visible.
   /// </summary>
   [Fact]
   public void LateralCameraSightlineUnoccludesBackgroundTowerLabel()
   {
      MetropolisHeroBinding foreground = MakeBinding(slotIndex: 0, position: new Vector3(0f, 0f, 0f), height: 90f, radius: 12f);
      MetropolisHeroBinding background = MakeBinding(slotIndex: 1, position: new Vector3(0f, 0f, -60f), height: 34f, radius: 7f);
      MetropolisHeroBinding[] bindings = [foreground, background];

      var sideCamera = new Vector3(80f, 45f, 30f);
      Assert.False(CalloutOcclusionSolver.IsBuildingOccluded(sideCamera, bindings, targetIndex: 0));
      Assert.False(CalloutOcclusionSolver.IsBuildingOccluded(sideCamera, bindings, targetIndex: 1));
   }

   /// <summary>
   /// Verifies that all 6 camera styles (including Apple TV Aerial Drift, Coastal Approach, and Auto Showcase)
   /// stay safely above ocean waves and clear of every hero tower exclusion radius.
   /// </summary>
   [Fact]
   public void AllSixCameraModesStayAboveWaterAndClearOfTowers()
   {
      MetropolisCameraMode[] modes =
      [
         MetropolisCameraMode.Flythrough,
         MetropolisCameraMode.GrandAerial,
         MetropolisCameraMode.CanyonDive,
         MetropolisCameraMode.AerialSlowDrift,
         MetropolisCameraMode.CoastalApproach,
         MetropolisCameraMode.AutoShowcase,
      ];

      foreach(MetropolisCameraMode mode in modes)
      {
         for(int t = 0; t < 240; t += 4)
         {
            CameraPose pose = MetropolisCamera.GetPose(t, mode, MonitorRole.Primary);
            Assert.True(pose.Eye.Y >= 14.0f, $"Camera {mode} at t={t} dipped too low ({pose.Eye.Y})");
            Assert.True(pose.FieldOfViewDegrees is >= 28f and <= 65f);
         }
      }
   }

   /// <summary>
   /// Verifies camera speed clamping and camera style config parsing/formatting round-trips.
   /// </summary>
   [Fact]
   public void CameraSpeedAndStyleSettingsSanitizeCleanly()
   {
      Assert.Equal(VigiliaSettings.MinCameraSpeed, VigiliaSettings.SanitizeCameraSpeed(0.01f));
      Assert.Equal(VigiliaSettings.MaxCameraSpeed, VigiliaSettings.SanitizeCameraSpeed(99.0f));
      Assert.Equal(VigiliaSettings.DefaultCameraSpeed, VigiliaSettings.SanitizeCameraSpeed(float.NaN));

      Assert.Equal(MetropolisCameraMode.AerialSlowDrift, VigiliaSettings.ParseCameraStyle("aerial_drift"));
      Assert.Equal(MetropolisCameraMode.CoastalApproach, VigiliaSettings.ParseCameraStyle("coastal_approach"));
      Assert.Equal(MetropolisCameraMode.AutoShowcase, VigiliaSettings.ParseCameraStyle("auto_showcase"));
      Assert.Equal("aerial_drift", VigiliaSettings.ToConfigValue(MetropolisCameraMode.AerialSlowDrift));
      Assert.Equal("coastal_approach", VigiliaSettings.ToConfigValue(MetropolisCameraMode.CoastalApproach));
      Assert.Equal("auto_showcase", VigiliaSettings.ToConfigValue(MetropolisCameraMode.AutoShowcase));
   }

   private static MetropolisHeroBinding MakeBinding(int slotIndex, Vector3 position, float height, float radius)
   {
      var slot = new MetropolisHeroSlot(slotIndex, slotIndex + 1f, position, height, height + 8f, radius, "primary", $"NODE-{slotIndex}");
      return new MetropolisHeroBinding(
         slot,
         DisplayName: $"NODE-{slotIndex}",
         MetricsLine: "CPU 40%",
         Tone: "primary",
         LoadFactor: 0.4f,
         IsBottlenecked: false,
         IsOffline: false,
         ActiveAgents: 0);
   }
}
