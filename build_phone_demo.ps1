param([switch]$Flash)
$ErrorActionPreference = 'Stop'
$toolchainRoot = 'C:\ncs\toolchains\4f5b6ad6dd'
$sdkRoot = 'C:\ncs\v3.4.1'
$toolchainEnv = Get-Content (Join-Path $toolchainRoot 'environment.json') | ConvertFrom-Json
foreach ($entry in $toolchainEnv.env_vars) {
    if ($entry.type -eq 'relative_paths') {
        $envValue = ($entry.values | ForEach-Object { Join-Path $toolchainRoot $_ }) -join ';'
    } else { $envValue = $entry.value }
    if ($entry.existing_value_treatment -eq 'prepend_to') {
        $envValue += ';' + [Environment]::GetEnvironmentVariable($entry.key, 'Process')
    }
    [Environment]::SetEnvironmentVariable($entry.key, $envValue, 'Process')
}
$env:ZEPHYR_BASE = Join-Path $sdkRoot 'zephyr'
$pythonExe = Join-Path $toolchainRoot 'opt\bin\python.exe'
$buildDirectory = Join-Path $PSScriptRoot 'build_ble'
& $pythonExe -m west build -b nrf52840dk/nrf52840 $PSScriptRoot -d $buildDirectory
if ($LASTEXITCODE -ne 0) { throw 'Build failed. The board was not flashed.' }
if ($Flash) {
    & $pythonExe -m west flash -d $buildDirectory
    if ($LASTEXITCODE -ne 0) { throw 'Flash failed. Check the DK USB connection and debugger tools.' }
}
