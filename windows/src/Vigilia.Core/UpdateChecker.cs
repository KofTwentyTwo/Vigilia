using System.Globalization;
using System.Net.Http.Headers;
using System.Text.Json;

namespace Vigilia.Core;

/// <summary>
/// Parses Semantic Versions and queries the canonical Gitea Releases API to detect newer Vigilia versions.
/// </summary>
public static class UpdateChecker
{
   /// <summary>
   /// Canonical Gitea Releases API endpoint returning the latest published Vigilia release.
   /// </summary>
   public const string LatestReleaseApiUrl = "https://git.kof22.com/api/v1/repos/KofTwentyTwo/Vigilia/releases/latest";

   /// <summary>
   /// Canonical Gitea Releases web page opened when viewing or downloading updates.
   /// </summary>
   public const string ReleasesPageUrl = "https://git.kof22.com/KofTwentyTwo/Vigilia/releases";

   private const int ExpectedCoreSegments = 3;
   private const int RequestTimeoutSeconds = 6;
   private const string UserAgentProduct = "Vigilia";

   /// <summary>
   /// Compares two SemVer strings (<c>X.Y.Z[-prerelease]</c>, with optional leading <c>v</c>).
   /// </summary>
   /// <param name="left">First version string.</param>
   /// <param name="right">Second version string.</param>
   /// <returns>Negative if <paramref name="left"/> &lt; <paramref name="right"/>, zero if equal, positive if greater.</returns>
   public static int CompareSemVer(string left, string right)
   {
      (int lMaj, int lMin, int lPat, string lPre) = ParseSemVer(left);
      (int rMaj, int rMin, int rPat, string rPre) = ParseSemVer(right);

      int cmp = lMaj.CompareTo(rMaj);
      if(cmp != 0)
      {
         return cmp;
      }

      cmp = lMin.CompareTo(rMin);
      if(cmp != 0)
      {
         return cmp;
      }

      cmp = lPat.CompareTo(rPat);
      if(cmp != 0)
      {
         return cmp;
      }

      bool leftStable = string.IsNullOrEmpty(lPre);
      bool rightStable = string.IsNullOrEmpty(rPre);
      if(leftStable && rightStable)
      {
         return 0;
      }

      if(leftStable != rightStable)
      {
         return leftStable ? 1 : -1;
      }

      return string.Compare(lPre, rPre, StringComparison.OrdinalIgnoreCase);
   }

   /// <summary>
   /// Strips optional leading <c>v</c> and <c>+build</c> metadata from a version string.
   /// </summary>
   /// <param name="rawVersion">Raw assembly informational version or Git tag.</param>
   /// <returns>Clean <c>MAJOR.MINOR.PATCH[-prerelease]</c> display version.</returns>
   public static string NormalizeVersionString(string? rawVersion)
   {
      if(string.IsNullOrWhiteSpace(rawVersion))
      {
         return "0.0.0";
      }

      string trimmed = rawVersion.Trim();
      if(trimmed.StartsWith('v') || trimmed.StartsWith('V'))
      {
         trimmed = trimmed[1..];
      }

      int plusIdx = trimmed.IndexOf('+', StringComparison.Ordinal);
      if(plusIdx >= 0)
      {
         trimmed = trimmed[..plusIdx];
      }

      return trimmed;
   }

