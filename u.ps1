# Morabaa 7 updater launcher. Downloads a pinned revision and verifies SHA-256.
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
try {
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/5dd24f20faaee83a00c2357f4354f55146aed615/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne '0C85BCA0F2AE19A8A2ED3D3A19E18A507E3B1A13DD6AF9B4A2D80FD69A49F14A') { throw 'Updater SHA256 verification failed. No update was started.' }
    Unblock-File -LiteralPath $path
    & $path
} finally {
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
}
