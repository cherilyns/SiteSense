param(
    [string]$ProbeSerial = $env:SITESENSE_PROBE_SERIAL,
    [string]$LoggerPath = $env:SITESENSE_RTT_LOGGER,
    [string]$ToolchainRoot = $env:SITESENSE_TOOLCHAIN_ROOT,
    [string]$BuildDirectory = (Join-Path $PSScriptRoot 'build_ble')
)
$ErrorActionPreference = 'Stop'
if (!$LoggerPath) {
    $loggerCommand = Get-Command JLinkRTTLogger.exe -ErrorAction SilentlyContinue
    if ($loggerCommand) { $LoggerPath = $loggerCommand.Source }
}
if (!$LoggerPath -and $env:ProgramFiles) {
    $seggerDirectory = Join-Path $env:ProgramFiles 'SEGGER'
    if (Test-Path -LiteralPath $seggerDirectory -PathType Container) {
        $loggerCandidate = Get-ChildItem -LiteralPath $seggerDirectory -Directory -Filter 'JLink*' |
            ForEach-Object { Join-Path $_.FullName 'JLinkRTTLogger.exe' } |
            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
            Sort-Object { (Get-Item -LiteralPath $_).LastWriteTime } -Descending |
            Select-Object -First 1
        if ($loggerCandidate) { $LoggerPath = $loggerCandidate }
    }
}
if (!$LoggerPath -or !(Test-Path -LiteralPath $LoggerPath -PathType Leaf)) {
    throw 'Install SEGGER J-Link and add JLinkRTTLogger.exe to PATH, or pass -LoggerPath. See docs/HARDWARE.md.'
}
$loggerExe = $LoggerPath
New-Item -ItemType Directory -Path $BuildDirectory -Force | Out-Null
$logFile = Join-Path $BuildDirectory 'readings-rtt.log'
$statusFile = Join-Path $BuildDirectory 'readings-rtt-status.log'
$errorFile = Join-Path $BuildDirectory 'readings-rtt-errors.log'
$existingLogger = Get-CimInstance Win32_Process -Filter "Name='JLinkRTTLogger.exe'" |
    Where-Object { $_.CommandLine -like ('*' + $logFile + '*') }
if ($existingLogger) {
    Write-Host 'Following the existing live RTT session. Press Ctrl+C to stop viewing.'
    Get-Content -LiteralPath $logFile -Tail 40 -Wait
    return
}
Set-Content -LiteralPath $logFile -Value ''
Write-Host 'Reading PCB output over SWD. Keep the PCB powered. Press Ctrl+C to stop.'
Write-Host 'Close other RTT/debug sessions if the connection fails. Samples may take 60 seconds.'
$loggerArgs = @('-Device', 'nRF52840_xxAA', '-If', 'SWD', '-Speed', '4000', '-RTTChannel', '0', ('"' + $logFile + '"'))
if ($ProbeSerial) { $loggerArgs = @('-USB', $ProbeSerial) + $loggerArgs }
# Reflashing can leave an obsolete RTT signature in RAM. Use the current ELF.
$nmCommand = Get-Command arm-zephyr-eabi-nm -ErrorAction SilentlyContinue
$nmExe = if ($nmCommand) { $nmCommand.Source } elseif ($ToolchainRoot) {
    Join-Path $ToolchainRoot 'opt/zephyr-sdk/gnu/arm-zephyr-eabi/bin/arm-zephyr-eabi-nm.exe'
} else { $null }
$elfFile = Join-Path $BuildDirectory 'renewable_node/zephyr/zephyr.elf'
if ($nmExe -and (Test-Path -LiteralPath $nmExe) -and (Test-Path -LiteralPath $elfFile)) {
    $rttSymbol = & $nmExe $elfFile | Select-String '^([0-9a-fA-F]+)\s+\w\s+_SEGGER_RTT$' | Select-Object -First 1
    if ($rttSymbol) { $loggerArgs = @('-RTTAddress', ('0x' + $rttSymbol.Matches[0].Groups[1].Value)) + $loggerArgs }
}
$loggerProcess = Start-Process -FilePath $loggerExe -ArgumentList $loggerArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput $statusFile -RedirectStandardError $errorFile
try {
    Start-Sleep -Seconds 2
    if ($loggerProcess.HasExited) {
        Get-Content -LiteralPath $statusFile
        Get-Content -LiteralPath $errorFile
        throw 'RTT logger exited. Check power, SWD, and other debugger sessions.'
    }
    Get-Content -LiteralPath $logFile -Wait
} finally {
    if (!$loggerProcess.HasExited) { Stop-Process -Id $loggerProcess.Id }
}
