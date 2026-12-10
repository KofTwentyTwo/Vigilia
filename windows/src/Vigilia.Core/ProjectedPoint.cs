using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Auto)]
public readonly record struct ProjectedPoint(float X, float Y, float NdcZ, float Depth);
