namespace Vigilia.Core;

/// <summary>
/// Selectable HUD telemetry density presets balancing ambient 3D skyline openness against live Mission Control depth.
/// </summary>
public enum HudDensityPreset
{
   /// <summary>Full ~56% x 60% roaming telemetry panel (Mission, Fleet, Agents, 16-20 Ops rows) plus spire callouts.</summary>
   MissionControl = 0,

   /// <summary>Slim ~44% x 38% roaming telemetry panel (Mission, Fleet, 2 Agents, 6 Ops rows) plus spire callouts.</summary>
   Compact = 1,

   /// <summary>Floating 3D hero spire callouts only, leaving 100% of the skyline unobstructed by the roaming panel.</summary>
   Cinematic = 2,

   /// <summary>Zero text or HUD chrome — pure 3D Grand Mainframe Metropolis only.</summary>
   Pure3D = 3,
}
