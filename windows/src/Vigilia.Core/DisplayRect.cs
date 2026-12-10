using System.Runtime.InteropServices;

namespace Vigilia.Core;

/// <summary>
/// Represents the virtual-desktop position and dimensions of a single physical display.
/// </summary>
[StructLayout(LayoutKind.Auto)]
public readonly record struct DisplayRect(float X, float Y, float Width, float Height);
