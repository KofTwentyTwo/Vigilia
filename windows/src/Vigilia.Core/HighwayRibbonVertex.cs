using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// GPU vertex layout for a translucent gossamer highway ribbon segment.
/// </summary>
[StructLayout(LayoutKind.Sequential)]
public readonly record struct HighwayRibbonVertex(
   Vector3 Position,
   Vector2 Uv,
   float RouteU,
   float LaneType,
   float Congested,
   float IsConduit);
