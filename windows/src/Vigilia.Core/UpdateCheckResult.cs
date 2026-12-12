namespace Vigilia.Core;

/// <summary>
/// Represents the outcome of a live Vigilia release update check against Gitea Releases.
/// </summary>
/// <param name="Succeeded">Whether the release endpoint responded with parseable metadata.</param>
/// <param name="UpdateAvailable">Whether a strictly newer release version exists than the running version.</param>
/// <param name="CurrentVersion">Normalized currently running SemVer string.</param>
/// <param name="LatestVersion">Latest release SemVer string reported by the forge, when available.</param>
/// <param name="ReleaseUrl">Clickable browser URL for the latest release page.</param>
/// <param name="StatusMessage">Concise human-readable status message for UI display.</param>
public sealed record UpdateCheckResult(
   bool Succeeded,
   bool UpdateAvailable,
   string CurrentVersion,
   string? LatestVersion,
   string? ReleaseUrl,
   string StatusMessage);
