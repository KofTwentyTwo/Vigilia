using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Sequential)]
public readonly record struct MetropolisVertex(
   Vector3 Position,
   Vector3 Normal,
   Vector2 Uv,
   Vector4 Meta);
