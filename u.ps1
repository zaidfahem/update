# Morabaa 7 updater launcher. Downloads a pinned revision and verifies SHA-256.
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
try {
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/02eedb6718b9c15d5187d82febb7d79c002b1747/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne '009EDEAFAE34D4AEAF9FDBEED77DD25972D7D3A2D8E9B2B67BA51905B6187A89') { throw 'Updater SHA256 verification failed. No update was started.' }
    Unblock-File -LiteralPath $path
    & $path
} finally {
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
}
