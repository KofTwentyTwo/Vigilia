using System.Numerics;

namespace Vigilia.Core;

/// <summary>
/// Computes camera spline trajectories, off-center multi-monitor projection matrices, and screen-space projections for the Metropolis scene.
/// </summary>
public static class MetropolisCamera
{
   /// <summary>
   /// Duration in seconds of one full flythrough or grand-aerial camera orbit.
   /// </summary>
   public const float LoopSeconds = 64.0f;

   /// <summary>
   /// Duration in seconds of one full canyon-dive spline loop.
   /// </summary>
   public const float CanyonLoopSeconds = 40.0f;

   /// <summary>
   /// Time offset in seconds separating secondary monitor aerial orbits from the primary camera.
   /// </summary>
   public const float SecondaryOrbitPhaseOffsetSeconds = 16.0f;

   /// <summary>
   /// Default near clipping plane distance in world units.
   /// </summary>
   public const float DefaultNearPlane = 2.5f;

   /// <summary>
   /// Default far clipping plane distance in world units (spans zoomed multi-monitor views and the distant Internet Moon uplink wisps).
   /// </summary>
   public const float DefaultFarPlane = 1400.0f;

   /// <summary>
   /// Maximum horizontal field of view in degrees allowed across a spanned multi-monitor frustum.
   /// </summary>
   public const float MaxSpanHorizontalFovDegrees = 104.0f;

   private const float OpenSplineMaxU = 0.999999f;
   private const float CatmullRomHalfFactor = 0.5f;
   private const float CatmullRomP1LinearCoeff = 2f;
   private const float CatmullRomP0QuadCoeff = 2f;
   private const float CatmullRomP1QuadCoeff = 5f;
   private const float CatmullRomP2QuadCoeff = 4f;
   private const float CatmullRomP1CubicCoeff = 3f;
   private const float CatmullRomP2CubicCoeff = 3f;
   private const int NextControlPointOffset = 2;

   private const float SecondaryAerialOrbitRadius = 168f;
   private const float SecondaryAerialBaseHeight = 76f;
   private const float PrimaryAerialOrbitRadius = 158f;
   private const float PrimaryAerialBaseHeight = 72f;
   private const float CanyonFieldOfViewDegrees = 46f;
   private const float FlythroughLowBlendCeilingY = 42f;
   private const float FlythroughLowBlendRangeY = 18f;
   private const float FlythroughBaseFieldOfViewDegrees = 43f;
   private const float FlythroughLowAltitudeFovBoostDegrees = 4f;
   private const float MinZoomOutThreshold = 1.0001f;
   private const float ClusterBaselineRadius = 86f;
   private const float ClusterFramingSpan = 170f;
   private const float MaxClusterFramingScale = 1.55f;
   private const float MinAspectRatio = 0.1f;
   private const float DegreesToRadians = MathF.PI / 180f;
   private const float HalfFactor = 0.5f;
   private const float FullFrustumSpanMultiplier = 2.0f;
   private const float MinClipW = 0.1f;
   private const float NdcToViewportScale = 0.5f;
   private const float NdcToViewportOffset = 0.5f;
   private const float FullCircleRadians = MathF.PI * 2f;
   private const float AerialHeightBobCycles = 2f;
   private const float AerialHeightBobAmplitude = 8f;
   private const float AerialFieldOfViewDegrees = 43f;

   /// <summary>
   /// Duration in seconds of one full Apple TV Aerial slow horizon drift loop.
   /// </summary>
   public const float AerialDriftLoopSeconds = 96.0f;

   /// <summary>
   /// Duration in seconds of one full Apple TV Aerial coastal ocean approach loop.
   /// </summary>
   public const float CoastalApproachLoopSeconds = 88.0f;

   /// <summary>
   /// Duration in seconds per segment during automatic multi-style showcase rotation.
   /// </summary>
   public const float AutoShowcaseSegmentSeconds = 45.0f;

   private const float AutoShowcaseBlendSeconds = 5.0f;
   private const float AerialDriftFovDegrees = 34.0f;
   private const float CoastalApproachMinFovDegrees = 36.0f;
   private const float CoastalApproachFovBoostDegrees = 5.0f;
   private const int AutoShowcaseModeCount = 5;

