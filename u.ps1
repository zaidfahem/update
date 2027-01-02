# Morabaa 7 updater launcher. Downloads pinned revisions and verifies SHA-256.
[CmdletBinding()]
param([switch]$Gui, [switch]$KeepTerminal, [switch]$ArchiveOldFolder, [switch]$ElevationRetry, [ValidatePattern('^[a-f0-9]{32}$')][string]$CredentialTicket)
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
        $child = Start-Process -FilePath $shell -ArgumentList $options -Verb RunAs -PassThru -ErrorAction Stop
        # Wait only for the elevated launcher, not the independent GUI.
        $child.WaitForExit()
        if ($child.ExitCode -ne 0) { throw "Elevated launcher exited with code $($child.ExitCode)." }
    } catch {
        $cause=$_.Exception.GetBaseException()
        if ($cause -is [ComponentModel.Win32Exception] -and $cause.NativeErrorCode -eq 1223) { Write-Warning 'Administrator request cancelled. No update started.'; return }
        throw
    } finally {
        if ($ticket) { Remove-Item -LiteralPath $ticket -Force -ErrorAction SilentlyContinue }
    }
    if ($Gui -and !$KeepTerminal -and $Host.Name -eq 'ConsoleHost') { $Host.SetShouldExit(0) }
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
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/4b7fa4bc3f66ade3d388b6f0297bb101672cb3c1/AccountingUpdater.ps1' -OutFile $path -UseBasicParsing
    $engineHash='41FABB1A0C2F41A08F82AF7983567CBF5940825FAA3F1E09C504162521D5CCC5'
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $engineHash) { throw 'Updater SHA256 verification failed. No update was started.' }
    Unblock-File -LiteralPath $path
    if ($Gui) {
        $guiPath = Join-Path $env:TEMP ('MorabaaGui_' + [Guid]::NewGuid().ToString('N') + '.ps1')
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/zaidfahem/update/4b1f092c8902ef05d9341c0044cd5c604618b336/MorabaaUpdaterGui.ps1' -OutFile $guiPath -UseBasicParsing
        $guiHash='09B3F937AA1917F129A8815F22C70429B5208039704256AA5D4F9AE33C8CBB54'
        if ((Get-FileHash -LiteralPath $guiPath -Algorithm SHA256).Hash -ne $guiHash) { throw 'GUI SHA256 verification failed. No update was started.' }
        Unblock-File -LiteralPath $guiPath
        Write-Host 'Morabaa GUI build 2027-01-02.4' -ForegroundColor Cyan
        # Transfer ownership of both verified files to a dedicated STA process.
        # Only generated ASCII leaf names enter the command. No user paths or credentials.
        $run = {
            $ErrorActionPreference='Stop'
            $guiFile=Join-Path $env:TEMP 'GUI_LEAF'
            $engineFile=Join-Path $env:TEMP 'ENGINE_LEAF'
            try {
                if ((Get-FileHash -LiteralPath $guiFile -Algorithm SHA256).Hash -ne 'GUI_HASH' -or
                    (Get-FileHash -LiteralPath $engineFile -Algorithm SHA256).Hash -ne 'ENGINE_HASH') {
                    throw 'Updater files changed before startup.'
                }
                $signal=[Threading.EventWaitHandle]::OpenExisting('READY_EVENT')
                try { & $guiFile -EnginePath $engineFile -ReadySignal $signal }
                finally { $signal.Dispose() }
            } catch {
                Add-Type -AssemblyName System.Windows.Forms
                [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Morabaa 7 Updater','OK','Error')
            } finally {
                Remove-Item -LiteralPath $engineFile,$guiFile -Force -ErrorAction SilentlyContinue
            }
        }
        $command=$run.ToString().Replace('GUI_LEAF',[IO.Path]::GetFileName($guiPath)).Replace('ENGINE_LEAF',[IO.Path]::GetFileName($path))
        $command=$command.Replace('GUI_HASH',$guiHash).Replace('ENGINE_HASH',$engineHash)
        $shell=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $argsGui='-NoProfile -STA -ExecutionPolicy RemoteSigned -Command "' + $command + '"'
        $readyName='Local\MorabaaGuiReady_'+[guid]::NewGuid().ToString('N')
        $ready=[Threading.EventWaitHandle]::new($false,[Threading.EventResetMode]::ManualReset,$readyName)
        $argsGui=$argsGui.Replace('READY_EVENT',$readyName)
        try {
        $hostProcess=Start-Process -FilePath $shell -ArgumentList $argsGui -WindowStyle Hidden -PassThru -ErrorAction Stop
        $guiPath=$null
        $path=$null
        $watch=[Diagnostics.Stopwatch]::StartNew()
        try {
            while (!$ready.WaitOne(100)) {
                if ($hostProcess.HasExited) { throw 'Updater closed before showing the login window.' }
                if ($watch.Elapsed.TotalSeconds -ge 60) { throw 'Login window not confirmed after 60 seconds. Check for an updater window before retrying.' }
            }
        } finally { $hostProcess.Dispose() }
        } finally { $ready.Dispose() }
        if (!$KeepTerminal -and $Host.Name -eq 'ConsoleHost') { $Host.SetShouldExit(0) }
    } else {
        & $path -ArchiveOldFolder:$ArchiveOldFolder
    }
} finally {
    if ($ElevationRetry -and $CredentialTicket) { $env:MORABAA_SQL_PASSWORD=$previousCredential }
    foreach ($file in @($path,$guiPath)) {
        if ($file -and (Test-Path -LiteralPath $file -PathType Leaf)) { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
    }
}
