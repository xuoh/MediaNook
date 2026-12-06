<#
.SYNOPSIS
    Builds MediaNook Windows x64 Release artifacts:
      1. Portable ZIP package (with pre-configured portable.mode)
      2. Inno Setup installer (.exe) if ISCC.exe is installed
      3. SHA-256 checksum manifest (dist\SHA256SUMS.txt)

.EXAMPLE
    .\scripts\package_release.ps1
    .\scripts\package_release.ps1 -SkipBuild
    .\scripts\package_release.ps1 -SkipInstaller
#>
[CmdletBinding()]
param(
    [switch]$SkipBuild,
    [switch]$SkipInstaller,
    [switch]$RequireInstaller
)

$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$PubspecPath = Join-Path $RepoRoot 'pubspec.yaml'
$ReleaseDir = Join-Path $RepoRoot 'build\windows\x64\runner\Release'
$DistDir = Join-Path $RepoRoot 'dist'
$IssPath = Join-Path $RepoRoot 'installer\medianook.iss'

# 1. Extract semantic version (strip +buildNumber) from pubspec.yaml
$PubspecText = Get-Content -Path $PubspecPath -Raw -Encoding UTF8
if ($PubspecText -notmatch '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)') {
    throw "Could not parse semantic version from $PubspecPath"
}
$AppVersion = $Matches[1]
Write-Host "==> Packaging MediaNook v$AppVersion (Windows x64)" -ForegroundColor Cyan

# 2. Build Flutter Windows Release unless -SkipBuild
if (-not $SkipBuild) {
    Push-Location $RepoRoot
    try {
        Write-Host "==> Running flutter build windows --release ..." -ForegroundColor Cyan
        flutter build windows --release
        if ($LASTEXITCODE -ne 0) {
            throw "flutter build windows --release failed with exit code $LASTEXITCODE"
        }
    } finally {
        Pop-Location
    }
}

# 3. Validate essential runtime binaries in Release output
$RequiredFiles = @(
    'MediaNook.exe',
    'flutter_windows.dll',
    'medianook_speech.dll',
    'data\flutter_assets\AssetManifest.bin'
)
foreach ($rel in $RequiredFiles) {
    $full = Join-Path $ReleaseDir $rel
    if (-not (Test-Path -Path $full)) {
        throw "Required release artifact missing: $full"
    }
}
Write-Host "==> Verified core binaries in $ReleaseDir" -ForegroundColor Green

# 4. Create Portable ZIP with portable.mode marker
if (-not (Test-Path -Path $DistDir)) {
    New-Item -ItemType Directory -Path $DistDir | Out-Null
}

$PortableStage = Join-Path $DistDir "staging_portable_$AppVersion"
if (Test-Path -Path $PortableStage) {
    Remove-Item -Path $PortableStage -Recurse -Force
}
New-Item -ItemType Directory -Path $PortableStage | Out-Null
Copy-Item -Path (Join-Path $ReleaseDir '*') -Destination $PortableStage -Recurse -Force
foreach ($noticeFile in @('LICENSE', 'THIRD_PARTY_NOTICES.md')) {
    $srcNotice = Join-Path $RepoRoot $noticeFile
    if (Test-Path -Path $srcNotice) {
        Copy-Item -Path $srcNotice -Destination $PortableStage -Force
    }
}
Set-Content -Path (Join-Path $PortableStage 'portable.mode') -Value "MediaNook Portable Mode" -Encoding UTF8

$PortableZip = Join-Path $DistDir "MediaNook-$AppVersion-windows-x64-portable.zip"
if (Test-Path -Path $PortableZip) {
    Remove-Item -Path $PortableZip -Force
}
Write-Host "==> Compressing portable ZIP: $PortableZip" -ForegroundColor Cyan
Compress-Archive -Path (Join-Path $PortableStage '*') -DestinationPath $PortableZip -CompressionLevel Optimal
Remove-Item -Path $PortableStage -Recurse -Force

$Artifacts = @($PortableZip)

# 5. Build Inno Setup installer if ISCC.exe is available
if (-not $SkipInstaller) {
    $IsccCandidates = @(
        (Get-Command iscc.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue),
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "${env:ProgramFiles}\Inno Setup 6\ISCC.exe",
        "${env:LOCALAPPDATA}\Programs\Inno Setup 6\ISCC.exe"
    ) | Where-Object { $_ -and (Test-Path -Path $_) }

    $IsccExe = $IsccCandidates | Select-Object -First 1
    if ($IsccExe) {
        Write-Host "==> Compiling Inno Setup installer via $IsccExe ..." -ForegroundColor Cyan
        & $IsccExe "/DAppVersion=$AppVersion" "/DReleaseDir=$ReleaseDir" "/DOutputDir=$DistDir" $IssPath
        if ($LASTEXITCODE -ne 0) {
            throw "Inno Setup compilation failed with exit code $LASTEXITCODE"
        }
        $SetupExe = Join-Path $DistDir "MediaNook-$AppVersion-windows-x64-setup.exe"
        if (Test-Path -Path $SetupExe) {
            $Artifacts += $SetupExe
        }
    } else {
        if ($RequireInstaller) {
            throw "Inno Setup (ISCC.exe) is required when -RequireInstaller is specified."
        }
        Write-Warning "Inno Setup (ISCC.exe) not found; skipped .exe installer compilation. Install Inno Setup 6 and re-run to build the installer."
    }
}

# 6. Write SHA256SUMS.txt
$ChecksumLines = @()
foreach ($file in $Artifacts) {
    $hash = (Get-FileHash -Path $file -Algorithm SHA256).Hash.ToLowerInvariant()
    $name = Split-Path -Path $file -Leaf
    $ChecksumLines += "$hash  $name"
}
$ChecksumsPath = Join-Path $DistDir 'SHA256SUMS.txt'
Set-Content -Path $ChecksumsPath -Value $ChecksumLines -Encoding UTF8

Write-Host ""
Write-Host "==> Release artifacts ready in $DistDir :" -ForegroundColor Green
foreach ($line in $ChecksumLines) {
    Write-Host "    $line"
}
