using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Represents a 3D camera viewpoint, look-at target, and vertical field of view.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct CameraPose(Vector3 Eye, Vector3 Target, float FieldOfViewDegrees);
