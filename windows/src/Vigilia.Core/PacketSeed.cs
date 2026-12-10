using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Stores deterministic simulation parameters for a single telemetry packet traversing a route.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct PacketSeed(
   int RouteIndex,
   float LaneOffset,
   int Direction,
   float Phase,
   float Speed,
   float Length,
   float Width,
   int ColorType,
   float YLift,
   float Brightness);
