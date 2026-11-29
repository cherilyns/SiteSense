param([string]$ProbeSerial = '1050243919')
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
$loggerArgs = @('-Device', 'nRF52840_xxAA', '-If', 'SWD', '-Speed', '4000', '-USB', $ProbeSerial, '-RTTChannel', '0', ('"' + $logFile + '"'))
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
