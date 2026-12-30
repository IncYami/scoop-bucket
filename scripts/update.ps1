[CmdletBinding()]
param([switch] $Commit)

$ErrorActionPreference = 'Stop'
$repo = 'IncYami/Aegisub.MCP'
$manifestPath = Join-Path $PSScriptRoot '..\bucket\aegisub-mcp.json'
$apiUri = "https://api.github.com/repos/$repo/releases/latest"
$headers = @{
    Accept = 'application/vnd.github+json'
    'User-Agent' = 'IncYami-scoop-bucket-updater'
    'X-GitHub-Api-Version' = '2022-11-28'
}

try {
    $release = Invoke-RestMethod -Uri $apiUri -Headers $headers
}
catch {
    $status = 0
    if ($_.Exception.Response -and $_.Exception.Response.StatusCode) {
        $status = [int]$_.Exception.Response.StatusCode
    }
    if ($status -eq 404) {
        Write-Host "No published latest release found for $repo; nothing to update."
        exit 0
    }
    throw
}

if (-not $release -or -not $release.tag_name) {
    Write-Host "No published latest release found for $repo; nothing to update."
    exit 0
}

$tag = [string]$release.tag_name
if ($tag -notmatch '^v(?<version>[0-9]+\.[0-9]+\.[0-9]+)$') {
    Write-Host "Latest tag '$tag' is not a stable vX.Y.Z release; nothing to update."
    exit 0
}
$version = $Matches.version
$releaseUrl = "https://github.com/$repo/releases/download/$tag"
$assetByName = @{}
foreach ($asset in $release.assets) {
    if ($asset.name -and $asset.browser_download_url) {
        $assetByName[[string]$asset.name] = $asset
    }
}
$exeName = 'aegisub-mcp.exe'
$checksumName = 'aegisub-mcp.exe.sha256'
if (-not $assetByName.ContainsKey($exeName) -or -not $assetByName.ContainsKey($checksumName)) {
    Write-Host "Release $tag does not contain both required assets; nothing to update."
    exit 0
}

$expectedExeUrl = "$releaseUrl/$exeName"
$expectedChecksumUrl = "$releaseUrl/$checksumName"
if ($assetByName[$exeName].browser_download_url -cne $expectedExeUrl -or
    $assetByName[$checksumName].browser_download_url -cne $expectedChecksumUrl) {
    throw "Release asset URLs do not match the fixed release URL for $tag."
}

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("scoop-aegisub-mcp-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempDir | Out-Null
try {
    $exePath = Join-Path $tempDir $exeName
    $checksumPath = Join-Path $tempDir $checksumName
    Invoke-WebRequest -Uri $expectedExeUrl -OutFile $exePath
    Invoke-WebRequest -Uri $expectedChecksumUrl -OutFile $checksumPath

    $checksumText = (Get-Content -LiteralPath $checksumPath -Raw).Trim()
    if ($checksumText -notmatch '^(?<hash>[A-Fa-f0-9]{64})[ \t]+\*?aegisub-mcp\.exe$') {
        throw "Checksum file must use sha256sum format for $exeName."
    }
    $publishedHash = $Matches.hash.ToLowerInvariant()
    $downloadedHash = (Get-FileHash -LiteralPath $exePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($downloadedHash -cne $publishedHash) {
        throw "Downloaded executable SHA-256 does not match the published checksum."
    }
}
finally {
    Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}

$existing = $null
if (Test-Path -LiteralPath $manifestPath) {
    $existing = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    if ($existing.version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') {
        throw "Existing manifest version is not a stable X.Y.Z value."
    }
    $currentVersion = [version]$existing.version
    $candidateVersion = [version]$version
    if ($candidateVersion -lt $currentVersion) {
        Write-Host "Release $version is older than manifest $($existing.version); refusing downgrade."
        exit 0
    }
    if ($candidateVersion -eq $currentVersion) {
        $currentHash = [string]$existing.architecture.'64bit'.hash
        if ($currentHash -and $currentHash.ToLowerInvariant() -cne $publishedHash) {
            throw "Release $version has a different hash than the existing manifest; refusing to overwrite it."
        }
        Write-Host "Manifest already tracks release $version; nothing to update."
        exit 0
    }
}

$manifest = [ordered]@{
    version = $version
    description = 'Model Context Protocol server for Aegisub'
    homepage = 'https://github.com/IncYami/Aegisub.MCP'
    license = 'Unknown'
    architecture = [ordered]@{
        '64bit' = [ordered]@{
            url = $expectedExeUrl
            hash = $publishedHash
        }
    }
    bin = $exeName
}
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $manifestPath) | Out-Null

$manifestJson = $manifest | ConvertTo-Json -Depth 8
$manifestJson | Set-Content -LiteralPath $manifestPath -Encoding utf8
Write-Host "Updated bucket/aegisub-mcp.json to $version ($publishedHash)."

if ($Commit) {
    git config user.name 'github-actions[bot]'
    if ($LASTEXITCODE -ne 0) { throw "git config user.name failed with exit code $LASTEXITCODE." }
    git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
    if ($LASTEXITCODE -ne 0) { throw "git config user.email failed with exit code $LASTEXITCODE." }
    git add -- bucket/aegisub-mcp.json
    if ($LASTEXITCODE -ne 0) { throw "git add failed with exit code $LASTEXITCODE." }

    git diff --cached --quiet
    $diffExitCode = $LASTEXITCODE
    if ($diffExitCode -eq 1) {
        git commit -m "Update aegisub-mcp to $version"
        if ($LASTEXITCODE -ne 0) { throw "git commit failed with exit code $LASTEXITCODE." }
        git push origin HEAD:main
        if ($LASTEXITCODE -ne 0) { throw "git push origin HEAD:main failed with exit code $LASTEXITCODE." }
    }
    elseif ($diffExitCode -eq 0) {
        Write-Host 'Manifest has no staged changes; no commit or push needed.'
    }
    else {
        throw "git diff --cached --quiet failed with exit code $diffExitCode."
    }
}
