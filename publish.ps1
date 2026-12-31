<#
.SYNOPSIS
  Publish a prayer page as a new version and make it the latest.

.DESCRIPTION
  Copies the page into site/<slug>/v<version>/, points site/<slug>/ at that
  version, rebuilds the home page, then commits, tags <slug>-v<version> and
  pushes. GitHub Actions deploys the site on push.

  An existing version folder is never overwritten.

.EXAMPLE
  .\publish.ps1 -Source C:\path\priere.html -Slug saint-michel -Title "Prière à saint Michel"
  First publish: v1.0.0.

.EXAMPLE
  .\publish.ps1 -Source C:\path\priere.html -Slug saint-michel -Bump patch
  Next version of an existing prayer (title and description are kept).
#>
[CmdletBinding()]
param(
    # An .html file, or a folder that contains index.html (copied with its assets).
    [Parameter(Mandatory = $true)][string]$Source,
    # Lowercase words joined by hyphens; becomes the URL path.
    [Parameter(Mandatory = $true)][string]$Slug,
    # Required on first publish; kept from prayers.json when omitted later.
    [string]$Title,
    [string]$Description,
    [ValidateSet('major', 'minor', 'patch')][string]$Bump = 'minor',
    # Explicit version (x.y.z) instead of -Bump.
    [string]$Version,
    # Commit and tag locally without pushing.
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
Import-Module (Join-Path $Root 'scripts\Site.psm1') -Force

if (-not (Test-Slug $Slug)) { throw "Slug '$Slug' must be lowercase letters and digits joined by hyphens, e.g. saint-michel." }
if (-not (Test-Path $Source)) { throw "Source not found: $Source" }
$Source = (Resolve-Path $Source).Path
if ((Test-Path $Source -PathType Container) -and -not (Test-Path (Join-Path $Source 'index.html'))) {
    throw "Folder $Source has no index.html."
}

$items = Read-Manifest $Root
$prayer = @($items | Where-Object { $_.slug -eq $Slug })[0]

if ($null -eq $prayer) {
    if (-not $Title) { throw "First publish of '$Slug': -Title is required." }
    $prayer = [pscustomobject]@{ slug = $Slug; title = $Title; description = $Description; latest = ''; versions = @() }
    $items = @($items) + $prayer
} else {
    if ($Title) { $prayer.title = $Title }
    if ($PSBoundParameters.ContainsKey('Description')) { $prayer.description = $Description }
}

if ($Version) {
    if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Version '$Version' must look like 1.2.0." }
    $new = $Version
} else {
    $new = Get-NextVersion $prayer $Bump
}

$dest = Join-Path $Root "site\$Slug\v$new"
if (Test-Path $dest) { throw "Version $new of '$Slug' already exists at $dest. Use a new version." }
if (@($prayer.versions | Where-Object { $_.version -eq $new }).Count -gt 0) { throw "Version $new is already listed in prayers.json." }

New-Item -ItemType Directory -Force $dest | Out-Null
if (Test-Path $Source -PathType Container) {
    Copy-Item -Path (Join-Path $Source '*') -Destination $dest -Recurse
} else {
    Copy-Item -Path $Source -Destination (Join-Path $dest 'index.html')
}

$prayer.versions = @($prayer.versions) + [pscustomobject]@{ version = $new; date = (Get-Date -Format 'yyyy-MM-dd') }
$prayer.latest = $new

Save-Manifest $Root $items
Write-LatestPointer $Root $prayer
Write-SiteIndex $Root $items

Save-AndPush -Root $Root -Message "Publish $Slug v$new" -Tag "$Slug-v$new" -NoPush:$NoPush

$owner = 'kyrie-eleison-777'; $repo = 'defense-prayers'
Write-Host ""
Write-Host "Latest:  https://$owner.github.io/$repo/$Slug/latest/   (share this one)"
Write-Host "Fixed:   https://$owner.github.io/$repo/$Slug/v$new/"
