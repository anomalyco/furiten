<#
.SYNOPSIS
Builds Furiten for Windows: the app, the CLI and the web app in one folder, and a zip of it.

.DESCRIPTION
  pwsh apps/desktop/scripts/bundle-windows.ps1

Leaves apps/desktop/target/release/bundle/windows/<Furiten|Furiten-Dev>-<version>-windows-x64/ holding
furiten-desktop.exe (its icon, version and manifest embedded), furiten.exe (the CLI, which starts the app beside it)
and web\ (the built web app, for web access), and a .zip of that folder's contents. No DLLs ship beside them: the
build uses the static CRT (.cargo/config.toml), and Rune loads Direct3D, DXGI and the other system DLLs by name.

FURITEN_CHANNEL=dev builds Furiten Dev (its own library in %LOCALAPPDATA%\Furiten Dev, the blueprint icon). As with
bundle.sh, FURITEN_RELEASE_CHANNEL is set only by the Release workflow. Prints the folder's path last.
#>
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$desktop = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$root = (Resolve-Path (Join-Path $desktop '../..')).Path
$out = Join-Path $desktop 'target/release/bundle/windows'

$channel = if ($env:FURITEN_CHANNEL) { $env:FURITEN_CHANNEL } else { 'production' }
$envArgs = @()
switch ($channel) {
    'production' { $appName = 'Furiten' }
    'dev' { $appName = 'Furiten Dev'; $envArgs += @('--config', "env.FURITEN_CHANNEL='dev'") }
    default { throw "FURITEN_CHANNEL must be dev or production, not $channel." }
}
switch ($env:FURITEN_RELEASE_CHANNEL) {
    { -not $_ } { break }
    { $_ -in 'stable', 'dev' } { $envArgs += @('--config', "env.FURITEN_RELEASE_CHANNEL='$_'"); break }
    default { throw "FURITEN_RELEASE_CHANNEL must be stable or dev, not $_." }
}

$packageId = cargo pkgid --manifest-path (Join-Path $desktop 'Cargo.toml') -p furiten-desktop
$version = $packageId -replace '^.*[@#]', ''
[Console]::Error.WriteLine("Building $appName $version for Windows...")

Push-Location (Join-Path $root 'apps/web')
try { bun run build | Out-Host } finally { Pop-Location }
# From the root, so .cargo/config.toml's static CRT applies to both builds.
Push-Location $root
try {
    cargo build --release --locked --manifest-path (Join-Path $desktop 'Cargo.toml') -p furiten-desktop @envArgs | Out-Host
    cargo build --release --locked --manifest-path (Join-Path $root 'Cargo.toml') -p furiten @envArgs | Out-Host
} finally { Pop-Location }

$stageName = "$($appName -replace ' ', '-')-$version-windows-x64"
$stage = Join-Path $out $stageName
Remove-Item -Recurse -Force $out -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force -Path $stage | Out-Null
Copy-Item (Join-Path $desktop 'target/release/furiten-desktop.exe') $stage
Copy-Item (Join-Path $root 'target/release/furiten.exe') $stage
Copy-Item -Recurse (Join-Path $root 'apps/web/dist') (Join-Path $stage 'web')

$zip = Join-Path $out "$stageName.zip"
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
[Console]::Error.WriteLine("Built $zip")
Write-Output $stage