   private static readonly Vector3[] s_aerialDriftEye =
   [
      new(-188f, 66f, 126f),
      new(-108f, 74f, 152f),
      new(-12f, 78f, 166f),
      new(94f, 72f, 150f),
      new(186f, 62f, 118f),
      new(164f, 84f, -46f),
      new(68f, 92f, -158f),
      new(-74f, 88f, -152f),
      new(-174f, 74f, -38f),
   ];

   private static readonly Vector3[] s_aerialDriftTarget =
   [
      new(-16f, 34f, -18f),
      new(-6f, 36f, -20f),
      new(0f, 38f, -20f),
      new(8f, 36f, -22f),
      new(14f, 34f, -20f),
      new(4f, 36f, -22f),
      new(-4f, 34f, -22f),
      new(-12f, 36f, -20f),
      new(-18f, 34f, -18f),
   ];

   private static readonly Vector3[] s_coastalApproachEye =
   [
      new(-42f, 19f, 224f),
      new(-14f, 22f, 168f),
      new(18f, 29f, 124f),
      new(74f, 44f, 98f),
      new(124f, 54f, 44f),
      new(92f, 48f, -68f),
      new(-34f, 52f, -124f),
      new(-126f, 36f, 32f),
      new(-98f, 24f, 164f),
   ];

   private static readonly Vector3[] s_coastalApproachTarget =
   [
      new(-4f, 32f, -18f),
      new(-2f, 34f, -20f),
      new(2f, 38f, -22f),
      new(4f, 36f, -20f),
      new(0f, 34f, -22f),
      new(-6f, 34f, -24f),
      new(-10f, 34f, -20f),
      new(-14f, 32f, -18f),
      new(-8f, 32f, -18f),
   ];

   private static readonly Vector3 s_aerialTarget = new(-2f, 36f, -18f);

   private static readonly Vector3[] s_flythroughEye =
   [
      new(28f, 58f, 152f),
      new(102f, 52f, 114f),
      new(134f, 44f, 40f),
      new(112f, 48f, -48f),
      new(30f, 62f, -134f),
      new(-80f, 56f, -118f),
      new(-132f, 46f, 22f),
      new(-92f, 40f, 102f),
      new(-18f, 50f, 144f),
   ];

   private static readonly Vector3[] s_flythroughTarget =
   [
      new(-4f, 36f, -20f),
      new(-2f, 36f, -22f),
      new(6f, 36f, -22f),
      new(8f, 36f, -26f),
      new(0f, 34f, -24f),
      new(-14f, 36f, -22f),
      new(-24f, 36f, -20f),
      new(-12f, 36f, -16f),
      new(-2f, 36f, -18f),
   ];

   private static readonly Vector3[] s_canyonEye =
   [
      new(6f, 28f, 98f),
      new(52f, 26f, 74f),
      new(94f, 30f, 16f),
      new(68f, 32f, -66f),
      new(-12f, 30f, -106f),
      new(-88f, 28f, -44f),
      new(-78f, 26f, 56f),
   ];

   private static readonly Vector3[] s_canyonTarget =
   [
      new(-2f, 30f, -16f),
      new(10f, 30f, -18f),
      new(18f, 30f, -20f),
      new(12f, 28f, -26f),
      new(-8f, 30f, -24f),
      new(-28f, 30f, -18f),
      new(-12f, 30f, -14f),
   ];

   /// <summary>
   /// Evaluates a uniform Catmull-Rom spline across the supplied control points.
   /// </summary>
   /// <param name="points">Ordered sequence of 3D control points.</param>
   /// <param name="u">Normalized curve parameter in [0, 1].</param>
   /// <param name="closed">Whether the spline wraps seamlessly from the last point back to the first.</param>
   /// <returns>The interpolated 3D point on the spline.</returns>
   public static Vector3 EvaluateCatmullRom(IReadOnlyList<Vector3> points, float u, bool closed)
   {
      int count = points.Count;
      if(count == 0)
      {
         return Vector3.Zero;
      }

      if(count == 1)
      {
         return points[0];
      }

      float wrappedU = closed ? ((u % 1f) + 1f) % 1f : Math.Clamp(u, 0f, OpenSplineMaxU);
      float scaled = closed ? wrappedU * count : wrappedU * (count - 1);
      int idx = (int)MathF.Floor(scaled);
      float f = scaled - idx;

      Vector3 p0 = SampleControlPoint(points, idx - 1, closed);
      Vector3 p1 = SampleControlPoint(points, idx, closed);
      Vector3 p2 = SampleControlPoint(points, idx + 1, closed);
      Vector3 p3 = SampleControlPoint(points, idx + NextControlPointOffset, closed);

      float f2 = f * f;
      float f3 = f2 * f;

      return CatmullRomHalfFactor * (
         (CatmullRomP1LinearCoeff * p1)
         + ((-p0 + p2) * f)
         + (((CatmullRomP0QuadCoeff * p0) - (CatmullRomP1QuadCoeff * p1) + (CatmullRomP2QuadCoeff * p2) - p3) * f2)
         + ((-p0 + (CatmullRomP1CubicCoeff * p1) - (CatmullRomP2CubicCoeff * p2) + p3) * f3));
   }

