using System.Numerics;

namespace Vigilia.Core;

/// <summary>
/// Defines the world-space placement, architectural bounds, and default styling of a Metropolis entity slot.
/// </summary>
public sealed record MetropolisHeroSlot(
   int SlotIndex,
   float RoleId,
   Vector3 Position,
   float Height,
   float SpireTop,
   float Radius,
   string DefaultTone,
   string RedactedName);
