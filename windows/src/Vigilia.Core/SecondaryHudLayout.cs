namespace Vigilia.Core;

public sealed record SecondaryHudLayout(
   HudRect Header,
   HudRect FleetDeepDive,
   HudRect OpsStreamFull);
