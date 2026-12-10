using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// GPU vertex layout for Metropolis building and structural geometry.
/// </summary>
[StructLayout(LayoutKind.Sequential)]
public readonly record struct MetropolisVertex(
   Vector3 Position,
   Vector3 Normal,
   Vector2 Uv,
   Vector4 Meta);