   /// <summary>
   /// Computes the camera pose for the requested elapsed time, trajectory mode, and monitor role.
   /// </summary>
   /// <param name="elapsedSeconds">Elapsed animation time in seconds.</param>
   /// <param name="mode">Camera trajectory preset.</param>
   /// <param name="role">Monitor role controlling secondary-display orbital offset behavior.</param>
   /// <returns>The evaluated <see cref="CameraPose"/>.</returns>
   public static CameraPose GetPose(float elapsedSeconds, MetropolisCameraMode mode, MonitorRole role = MonitorRole.Primary)
   {
      if(mode == MetropolisCameraMode.AutoShowcase)
      {
         return EvaluateAutoShowcase(elapsedSeconds, role);
      }

      return EvaluateSingleModePose(elapsedSeconds, mode, role);
   }

   /// <summary>
   /// Smoothly cross-blends across all 5 cinematic camera paths on a 45-second cadence with zero hard cuts.
   /// </summary>
   private static CameraPose EvaluateAutoShowcase(float elapsedSeconds, MonitorRole role)
   {
      float positiveTime = elapsedSeconds >= 0f ? elapsedSeconds : 0f;
      int segIndex = (int)MathF.Floor(positiveTime / AutoShowcaseSegmentSeconds);
      float segLocal = positiveTime - (segIndex * AutoShowcaseSegmentSeconds);

      MetropolisCameraMode current = ResolveShowcaseMode(segIndex);
      CameraPose poseA = EvaluateSingleModePose(elapsedSeconds, current, role);

      float blendStart = AutoShowcaseSegmentSeconds - AutoShowcaseBlendSeconds;
      if(segLocal <= blendStart)
      {
         return poseA;
      }

      MetropolisCameraMode next = ResolveShowcaseMode(segIndex + 1);
      CameraPose poseB = EvaluateSingleModePose(elapsedSeconds, next, role);
      float rawT = Math.Clamp((segLocal - blendStart) / AutoShowcaseBlendSeconds, 0f, 1f);
      float t = rawT * rawT * (3f - (2f * rawT));
      return new CameraPose(
         Vector3.Lerp(poseA.Eye, poseB.Eye, t),
         Vector3.Lerp(poseA.Target, poseB.Target, t),
         poseA.FieldOfViewDegrees + ((poseB.FieldOfViewDegrees - poseA.FieldOfViewDegrees) * t));
   }

   /// <summary>
   /// Maps a showcase segment index to a concrete non-composite camera trajectory style.
   /// </summary>
   private static MetropolisCameraMode ResolveShowcaseMode(int segmentIndex)
   {
      int slot = ((segmentIndex % AutoShowcaseModeCount) + AutoShowcaseModeCount) % AutoShowcaseModeCount;
      return slot switch
      {
         0 => MetropolisCameraMode.AerialSlowDrift,
         1 => MetropolisCameraMode.CoastalApproach,
         2 => MetropolisCameraMode.Flythrough,
         3 => MetropolisCameraMode.GrandAerial,
         _ => MetropolisCameraMode.CanyonDive,
      };
   }

