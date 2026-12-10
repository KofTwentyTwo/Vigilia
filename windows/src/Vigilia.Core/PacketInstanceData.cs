using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Sequential)]
public readonly record struct PacketInstanceData(
   Vector3 Position,
   Vector3 Tangent,
   Vector2 Size,
   Vector4 ColorAndBoost);
