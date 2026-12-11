param(
    [switch]$Flash,
    [string]$ProbeSerial,
    [string]$SdkRoot = $env:SITESENSE_SDK_ROOT,
    [string]$ToolchainRoot = $env:SITESENSE_TOOLCHAIN_ROOT,
    [string]$BuildDirectory = (Join-Path $PSScriptRoot 'build_ble')
)
$ErrorActionPreference = 'Stop'
if ($Flash -and [string]::IsNullOrWhiteSpace($ProbeSerial)) {
    throw 'Pass -ProbeSerial with the intended DK J-Link serial when using -Flash. See docs/BUILD.md.'
}
if ($ToolchainRoot) {
    if (!$SdkRoot) { throw '-ToolchainRoot also requires -SdkRoot (or SITESENSE_SDK_ROOT).' }
    $toolchainEnvironmentFile = Join-Path $ToolchainRoot 'environment.json'
    if (!(Test-Path -LiteralPath $toolchainEnvironmentFile -PathType Leaf)) {
        throw "Toolchain environment not found: $toolchainEnvironmentFile"
    }
    $toolchainEnvironment = Get-Content -LiteralPath $toolchainEnvironmentFile -Raw | ConvertFrom-Json
    foreach ($entry in $toolchainEnvironment.env_vars) {
        if ($entry.type -eq 'relative_paths') {
            $envValue = ($entry.values | ForEach-Object { Join-Path $ToolchainRoot $_ }) -join [IO.Path]::PathSeparator
        } else { $envValue = $entry.value }
        if ($entry.existing_value_treatment -eq 'prepend_to') {
            $previousValue = [Environment]::GetEnvironmentVariable($entry.key, 'Process')
            if ($previousValue) { $envValue += [IO.Path]::PathSeparator + $previousValue }
        }
        [Environment]::SetEnvironmentVariable($entry.key, $envValue, 'Process')
    }
}
if ($SdkRoot) {
    $zephyrDirectory = Join-Path $SdkRoot 'zephyr'
    if (!(Test-Path -LiteralPath (Join-Path $zephyrDirectory 'CMakeLists.txt') -PathType Leaf)) {
        throw "SDK root must contain zephyr/CMakeLists.txt: $SdkRoot"
    }
    $env:ZEPHYR_BASE = $zephyrDirectory
}
if (!$env:ZEPHYR_BASE) {
    throw 'Open an nRF Connect SDK v3.4.1 terminal, or pass -SdkRoot and -ToolchainRoot. See docs/BUILD.md.'
}
if ($ToolchainRoot) {
    $pythonExecutable = Join-Path $ToolchainRoot 'opt/bin/python.exe'
    if (!(Test-Path -LiteralPath $pythonExecutable -PathType Leaf)) {
        throw "Toolchain Python not found: $pythonExecutable"
    }
    $westCommand = $pythonExecutable
    $westPrefix = @('-m', 'west')
} else {
    $westExecutable = Get-Command west -ErrorAction SilentlyContinue
    if (!$westExecutable) { throw 'west was not found. Open the SDK terminal or supply both SDK/toolchain paths.' }
    $westCommand = $westExecutable.Source
    $westPrefix = @()
}
& $westCommand @westPrefix build -b nrf52840dk/nrf52840 $PSScriptRoot -d $BuildDirectory --pristine=auto
if ($LASTEXITCODE -ne 0) { throw 'Build failed. The board was not flashed.' }
if ($Flash) {
    & $westCommand @westPrefix flash -d $BuildDirectory --runner jlink --dev-id $ProbeSerial
    if ($LASTEXITCODE -ne 0) { throw 'Flash failed. Check the DK USB connection and debugger tools.' }
}
