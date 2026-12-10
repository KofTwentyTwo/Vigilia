namespace Vigilia.Core;

/// <summary>
/// Defines the computed panel rectangles for the primary monitor HUD layout.
/// </summary>
public sealed record PrimaryHudLayout(
   HudRect Header,
   HudRect FleetTopologyBand,
   HudRect MissionSpotlight,
   HudRect RemoteTicker,
   HudRect OpsStream);
