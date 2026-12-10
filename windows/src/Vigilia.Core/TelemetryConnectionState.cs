namespace Vigilia.Core;

/// <summary>
/// Represents the current connectivity state of the telemetry SSE stream client.
/// </summary>
public enum TelemetryConnectionState
{
   Reconnecting = 0,
   Connected = 1,
   Demo = 2,
}
