# Morabaa 7 updater launcher. Downloads an exact updater revision and verifies its SHA-256 before execution.
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/18f093fab86e17479a584a9e4e578e33a0021bba/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne '12B61FEAFE6DA6D60588C15165E567E63C6F59334D17B5672C00FEC6346632D0') { throw 'Updater SHA256 verification failed. No update was started.' }
Unblock-File -LiteralPath $path
& $path
