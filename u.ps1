# Morabaa 7 updater launcher. Downloads a pinned revision and verifies SHA-256.
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
try {
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/5d3ac4685014904547265517d65b9508781a92f9/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne 'CF2CA263351F028909E71129EE15E2FD89385D84ACA8C715F9C1A90FC0864EF7') { throw 'Updater SHA256 verification failed. No update was started.' }
    Unblock-File -LiteralPath $path
    & $path
} finally {
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
}
