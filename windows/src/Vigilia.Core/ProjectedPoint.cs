using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Represents a 3D world position projected into 2D viewport coordinates with normalized depth.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct ProjectedPoint(float X, float Y, float NdcZ, float Depth);
