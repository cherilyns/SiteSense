param([string]$ProbeSerial = $env:SITESENSE_PROBE_SERIAL)
$ErrorActionPreference = 'Stop'
$loggerExe = 'C:\Program Files\SEGGER\JLink_V984\JLinkRTTLogger.exe'
$logFile = Join-Path $PSScriptRoot 'build_ble\readings-rtt.log'
$statusFile = Join-Path $PSScriptRoot 'build_ble\readings-rtt-status.log'
$errorFile = Join-Path $PSScriptRoot 'build_ble\readings-rtt-errors.log'
if (!(Test-Path -LiteralPath $loggerExe)) { throw "Missing RTT logger: $loggerExe" }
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
$nmExe = 'C:\ncs\toolchains\4f5b6ad6dd\opt\zephyr-sdk\gnu\arm-zephyr-eabi\bin\arm-zephyr-eabi-nm.exe'
$elfFile = Join-Path $PSScriptRoot 'build_ble\renewable_node\zephyr\zephyr.elf'
if ((Test-Path -LiteralPath $nmExe) -and (Test-Path -LiteralPath $elfFile)) {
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
