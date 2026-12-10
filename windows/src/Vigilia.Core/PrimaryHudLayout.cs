namespace Vigilia.Core;

public sealed record PrimaryHudLayout(
   HudRect Header,
   HudRect FleetTopologyBand,
   HudRect MissionSpotlight,
   HudRect RemoteTicker,
   HudRect OpsStream);
