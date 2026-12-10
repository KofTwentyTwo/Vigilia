using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Auto)]
public readonly record struct MistPlumeSpec(
   Vector3 Position,
   float Scale,
   string Tint,
   float Seed);
