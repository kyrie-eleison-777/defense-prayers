# Shared functions for publish.ps1 and set-latest.ps1.
# Written for Windows PowerShell 5.1 (also runs on PowerShell 7).

Set-StrictMode -Version 2.0

$Utf8NoBom = New-Object System.Text.UTF8Encoding $false

function Write-Utf8File {
    param([string]$Path, [string]$Text)
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, $Utf8NoBom)
}

function ConvertTo-HtmlText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return [System.Net.WebUtility]::HtmlEncode($Text)
}

function Test-Slug {
    param([string]$Slug)
    return $Slug -match '^[a-z0-9]+(-[a-z0-9]+)*$'
}

function Read-Manifest {
    param([string]$Root)
    $path = Join-Path $Root 'prayers.json'
    if (-not (Test-Path $path)) { return ,@() }
    $raw = [System.IO.File]::ReadAllText($path, $Utf8NoBom)
    if ($raw.Trim() -eq '') { return ,@() }
    # Piping through ForEach-Object unwraps the array that Windows PowerShell's
    # ConvertFrom-Json returns as a single object.
    $items = @(ConvertFrom-Json -InputObject $raw | ForEach-Object { $_ })
    foreach ($p in $items) { $p.versions = @($p.versions | ForEach-Object { $_ }) }
    return ,$items
}

function Save-Manifest {
    param([string]$Root, [object[]]$Items)
    $json = ConvertTo-Json -InputObject @($Items) -Depth 6
    Write-Utf8File (Join-Path $Root 'prayers.json') ($json + "`n")
}

function Get-SortedVersions {
    param([object]$Prayer)
    return @($Prayer.versions | Sort-Object { [version]$_.version })
}

function Get-NextVersion {
    param([object]$Prayer, [ValidateSet('major', 'minor', 'patch')][string]$Bump)
    if ($null -eq $Prayer -or @($Prayer.versions).Count -eq 0) { return '1.0.0' }
    $top = [version](Get-SortedVersions $Prayer)[-1].version
    switch ($Bump) {
        'major' { return "$($top.Major + 1).0.0" }
        'minor' { return "$($top.Major).$($top.Minor + 1).0" }
        'patch' { return "$($top.Major).$($top.Minor).$($top.Build + 1)" }
    }
}

function Write-LatestPointer {
    # site/<slug>/latest/ (the address to share) and site/<slug>/ both serve a
    # copy of the latest version folder: no redirect, so the address never changes.
    # Version folders v<x.y.z>/ are kept; everything else is replaced.
    param([string]$Root, [object]$Prayer)
    $dir = Join-Path $Root "site\$($Prayer.slug)"
    $src = Join-Path $dir "v$($Prayer.latest)"
    if (-not (Test-Path (Join-Path $src 'index.html'))) { throw "Missing $src\index.html" }
    Get-ChildItem -LiteralPath $dir -Force |
        Where-Object { -not ($_.PSIsContainer -and $_.Name -match '^v\d+\.\d+\.\d+$') } |
        Remove-Item -Recurse -Force -Confirm:$false
    $latest = Join-Path $dir 'latest'
    New-Item -ItemType Directory -Force $latest | Out-Null
    Copy-Item -Path (Join-Path $src '*') -Destination $latest -Recurse
    Copy-Item -Path (Join-Path $src '*') -Destination $dir -Recurse
}

function Write-SiteIndex {
    # site/index.html: home page listing every prayer, built from prayers.json.
    param([string]$Root, [object[]]$Items)
    $template = [System.IO.File]::ReadAllText((Join-Path $Root 'scripts\index.template.html'), $Utf8NoBom)
    $sb = New-Object System.Text.StringBuilder
    if (@($Items).Count -eq 0) {
        [void]$sb.AppendLine('  <p class="empty">Coming soon.</p>')
    } else {
        [void]$sb.AppendLine('  <ul class="list">')
        foreach ($p in $Items) {
            $slug = $p.slug
            $title = ConvertTo-HtmlText $p.title
            $latest = @($p.versions | Where-Object { $_.version -eq $p.latest })[0]
            [void]$sb.AppendLine('    <li class="card">')
            [void]$sb.AppendLine("      <h2><a href=`"$slug/latest/`">$title</a></h2>")
            if ($p.description) {
                [void]$sb.AppendLine("      <p class=`"desc`">$(ConvertTo-HtmlText $p.description)</p>")
            }
            [void]$sb.AppendLine("      <p class=`"meta`"><span class=`"v`">v$($p.latest)</span> &middot; $($latest.date)</p>")
            $older = @(Get-SortedVersions $p | Where-Object { $_.version -ne $p.latest })
            if ($older.Count -gt 0) {
                [array]::Reverse($older)
                [void]$sb.AppendLine('      <details class="older"><summary>Autres versions &middot; Other versions</summary><ul>')
                foreach ($o in $older) {
                    [void]$sb.AppendLine("        <li><a href=`"$slug/v$($o.version)/`">v$($o.version)</a> &middot; $($o.date)</li>")
                }
                [void]$sb.AppendLine('      </ul></details>')
            }
            [void]$sb.AppendLine('    </li>')
        }
        [void]$sb.AppendLine('  </ul>')
        [void]$sb.AppendLine('  <footer>Chaque pri&egrave;re s&rsquo;ouvre sur sa derni&egrave;re version. Les versions ant&eacute;rieures restent en ligne &agrave; leur propre adresse. &middot; Each prayer opens at its latest version; earlier versions stay online at their own address.</footer>')
    }
    Write-Utf8File (Join-Path $Root 'site\index.html') ($template.Replace('<!--PRAYERS-->', $sb.ToString().TrimEnd()))
}

function Invoke-Git {
    param([string]$Root, [Parameter(ValueFromRemainingArguments = $true)][string[]]$GitArgs)
    & git -C $Root @GitArgs
    if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') failed (exit $LASTEXITCODE)" }
}

function Save-AndPush {
    param([string]$Root, [string]$Message, [string]$Tag, [switch]$NoPush)
    Invoke-Git $Root add -- site prayers.json
    Invoke-Git $Root commit -m $Message -- site prayers.json
    if ($Tag) { Invoke-Git $Root tag -a $Tag -m $Message }
    if ($NoPush) {
        Write-Host "Committed locally (not pushed): $Message"
    } else {
        Invoke-Git $Root push origin HEAD --follow-tags
        Write-Host "Pushed: $Message"
    }
}

Export-ModuleMember -Function *
