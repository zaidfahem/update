# Morabaa 7 updater launcher. Downloads a pinned revision and verifies SHA-256.
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
try {
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/35b9b0f0ede9bdc20f58e057374a36c7c3a6a343/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne '7549652623BC4DD404EB7EA4D5134BF235ADCC63ED1D1B423FEE8E4A84903F80') { throw 'Updater SHA256 verification failed. No update was started.' }
    Unblock-File -LiteralPath $path
    & $path
} finally {
    if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue }
}
