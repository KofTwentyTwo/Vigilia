namespace Vigilia.Core;

/// <summary>
/// Defines the computed panel rectangles for the secondary monitor HUD layout.
/// </summary>
public sealed record SecondaryHudLayout(
   HudRect Header,
   HudRect FleetDeepDive,
   HudRect OpsStreamFull);
