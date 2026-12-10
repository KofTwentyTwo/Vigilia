using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Sequential)]
public readonly record struct HighwayRibbonVertex(
   Vector3 Position,
   Vector2 Uv,
   float RouteU,
   float LaneType,
   float Congested,
   float IsConduit);