   /// <summary>
   /// Evaluates a single concrete (non-composite) camera mode trajectory.
   /// </summary>
   private static CameraPose EvaluateSingleModePose(float elapsedSeconds, MetropolisCameraMode mode, MonitorRole role)
   {
      if(role == MonitorRole.Secondary && mode == MetropolisCameraMode.Flythrough)
      {
         return ComputeGrandAerial(
            elapsedSeconds + SecondaryOrbitPhaseOffsetSeconds,
            SecondaryAerialOrbitRadius,
            SecondaryAerialBaseHeight);
      }

      if(mode == MetropolisCameraMode.GrandAerial)
      {
         float phase = role == MonitorRole.Secondary
            ? elapsedSeconds + SecondaryOrbitPhaseOffsetSeconds
            : elapsedSeconds;
         return ComputeGrandAerial(phase, PrimaryAerialOrbitRadius, PrimaryAerialBaseHeight);
      }

      if(mode == MetropolisCameraMode.CanyonDive)
      {
         float u = (((elapsedSeconds % CanyonLoopSeconds) + CanyonLoopSeconds) % CanyonLoopSeconds) / CanyonLoopSeconds;
         Vector3 eye = EvaluateCatmullRom(s_canyonEye, u, closed: true);
         Vector3 target = EvaluateCatmullRom(s_canyonTarget, u, closed: true);
         return new CameraPose(eye, target, CanyonFieldOfViewDegrees);
      }

      if(mode == MetropolisCameraMode.AerialSlowDrift)
      {
         float u = (((elapsedSeconds % AerialDriftLoopSeconds) + AerialDriftLoopSeconds) % AerialDriftLoopSeconds) / AerialDriftLoopSeconds;
         Vector3 eye = EvaluateCatmullRom(s_aerialDriftEye, u, closed: true);
         Vector3 target = EvaluateCatmullRom(s_aerialDriftTarget, u, closed: true);
         return new CameraPose(eye, target, AerialDriftFovDegrees);
      }

      if(mode == MetropolisCameraMode.CoastalApproach)
      {
         float u = (((elapsedSeconds % CoastalApproachLoopSeconds) + CoastalApproachLoopSeconds) % CoastalApproachLoopSeconds) / CoastalApproachLoopSeconds;
         Vector3 eye = EvaluateCatmullRom(s_coastalApproachEye, u, closed: true);
         Vector3 target = EvaluateCatmullRom(s_coastalApproachTarget, u, closed: true);
         float lowFactor = Math.Clamp((44f - eye.Y) / 24f, 0f, 1f);
         return new CameraPose(eye, target, CoastalApproachMinFovDegrees + (lowFactor * CoastalApproachFovBoostDegrees));
      }

      float flyU = (((elapsedSeconds % LoopSeconds) + LoopSeconds) % LoopSeconds) / LoopSeconds;
      Vector3 flyEye = EvaluateCatmullRom(s_flythroughEye, flyU, closed: true);
      Vector3 flyTarget = EvaluateCatmullRom(s_flythroughTarget, flyU, closed: true);
      float lowBlend = Math.Clamp((FlythroughLowBlendCeilingY - flyEye.Y) / FlythroughLowBlendRangeY, 0f, 1f);
      return new CameraPose(flyEye, flyTarget, FlythroughBaseFieldOfViewDegrees + (lowBlend * FlythroughLowAltitudeFovBoostDegrees));
   }

   /// <summary>
   /// Computes an automatic framing pullback multiplier in <c>[1.0, 1.55]</c> when a cluster grows beyond the 5-node inner harbor
   /// so large 6..16-node fleets remain cleanly framed with zero clipped outer towers.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <returns>Framing distance multiplier (<c>1.0</c> for compact 1..5-node clusters).</returns>
   public static float ComputeClusterFramingScale(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      float maxRadius = 0f;
      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         if(b.IsSatellite)
         {
            continue;
         }

         float r = MathF.Sqrt((b.Slot.Position.X * b.Slot.Position.X) + (b.Slot.Position.Z * b.Slot.Position.Z)) + b.Slot.Radius;
         if(r > maxRadius)
         {
            maxRadius = r;
         }
      }

      if(maxRadius <= ClusterBaselineRadius)
      {
         return 1.0f;
      }