   /// <summary>
   /// Evaluates a Gitea <c>/releases/latest</c> JSON payload against the currently running version.
   /// </summary>
   /// <param name="currentVersion">Running Vigilia version string.</param>
   /// <param name="releaseJson">Raw JSON response from Gitea Releases API.</param>
   /// <returns>A structured <see cref="UpdateCheckResult"/>.</returns>
   public static UpdateCheckResult EvaluateLatestReleaseJson(string currentVersion, string releaseJson)
   {
      string currentNorm = NormalizeVersionString(currentVersion);
      using var doc = JsonDocument.Parse(releaseJson);
      JsonElement root = doc.RootElement;

      string? rawTag = root.TryGetProperty("tag_name", out JsonElement tagEl) ? tagEl.GetString() : null;
      string? htmlUrl = root.TryGetProperty("html_url", out JsonElement urlEl) ? urlEl.GetString() : null;
      if(string.IsNullOrWhiteSpace(rawTag))
      {
         return new UpdateCheckResult(false, false, currentNorm, null, ReleasesPageUrl, "Release metadata did not include a version tag.");
      }

      string latestNorm = NormalizeVersionString(rawTag);
      string targetUrl = string.IsNullOrWhiteSpace(htmlUrl) ? ReleasesPageUrl : htmlUrl;
      bool newer = CompareSemVer(latestNorm, currentNorm) > 0;
      string status = newer
         ? $"Update available: v{latestNorm} (you have v{currentNorm})"
         : $"You are up to date (v{currentNorm}).";

      return new UpdateCheckResult(true, newer, currentNorm, latestNorm, targetUrl, status);
   }

   /// <summary>
   /// Queries Gitea Releases asynchronously to check whether a newer Vigilia release is available.
   /// </summary>
   /// <param name="currentVersion">Currently running Vigilia version string.</param>
   /// <param name="cancellationToken">Cancellation token for the HTTP request.</param>
   /// <returns>A structured <see cref="UpdateCheckResult"/>.</returns>
   public static async Task<UpdateCheckResult> CheckForUpdatesAsync(string currentVersion, CancellationToken cancellationToken = default)
   {
      string currentNorm = NormalizeVersionString(currentVersion);
      try
      {
         using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(RequestTimeoutSeconds) };
         http.DefaultRequestHeaders.UserAgent.Add(new ProductInfoHeaderValue(UserAgentProduct, currentNorm));
         http.DefaultRequestHeaders.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));

         using HttpResponseMessage response = await http.GetAsync(LatestReleaseApiUrl, cancellationToken).ConfigureAwait(false);
         if(!response.IsSuccessStatusCode)
         {
            return new UpdateCheckResult(
               false,
               false,
               currentNorm,
               null,
               ReleasesPageUrl,
               $"Could not check for updates (HTTP {(int)response.StatusCode}).");
         }

         string payload = await response.Content.ReadAsStringAsync(cancellationToken).ConfigureAwait(false);
         return EvaluateLatestReleaseJson(currentNorm, payload);
      }
      catch(OperationCanceledException)
      {
         return new UpdateCheckResult(false, false, currentNorm, null, ReleasesPageUrl, "Update check timed out.");
      }
      catch(Exception ex) when(ex is HttpRequestException or JsonException)
      {
         return new UpdateCheckResult(false, false, currentNorm, null, ReleasesPageUrl, "Unable to reach git.kof22.com right now.");
      }
   }

   /// <summary>
   /// Parses a SemVer string into numeric <c>(Major, Minor, Patch)</c> components and optional prerelease suffix.
   /// </summary>
   private static (int Major, int Minor, int Patch, string Prerelease) ParseSemVer(string? version)
   {
      string norm = NormalizeVersionString(version);
      int dashIdx = norm.IndexOf('-', StringComparison.Ordinal);
      string core = dashIdx >= 0 ? norm[..dashIdx] : norm;
      string prerelease = dashIdx >= 0 ? norm[(dashIdx + 1)..] : string.Empty;

      string[] parts = core.Split('.');
      int major = parts.Length > 0 && int.TryParse(parts[0], NumberStyles.Integer, CultureInfo.InvariantCulture, out int m) ? m : 0;
      int minor = parts.Length > 1 && int.TryParse(parts[1], NumberStyles.Integer, CultureInfo.InvariantCulture, out int n) ? n : 0;
      int patch = parts.Length >= ExpectedCoreSegments && int.TryParse(parts[2], NumberStyles.Integer, CultureInfo.InvariantCulture, out int p) ? p : 0;
      return (major, minor, patch, prerelease);
   }
}
