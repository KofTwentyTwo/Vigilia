using System.Numerics;

namespace Vigilia.Core;

public sealed record MetropolisHeroSlot(
   int SlotIndex,
   float RoleId,
   Vector3 Position,
   float Height,
   float SpireTop,
   float Radius,
   string DefaultTone,
   string RedactedName);
