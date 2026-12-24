# Morabaa 7 updater launcher. Downloads pinned revisions and verifies SHA-256.
[CmdletBinding()]
param([switch]$Gui)
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
$guiPath = $null
try {
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/b026c5154bdaaefcfb5c7a908e161167404bbb4e/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne 'C7AF1523CF9E291A748135B4AEDDAAA6CF5311712BBD15CF191146490FC0F43B') { throw 'Updater SHA256 verification failed. No update was started.' }
    Unblock-File -LiteralPath $path
    if ($Gui) {
        $guiPath = Join-Path $env:TEMP ('MorabaaGui_' + [Guid]::NewGuid().ToString('N') + '.ps1')
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/5633ce62c95abd5691ea6a8516f013e1c4f07b0d/MorabaaUpdaterGui.ps1' -OutFile $guiPath -UseBasicParsing
        if ((Get-FileHash -LiteralPath $guiPath -Algorithm SHA256).Hash -ne '18BBE57992ECA29865F6584141539088BDFB6845568B40D642D60F2A3E2D4723') { throw 'GUI SHA256 verification failed. No update was started.' }
        Unblock-File -LiteralPath $guiPath
        & $guiPath -EnginePath $path
    } else {
        & $path
    }
} finally {
    foreach ($file in @($path,$guiPath)) {
        if ($file -and (Test-Path -LiteralPath $file -PathType Leaf)) { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
    }
}
