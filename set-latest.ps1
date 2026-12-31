<#
.SYNOPSIS
  Roll back (or forward): point a prayer's address at a version that is already published.

.EXAMPLE
  .\set-latest.ps1 -Slug saint-michel -Version 1.0.0
  https://kyrie-eleison-777.github.io/defense-prayers/saint-michel/ now opens v1.0.0.
  Nothing is deleted; the newer version stays online at its own address.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Slug,
    [Parameter(Mandatory = $true)][string]$Version,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
Import-Module (Join-Path $Root 'scripts\Site.psm1') -Force

$items = Read-Manifest $Root
$prayer = @($items | Where-Object { $_.slug -eq $Slug })[0]
if ($null -eq $prayer) { throw "No prayer '$Slug' in prayers.json." }

$known = @($prayer.versions | ForEach-Object { $_.version })
if ($known -notcontains $Version) { throw "'$Slug' has no version $Version. Published: $($known -join ', ')" }
if (-not (Test-Path (Join-Path $Root "site\$Slug\v$Version\index.html"))) { throw "site\$Slug\v$Version\index.html is missing." }
if ($prayer.latest -eq $Version) { Write-Host "'$Slug' already points to v$Version."; return }

$from = $prayer.latest
$prayer.latest = $Version

Save-Manifest $Root $items
Write-LatestPointer $Root $prayer
Write-SiteIndex $Root $items

Save-AndPush -Root $Root -Message "Point $Slug to v$Version (was v$from)" -NoPush:$NoPush
