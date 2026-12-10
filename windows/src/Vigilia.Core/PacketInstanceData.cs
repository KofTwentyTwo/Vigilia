using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Per-instance GPU transform and color payload for a single animated telemetry packet.
/// </summary>
[StructLayout(LayoutKind.Sequential)]
public readonly record struct PacketInstanceData(
   Vector3 Position,
   Vector3 Tangent,
   Vector2 Size,
   Vector4 ColorAndBoost);
