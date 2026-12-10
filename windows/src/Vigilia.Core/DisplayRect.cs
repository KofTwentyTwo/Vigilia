using System.Runtime.InteropServices;

namespace Vigilia.Core;

[StructLayout(LayoutKind.Auto)]
public readonly record struct DisplayRect(float X, float Y, float Width, float Height);
