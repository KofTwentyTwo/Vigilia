namespace Vigilia.Core;

/// <summary>
/// Represents the current organic lifecycle stage of a satellite workload or service water parcel.
/// </summary>
public enum SatellitePhase
{
   /// <summary>Parcel is vacant open ocean.</summary>
   Empty = 0,

   /// <summary>New pavilion is rising with monumental weight out of the ocean and sea-mist fog (~16s).</summary>
   Emerging = 1,

   /// <summary>Pavilion is fully surfaced, powered on, and actively serving a live thread or service.</summary>
   Active = 2,

   /// <summary>Workload finished; misty conduit evaporates, rooms switch off in clusters, and callout dims (~2 min live / 12s demo).</summary>
   PowerDown = 3,

   /// <summary>Darkened monolith weathers with salt-matte glass, oxidized steel, rare flickering rooms, and subtle upper bay erosion.</summary>
   Weathering = 4,

   /// <summary>Dead building develops a subtle settling tilt and slowly sinks back into the ocean waves and mist.</summary>
   Submerging = 5,

   /// <summary>Parcel was reclaimed when full; existing decayed building smoothly sinks over ~12s before the replacement rises.</summary>
   Evicting = 6,
}
