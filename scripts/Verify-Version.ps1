<#
.SYNOPSIS
   Validates strict Semantic Versioning consistency across Vigilia's Rust, Windows,
   and macOS manifests, and optionally validates a Git release tag against them.
.DESCRIPTION
   Reads the version declared in:
     - daemon/Cargo.toml (version)
     - windows/Directory.Build.props (VersionPrefix)
     - macos/project.yml (MARKETING_VERSION)
   Ensures every manifest uses strict MAJOR.MINOR.PATCH SemVer and agrees on the
   exact same version. When -Tag is provided, validates strict vX.Y.Z[-prerelease]
   syntax, checks that the tag's base version matches all manifests, and optionally
   emits version, base_version, and prerelease outputs for GitHub Actions.
.PARAMETER Tag
   Optional Git tag name to validate (e.g. v0.2.0 or v0.2.0-rc.1).
.PARAMETER GitHubOutput
   Optional path to a GitHub Actions GITHUB_OUTPUT file to write parsed outputs.
#>
[CmdletBinding()]
param(
   [string]$Tag = "",
   [string]$GitHubOutput = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$SemVerCorePattern = '^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$'
$SemVerTagPattern = '^v(?<base>(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*))(?:-(?<pre>(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*))?$'

$repoRoot = Split-Path -Parent $PSScriptRoot

<#
.SYNOPSIS
   Extracts a single regex capture group value from a text file.
#>
function Get-ManifestVersion {
   param(
      [Parameter(Mandatory)] [string]$RelativePath,
      [Parameter(Mandatory)] [string]$Pattern,
      [Parameter(Mandatory)] [string]$Label
   )

   $fullPath = Join-Path $repoRoot $RelativePath
   if (-not (Test-Path -LiteralPath $fullPath)) {
      throw "Missing version manifest '$RelativePath' ($Label)."
   }

   $content = Get-Content -LiteralPath $fullPath -Raw
   $match = [regex]::Match($content, $Pattern)
   if (-not $match.Success) {
      throw "Could not parse $Label version from '$RelativePath'."
   }

   $value = $match.Groups[1].Value.Trim()
   if ($value -notmatch $SemVerCorePattern) {
      throw "$Label version '$value' in '$RelativePath' is not strict MAJOR.MINOR.PATCH SemVer."
   }

   return $value
}

$cargoVersion = Get-ManifestVersion -RelativePath "daemon/Cargo.toml" -Pattern '(?m)^version\s*=\s*"([^"]+)"' -Label "Rust Cargo.toml"
$windowsVersion = Get-ManifestVersion -RelativePath "windows/Directory.Build.props" -Pattern '<VersionPrefix>([^<]+)</VersionPrefix>' -Label "Windows Directory.Build.props"
$macosVersion = Get-ManifestVersion -RelativePath "macos/project.yml" -Pattern '(?m)^\s*MARKETING_VERSION:\s*"?([^"\r\n]+)"?' -Label "macOS project.yml"
$readmeVersion = Get-ManifestVersion -RelativePath "README.md" -Pattern '\|\s*\*\*Version\*\*\s*\|\s*`([^`]+)`\s*\|' -Label "README.md"
$installWinVersion = Get-ManifestVersion -RelativePath "docs/INSTALL.md" -Pattern 'Vigilia-([0-9A-Za-z.-]+)-Windows-Setup\.exe' -Label "docs/INSTALL.md (Windows)"
$installMacVersion = Get-ManifestVersion -RelativePath "docs/INSTALL.md" -Pattern 'Vigilia-([0-9A-Za-z.-]+)-macOS\.pkg' -Label "docs/INSTALL.md (macOS)"

$changelogPath = Join-Path $repoRoot "CHANGELOG.md"
if (-not (Test-Path -LiteralPath $changelogPath)) {
   throw "Missing CHANGELOG.md."
}
$changelogContent = Get-Content -LiteralPath $changelogPath -Raw
$changelogPattern = "(?m)^## \[$([regex]::Escape($cargoVersion))\]"
if (-not [regex]::IsMatch($changelogContent, $changelogPattern)) {
   throw "CHANGELOG.md does not contain a release heading '## [$cargoVersion]'."
}

Write-Host "Manifest & documentation versions:"
Write-Host "  daemon/Cargo.toml             : $cargoVersion"
Write-Host "  windows/Directory.Build.props : $windowsVersion"
Write-Host "  macos/project.yml             : $macosVersion"
Write-Host "  README.md                     : $readmeVersion"
Write-Host "  docs/INSTALL.md (Windows)     : $installWinVersion"
Write-Host "  docs/INSTALL.md (macOS)       : $installMacVersion"
Write-Host "  CHANGELOG.md                  : ## [$cargoVersion] present"

if ($cargoVersion -ne $windowsVersion -or $cargoVersion -ne $macosVersion -or $cargoVersion -ne $readmeVersion -or $cargoVersion -ne $installWinVersion -or $cargoVersion -ne $installMacVersion) {
   throw "Version mismatch across manifests/docs: Cargo=$cargoVersion, Windows=$windowsVersion, macOS=$macosVersion, README=$readmeVersion, INSTALL(Win)=$installWinVersion, INSTALL(macOS)=$installMacVersion. Keep all versions aligned before releasing."
}

$resolvedVersion = $cargoVersion
$resolvedBase = $cargoVersion
$isPrerelease = $false

if (-not [string]::IsNullOrWhiteSpace($Tag)) {
   $tagMatch = [regex]::Match($Tag.Trim(), $SemVerTagPattern)
   if (-not $tagMatch.Success) {
      throw "Tag '$Tag' is not valid Semantic Versioning (expected vMAJOR.MINOR.PATCH or vMAJOR.MINOR.PATCH-prerelease)."
   }

   $resolvedBase = $tagMatch.Groups['base'].Value
   $preGroup = $tagMatch.Groups['pre']
   if ($preGroup.Success -and -not [string]::IsNullOrWhiteSpace($preGroup.Value)) {
      $isPrerelease = $true
      $resolvedVersion = "$resolvedBase-$($preGroup.Value)"
   }
   else {
      $resolvedVersion = $resolvedBase
   }

   if ($resolvedBase -ne $cargoVersion) {
      throw "Tag '$Tag' has base version '$resolvedBase', which does not match repository manifests ('$cargoVersion'). Bump manifests to '$resolvedBase' before tagging."
   }

   Write-Host "Tag validation passed: tag=$Tag version=$resolvedVersion prerelease=$isPrerelease"
}
else {
   Write-Host "Version consistency check passed: $resolvedVersion"
}

if (-not [string]::IsNullOrWhiteSpace($GitHubOutput)) {
   @(
      "version=$resolvedVersion"
      "base_version=$resolvedBase"
      "prerelease=$($isPrerelease.ToString().ToLowerInvariant())"
   ) | Out-File -FilePath $GitHubOutput -Encoding utf8 -Append
}