      return Math.Clamp(1.0f + ((maxRadius - ClusterBaselineRadius) / ClusterFramingSpan), 1.0f, MaxClusterFramingScale);
   }

   /// <summary>
   /// Scales a camera pose outward from its look target to accommodate expanded multi-ring fleet clusters.
   /// </summary>
   /// <param name="pose">Baseline camera pose.</param>
   /// <param name="framingScale">Framing pullback multiplier computed by <see cref="ComputeClusterFramingScale"/>.</param>
   /// <returns>The adjusted <see cref="CameraPose"/>.</returns>
   public static CameraPose ApplyClusterFramingScale(CameraPose pose, float framingScale)
   {
      if(framingScale <= MinZoomOutThreshold)
      {
         return pose;
      }

      Vector3 delta = pose.Eye - pose.Target;
      var scaledEye = new Vector3(
         pose.Target.X + (delta.X * framingScale),
         pose.Target.Y + (delta.Y * (1.0f + ((framingScale - 1.0f) * 0.65f))),
         pose.Target.Z + (delta.Z * framingScale));
      return pose with { Eye = scaledEye };
   }

   /// <summary>
   /// Pulls the camera eye backward along its look vector to frame ultrawide or multi-monitor canvases.
   /// </summary>
   /// <param name="pose">Base camera pose.</param>
   /// <param name="span">Multi-monitor display span viewport.</param>
   /// <returns>The adjusted <see cref="CameraPose"/>.</returns>
   public static CameraPose ApplyCanvasZoomOut(CameraPose pose, DisplaySpanViewport span)
   {
      float zoomOut = DisplaySpanViewport.ComputeCanvasZoomOutFactor(span);
      if(zoomOut <= MinZoomOutThreshold)
      {
         return pose;
      }

      Vector3 zoomedEye = pose.Target + ((pose.Eye - pose.Target) * zoomOut);
      return pose with { Eye = zoomedEye };
   }

   /// <summary>
   /// Builds symmetric perspective view and projection matrices for a single viewport aspect ratio.
   /// </summary>
   /// <param name="pose">Camera viewpoint, target, and vertical field of view.</param>
   /// <param name="aspectRatio">Viewport width divided by height.</param>
   /// <param name="nearPlane">Near clipping plane distance.</param>
   /// <param name="farPlane">Far clipping plane distance.</param>
   /// <returns>View, projection, combined view-projection, and inverse view-projection matrices.</returns>
   public static (Matrix4x4 View, Matrix4x4 Projection, Matrix4x4 ViewProjection, Matrix4x4 InverseViewProjection) CreateViewProjection(
      CameraPose pose,
      float aspectRatio,
      float nearPlane = DefaultNearPlane,
      float farPlane = DefaultFarPlane)
   {
      float safeAspect = MathF.Max(MinAspectRatio, aspectRatio);
      float fovRadians = pose.FieldOfViewDegrees * DegreesToRadians;
      var view = Matrix4x4.CreateLookAt(pose.Eye, pose.Target, Vector3.UnitY);
      var projection = Matrix4x4.CreatePerspectiveFieldOfView(fovRadians, safeAspect, nearPlane, farPlane);
      return ComposeViewProjection(view, projection);
   }

   /// <summary>
   /// Builds off-center perspective view and projection matrices for a single monitor slice of a unified virtual canvas.
   /// </summary>
   /// <param name="pose">Camera viewpoint, target, and vertical field of view.</param>
   /// <param name="span">Display span describing this monitor's sub-rectangle within the virtual desktop.</param>
   /// <param name="nearPlane">Near clipping plane distance.</param>
   /// <param name="farPlane">Far clipping plane distance.</param>
   /// <returns>View, projection, combined view-projection, and inverse view-projection matrices.</returns>
   public static (Matrix4x4 View, Matrix4x4 Projection, Matrix4x4 ViewProjection, Matrix4x4 InverseViewProjection) CreateViewProjection(
      CameraPose pose,
      DisplaySpanViewport span,
      float nearPlane = DefaultNearPlane,
      float farPlane = DefaultFarPlane)
   {
      float fovRadians = pose.FieldOfViewDegrees * DegreesToRadians;
      float halfHeightAtNear = nearPlane * MathF.Tan(fovRadians * HalfFactor);
      float maxHalfWidthAtNear = nearPlane * MathF.Tan((MaxSpanHorizontalFovDegrees * HalfFactor) * DegreesToRadians);

      float unitsPerPixelY = (FullFrustumSpanMultiplier * halfHeightAtNear) / MathF.Max(1.0f, span.ReferenceHeight);
      float unitsPerPixelXCap = (FullFrustumSpanMultiplier * maxHalfWidthAtNear) / MathF.Max(1.0f, span.VirtualWidth);
      float unitsPerPixel = MathF.Min(unitsPerPixelY, unitsPerPixelXCap);

      float virtualCenterX = span.VirtualWidth * HalfFactor;
      float virtualCenterY = span.VirtualHeight * HalfFactor;

      float left = (span.ScreenX - virtualCenterX) * unitsPerPixel;
      float right = (span.ScreenX + span.ScreenWidth - virtualCenterX) * unitsPerPixel;
      float top = (virtualCenterY - span.ScreenY) * unitsPerPixel;
      float bottom = (virtualCenterY - (span.ScreenY + span.ScreenHeight)) * unitsPerPixel;

      var view = Matrix4x4.CreateLookAt(pose.Eye, pose.Target, Vector3.UnitY);
      var projection = Matrix4x4.CreatePerspectiveOffCenter(left, right, bottom, top, nearPlane, farPlane);
      return ComposeViewProjection(view, projection);
   }

   /// <summary>
   /// Projects a 3D world coordinate into 2D screen-space pixel coordinates.
   /// </summary>
   /// <param name="worldPosition">World-space point to project.</param>
   /// <param name="viewProjection">Combined view-projection matrix.</param>
   /// <param name="viewportWidth">Target viewport width in pixels.</param>
   /// <param name="viewportHeight">Target viewport height in pixels.</param>
   /// <returns>The projected screen point, or <see langword="null"/> if behind the camera near threshold.</returns>
   public static ProjectedPoint? ProjectToScreen(
      Vector3 worldPosition,
      Matrix4x4 viewProjection,
      float viewportWidth,
      float viewportHeight)
   {
      var clip = Vector4.Transform(new Vector4(worldPosition, 1f), viewProjection);
      if(clip.W <= MinClipW)
      {
         return null;
      }

      float invW = 1f / clip.W;
      float ndcX = clip.X * invW;
      float ndcY = clip.Y * invW;
      float ndcZ = clip.Z * invW;
      float x = ((ndcX * NdcToViewportScale) + NdcToViewportOffset) * viewportWidth;
      float y = (NdcToViewportOffset - (ndcY * NdcToViewportScale)) * viewportHeight;
      return new ProjectedPoint(x, y, ndcZ, clip.W);
   }

   /// <summary>
   /// Multiplies view and projection matrices and computes the inverse view-projection matrix with identity fallback.
   /// </summary>
   /// <param name="view">Camera view matrix.</param>
   /// <param name="projection">Camera projection matrix.</param>
   /// <returns>The complete set of camera transform matrices.</returns>
   private static (Matrix4x4 View, Matrix4x4 Projection, Matrix4x4 ViewProjection, Matrix4x4 InverseViewProjection) ComposeViewProjection(
      Matrix4x4 view,
      Matrix4x4 projection)
   {
      Matrix4x4 viewProjection = view * projection;
      if(!Matrix4x4.Invert(viewProjection, out Matrix4x4 inverseViewProjection))
      {
         inverseViewProjection = Matrix4x4.Identity;
      }

      return (view, projection, viewProjection, inverseViewProjection);
   }

   /// <summary>
   /// Computes an elevated circular orbital camera pose with subtle sinusoidal altitude oscillation.
   /// </summary>
   /// <param name="seconds">Orbit phase time in seconds.</param>
   /// <param name="radius">Horizontal orbit radius around the Metropolis center.</param>
   /// <param name="baseHeight">Mean camera altitude in world units.</param>
   /// <returns>The orbital <see cref="CameraPose"/>.</returns>
   private static CameraPose ComputeGrandAerial(float seconds, float radius, float baseHeight)
   {
      float angle = (seconds / LoopSeconds) * FullCircleRadians;
      var eye = new Vector3(
         MathF.Sin(angle) * radius,
         baseHeight + (MathF.Sin(angle * AerialHeightBobCycles) * AerialHeightBobAmplitude),
         MathF.Cos(angle) * radius);
      return new CameraPose(eye, s_aerialTarget, AerialFieldOfViewDegrees);
   }

   /// <summary>
   /// Retrieves a control point from a spline sequence with either periodic wrap or endpoint clamping.
   /// </summary>
   /// <param name="points">Control point list.</param>
   /// <param name="index">Raw control point index.</param>
   /// <param name="closed">Whether out-of-range indices wrap around modulo count.</param>
   /// <returns>The resolved control point.</returns>
   private static Vector3 SampleControlPoint(IReadOnlyList<Vector3> points, int index, bool closed)
   {
      int count = points.Count;
      if(closed)
      {
         int wrapped = ((index % count) + count) % count;
         return points[wrapped];
      }

      int clamped = Math.Clamp(index, 0, count - 1);
      return points[clamped];
   }
}
