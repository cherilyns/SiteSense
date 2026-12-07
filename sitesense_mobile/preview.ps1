$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$taskFlutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
$taskFlutter = if ($taskFlutterCommand) { $taskFlutterCommand.Source } else {
    Join-Path $PSScriptRoot '..\..\.tools\flutter\bin\flutter.bat'
}
if (!(Test-Path -LiteralPath $taskFlutter)) {
    throw 'Local Flutter SDK not found. Install Flutter and run: flutter run -d chrome'
}
& $taskFlutter run -d chrome
