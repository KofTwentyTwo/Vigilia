using System.Numerics;

namespace Vigilia.Core;

public static class MetropolisCamera
{
   public const float LoopSeconds = 64.0f;
   public const float CanyonLoopSeconds = 40.0f;
   public const float SecondaryOrbitPhaseOffsetSeconds = 16.0f;
   public const float DefaultNearPlane = 2.5f;
   public const float DefaultFarPlane = 960.0f;
   public const float MaxSpanHorizontalFovDegrees = 104.0f;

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

      float wrappedU = closed ? ((u % 1f) + 1f) % 1f : Math.Clamp(u, 0f, 0.999999f);
      float scaled = closed ? wrappedU * count : wrappedU * (count - 1);
      int idx = (int)MathF.Floor(scaled);
      float f = scaled - idx;

      Vector3 p0 = SampleControlPoint(points, idx - 1, closed);
      Vector3 p1 = SampleControlPoint(points, idx, closed);
      Vector3 p2 = SampleControlPoint(points, idx + 1, closed);
      Vector3 p3 = SampleControlPoint(points, idx + 2, closed);

      float f2 = f * f;
      float f3 = f2 * f;

      return 0.5f * (
         (2f * p1)
         + ((-p0 + p2) * f)
         + (((2f * p0) - (5f * p1) + (4f * p2) - p3) * f2)
         + ((-p0 + (3f * p1) - (3f * p2) + p3) * f3));
   }

   public static CameraPose GetPose(float elapsedSeconds, MetropolisCameraMode mode, MonitorRole role = MonitorRole.Primary)
   {
      if(role == MonitorRole.Secondary && mode == MetropolisCameraMode.Flythrough)
      {
         return ComputeGrandAerial(elapsedSeconds + SecondaryOrbitPhaseOffsetSeconds, 168f, 76f);
      }

      if(mode == MetropolisCameraMode.GrandAerial)
      {
         float phase = role == MonitorRole.Secondary
            ? elapsedSeconds + SecondaryOrbitPhaseOffsetSeconds
            : elapsedSeconds;
         return ComputeGrandAerial(phase, 158f, 72f);
      }

      if(mode == MetropolisCameraMode.CanyonDive)
      {
         float u = (((elapsedSeconds % CanyonLoopSeconds) + CanyonLoopSeconds) % CanyonLoopSeconds) / CanyonLoopSeconds;
         Vector3 eye = EvaluateCatmullRom(s_canyonEye, u, closed: true);
         Vector3 target = EvaluateCatmullRom(s_canyonTarget, u, closed: true);
         return new CameraPose(eye, target, 46f);
      }

      float flyU = (((elapsedSeconds % LoopSeconds) + LoopSeconds) % LoopSeconds) / LoopSeconds;
      Vector3 flyEye = EvaluateCatmullRom(s_flythroughEye, flyU, closed: true);
      Vector3 flyTarget = EvaluateCatmullRom(s_flythroughTarget, flyU, closed: true);
      float lowBlend = Math.Clamp((42f - flyEye.Y) / 18f, 0f, 1f);
      return new CameraPose(flyEye, flyTarget, 43f + (lowBlend * 4f));
   }

   public static CameraPose ApplyCanvasZoomOut(CameraPose pose, DisplaySpanViewport span)
   {
      float zoomOut = DisplaySpanViewport.ComputeCanvasZoomOutFactor(span);
      if(zoomOut <= 1.0001f)
      {
         return pose;
      }

      Vector3 zoomedEye = pose.Target + ((pose.Eye - pose.Target) * zoomOut);
      return pose with { Eye = zoomedEye };
   }

   public static (Matrix4x4 View, Matrix4x4 Projection, Matrix4x4 ViewProjection, Matrix4x4 InverseViewProjection) CreateViewProjection(
      CameraPose pose,
      float aspectRatio,
      float nearPlane = DefaultNearPlane,
      float farPlane = DefaultFarPlane)
   {
      float safeAspect = MathF.Max(0.1f, aspectRatio);
      float fovRadians = pose.FieldOfViewDegrees * (MathF.PI / 180f);
      var view = Matrix4x4.CreateLookAt(pose.Eye, pose.Target, Vector3.UnitY);
      var projection = Matrix4x4.CreatePerspectiveFieldOfView(fovRadians, safeAspect, nearPlane, farPlane);
      return ComposeViewProjection(view, projection);
   }

   public static (Matrix4x4 View, Matrix4x4 Projection, Matrix4x4 ViewProjection, Matrix4x4 InverseViewProjection) CreateViewProjection(
      CameraPose pose,
      DisplaySpanViewport span,
      float nearPlane = DefaultNearPlane,
      float farPlane = DefaultFarPlane)
   {
      float fovRadians = pose.FieldOfViewDegrees * (MathF.PI / 180f);
      float halfHeightAtNear = nearPlane * MathF.Tan(fovRadians * 0.5f);
      float maxHalfWidthAtNear = nearPlane * MathF.Tan((MaxSpanHorizontalFovDegrees * 0.5f) * (MathF.PI / 180f));

      float unitsPerPixelY = (2.0f * halfHeightAtNear) / MathF.Max(1.0f, span.ReferenceHeight);
      float unitsPerPixelXCap = (2.0f * maxHalfWidthAtNear) / MathF.Max(1.0f, span.VirtualWidth);
      float unitsPerPixel = MathF.Min(unitsPerPixelY, unitsPerPixelXCap);

      float virtualCenterX = span.VirtualWidth * 0.5f;
      float virtualCenterY = span.VirtualHeight * 0.5f;

      float left = (span.ScreenX - virtualCenterX) * unitsPerPixel;
      float right = (span.ScreenX + span.ScreenWidth - virtualCenterX) * unitsPerPixel;
      float top = (virtualCenterY - span.ScreenY) * unitsPerPixel;
      float bottom = (virtualCenterY - (span.ScreenY + span.ScreenHeight)) * unitsPerPixel;

      var view = Matrix4x4.CreateLookAt(pose.Eye, pose.Target, Vector3.UnitY);
      var projection = Matrix4x4.CreatePerspectiveOffCenter(left, right, bottom, top, nearPlane, farPlane);
      return ComposeViewProjection(view, projection);
   }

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

   public static ProjectedPoint? ProjectToScreen(
      Vector3 worldPosition,
      Matrix4x4 viewProjection,
      float viewportWidth,
      float viewportHeight)
   {
      var clip = Vector4.Transform(new Vector4(worldPosition, 1f), viewProjection);
      if(clip.W <= 0.1f)
      {
         return null;
      }

      float invW = 1f / clip.W;
      float ndcX = clip.X * invW;
      float ndcY = clip.Y * invW;
      float ndcZ = clip.Z * invW;
      float x = ((ndcX * 0.5f) + 0.5f) * viewportWidth;
      float y = (0.5f - (ndcY * 0.5f)) * viewportHeight;
      return new ProjectedPoint(x, y, ndcZ, clip.W);
   }

   private static CameraPose ComputeGrandAerial(float seconds, float radius, float baseHeight)
   {
      float angle = (seconds / LoopSeconds) * MathF.PI * 2f;
      var eye = new Vector3(
         MathF.Sin(angle) * radius,
         baseHeight + (MathF.Sin(angle * 2f) * 8f),
         MathF.Cos(angle) * radius);
      var target = new Vector3(-2f, 36f, -18f);
      return new CameraPose(eye, target, 43f);
   }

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
