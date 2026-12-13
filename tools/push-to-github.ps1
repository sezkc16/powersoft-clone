<#
.SYNOPSIS
    Creates a GitHub repository and uploads every project file through the REST
    API. No git install required.

.DESCRIPTION
    - Creates the repo (or reuses it if it already exists).
    - Walks this project directory and PUTs each file as a commit to `main`.
    - Files over the 1 MB contents-API limit are rejected with a clear message
      (this project has none; the icon is 7 KB).

.EXAMPLE
    .\tools\push-to-github.ps1 -Token ghp_xxxxxxxxxxxx -Repo powersoft-clone

.EXAMPLE
    .\tools\push-to-github.ps1 -Token ghp_xxx -Repo powersoft-clone -DryRun
#>
param(
    [Parameter(Mandatory = $true)][string]$Token,
    [string]$Repo = "powersoft-clone",
    [string]$Owner,
    [ValidateSet('public', 'private')][string]$Visibility = 'public',
    [string]$Description = "MLBB utility dylib: collection wall, account readout, auto-buy, local license, UIKit menu",
    [string]$Branch = "main",
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$headers = @{
    Authorization          = "Bearer $Token"
    Accept                 = "application/vnd.github+json"
    "X-GitHub-Api-Version" = "2022-11-28"
    "User-Agent"           = "powersoft-push"
}

function Api {
    param([string]$Method, [string]$Url, $Body)
    if ($DryRun) { return $null }
    if ($Body) {
        return Invoke-RestMethod -Method $Method -Uri $Url -Headers $headers `
            -Body ($Body | ConvertTo-Json -Depth 8 -Compress) -ContentType "application/json"
    }
    return Invoke-RestMethod -Method $Method -Uri $Url -Headers $headers
}

# ---------------------------------------------------------------- who are we
if (-not $Owner) {
    if ($DryRun) {
        $Owner = "<your-login>"
    } else {
        $me = Api GET "https://api.github.com/user"
        $Owner = $me.login
    }
}
Write-Host "owner : $Owner"
Write-Host "repo  : $Repo"
Write-Host "mode  : $Visibility$(if ($DryRun) { ' (dry run)' })"

# ---------------------------------------------------------------- create repo
$existing = $false
if (-not $DryRun) {
    try {
        Api GET "https://api.github.com/repos/$Owner/$Repo" | Out-Null
        $existing = $true
        Write-Host "repo exists, uploading into it"
    } catch {
        if ($_.Exception.Response.StatusCode.value__ -ne 404) { throw }
    }
}

if (-not $existing -and -not $DryRun) {
    $body = @{
        name        = $Repo
        description = $Description
        private     = ($Visibility -eq 'private')
        auto_init   = $true          # gives us a main branch to commit onto
    }
    # POST /user/repos creates under the authenticated account; use /orgs for orgs.
    Api POST "https://api.github.com/user/repos" $body | Out-Null
    Write-Host "repo created"
    Start-Sleep -Seconds 2
}

# ---------------------------------------------------------------- upload files
$skipDirs = @('.git', 'deps', 'libs', 'build', 'node_modules', '.vs', 'bin', 'obj')
$skipExt  = @('.zip', '.dylib', '.a', '.o', '.log')

$files = Get-ChildItem -Path $root -Recurse -File | Where-Object {
    $rel = $_.FullName.Substring($root.Length + 1)
    $parts = $rel -split '[\\/]'
    -not ($parts | Where-Object { $skipDirs -contains $_ }) -and
    -not ($skipExt -contains $_.Extension.ToLower())
} | Sort-Object FullName

Write-Host "files : $($files.Count)"
$i = 0
foreach ($f in $files) {
    $i++
    $rel = $f.FullName.Substring($root.Length + 1).Replace('\', '/')
    $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($f.FullName))

    if ($f.Length -gt 950000) {
        Write-Warning "skip (too big for contents API): $rel  $([math]::Round($f.Length/1MB,2)) MB"
        continue
    }
    if ($DryRun) {
        Write-Host ("  [{0,2}/{1}] {2}  ({3} bytes)" -f $i, $files.Count, $rel, $f.Length)
        continue
    }

    $url = "https://api.github.com/repos/$Owner/$Repo/contents/$rel"
    $payload = @{
        message = "add $rel"
        content = $b64
        branch  = $Branch
    }
    try {
        Api PUT $url $payload | Out-Null
        Write-Host ("  ok  {0}" -f $rel)
    } catch {
        $code = $_.Exception.Response.StatusCode.value__
        if ($code -eq 422) {
            # file already there: fetch its sha and update in place
            $cur = Api GET "$url?ref=$Branch"
            $payload.sha = $cur.sha
            $payload.message = "update $rel"
            Api PUT $url $payload | Out-Null
            Write-Host ("  upd {0}" -f $rel)
        } else {
            Write-Warning ("  FAIL {0} ({1})" -f $rel, $code)
        }
    }
}

if ($DryRun) {
    Write-Host "`ndry run: nothing was sent."
    return
}

Write-Host "`ndone."
Write-Host "repo    : https://github.com/$Owner/$Repo"
Write-Host "actions : https://github.com/$Owner/$Repo/actions"
Write-Host "artifact: Actions -> Build Powersoft -> Powersoft-dylib"
