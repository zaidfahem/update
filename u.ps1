# Morabaa 7 updater launcher. Downloads pinned revisions and verifies SHA-256.
[CmdletBinding()]
param([switch]$Gui, [switch]$ArchiveOldFolder, [switch]$ElevationRetry, [ValidatePattern('^[a-f0-9]{32}$')][string]$CredentialTicket)
$ErrorActionPreference = 'Stop'
$isAdmin = ([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    if ($ElevationRetry) { throw 'Administrator rights were not granted. No update started.' }
    if (-not $PSCommandPath) { throw 'Download u.ps1 and run it as a file to request administrator rights.' }
    $shell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $options = '-NoProfile -STA -ExecutionPolicy RemoteSigned -File "' + $PSCommandPath + '" -ElevationRetry'
    if ($Gui) { $options += ' -Gui' }
    if ($ArchiveOldFolder) { $options += ' -ArchiveOldFolder' }
    $ticket = $null
    try {
        # Elevation may discard process-only variables. Pass a user-bound DPAPI blob, never a password on the command line.
        if ($env:MORABAA_SQL_PASSWORD) {
            $id=[guid]::NewGuid().ToString('N')
            $ticket = Join-Path ([IO.Path]::GetTempPath()) ('MorabaaUac_' + $id + '.dat')
            $secure = ConvertTo-SecureString -String $env:MORABAA_SQL_PASSWORD -AsPlainText -Force
            try { [IO.File]::WriteAllText($ticket,($secure | ConvertFrom-SecureString)) } finally { $secure.Dispose() }
            $options += ' -CredentialTicket ' + $id
        }
        $child = Start-Process -FilePath $shell -ArgumentList $options -Verb RunAs -Wait -PassThru -ErrorAction Stop
        if ($child.ExitCode -ne 0) { throw "Elevated launcher exited with code $($child.ExitCode)." }
    } catch {
        $cause=$_.Exception.GetBaseException()
        if ($cause -is [ComponentModel.Win32Exception] -and $cause.NativeErrorCode -eq 1223) { Write-Warning 'Administrator request cancelled. No update started.'; return }
        throw
    } finally {
        if ($ticket) { Remove-Item -LiteralPath $ticket -Force -ErrorAction SilentlyContinue }
    }
    return
}
$previousCredential=$env:MORABAA_SQL_PASSWORD
if ($ElevationRetry -and $CredentialTicket) {
    try {
        $ticket=Join-Path ([IO.Path]::GetTempPath()) ('MorabaaUac_' + $CredentialTicket + '.dat')
        $secure=ConvertTo-SecureString -String ([IO.File]::ReadAllText($ticket)) -ErrorAction Stop
        try { $env:MORABAA_SQL_PASSWORD=[Net.NetworkCredential]::new('sa',$secure).Password } finally { $secure.Dispose() }
    } catch { Write-Warning 'Automatic SQL credential unavailable under this Windows account. Manual entry may be required.' }
}
$path = Join-Path $env:TEMP ('MorabaaUpdater_' + [Guid]::NewGuid().ToString('N') + '.ps1')
$guiPath = $null
try {
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/18d99777f76945acf9192aed135e8d91579ed3dc/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne 'AC4EB19D0ABD3E93369D80DEAED49638663803207363CADF3F82797282379D6A') { throw 'Updater SHA256 verification failed. No update was started.' }
    Unblock-File -LiteralPath $path
    if ($Gui) {
        $guiPath = Join-Path $env:TEMP ('MorabaaGui_' + [Guid]::NewGuid().ToString('N') + '.ps1')
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/c68524faec10cb0c9fd8303773b289a51a21411d/MorabaaUpdaterGui.ps1' -OutFile $guiPath -UseBasicParsing
        if ((Get-FileHash -LiteralPath $guiPath -Algorithm SHA256).Hash -ne '340AE3847E66EED4F3ACC32925FC3FCD3295B38E874BC809EE4EB918734ADB7A') { throw 'GUI SHA256 verification failed. No update was started.' }
        Unblock-File -LiteralPath $guiPath
        Write-Host 'Morabaa GUI build 2026-12-28.3' -ForegroundColor Cyan
        & $guiPath -EnginePath $path
    } else {
        & $path -ArchiveOldFolder:$ArchiveOldFolder
    }
} finally {
    if ($ElevationRetry -and $CredentialTicket) { $env:MORABAA_SQL_PASSWORD=$previousCredential }
    foreach ($file in @($path,$guiPath)) {
        if ($file -and (Test-Path -LiteralPath $file -PathType Leaf)) { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
    }
}
