using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Describes a volumetric light shaft positioned in the Metropolis scene.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct GodRaySpec(
   Vector3 BasePosition,
   float Width,
   float Height,
   float LeanX,
   float Intensity);
