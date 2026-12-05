# Ali Access Max (based on Arman VPN, GPL-3.0): the same build, under our
# name, with the core built with sing-box's protocols for My configs.
# Builds the Windows app with its core into dist\:
# - Ali-Access-Max-<version>\: arman-vpn.exe (the Flutter app),
#   core\arman-vpn-core.exe (the Go core, which the app starts with -app),
#   and core\arman-vpn-tun.exe (the TUN service, which the app or Setup
#   installs; scripts\build-windows-tun.ps1 says how it is signed), to run
#   here;
# - Ali-Access-<version>-Windows-x64.zip: the portable app, an "Ali Access Max"
#   folder to unpack anywhere (or over an older one);
# - Ali-Access-Max-<version>-Windows-Setup-x64.exe: the installer
#   (app\windows\installer\arman-vpn.iss, Inno Setup 6).
# The app keeps its data (accounts, settings, logs) in user-data beside it.
# The zip and the installer are made from a clean copy, never with a
# user-data folder. The version is "major.minor.patch" from app\pubspec.yaml,
# or -AppVersion (to make a test release for the app's updates); a folder that
# already exists is refused, because a running build locks its files.
# The core and the TUN service get the public half of the update signing key
# (scripts\signing-key.ps1): the app installs only releases whose
# SHA256SUMS.txt its private half signed.
# PowerShell 7: Windows PowerShell 5.1 writes zip paths with backslashes.
#Requires -Version 7
param([string]$AppVersion)
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$match = Select-String -Path "$root\app\pubspec.yaml" -Pattern '^version:\s*(\d+\.\d+\.\d+)'
if (-not $match) { throw 'No version in app\pubspec.yaml' }
$version = $match.Matches[0].Groups[1].Value
if ($AppVersion) { $version = $AppVersion }
$out = "$root\dist\Ali-Access-Max-$version"
if (Test-Path $out) { throw "$out already exists; bump the version in app\pubspec.yaml" }

# Inno Setup's compiler: ISCC on the PATH, else its usual places.
$iscc = (Get-Command ISCC.exe -ErrorAction SilentlyContinue).Source
if (-not $iscc) {
    $iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "$env:ProgramFiles\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $iscc) { throw 'Inno Setup 6 is needed for the installer (winget install JRSoftware.InnoSetup)' }

Push-Location "$root\app"
try {
    # Flutter copies the assets into the build folder but never removes the
    # ones taken out of the app; start from empty copies so old files (such
    # as earlier PNG flags) do not ship.
    foreach ($stale in "build\flutter_assets", "build\windows\x64\runner\Release\data\flutter_assets") {
        if (Test-Path $stale) { Remove-Item -LiteralPath $stale -Recurse -Force }
    }
    # The packages from the local cache when it has them; from pub.dev
    # otherwise (a new machine). pub.dev refuses some requests from some
    # countries (its security advisories), which an offline get avoids.
    flutter pub get --offline
    if ($LASTEXITCODE -ne 0) { flutter pub get }
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
    flutter build windows --release --no-pub --dart-define=APP_VERSION=$version
    if ($LASTEXITCODE -ne 0) { throw 'flutter build failed' }
} finally { Pop-Location }

New-Item -ItemType Directory -Force "$root\dist" | Out-Null
Copy-Item "$root\app\build\windows\x64\runner\Release" $out -Recurse
# Without it the window stays empty on copies of Windows that lack their own
# (app\windows\CMakeLists.txt copies it from the Windows SDK).
if (-not (Test-Path "$out\d3dcompiler_47.dll")) {
    throw 'd3dcompiler_47.dll is not in the build: install the Windows SDK (Visual Studio Installer, C++ desktop development)'
}

$public = & "$PSScriptRoot\signing-key.ps1"
Push-Location "$root\core"
try {
    # The executable's icon and version information (Windows resources).
    $env:APP_VERSION = $version
    go generate ./cmd/arman-vpn-core
    if ($LASTEXITCODE -ne 0) { throw 'go generate failed' }
    $ldflags = "-s -w -X github.com/armanlife/arman-vpn-client/core/internal/version.Current=$version"
    if ($public) { $ldflags += " -X github.com/armanlife/arman-vpn-client/core/internal/signing.Key=$public" }
    # Optional local build settings (scripts\build-local.ps1), for a machine
    # that is set up to add its own. Without that file the ordinary client is
    # built, which is what this repository's sources make on their own.
    $local = @{ Tags = @(); Ldflags = '' }
    if (Test-Path "$PSScriptRoot\build-local.ps1") {
        $local = & "$PSScriptRoot\build-local.ps1"
    }
    $ldflags += $local.Ldflags
    # sing-box's protocols for My configs (internal/customproxy), as the
    # Android library has them.
    $tags = @('with_quic', 'with_utls', 'with_wireguard', 'with_gvisor') + $local.Tags
    go build -trimpath -tags ($tags -join ',') -ldflags $ldflags -o "$out\core\arman-vpn-core.exe" ./cmd/arman-vpn-core
    if ($LASTEXITCODE -ne 0) { throw 'go build failed' }
    & "$PSScriptRoot\build-windows-tun.ps1" -Version $version -Out "$out\core" -PublicKey $public
} finally { Pop-Location }

# The WARP engine (core/internal/warp), when this checkout has it:
# third_party\aether\windows-x64\aether.exe, which CI builds and a local
# build may put there. Without it the build has no WARP.
$warpEngine = "$root\third_party\aether\windows-x64\aether.exe"
if (Test-Path $warpEngine) {
    Copy-Item $warpEngine "$out\core\aether.exe" -Force
} else {
    Write-Host "No WARP engine at $warpEngine; the build has no WARP"
}

# A clean copy named as the user sees it, for the zip and the installer.
$stage = "$root\dist\.stage-$version"
$app = "$stage\Ali Access Max"
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $app | Out-Null
Get-ChildItem $out -Force | Where-Object { $_.Name -notin 'user-data', 'portable' } | Copy-Item -Destination $app -Recurse
# The license (GPL-3.0) and the credit to Arman VPN go with the app.
Copy-Item "$root\LICENSE" "$app\LICENSE.txt"
Set-Content -Path "$app\NOTICE.txt" -Encoding utf8 -Value @"
Ali Access Max $version
https://github.com/painassist/ali-access

Based on Arman VPN by Arman (https://github.com/armanlife/arman-vpn-client),
licensed under the GNU General Public License v3.0 (LICENSE.txt).
My configs run on sing-box (https://github.com/SagerNet/sing-box, GPL-3.0).
"@
try {
    # The zip's name is the one the core's update looks for
    # (core\internal\update: Ali-Access-<version>-Windows-x64.zip).
    $zip = "$root\dist\Ali-Access-$version-Windows-x64.zip"
    Compress-Archive -Path $app -DestinationPath $zip -CompressionLevel Optimal -Force

    $setupName = "Ali-Access-Max-$version-Windows-Setup-x64"
    & $iscc /Q "/DAppVersion=$version" "/DSourceDir=$app" "/DOutputDir=$root\dist" "/DOutputName=$setupName" "$root\app\windows\installer\arman-vpn.iss"
    if ($LASTEXITCODE -ne 0) { throw 'the installer did not build' }
} finally { Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue }

Write-Host "Built $out"
foreach ($f in $zip, "$root\dist\$setupName.exe") {
    Write-Host ("Built {0} ({1:N1} MB)" -f $f, ((Get-Item $f).Length / 1MB))
}
