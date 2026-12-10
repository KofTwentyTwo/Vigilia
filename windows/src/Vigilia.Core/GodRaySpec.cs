using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Auto)]
public readonly record struct GodRaySpec(
   Vector3 BasePosition,
   float Width,
   float Height,
   float LeanX,
   float Intensity);
