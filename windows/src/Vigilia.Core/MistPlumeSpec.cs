using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Describes a volumetric ground-level mist plume billboard in the Metropolis scene.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct MistPlumeSpec(
   Vector3 Position,
   float Scale,
   string Tint,
   float Seed);
