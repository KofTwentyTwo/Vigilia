using System.Numerics;
using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Auto)]
public readonly record struct CameraPose(Vector3 Eye, Vector3 Target, float FieldOfViewDegrees);
