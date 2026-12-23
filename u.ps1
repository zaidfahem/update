# Morabaa 7 updater launcher. Downloads an exact updater revision and verifies its SHA-256 before execution.
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/25ca89d5481fee8bd34c0cafc302a689617bc844/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne '74FDD97459B022427D9A9C3259CA39E85E9A7854AE939946B70FCD94E012A640') { throw 'Updater SHA256 verification failed. No update was started.' }
Unblock-File -LiteralPath $path
& $path
