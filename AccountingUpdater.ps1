# Accounting updater - pilot version for Windows PowerShell 5.1.
# Run from a folder OUTSIDE the installed application. Do not put the ZIP there.
# No database migration or automatic database restore is performed.
[CmdletBinding()]
param([hashtable]$UiContext, [switch]$ArchiveOldFolder)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Test-StopUpdate {
    if ($UiContext -and $UiContext['StopRequested']) {
        $err = [OperationCanceledException]::new('Stopped by operator.')
        $err.Data['OperatorStop']=$true
        throw $err
    }
}

# Optional graphical front end uses the same engine. Console prompts stay available.
function Read-UpdaterInput([string]$Message, [switch]$AsSecureString) {
    if (-not $UiContext) {
        if ($AsSecureString) { return (Read-Host $Message -AsSecureString) }
        return (Read-Host $Message)
    }
    Test-StopUpdate
    if ($Message -eq 'Press Enter to exit') { return '' }
    if ($UiContext.Presets.ContainsKey($Message)) {
        $answer = $UiContext.Presets[$Message]
        $UiContext.Presets.Remove($Message)
        return $answer
    }
    $request = [hashtable]::Synchronized(@{ Message=$Message; Secure=[bool]$AsSecureString; Value=$null; Signal=(New-Object System.Threading.ManualResetEventSlim($false)) })
    $UiContext.Requests.Enqueue($request)
    try { $request.Signal.Wait(); Test-StopUpdate; return $request.Value } finally { $request.Signal.Dispose() }
}
function Invoke-VerifiedTransfer([string]$Executable,[string[]]$Options,[string]$Url,[string]$Path,[long]$Size,[string]$Hash,[switch]$QuietProgress) {
    Test-StopUpdate
    if ($Size -le 0 -or $Hash -notmatch '^[a-fA-F0-9]{64}$') { throw 'Invalid package metadata.' }
    if ((Test-Path -LiteralPath $Path) -and ((Get-Item -LiteralPath $Path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe download file.' }
    $child = New-Object Diagnostics.Process
    $client=$null;$response=$null
    if($Executable){$child.StartInfo.FileName = $Executable}
    $child.StartInfo.UseShellExecute = $false
    $child.StartInfo.CreateNoWindow = $true
    $child.StartInfo.RedirectStandardOutput = $true
    $child.StartInfo.RedirectStandardError = $true
    $started = $false
    $sha = [Security.Cryptography.SHA256]::Create()
    $file = $null
    try {
        $file = [IO.File]::Open($Path,'OpenOrCreate','ReadWrite','None')
        $offset = $file.Length
        if ($offset -gt $Size) { throw 'Unexpected partial package size.' }
        $buffer = New-Object byte[] 131072
        # Only read the existing prefix on resume. Hash new bytes directly from the response stream.
        while ($file.Position -lt $offset) {
            Test-StopUpdate
            $n = $file.Read($buffer,0,$buffer.Length)
            if (!$n) { throw 'Cannot read partial package.' }
            $null = $sha.TransformBlock($buffer,0,$n,$null,0)
        }
        if ($offset -lt $Size) {
            if (!$Executable) {
                Add-Type -AssemblyName System.Net.Http
                $handler=[Net.Http.HttpClientHandler]::new()
                $handler.AllowAutoRedirect=$false
                $client=[Net.Http.HttpClient]::new($handler)
                $client.Timeout=[TimeSpan]::FromSeconds(30)
                if ($offset) { $client.DefaultRequestHeaders.Range=[Net.Http.Headers.RangeHeaderValue]::new($offset,$null) }
                $task=$client.GetAsync($Url,[Net.Http.HttpCompletionOption]::ResponseHeadersRead)
                while(!$task.Wait(150)){Test-StopUpdate}
                $response=$task.GetAwaiter().GetResult()
                if ($response.StatusCode -eq 206) {
                    $range=$response.Content.Headers.ContentRange
                    if(!$range -or $range.From -ne $offset -or $range.Length -ne $Size){throw 'Unexpected download range.'}
                } elseif ($response.StatusCode -eq 200) {
                    if ($offset) { $file.SetLength(0);$file.Position=0;$offset=0;$sha.Initialize() }
                } else {throw "Download returned HTTP $([int]$response.StatusCode)."}
                $stream=$response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
            } else {
            $parts = @('-q','--silent','--show-error') + $Options
            if ($offset) { $parts += @('--continue-at',"$offset") }
            $parts += @('--output','-','--url',$Url)
            $child.StartInfo.Arguments = ($parts | ForEach-Object {
                if ($_.Contains('"') -or $_.EndsWith('\')) { throw 'Invalid download argument.' }
                '"' + $_ + '"'
            }) -join ' '
            $started = $child.Start()
            if (!$started) { throw 'Cannot start curl.' }
            $errors = $child.StandardError.ReadToEndAsync()
            $stream = $child.StandardOutput.BaseStream
            }
            $clock = [Diagnostics.Stopwatch]::StartNew()
            $next = if($QuietProgress){[long]::MaxValue}else{0}
            $filled = 0
            while ($true) {
                $read = $stream.ReadAsync($buffer,$filled,($buffer.Length-$filled))
                $idle=[Diagnostics.Stopwatch]::StartNew()
                while (!$read.Wait(150)) { Test-StopUpdate; if($idle.Elapsed.TotalSeconds -gt 35){throw "Download stalled."} }
                $filled += $read.Result
                if ($read.Result -and $filled -lt $buffer.Length -and $clock.ElapsedMilliseconds -lt $next) { continue }
                Test-StopUpdate
                if ($file.Position + $filled -gt $Size) { throw 'Package exceeds expected size.' }
                if ($filled) {
                    $file.Write($buffer,0,$filled)
                    $null = $sha.TransformBlock($buffer,0,$filled,$null,0)
                    $filled = 0
                }
                if (!$read.Result) { break }
                if (!$QuietProgress -and $clock.ElapsedMilliseconds -ge $next) {
                    $next = $clock.ElapsedMilliseconds + 500
                    $done = $file.Position
                    $pct = [Math]::Min(99,[int][Math]::Floor(100.0*$done/$Size))
                    $rate = ($done-$offset)/[Math]::Max(0.01,$clock.Elapsed.TotalSeconds)
                    $speed = [math]::Round($rate/1MB,2)
                    $eta = [TimeSpan]::FromSeconds([Math]::Ceiling(($Size-$done)/$rate)).ToString('hh\:mm\:ss')
                    if ($UiContext) { Write-Host "$pct $Size $pct $done 0 0 $($speed)M 0 --:--:-- 00:00:00 $eta $($speed)M" }
                    else { Write-Host "$pct%  $speed MB/s  ETA $eta" }
                }
            }
            if($started){
            while (!$child.WaitForExit(150)) { Test-StopUpdate }
            Test-StopUpdate
            if ($child.ExitCode -ne 0) {
                if ($errors.Result) { Write-Warning $errors.Result.Trim() }
                return $child.ExitCode
            }
            }
        }
        if ($file.Length -ne $Size) { return 18 }
        $null = $sha.TransformFinalBlock($buffer,0,0)
        if ([BitConverter]::ToString($sha.Hash).Replace('-','') -ne $Hash) {
            $file.SetLength(0)
            throw 'Package SHA256 mismatch. Download discarded.'
        }
        $file.Flush()
        return 0
    } finally {
        try { if ($started -and !$child.HasExited) { $child.Kill(); $child.WaitForExit() } }
        finally { if($response){$response.Dispose()}; if($client){$client.Dispose()}; $child.Dispose(); $sha.Dispose(); if ($file) { $file.Dispose() } }
    }
}
function Get-LocalSqlPasswordPath([string]$Server) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { $id = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Server.Trim().ToLowerInvariant())))).Replace('-','') } finally { $sha.Dispose() }
    Join-Path (Join-Path $env:LOCALAPPDATA 'MorabaaUpdaterCredentials') ($id + '.dpapi')
}
function Get-LocalSqlPassword([string]$Server) {
    try {
        $path = Get-LocalSqlPasswordPath $Server
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $item = Get-Item -LiteralPath $path -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unsafe credential file.' }
            return ((Get-Content -LiteralPath $path -Raw).Trim() | ConvertTo-SecureString -ErrorAction Stop)
        }
    } catch { Write-Warning 'Stored SQL credential unavailable. Enter it again.' }
    return $null
}
function Save-LocalSqlPassword([string]$Server, [Security.SecureString]$Password) {
    try {
        $path = Get-LocalSqlPasswordPath $Server
        $folder = Split-Path -Parent $path
        $null = New-Item -ItemType Directory -Path $folder -Force
        $item = Get-Item -LiteralPath $folder -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unsafe credential folder.' }
        if (Test-Path -LiteralPath $path) {
            $file = Get-Item -LiteralPath $path -Force
            if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe credential file.' }
        }
        # DPAPI, tied to this Windows user and computer; never log the value.
        $Password | ConvertFrom-SecureString | Set-Content -LiteralPath $path -Encoding ASCII -ErrorAction Stop
        Write-Host 'SQL credential saved encrypted for this Windows user.' -ForegroundColor Cyan
    } catch { Write-Warning 'Unable to save the local encrypted SQL credential. Backup will continue.' }
}
# Access service credentials are provisioned by the operator once per authorized Windows user.
# Never embed Cloudflare or SQL credentials in the public updater.
function Get-LaunchSqlPassword {
    $value = [Environment]::GetEnvironmentVariable('MORABAA_SQL_PASSWORD','Process')
    if ([string]::IsNullOrEmpty($value)) { return $null }
    try { return (ConvertTo-SecureString -String $value -AsPlainText -Force) }
    finally { $value = $null }
}

$script:SkipCachedSqlPassword = $false
function Ask([string]$Message) {
    $value = (Read-UpdaterInput $Message).Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { throw "A value is required: $Message" }
    return $value
}
function Test-Within([string]$Child, [string]$Parent) {
    $c = [IO.Path]::GetFullPath($Child).TrimEnd('\')
    $p = [IO.Path]::GetFullPath($Parent).TrimEnd('\')
    return $c.Equals($p, 'OrdinalIgnoreCase') -or $c.StartsWith($p + '\', 'OrdinalIgnoreCase')
}
function Assert-PlainTree([string]$Root) {
    $item = Get-Item -LiteralPath $Root -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Reparse point: $Root" }
    foreach ($child in Get-ChildItem -LiteralPath $Root -Force) {
        if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Reparse point not supported: $($child.FullName)"
        }
        if ($child.PSIsContainer) { Assert-PlainTree $child.FullName }
    }
}
function Invoke-FileCopy([string]$Source, [string]$Destination, [switch]$Overlay) {
    $copy = if ($Overlay) { '/COPY:DAT' } else { '/COPY:DATS' }
    $extra = if ($Overlay) { @('/IS', '/IT') } else { @() }
    & robocopy.exe $Source $Destination /E $copy /DCOPY:DAT /R:1 /W:1 /XJ /NP /NFL /NDL @extra | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Robocopy failed (code $LASTEXITCODE)." }
}
function Get-TargetProcesses([string]$Root, [string[]]$TargetExeNames) {
    $names = @($TargetExeNames | ForEach-Object {
        [Management.Automation.WildcardPattern]::Escape([IO.Path]::GetFileNameWithoutExtension($_))
    } | Sort-Object -Unique)
    if (!$names.Count) { return }
    foreach ($proc in Get-Process -Name $names -ErrorAction SilentlyContinue) {
        if ($proc.HasExited) { continue }
        $path = $null
        try { $path = $proc.Path } catch {}
        if (!$path -and !$proc.HasExited) {
            $row = Get-CimInstance Win32_Process -Filter "ProcessId=$($proc.Id)" -Property ExecutablePath -ErrorAction Stop
            if ($row) { $path = $row.ExecutablePath }
        }
        if ($proc.HasExited) { continue }
        if (!$path) { throw "Cannot verify path for $($proc.ProcessName) (PID $($proc.Id))." }
        if (($TargetExeNames -contains [IO.Path]::GetFileName($path)) -and (Test-Within $path $Root)) { $proc }
    }
}

function Close-UpdateTargets([string]$Root, [string[]]$TargetExeNames, [bool]$Saved) {
    $running = @(Get-TargetProcesses $Root $TargetExeNames)
    if (!$running.Count) { return }
    foreach ($p in $running) {
        Test-StopUpdate
        if ($p.HasExited) { continue }
        Write-Host "Closing $($p.ProcessName) (PID $($p.Id))..."
        try { $null = $p.CloseMainWindow() } catch { if (!$p.HasExited) { throw } }
    }
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $previous = ''
    do {
        Test-StopUpdate
        $pending = @($running | Where-Object { !$_.HasExited })
        if (!$pending.Count) { break }
        $label = ($pending | ForEach-Object { "$($_.ProcessName) (PID $($_.Id))" }) -join ', '
        if ($label -ne $previous) { Write-Host "Waiting up to 3s total: $label"; $previous = $label }
        $left = 3000 - $clock.ElapsedMilliseconds
        if ($left -le 0) { break }
        Start-Sleep -Milliseconds ([Math]::Min(100, [int]$left))
    } while ($true)
    if ($pending.Count) {
        if (!$Saved -and (Read-UpdaterInput "Work saved? Type YES to force close $label") -ne 'YES') {
            throw 'Force close declined. Save your work and close the program before retrying.'
        }
        foreach ($p in $pending) {
            Test-StopUpdate
            if ($p.HasExited) { continue }
            Write-Host "Force closing $($p.ProcessName) (PID $($p.Id))..." -ForegroundColor Yellow
            try { $p.Kill() } catch { if (!$p.HasExited) { throw } }
        }
        # Allow asynchronous termination to finish, without a fixed sleep per process.
        $clock.Restart()
        foreach ($p in $pending) {
            $left = 1000 - $clock.ElapsedMilliseconds
            if ($left -gt 0 -and !$p.HasExited) { $null = $p.WaitForExit([int]$left) }
        }
    }
    $remaining = @(Get-TargetProcesses $Root $TargetExeNames)
    if ($remaining.Count) {
        $label = ($remaining | ForEach-Object { "$($_.ProcessName) (PID $($_.Id))" }) -join ', '
        throw "Still running or reopened: $label. Close before retrying."
    }
}

function Invoke-UpdateStep([string]$Name, [scriptblock]$Action, [switch]$Optional) {
    while ($true) {
        try {
            Test-StopUpdate
            Write-Host "STEP: $Name" -ForegroundColor Cyan
            return & $Action
        }
        catch {
            if ($_.Exception.Data.Contains('RollbackIncomplete')) { throw }
            Test-StopUpdate
            if ($_.Exception.Data.Contains('ServerChoiceCancelled') -or $_.Exception.Data.Contains('RollbackIncomplete') -or $_.Exception.Data.Contains('VersionBlocked')) { throw }
            Write-Warning "$Name failed: $($_.Exception.Message)"
            $prompt = if ($Optional) { 'Enter = retry this step, 0 = skip this step' } else { 'Enter = retry this step, 0 = cancel update' }
            if ($UiContext -and $_.Exception.Data.Contains('EmptyServerFile')) {
                $emptyFile = [string]$_.Exception.Data['EmptyServerFile']
                if ($Name -eq 'Find installation') {
                    $UiContext.InstallPath = [IO.Path]::GetDirectoryName($emptyFile)
                    $UiContext.ManualPath = $true
                }
                $prompt = 'EmptyServerFile|' + $emptyFile
            }
            do { $choice = (Read-UpdaterInput $prompt).Trim() } while ($choice -ne '' -and $choice -ne '0')
            if ($choice -eq '0') {
                if ($Optional) { Write-Warning "$Name skipped by operator."; return }
                throw
            }
        }
    }
}
function Get-UpdateTarget([string]$Root, [string]$RelativePath) {
    $path = [IO.Path]::GetFullPath((Join-Path $Root $RelativePath))
    if ($path -ieq $Root -or -not (Test-Within $path $Root)) { throw "Unsafe file path: $RelativePath" }
    return $path
}
# Only change the ReadOnly, Hidden and System flags on the exact target file.
# Do not change ACLs, ownership, unrelated files or directory attributes.
function Get-UpdateFileProtection([string]$Path) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unsafe file: $Path" }
    return ([int]$item.Attributes -band 7)
}
function Set-UpdateFileProtection([string]$Path, [int]$Flags) {
    $desired = $Flags -band 7
    if ((Get-UpdateFileProtection $Path) -eq $desired) { return }
    # attrib.exe changes only the named flags; it does not cast all NTFS
    # attribute bits to the .NET FileAttributes enum (older PowerShell
    # versions reject newer Windows/cloud-file attribute values).
    $attribExe = Join-Path $env:windir 'System32\attrib.exe'
    & $attribExe -R -S -H $Path | Out-Null
    if ($LASTEXITCODE -ne 0 -or (Get-UpdateFileProtection $Path) -ne 0) {
        throw "Unable to clear file attributes: $Path"
    }
    if ($desired -ne 0) {
        $options = @()
        if ($desired -band 1) { $options += '+R' }
        if ($desired -band 2) { $options += '+H' }
        if ($desired -band 4) { $options += '+S' }
        & $attribExe @options $Path | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Unable to restore file attributes: $Path" }
    }
    if ((Get-UpdateFileProtection $Path) -ne $desired) { throw "Unable to set file attributes: $Path" }
}
function Invoke-TransactionalUpdate([string]$Payload, [string]$Root, [string]$Work, [string]$ConfigPath, [string[]]$TargetExes) {
    Assert-PlainTree $Root
    Assert-PlainTree $Payload
    if (@(Get-TargetProcesses $Root $TargetExes).Count -gt 0) { throw 'Application has reopened. Close it before retrying.' }
    $configHash = (Get-FileHash -LiteralPath $ConfigPath -Algorithm SHA256).Hash
    $journal = Join-Path $Work ('rollback_' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $journal
    $snapshotDir = Join-Path $journal 'original_files'
    $null = New-Item -ItemType Directory -Path $snapshotDir
    $plan = New-Object 'System.Collections.Generic.List[object]'
    $dirs = New-Object 'System.Collections.Generic.List[object]'
    $touched = New-Object 'System.Collections.Generic.List[object]'
    $createdDirs = New-Object 'System.Collections.Generic.List[string]'

    # Build a complete, verified rollback snapshot before changing live files.
    foreach ($dir in @(Get-ChildItem -LiteralPath $Payload -Directory -Recurse -Force | Sort-Object { $_.FullName.Length })) {
        Test-StopUpdate
        $rel = $dir.FullName.Substring($Payload.Length).TrimStart('\')
        $dest = Get-UpdateTarget $Root $rel
        if (Test-Path -LiteralPath $dest -PathType Leaf) { throw "File blocks update directory: $dest" }
        $dirs.Add([pscustomobject]@{ Relative=$rel; Destination=$dest; Existed=(Test-Path -LiteralPath $dest -PathType Container) })
    }
    foreach ($file in @(Get-ChildItem -LiteralPath $Payload -File -Recurse -Force)) {
        Test-StopUpdate
        $rel = $file.FullName.Substring($Payload.Length).TrimStart('\')
        if ($rel -ieq 'ServerName.txt') { continue }
        $dest = Get-UpdateTarget $Root $rel
        if (Test-Path -LiteralPath $dest -PathType Container) { throw "Directory blocks update file: $dest" }
        $old = Test-Path -LiteralPath $dest -PathType Leaf
        $original = $null
        $oldHash = $null
        $oldProtection = 0
        if ($old) {
            $oldProtection = Get-UpdateFileProtection $dest
            $original = Get-UpdateTarget $snapshotDir $rel
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $original) -Force
            Copy-Item -LiteralPath $dest -Destination $original -Force -ErrorAction Stop
            $oldHash = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
            if ((Get-FileHash -LiteralPath $original -Algorithm SHA256).Hash -ne $oldHash) {
                throw "Rollback snapshot hash mismatch: $rel"
            }
        }
        $plan.Add([pscustomobject]@{
            Relative=$rel; Source=$file.FullName; Destination=$dest
            Existed=$old; Original=$original; OriginalHash=$oldHash; OriginalProtection=$oldProtection
            NewHash=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        })
    }
    [pscustomobject]@{ InstallRoot=$Root; Files=$plan.ToArray(); Directories=$dirs.ToArray() } |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $journal 'manifest.json') -Encoding UTF8
    Write-Host "Verified rollback snapshot: $journal" -ForegroundColor Cyan
    if (@(Get-TargetProcesses $Root $TargetExes).Count -gt 0) { throw 'Application has reopened. No files changed.' }
    try {
        foreach ($dir in $dirs) {
            Test-StopUpdate
            if (-not $dir.Existed) {
                if (Test-Path -LiteralPath $dir.Destination) { throw "Unexpected directory appeared: $($dir.Destination)" }
                $null = New-Item -ItemType Directory -Path $dir.Destination -ErrorAction Stop
                $createdDirs.Add($dir.Destination)
            }
        }
        foreach ($entry in $plan) {
            Test-StopUpdate
            if ($entry.Existed) {
                if (-not (Test-Path -LiteralPath $entry.Destination -PathType Leaf) -or
                    (Get-FileHash -LiteralPath $entry.Destination -Algorithm SHA256).Hash -ne $entry.OriginalHash) {
                    throw "Original file changed since snapshot: $($entry.Relative)"
                }
            } elseif (Test-Path -LiteralPath $entry.Destination) { throw "Unexpected file appeared: $($entry.Relative)" }
            $touched.Add($entry) # Include partial writes and attribute changes in rollback.
            if ($entry.Existed) { Set-UpdateFileProtection $entry.Destination 0 }
            Copy-Item -LiteralPath $entry.Source -Destination $entry.Destination -Force -ErrorAction Stop
            if ($entry.Existed) { Set-UpdateFileProtection $entry.Destination $entry.OriginalProtection }
            if ((Get-FileHash -LiteralPath $entry.Destination -Algorithm SHA256).Hash -ne $entry.NewHash) {
                throw "Updated file hash mismatch: $($entry.Relative)"
            }
        }
        if ((Get-FileHash -LiteralPath $ConfigPath -Algorithm SHA256).Hash -ne $configHash) {
            throw 'ServerName.txt changed unexpectedly during update.'
        }
        foreach ($entry in $plan) {
            Test-StopUpdate
            if ((Get-FileHash -LiteralPath $entry.Destination -Algorithm SHA256).Hash -ne $entry.NewHash) {
                throw "Final file verification failed: $($entry.Relative)"
            }
        }
        if ($UiContext) {
            [Threading.Monitor]::Enter($UiContext.SyncRoot)
            try { Test-StopUpdate; $UiContext['Committed']=$true }
            finally { [Threading.Monitor]::Exit($UiContext.SyncRoot) }
        }
    } catch {
        $updateError = $_.Exception.Message
        Write-Warning "File update interrupted: $updateError. Restoring previous files..."
        $errors = New-Object 'System.Collections.Generic.List[string]'
        for ($i = $touched.Count - 1; $i -ge 0; $i--) {
            $entry = $touched[$i]
            try {
                $dest = Get-UpdateTarget $Root $entry.Relative
                if ($dest -ine $entry.Destination) { throw 'Rollback path changed.' }
                if (Test-Path -LiteralPath $dest) {
                    $item = Get-Item -LiteralPath $dest -Force
                    if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe rollback destination.' }
                }
                if ($entry.Existed) {
                    if ((Get-FileHash -LiteralPath $entry.Original -Algorithm SHA256).Hash -ne $entry.OriginalHash) { throw 'Rollback backup hash mismatch.' }
                    if (Test-Path -LiteralPath $dest -PathType Leaf) { Set-UpdateFileProtection $dest 0 }
                    Copy-Item -LiteralPath $entry.Original -Destination $dest -Force -ErrorAction Stop
                    Set-UpdateFileProtection $dest $entry.OriginalProtection
                    if ((Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $entry.OriginalHash) { throw 'Restored file hash mismatch.' }
                } elseif (Test-Path -LiteralPath $dest -PathType Leaf) {
                    Set-UpdateFileProtection $dest 0
                    Remove-Item -LiteralPath $dest -Force -ErrorAction Stop
                    if (Test-Path -LiteralPath $dest) { throw 'New file was not removed.' }
                }
            } catch { $errors.Add("$($entry.Relative): $($_.Exception.Message)") }
        }
        for ($i = $createdDirs.Count - 1; $i -ge 0; $i--) {
            try {
                $dirPath = $createdDirs[$i]
                if (-not (Test-Within $dirPath $Root) -or $dirPath -ieq $Root) { throw 'Unsafe directory path.' }
                if (Test-Path -LiteralPath $dirPath -PathType Container) {
                    $item = Get-Item -LiteralPath $dirPath -Force
                    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse point.' }
                    if (@(Get-ChildItem -LiteralPath $dirPath -Force).Count -eq 0) {
                        Remove-Item -LiteralPath $dirPath -Force -ErrorAction Stop
                    }
                }
            } catch { $errors.Add("$($createdDirs[$i]): $($_.Exception.Message)") }
        }
        if ($errors.Count -gt 0) {
            $ex = New-Object System.Exception("ROLLBACK INCOMPLETE. Do not run Morabaa. Recovery files: $journal. Errors: $($errors -join '; ')")
            $ex.Data['RollbackIncomplete'] = $true
            throw $ex
        }
        Write-Host 'Rollback complete. Previously overwritten files restored and newly added files removed.' -ForegroundColor Green
        throw "File update failed and was rolled back: $updateError"
    }
    Write-Host 'All updated files verified successfully.' -ForegroundColor Green
}

function Find-MorabaaExe([string]$ExeName) {
    if ($UiContext -and $UiContext.ManualPath) {
        $typedPath = ([string]$UiContext.InstallPath).Trim().Trim('"')
        if ([string]::IsNullOrWhiteSpace($typedPath)) { $typedPath = (Ask 'Paste the full path to Morabaa 7.exe or its installation folder').Trim('"') }
        $UiContext.InstallPath = ''
        if (-not [IO.Path]::IsPathRooted($typedPath)) { throw 'Enter an absolute path.' }
        $item = Get-Item -LiteralPath $typedPath -Force
        if ($item.PSIsContainer) { $item = Get-Item -LiteralPath (Join-Path $item.FullName $ExeName) -Force }
        if ($item.PSIsContainer -or $item.Name -ine $ExeName) { throw "The selected path must contain $ExeName." }
        return $item.FullName
    }
    $processName = [IO.Path]::GetFileNameWithoutExtension($ExeName)
    $paths = @()
    foreach ($proc in Get-Process -Name $processName -ErrorAction SilentlyContinue) {
        try { if ($proc.Path) { $paths += $proc.Path } } catch {}
    }
    try {
        foreach ($proc in Get-CimInstance -ClassName Win32_Process -Filter "Name = '$ExeName'" -ErrorAction Stop) {
            if ($proc.ExecutablePath) { $paths += $proc.ExecutablePath }
        }
    } catch {}
    $paths = @($paths | Where-Object { (Test-Path -LiteralPath $_ -PathType Leaf) -and ([IO.Path]::GetFileName($_) -ieq $ExeName) } | Sort-Object -Unique)
    if ($paths.Count -eq 1) {
        Write-Host "Automatically detected: $($paths[0])" -ForegroundColor Green
        return $paths[0]
    }
    if ($paths.Count -gt 1) {
        Write-Host 'Multiple running installations found:'
        for ($i=0; $i -lt $paths.Count; $i++) { Write-Host "  $($i+1). $($paths[$i])" }
        $selection = Ask 'Enter the correct installation number, or type the full path'
        $index = 0
        if ([int]::TryParse($selection,[ref]$index) -and $index -ge 1 -and $index -le $paths.Count) {
            return $paths[$index-1]
        }
        $typed = $selection.Trim('"')
    } else {
        Write-Host 'The running app could not be detected. You can select its installation manually.' -ForegroundColor Yellow
        $typed = (Ask "Paste the full path to $ExeName or its installation folder").Trim('"')
    }
    if (-not [IO.Path]::IsPathRooted($typed)) { throw 'Enter an absolute path.' }
    $item = Get-Item -LiteralPath $typed -Force
    if ($item.PSIsContainer) { $item = Get-Item -LiteralPath (Join-Path $item.FullName $ExeName) -Force }
    if ($item.PSIsContainer -or $item.Name -ine $ExeName) { throw "The selected path must contain $ExeName." }
    return $item.FullName
}
function Get-MorabaaServer([string]$InstallRoot) {
    $config = Join-Path $InstallRoot 'ServerName.txt'
    if (-not (Test-Path -LiteralPath $config -PathType Leaf)) {
        throw "ServerName.txt is missing: $config"
    }
    if ((Get-Item -LiteralPath $config -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'ServerName.txt is a reparse point.'
    }
    $name = Get-Content -LiteralPath $config -Raw
    if ([string]::IsNullOrWhiteSpace($name)) {
        $problem = [IO.InvalidDataException]::new("ServerName.txt is empty. Enter the SQL Server name, save the file, then retry. File: $config")
        $problem.Data['EmptyServerFile'] = $config
        throw $problem
    }
    $name = $name.Trim()
    if ($name -match '[\r\n;=]' -or $name.Length -gt 255) {
        throw 'ServerName.txt must contain only the SQL Server name on a single line.'
    }
    return $name
}
function Get-MorabaaLocalInstances {
    $services = @(Get-Service -Name 'MSSQL*' -ErrorAction Stop)
    foreach ($svc in $services) {
        if ($svc.Status -ne 'Running') { continue }
        if ($svc.Name -ieq 'MSSQLSERVER') { $env:COMPUTERNAME }
        elseif ($svc.Name -match '^MSSQL\$([a-zA-Z0-9_$-]{1,16})$') { $env:COMPUTERNAME + '\' + $Matches[1] }
    }
}
function Test-MorabaaDatabase([string]$Server,[Security.SecureString]$Password) {
    $parts=$Server.Split('\')
    if($parts[0] -ine $env:COMPUTERNAME -or $parts.Count -gt 2){throw 'Expected local SQL service'}
    $instance=''
    if($parts.Count -eq 2){
        $instance=$parts[1]
        if($instance -notmatch '^[a-zA-Z0-9_$-]{1,16}$'){throw 'Invalid SQL instance'}
    }
    $builder=New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $builder['Data Source']='lpc:' + $Server
    $builder['Initial Catalog']='master'
    $builder['Connect Timeout']=4
    $builder['Pooling']=$false
    $builder['Application Name']='MorabaaLocalPicker'
    $builder['Encrypt']=$true
    $builder['TrustServerCertificate']=$true
    if($Password){
        $Password.MakeReadOnly()
        $credential=[System.Data.SqlClient.SqlCredential]::new('sa',$Password)
        $connection=[System.Data.SqlClient.SqlConnection]::new($builder.ConnectionString,$credential)
    }else{
        $builder['Integrated Security']=$true
        $connection=[System.Data.SqlClient.SqlConnection]::new($builder.ConnectionString)
    }
    try{
        $connection.Open()
        $cmd=$connection.CreateCommand()
        try{
            $cmd.CommandTimeout=4
            $cmd.CommandText=@'
SELECT CASE
 WHEN UPPER(CONVERT(nvarchar(128),SERVERPROPERTY('MachineName'))) <> UPPER(@pc)
 OR UPPER(COALESCE(CONVERT(nvarchar(128),SERVERPROPERTY('InstanceName')),N'')) <> UPPER(@instance) THEN 0
 WHEN EXISTS (SELECT 1 FROM sys.databases WHERE name=@db AND database_id>4 AND state_desc='ONLINE'
 AND source_database_id IS NULL AND HAS_DBACCESS(name)=1) THEN 1
 WHEN HAS_PERMS_BY_NAME(NULL,NULL,'VIEW ANY DATABASE')=1 AND DB_ID(@db) IS NULL THEN 0
 ELSE -1 END
'@
            $cmd.Parameters.Add('@pc',[Data.SqlDbType]::NVarChar,128).Value=$env:COMPUTERNAME
            $cmd.Parameters.Add('@instance',[Data.SqlDbType]::NVarChar,128).Value=$instance
            $cmd.Parameters.Add('@db',[Data.SqlDbType]::NVarChar,128).Value='MorabaaDB'
            return [int]$cmd.ExecuteScalar()
        }finally{$cmd.Dispose()}
    }catch{return -1}finally{$connection.Dispose()}
}
function Get-VerifiedMorabaaChoices([string]$OnlyServer='') {
    Add-Type -AssemblyName System.Data
    $localInstances=@(Get-MorabaaLocalInstances | Sort-Object -Unique)
    foreach($server in $localInstances){
        if($OnlyServer -and $OnlyServer -ine $server){continue}
        Write-Host "Checking local SQL service: $server" -ForegroundColor Cyan
        $result=Test-MorabaaDatabase $server $null
        if($result -eq -1){
            $secret=Get-LaunchSqlPassword
            if(!$secret){$secret=Get-LocalSqlPassword $server}
            if($secret){
                try{$result=Test-MorabaaDatabase $server $secret}finally{$secret.Dispose()}
            }
        }
        if($result -eq 1){$server}
        elseif($result -eq -1){Write-Warning "Could not verify MorabaaDB on $server. Check local SQL access and service settings."}
    }
}
function Read-MorabaaChoice([string[]]$Choices,[string]$FilePath){
    if($UiContext){
        $request=[hashtable]::Synchronized(@{Message='ChooseLocalMorabaa';Secure=$false;Choices=$Choices;FilePath=$FilePath;Value=$null;Signal=[Threading.ManualResetEventSlim]::new($false)})
        $UiContext.Requests.Enqueue($request)
        try{$request.Signal.Wait();return [string]$request.Value}finally{$request.Signal.Dispose()}
    }
    Write-Host "ServerName.txt is empty: $FilePath" -ForegroundColor Yellow
    if(!$Choices.Count){Write-Warning 'No accessible local MorabaaDB was verified. Check SQL services or edit ServerName.txt manually.'}
    for($i=0;$i -lt $Choices.Count;$i++){Write-Host "$($i+1). $($Choices[$i])   MorabaaDB"}
    return (Read-Host 'Choose a verified server number, R to rescan/reload the file, or 0 to cancel')
}
function Save-MorabaaChoice([string]$FilePath,[string]$Server){
    $original=Get-Item -LiteralPath $FilePath -Force
    if($original.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Refusing linked ServerName.txt'}
    if(![string]::IsNullOrWhiteSpace([IO.File]::ReadAllText($FilePath))){throw 'ServerName.txt changed. Retry to read the updated file.'}
    $suffix=[guid]::NewGuid().ToString('N')
    $temp=$FilePath+'.'+$suffix+'.tmp'
    $copy=$FilePath+'.'+$suffix+'.bak'
    try{
        [IO.File]::WriteAllText($temp,$Server,[Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($temp,$FilePath,$copy)
        Write-Host "ServerName.txt saved. Previous file: $copy" -ForegroundColor Green
    }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
}
function Resolve-MorabaaServerFile([string]$Root,[string]$Mode){
    while($true){
        try{[void](Get-MorabaaServer $Root);return}
        catch{
            if($Mode -ne 'MAIN' -or !$_.Exception.Data.Contains('EmptyServerFile')){throw}
            $file=[string]$_.Exception.Data['EmptyServerFile']
        }
        Write-Host 'ServerName.txt is empty. Checking local databases...' -ForegroundColor Yellow
        $choices=@(Get-VerifiedMorabaaChoices)
        $answer=Read-MorabaaChoice $choices $file
        if($answer -eq 'R'){continue}
        if($answer -eq '0' -or [string]::IsNullOrWhiteSpace($answer)){
            $cancel=[OperationCanceledException]::new('Server selection cancelled. No files updated.')
            $cancel.Data['ServerChoiceCancelled']=$true
            throw $cancel
        }
        $index=0
        if(![int]::TryParse($answer,[ref]$index) -or $index -lt 1 -or $index -gt $choices.Count){continue}
        $chosen=$choices[$index-1]
        if($chosen -notin @(Get-VerifiedMorabaaChoices -OnlyServer $chosen)){
            Write-Warning 'The selected database is no longer available. Refreshing the list.'
            continue
        }
        Save-MorabaaChoice $file $chosen
        if((Get-MorabaaServer $Root) -ne $chosen){throw 'ServerName.txt verification failed'}
        Write-Host "Selected SQL Server: $chosen | MorabaaDB" -ForegroundColor Green
        return
    }
}


function Get-MorabaaVersion([string]$ExePath) {
    try {
        $info = (Get-Item -LiteralPath $ExePath -Force -ErrorAction Stop).VersionInfo
    } catch { return '' }

    # Some builds leave FileVersion at 1.0.0.0 but publish the release in ProductVersion.
    $file = ([string]$info.FileVersion).Trim()
    $product = ([string]$info.ProductVersion).Trim()
    $fields = [ordered]@{
        FileVersion = $file
        ProductVersion = $product
        FileParts = '{0}.{1}.{2}.{3}' -f $info.FileMajorPart,$info.FileMinorPart,$info.FileBuildPart,$info.FilePrivatePart
        ProductParts = '{0}.{1}.{2}.{3}' -f $info.ProductMajorPart,$info.ProductMinorPart,$info.ProductBuildPart,$info.ProductPrivatePart
    }
    $found = $null
    foreach ($field in $fields.Keys) {
        if ($fields[$field] -notmatch '^v?(7\.0\.)?([1-9][0-9]*)\.([0-9]+)(?:\+[a-zA-Z0-9._-]+)?$') { continue }
        if (!$Matches[1] -and $Matches[2].Length -lt 3) { continue }
        $candidate = ConvertTo-MorabaaReleaseVersion ("$($Matches[2]).$($Matches[3])")
        if ($null -eq $candidate) { continue }
        if ($found -and $found -ne $candidate) {
            Write-Warning "Conflicting release metadata: $found / $candidate. Check $ExePath"
            return "conflicting-metadata: $found / $candidate"
        }
        $found = $candidate
    }
    if ($found) {
        if ($file -ne "7.0.$found") { Write-Host "FileVersion '$file', verified release metadata: 7.0.$found" -ForegroundColor Cyan }
        return "7.0.$found"
    }
    Write-Warning "No recognized release: FileVersion '$file', ProductVersion '$product'. Check $ExePath"
    return "unknown: FileVersion=$file, ProductVersion=$product"
}

# Never use an operator-supplied version for the downloaded package.
$script:LegacyInstall=$null
function Get-InstalledRelease([string]$Path) {
    if ($script:LegacyInstall) {
        if ($Path -ine $script:LegacyInstall.Path -or (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $script:LegacyInstall.Hash) {
            throw 'Installed executable changed since the version was confirmed. Restart updater.'
        }
        return $script:LegacyInstall.Version
    }
    $detected=Get-MorabaaVersion $Path
    if ($detected -ne 'unknown: FileVersion=1.0.0.0, ProductVersion=1.0.0.0') { return $detected }
    $digest=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    Write-Host "Legacy version metadata (1.0.0.0): $Path" -ForegroundColor Yellow
    while ($true) {
        $answer=([string](Read-UpdaterInput 'Enter the CURRENT version shown inside Morabaa, not the update version (blank cancels)')).Trim()
        if (!$answer -or $answer -eq '0') {
            $err=[OperationCanceledException]::new('Installed version not confirmed. Update cancelled.')
            $err.Data['OperatorStop']=$true
            throw $err
        }
        if ($answer -notmatch '^(?:7\.0\.)?[1-9][0-9]{2,4}\.[0-9]{1,5}$') {
            Write-Warning 'Enter the build and revision as NNN.N or 7.0.NNN.N.'
            continue
        }
        $v=ConvertTo-MorabaaReleaseVersion $answer
        if (!$v) { continue }
        $confirmed=Read-UpdaterInput "Confirm current Morabaa version 7.0.$v (YES to confirm)"
        if ($confirmed -ne 'YES') { continue }
        $script:LegacyInstall=@{Path=$Path;Hash=$digest;Version="7.0.$v"}
        Write-Host "Operator-confirmed installed version for this run: 7.0.$v" -ForegroundColor Yellow
        return Get-InstalledRelease $Path
    }
}

function Test-PrivateIPv4([System.Net.IPAddress]$Address) {
    if ($Address.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    $b = $Address.GetAddressBytes()
    return ($b[0] -eq 10 -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or ($b[0] -eq 192 -and $b[1] -eq 168))
}
function Get-LanServerName([string]$ServerValue) {
    $name = $ServerValue.Trim()
    if ($name.StartsWith('tcp:', [StringComparison]::OrdinalIgnoreCase)) { $name = $name.Substring(4) }
    $name = ($name -split '[\\,]',2)[0].Trim()
    if ($name -in @('.', '(local)', 'localhost') -or
        $name -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$') { return $null }
    return $name
}
function Try-LanZip([string]$InstallRoot, [string]$ZipPath, [long]$ExpectedSize, [string]$ExpectedHash) {
    $partial = $null
    try {
        $serverName = Get-LanServerName (Get-MorabaaServer $InstallRoot)
        if (-not $serverName) { Write-Host 'No LAN hostname in ServerName.txt. Using direct download.'; return $false }
        # Bound DNS and the TCP connection to a single ten-second budget.
        Write-Host "Resolving configured server: $serverName (up to 10 seconds to connect)" -ForegroundColor Cyan
        $connectTimer = [System.Diagnostics.Stopwatch]::StartNew()
        $dnsTask = [System.Net.Dns]::GetHostAddressesAsync($serverName)
        if (-not $dnsTask.Wait(10000)) { throw 'LAN DNS lookup timed out (10 seconds).' }
        $address = @($dnsTask.GetAwaiter().GetResult() | Where-Object { Test-PrivateIPv4 $_ } | Select-Object -First 1)
        if ($address.Count -eq 0) { throw 'Configured server did not resolve to a private IPv4 address.' }
        $ip = $address[0].ToString()
        $fileName = [IO.Path]::GetFileName($ZipPath)
        if ($fileName -notmatch '^Morabaa7_[A-Za-z0-9._-]+\.(?:zip|rar)$') { throw 'Unexpected cache filename.' }
        $cache = Get-Item -LiteralPath (Split-Path -Parent $ZipPath) -Force
        if (-not $cache.PSIsContainer -or ($cache.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe LAN destination.' }
        $partial = Join-Path $cache.FullName ('LAN_' + [Guid]::NewGuid().ToString('N') + '.part')
        $uri = "http://$($serverName):8765/morabaa-updates/$fileName"
        Write-Host "Checking ONLY the configured server: $serverName ($ip)" -ForegroundColor Cyan
        $curl = Get-Command 'curl.exe' -ErrorAction Stop
        # Pin the DNS result, bypass proxies, and never follow redirects.
        $remaining = 10.0 - $connectTimer.Elapsed.TotalSeconds
        if ($remaining -le 0) { throw 'LAN connection deadline reached (10 seconds).' }
        $connectTimeout = ([Math]::Max(0.001,$remaining)).ToString('0.000',[System.Globalization.CultureInfo]::InvariantCulture)
        # Stream the transfer and report progress while hashing.
        # Fall back when throughput stays below 1 KiB/s for ten seconds.
        Write-Host 'Downloading from LAN (progress, speed and remaining time):' -ForegroundColor Cyan
        $options = @('--noproxy','*','--fail','--show-error','--connect-timeout',$connectTimeout,'--max-time','600','--speed-time','10','--speed-limit','1024')
        if ($serverName -ne $ip) { $options += @('--resolve',"$($serverName):8765:$ip") }
        $exitCode = Invoke-VerifiedTransfer $curl.Source $options $uri $partial $ExpectedSize $ExpectedHash
        if ($exitCode -ne 0) { throw "LAN transfer failed (curl $exitCode)." }
        if (Test-Path -LiteralPath $ZipPath) {
            $target = Get-Item -LiteralPath $ZipPath -Force
            if ($target.PSIsContainer -or ($target.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe existing download path.' }
        }
        Move-Item -LiteralPath $partial -Destination $ZipPath -Force -ErrorAction Stop
        Write-Host "Verified LAN update from $serverName. Internet download skipped." -ForegroundColor Green
        return $true
    } catch {
        Test-StopUpdate
        Write-Host "LAN unavailable or verification failed. Falling back to direct download: $($_.Exception.Message)" -ForegroundColor Yellow
        return $false
    } finally {
        if ($partial -and (Test-Path -LiteralPath $partial -PathType Leaf)) {
            Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue
        }
    }
}
function Start-LanDistribution([string]$ZipPath) {
    # The update is public; expose ONLY this ZIP for up to two hours.
    # No SMB shares, guest authentication, accounts, firewall or network policy changes.
    $cacheDir = Join-Path ([IO.Path]::GetTempPath()) ('MorabaaLan_' + [Guid]::NewGuid().ToString('N'))
    $cacheReady = $false
    $process = $null
    $cacheZip = $null
    $helper = $null
    try {
        $zipItem = Get-Item -LiteralPath $ZipPath -Force
        if ($zipItem.PSIsContainer -or ($zipItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $zipItem.Name -notmatch '^Morabaa7_[A-Za-z0-9._-]+\.(?:zip|rar)$') { throw 'Unsafe LAN cache package.' }
        $null = New-Item -ItemType Directory -Path $cacheDir
        $cacheZip = Join-Path $cacheDir $zipItem.Name
        Copy-Item -LiteralPath $zipItem.FullName -Destination $cacheZip -ErrorAction Stop
        if ((Get-FileHash -LiteralPath $cacheZip -Algorithm SHA256).Hash -ne
            $script:PackageDigest) { throw 'Local LAN cache hash mismatch.' }
        $helper = Join-Path $cacheDir 'serve.ps1'
        $helperSource = @'
param([Parameter(Mandatory=$true)][string]$CacheDir,[Parameter(Mandatory=$true)][string]$ZipName)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
function IsPrivateIPv4([Net.IPAddress]$Address) {
    if ($Address.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) { return $false }
    $b=$Address.GetAddressBytes()
    return ($b[0] -eq 10 -or ($b[0] -eq 172 -and $b[1] -ge 16 -and $b[1] -le 31) -or ($b[0] -eq 192 -and $b[1] -eq 168))
}
function IsSameSubnet([Net.IPAddress]$Remote,[Net.IPAddress]$Local,[int]$PrefixLength) {
    if (-not (IsPrivateIPv4 $Remote)) { return $false }
    $r=$Remote.GetAddressBytes();$l=$Local.GetAddressBytes()
    for($i=0;$i -lt 4;$i++){
        $bits=[Math]::Max(0,[Math]::Min(8,$PrefixLength-8*$i))
        if ($bits -eq 0) { break }
        $mask=256-(1 -shl (8-$bits))
        if (($r[$i] -band $mask) -ne ($l[$i] -band $mask)) { return $false }
    }
    return $true
}
$cache=Get-Item -LiteralPath $CacheDir -Force
$temp=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
if (-not $cache.PSIsContainer -or ($cache.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
    $cache.Parent.FullName.TrimEnd('\') -ine $temp -or $cache.Name -notmatch '^MorabaaLan_[a-fA-F0-9]{32}$' -or
    $ZipName -notmatch '^Morabaa7_[A-Za-z0-9._-]+\.(?:zip|rar)$') { throw 'Invalid cache.' }
$zip=Get-Item -LiteralPath (Join-Path $cache.FullName $ZipName) -Force
if ($zip.PSIsContainer -or ($zip.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid ZIP.' }
$listener=$null
try {
    $interfaces=@(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | Where-Object {
        $_.AddressState -eq 'Preferred' -and $_.PrefixLength -ge 8 -and $_.PrefixLength -le 32 -and (IsPrivateIPv4 ([Net.IPAddress]::Parse($_.IPAddress)))
    })
    if ($interfaces.Count -eq 0) { throw 'No private IPv4 LAN interface.' }
    $listener=New-Object System.Net.HttpListener
    # Explicit names and private addresses only: no wildcard HTTP prefixes.
    $names=@($env:COMPUTERNAME)+@($interfaces | ForEach-Object { $_.IPAddress })
    foreach($name in ($names | Sort-Object -Unique)) {
        if ($name -match '^[A-Za-z0-9][A-Za-z0-9.-]*$') {
            $listener.Prefixes.Add("http://$($name):8765/morabaa-updates/")
        }
    }
    $listener.AuthenticationSchemes=[Net.AuthenticationSchemes]::Anonymous
    $listener.Start()
    [IO.File]::WriteAllText((Join-Path $cache.FullName 'ready.txt'),'READY')
    $deadline=[DateTime]::UtcNow.AddHours(2)
    $exactPath="/morabaa-updates/$ZipName"
    while([DateTime]::UtcNow -lt $deadline){
        $pending=$listener.GetContextAsync()
        while(-not $pending.Wait(1000) -and [DateTime]::UtcNow -lt $deadline){}
        if(-not $pending.IsCompleted){break}
        $ctx=$pending.GetAwaiter().GetResult()
        $response=$ctx.Response
        try {
            $remote=$ctx.Request.RemoteEndPoint.Address
            if ($remote.IsIPv4MappedToIPv6) { $remote=$remote.MapToIPv4() }
            $allowed=$false
            foreach ($iface in $interfaces) {
                if (IsSameSubnet $remote ([Net.IPAddress]::Parse($iface.IPAddress)) $iface.PrefixLength) { $allowed=$true;break }
            }
            if(-not $allowed){$response.StatusCode=403;continue}
            if($ctx.Request.HttpMethod -notin @('GET','HEAD') -or $ctx.Request.Url.AbsolutePath -cne $exactPath -or $ctx.Request.Url.Query){$response.StatusCode=404;continue}
            $response.StatusCode=200
            $response.ContentType=if($ZipName -like '*.rar'){'application/vnd.rar'}else{'application/zip'}
            $response.ContentLength64=$zip.Length
            $response.Headers.Add('Cache-Control','no-store')
            if($ctx.Request.HttpMethod -eq 'GET'){
                $stream=[IO.File]::OpenRead($zip.FullName)
                try {
                    $buffer=New-Object byte[] 65536
                    while (($read=$stream.Read($buffer,0,$buffer.Length)) -gt 0) {
                        if ([DateTime]::UtcNow -ge $deadline) { break }
                        $response.OutputStream.Write($buffer,0,$read)
                    }
                } finally {$stream.Dispose()}
            }
        } catch {} finally { try { $response.Close() } catch {} }
    }
} catch {
    try { [IO.File]::WriteAllText((Join-Path $cache.FullName 'failed.txt'),$_.Exception.Message) } catch {}
} finally {
    if($listener){try{$listener.Close()}catch{}}
    # Delete only the three generated artifacts; never delete an arbitrary tree.
    foreach($file in @($zip.FullName,(Join-Path $cache.FullName 'ready.txt'),(Join-Path $cache.FullName 'serve.ps1'))){
        if(Test-Path -LiteralPath $file -PathType Leaf){Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue}
    }
    if(@(Get-ChildItem -LiteralPath $cache.FullName -Force).Count -eq 0){Remove-Item -LiteralPath $cache.FullName -Force -ErrorAction SilentlyContinue}
}
'@
        [IO.File]::WriteAllText($helper,$helperSource,(New-Object Text.UTF8Encoding($true)))
        $winPS=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $args=@('-NoProfile','-File',('"{0}"' -f $helper),'-CacheDir',('"{0}"' -f $cacheDir),'-ZipName',('"{0}"' -f $zipItem.Name))
        $process=Start-Process -FilePath $winPS -ArgumentList $args -WindowStyle Hidden -PassThru -ErrorAction Stop
        $ready=Join-Path $cacheDir 'ready.txt'
        $failed=Join-Path $cacheDir 'failed.txt'
        for($i=0;$i -lt 40;$i++){
            if(Test-Path -LiteralPath $ready -PathType Leaf){$cacheReady=$true;break}
            if((Test-Path -LiteralPath $failed -PathType Leaf) -or $process.HasExited){break}
            Start-Sleep -Milliseconds 250
        }
        if(-not $cacheReady){
            $reason=if(Test-Path -LiteralPath $failed){Get-Content -LiteralPath $failed -Raw}else{'Listener did not report ready.'}
            throw $reason
        }
        Write-Host "LAN update distributor ready for 2 hours at $env:COMPUTERNAME port 8765." -ForegroundColor Green
        Write-Host 'Only the verified public package is served. No Windows sharing settings were changed.' -ForegroundColor Cyan
    } catch {
        Write-Warning "LAN distribution unavailable: $($_.Exception.Message). Branches will use direct downloads."
        if (-not $process -or $process.HasExited) {
            foreach ($file in @($cacheZip,$helper)) {
                if ($file -and (Test-Path -LiteralPath $file -PathType Leaf) -and (Test-Within $file $cacheDir)) {
                    Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }
}

# Morabaa 7 file versions use 7.0.<build>.<revision>; release tags use <build>.<revision>.
function ConvertTo-MorabaaReleaseVersion([string]$Value) {
    if ($Value -notmatch '^(?:v)?(?:7\.0\.)?([0-9]+)\.([0-9]+)$') { return $null }
    $parsed = $null
    if ([version]::TryParse(('{0}.{1}' -f $Matches[1], $Matches[2]), [ref]$parsed)) { return $parsed }
    return $null
}
function Assert-MorabaaNotOlder([string]$Installed, [string]$Target, [string]$Source) {
    $current = ConvertTo-MorabaaReleaseVersion $Installed
    $next = ConvertTo-MorabaaReleaseVersion $Target
    $reason = $null
    if ($null -eq $current) { $reason = "Cannot determine installed Morabaa version '$Installed'. Update stopped for safety." }
    elseif ($null -eq $next) { $reason = "Cannot determine $Source version '$Target'. Update stopped for safety." }
    elseif ($next -lt $current) { $reason = "Downgrade blocked: installed $Installed, $Source $Target." }
    if ($reason) {
        $errorObject = New-Object System.InvalidOperationException($reason)
        $errorObject.Data['VersionBlocked'] = $true
        throw $errorObject
    }
}

function Get-AvailableReleaseTags([switch]$Display) {
    $script:ExperimentalTags=@{}
    $pinned=$null
    $uri='https://raw.githubusercontent.com/zaidfahem/update/main/downloads.json'
    $manifest=Invoke-RestMethod -Uri $uri -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop
    if($manifest -is [string]){$manifest=ConvertFrom-Json -InputObject $manifest -ErrorAction Stop}
    $script:DirectPackages=@{}
    foreach($prop in $manifest.PSObject.Properties){
        $key=$prop.Name
        $item=$prop.Value
        if($key -notmatch '^\d+\.\d+$' -or !(ConvertTo-MorabaaReleaseVersion $key)){throw "Invalid release: $key"}
        if($item.url -notmatch '^https://[^\s"?#]+\.(rar|zip)(\?[^\s"#]*)?$' -or [long]$item.size -le 0 -or $item.sha256 -notmatch '^[0-9a-f]{64}$'){throw "Invalid download metadata: $key"}
        foreach($flag in 'latest','experimental'){
            if($item.PSObject.Properties[$flag] -and $item.$flag -isnot [bool]){throw "Invalid $flag flag for $key"}
        }
        if($item.PSObject.Properties['experimental'] -and $item.experimental){$script:ExperimentalTags[$key]=$true}
        if($item.PSObject.Properties['latest'] -and $item.latest){
            if($pinned -or $script:ExperimentalTags[$key]){throw 'Invalid latest release designation.'}
            $pinned=$key
        }
        $script:DirectPackages[$key]=$item
    }
    if(!$script:DirectPackages.Count){throw 'Empty downloads.json'}
    $ordered=@($script:DirectPackages.Keys | Sort-Object {[version]$_} -Descending)
    if(!$pinned){$pinned=$ordered | Where-Object {!$script:ExperimentalTags[$_]} | Select-Object -First 1}
    if(!$pinned){throw 'No stable release available.'}
    $pinned
    foreach($key in $ordered){
        if($key -eq $pinned){continue}
        if($Display -and $script:ExperimentalTags[$key]){"$key [Beta]"}else{$key}
    }
}
function Get-RarTool([string]$WorkFolder) {
    foreach($base in @($env:ProgramW6432,$env:ProgramFiles,[Environment]::GetFolderPath('ProgramFilesX86'))){
        if(!$base){continue}
        $app=Join-Path $base 'WinRAR\UnRAR.exe'
        if(Test-Path -LiteralPath $app -PathType Leaf){
            $sig=Get-AuthenticodeSignature -LiteralPath $app
            if($sig.Status -eq 'Valid' -and $sig.SignerCertificate.Subject -like 'CN=win.rar GmbH,*' -and (Get-Item $app).VersionInfo.FileMajorPart -ge 7){return $app}
        }
    }
    if(![Environment]::Is64BitOperatingSystem){throw 'Install WinRAR 7 or newer on this 32-bit PC.'}
    $folder=Join-Path $WorkFolder ('unrar_'+[guid]::NewGuid().ToString('N'))
    $null=New-Item -ItemType Directory -Path $folder
    $sfx=Join-Path $folder 'unrarw64.exe'
    $app=Join-Path $folder 'UnRAR.exe'
    Write-Host 'Downloading verified portable UnRAR from RARLAB...'
    $expected='45559DCBF0BD37416FEDE4EE657EE2129599DA4D0CF0C1D31D033AEB8A637CD2'
    $code=Invoke-VerifiedTransfer '' @() 'https://www.rarlab.com/rar/unrarw64.exe' $sfx 724112 $expected -QuietProgress
    if($code){throw 'Portable UnRAR download failed. Install WinRAR 7 or newer.'}
    Test-StopUpdate
    # Run only the pinned RARLAB self-extractor, never a release package.
    $lock=[IO.File]::Open($sfx,'Open','Read','Read')
    try{
        if((Get-FileHash -InputStream $lock -Algorithm SHA256).Hash -ne $expected){throw 'UnRAR bootstrap verification failed.'}
        $si=[Diagnostics.ProcessStartInfo]::new($sfx)
        $si.UseShellExecute=$false
        $si.WorkingDirectory=$folder
        $si.Arguments='-s -d"'+$folder+'"'
        $si.CreateNoWindow=$true
        $si.WindowStyle='Hidden'
        $si.EnvironmentVariables.Remove('MORABAA_SQL_PASSWORD')
        $proc=[Diagnostics.Process]::Start($si)
        try{
            $timer=[Diagnostics.Stopwatch]::StartNew()
            while(!$proc.WaitForExit(150)){
                Test-StopUpdate
                if($timer.Elapsed.TotalSeconds -gt 45){throw 'Portable UnRAR setup timed out.'}
            }
            if($proc.ExitCode -ne 0){throw "Portable UnRAR setup failed ($($proc.ExitCode))."}
        }finally{
            if(!$proc.HasExited){$proc.Kill();[void]$proc.WaitForExit(3000)}
            $proc.Dispose()
        }
    }finally{$lock.Dispose()}
    if(!(Test-Path -LiteralPath $app -PathType Leaf) -or (Get-FileHash -LiteralPath $app).Hash -ne 'D8C4830D950A7DC14E3AA3FC7FB1E97ED6DD3259CED121FEE8A13945CBB660EE'){throw 'UnRAR verification failed.'}
    Write-Host 'Portable UnRAR ready.' -ForegroundColor Green
    return $app
}
function Expand-UpdatePackage([string]$Package,[string]$Destination,[string]$WorkFolder){
    if($Package.EndsWith('.zip',[StringComparison]::OrdinalIgnoreCase)){
        Expand-Archive -LiteralPath $Package -DestinationPath $Destination
        return
    }
    $tool=Get-RarTool $WorkFolder
    $names=@(& $tool lb -p- $Package)
    if($LASTEXITCODE -ne 0 -or !$names.Count){throw 'Cannot list RAR package.'}
    foreach($entryName in $names){
        if($entryName -match '(^[\\/]|:|(^|[\\/])\.\.([\\/]|$))'){throw 'Unsafe RAR path.'}
    }
    Test-StopUpdate
    $null=New-Item -ItemType Directory -Path $Destination
    & $tool x -idq -p- -o- -ol- $Package ($Destination+'\')
    if($LASTEXITCODE -ne 0){throw "RAR extraction failed: $LASTEXITCODE"}
    Test-StopUpdate
}
function Select-UpdateReleaseTag([string[]]$tags) {
    if($UiContext){return [string]$UiContext.SelectedRelease}
    if($tags.Count -eq 0){throw 'No verified numeric releases available.'}
    Write-Host 'Available releases:' -ForegroundColor Cyan
    for($i=0;$i -lt $tags.Count;$i++){Write-Host ("  {0}. {1}" -f ($i+1),($tags[$i]+$(if($script:ExperimentalTags[$tags[$i]]){" [Beta]"})))}
    $choice=(Read-UpdaterInput 'Select release number (Enter = latest)').Trim()
    if($choice -eq ''){return $tags[0]}
    $index=0
    if(-not [int]::TryParse($choice,[ref]$index) -or $index -lt 1 -or $index -gt $tags.Count){throw 'Choose a number from the release list or press Enter for the latest stable version.'}
    return $tags[$index-1]
}
function Get-UpdatePackage([string]$WorkFolder, [string]$Mode, [string]$InstallRoot) {
    $available = @(Get-AvailableReleaseTags)
    $tag = Select-UpdateReleaseTag $available
    if (!$tag) { $tag = $available[0] }
    if (!$script:DirectPackages.ContainsKey($tag)) { throw "Release $tag unavailable. Refresh the list." }
    if($script:ExperimentalTags[$tag]){
        if($UiContext){
            if($UiContext.ExperimentalApproved -ne $tag){throw 'Release changed to beta. Refresh and confirm selection.'}
        }elseif((Read-UpdaterInput "Experimental release $tag. Type YES to continue") -ne 'YES'){throw 'Beta installation not confirmed.'}
    }
    $installedVersion = Get-InstalledRelease (Join-Path $InstallRoot 'Morabaa 7.exe')
    Assert-MorabaaNotOlder $installedVersion $tag 'selected release'
    Write-Host "Version check: installed $installedVersion; selected $tag" -ForegroundColor Cyan
    $item=$script:DirectPackages[$tag]
    $actualTag=$tag
    $script:SelectedPackageTag=$tag
    $expectedHash=$item.sha256
    $script:PackageDigest=$expectedHash
    $expectedSize=[long]$item.size
    $downloadUrl=$item.url
    $extension=[IO.Path]::GetExtension(([uri]$downloadUrl).AbsolutePath).ToLowerInvariant()
    if($extension -notin '.rar','.zip'){throw 'Unknown package format.'}
    # Fixed cache folder so resumed or completed downloads are always found
    $downloadDir = Join-Path ([IO.Path]::GetTempPath()) 'MorabaaUpdates'
    if (-not (Test-Path -LiteralPath $downloadDir -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $downloadDir -Force
    }
    $safeTag = $actualTag -replace '[^a-zA-Z0-9._-]', '_'
    $zipPath = Join-Path $downloadDir "Morabaa7_$safeTag$extension"
    $sizeMB = [math]::Round($expectedSize / 1MB, 1)

    # Check if file already exists
    if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
        $currentSize = (Get-Item -LiteralPath $zipPath).Length
        if ($currentSize -eq $expectedSize) {
            Write-Host "Found existing complete file: $zipPath. Verifying hash..." -ForegroundColor Cyan
            if ((Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash -eq $expectedHash) {
                Write-Host "Verified cached download: $actualTag (skipping download)" -ForegroundColor Green
                return $zipPath
            } else {
                Write-Host 'Existing file hash mismatch. Removing and re-downloading...' -ForegroundColor Yellow
                Remove-Item -LiteralPath $zipPath -Force
            }
        } elseif ($currentSize -gt $expectedSize) {
            Write-Host 'Existing file is larger than expected. Removing and re-downloading...' -ForegroundColor Yellow
            Remove-Item -LiteralPath $zipPath -Force
        } else {
            $curMB = [math]::Round($currentSize / 1MB, 1)
            Write-Host "Found partial download ($curMB MB / $sizeMB MB). Resuming..." -ForegroundColor Yellow
        }
    } else {
        Write-Host "Downloading release: $actualTag ($sizeMB MB) to $zipPath..." -ForegroundColor Cyan
    }

    if ($Mode -eq 'BRANCH' -and (Try-LanZip $InstallRoot $zipPath $expectedSize $expectedHash)) { return $zipPath }

    Write-Host 'Downloading from direct server...' -ForegroundColor Cyan
    $attempt = 0
    while ($true) {
        $attempt++
        try { $exitCode = Invoke-VerifiedTransfer '' @() $downloadUrl $zipPath $expectedSize $expectedHash }
        catch {
            Test-StopUpdate
            if($attempt -ge 3 -or $_.Exception.Message -match 'SHA256|exceeds expected|HTTP 4'){throw}
            Write-Warning $_.Exception.Message
            $exitCode=18
        }
        if ($exitCode -eq 0) { break }
        if ($attempt -ge 3 -or $exitCode -in @(22,33,36,23)) { throw "Download interrupted (curl code $exitCode). Partial package retained for retry." }
        Write-Host "Download interrupted (code $exitCode). Retrying & resuming in 5 seconds (attempt $attempt)..." -ForegroundColor Yellow
        for ($pause=0; $pause -lt 25; $pause++) { Test-StopUpdate; Start-Sleep -Milliseconds 200 }
    }

    Write-Host "Verified direct download: $actualTag" -ForegroundColor Green
    return $zipPath
}
function New-VerifiedSqlBackup([string]$InstallRoot, [string]$AppVersion) {
    Add-Type -AssemblyName System.Data
    $server = Get-MorabaaServer $InstallRoot
    $database = 'MorabaaDB'
    $login = 'sa'
    Write-Host "SQL Server: $server | DB: $database | Login: $login"
    $password = $null
    $fromCache = $false
    $fromLaunch = $false
    if (-not $script:SkipCachedSqlPassword) {
        $password = Get-LaunchSqlPassword
        $fromLaunch = ($null -ne $password)
        if (-not $fromLaunch) {
            $password = Get-LocalSqlPassword $server
            $fromCache = ($null -ne $password)
        }
    }
    if ($fromLaunch) { Write-Host 'Using SQL credential supplied by launcher.' -ForegroundColor Cyan }
    elseif ($fromCache) { Write-Host 'Using saved encrypted SQL credential.' -ForegroundColor Cyan }
    else { $password = Read-UpdaterInput 'SQL password (manual fallback)' -AsSecureString }
    $builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $builder['Data Source'] = $server
    $builder['Initial Catalog'] = 'master'
    $builder['Encrypt'] = $true
    $builder['TrustServerCertificate'] = $true
    $builder['Connect Timeout'] = 15
    $builder['Pooling'] = $false
    $builder['Application Name'] = 'AccountingUpdater'
    $conn = $null
    try {
        while ($true) {
            if ($null -eq $password -or $password.Length -eq 0) { throw 'Password is required.' }
            $password.MakeReadOnly()
            $credential = New-Object System.Data.SqlClient.SqlCredential($login, $password)
            $conn = New-Object System.Data.SqlClient.SqlConnection($builder.ConnectionString, $credential)
            try { $conn.Open(); break } catch {
                $conn.Dispose(); $conn = $null
                $script:SkipCachedSqlPassword = $true
                if (-not ($fromLaunch -or $fromCache)) { throw }
                Write-Warning 'Automatic SQL login failed. Enter SQL password manually.'
                $password.Dispose(); $password = $null
                $fromLaunch=$false; $fromCache=$false
                $password = Read-UpdaterInput 'SQL password (manual fallback)' -AsSecureString
            }
        }
        if (-not ($fromCache -or $fromLaunch)) { Save-LocalSqlPassword $server $password }
        $script:SkipCachedSqlPassword = $false
        $cmd = $conn.CreateCommand()
        try {
            $cmd.CommandTimeout = 0
            $cmd.CommandText = "SELECT CONVERT(nvarchar(128), SERVERPROPERTY('ServerName'))"
            $actualServer = [string]$cmd.ExecuteScalar()
            Write-Host "Connected to SQL server: $actualServer" -ForegroundColor Green
            $cmd.CommandText = "SELECT COUNT(*) FROM sys.databases WHERE name = @db AND state_desc = 'ONLINE' AND database_id > 4"
            $null = $cmd.Parameters.Add('@db', [System.Data.SqlDbType]::NVarChar, 128)
            $cmd.Parameters['@db'].Value = $database
            if ([int]$cmd.ExecuteScalar() -ne 1) { throw 'Database is not an accessible, online user database.' }

            # Automatically create "Backup Before Update" on the same drive as the app
            $driveRoot = [IO.Path]::GetPathRoot($InstallRoot)
            $folder = Join-Path $driveRoot 'Backup Before Update'
            if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
                $null = New-Item -ItemType Directory -Path $folder -Force
                Write-Host "Created backup folder: $folder" -ForegroundColor Green
            } else {
                Write-Host "Using backup folder: $folder" -ForegroundColor Cyan
            }

            if (Test-Within $folder $InstallRoot) { throw 'SQL backup folder must be outside the app folder.' }
            $safeName = $database -replace '[^a-zA-Z0-9_-]', '_'
            $verTag = if ($AppVersion) { "_v$AppVersion" } else { '' }
            $suffix = [Guid]::NewGuid().ToString('N').Substring(0,8)
            $backup = $folder.TrimEnd('\') + '\' + $safeName + $verTag + '_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '_' + $suffix + '.bak'
            $null = $cmd.Parameters.Add('@file', [System.Data.SqlDbType]::NVarChar, 4000)
            $cmd.Parameters['@file'].Value = $backup
            $cmd.CommandText = 'BACKUP DATABASE @db TO DISK = @file WITH COPY_ONLY, CHECKSUM, STOP_ON_ERROR'
            Write-Host "Creating SQL backup at: $backup..."
            $null = $cmd.ExecuteNonQuery()
            $cmd.CommandText = 'RESTORE VERIFYONLY FROM DISK = @file WITH CHECKSUM, STOP_ON_ERROR'
            $null = $cmd.ExecuteNonQuery()
            Write-Host "SQL backup verified: $backup" -ForegroundColor Green
            return $backup
        } finally { $cmd.Dispose() }
    } finally { if ($conn) { $conn.Dispose() }; if ($password) { $password.Dispose() } }
}


function Clear-SuccessTemp([string]$WorkFolder, [string]$ZipPath) {
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
    # Remove only the verified ZIP used by this successful update, never backups.
    try {
        if ($ZipPath -and (Test-Path -LiteralPath $ZipPath -PathType Leaf)) {
            $zip = Get-Item -LiteralPath $ZipPath -Force
            $cache = Get-Item -LiteralPath (Join-Path $tempRoot 'MorabaaUpdates') -Force
            if ($cache.PSIsContainer -and
                -not ($cache.Attributes -band [IO.FileAttributes]::ReparsePoint) -and
                $cache.Parent.FullName.TrimEnd('\') -ieq $tempRoot -and
                $zip.DirectoryName -ieq $cache.FullName -and
                $zip.Name -match '^Morabaa7_[A-Za-z0-9._-]+\.(?:zip|rar)$' -and
                -not ($zip.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                Remove-Item -LiteralPath $zip.FullName -Force -ErrorAction Stop
                Write-Host 'Downloaded package cleaned.' -ForegroundColor Cyan
            } else { throw 'Package path did not pass the cleanup safety checks. Left untouched.' }
        }
    } catch { throw "Could not remove downloaded package: $($_.Exception.Message)" }
    # Remove the unique extraction/staging directory created by this run.
    try {
        if ($WorkFolder -and (Test-Path -LiteralPath $WorkFolder -PathType Container)) {
            $folder = Get-Item -LiteralPath $WorkFolder -Force
            if ($folder.Parent.FullName.TrimEnd('\') -ine $tempRoot -or
                $folder.Name -notmatch '^AccountingUpdate_[a-fA-F0-9]{32}$') {
                throw 'Temporary directory did not pass the cleanup safety checks.'
            }
            Assert-PlainTree $folder.FullName
            Remove-Item -LiteralPath $folder.FullName -Recurse -Force -ErrorAction Stop
            Write-Host 'Temporary extraction and staging files cleaned.' -ForegroundColor Cyan
        }
    } catch { throw "Could not clean temporary workspace: $($_.Exception.Message)" }
}
function Start-UpdatedMorabaa([string]$ExePath, [string]$InstallRoot) {
    try {
        if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { throw 'Updated executable not found.' }
        if (@(Get-TargetProcesses $InstallRoot @([IO.Path]::GetFileName($ExePath))).Count -gt 0) {
            Write-Host 'Morabaa is already running.' -ForegroundColor Green
            return
        }
        $app = Start-Process -FilePath $ExePath -WorkingDirectory $InstallRoot -PassThru -ErrorAction Stop
        Write-Host "Morabaa launched (PID: $($app.Id)). Please verify it opens correctly." -ForegroundColor Green
    } catch { throw "Files were updated successfully, but automatic launch failed: $($_.Exception.Message). Open Morabaa manually if you skip this step." }
}

# Full old-folder ZIP is optional; the SQL backup and transaction snapshot are not.
function New-PreviousAppArchive([string]$Root,[string]$Work,[string]$AppVersion,[string]$BackupFolder){
    $null=New-Item -ItemType Directory -Path $BackupFolder -Force
    $tag=(Get-Date -Format 'yyyyMMdd_HHmmss')+'_'+[Guid]::NewGuid().ToString('N').Substring(0,8)
    $base=Split-Path -Leaf $Root
    $verTag=if($AppVersion){"_v$AppVersion"}else{''}
    $previousZip=Join-Path $BackupFolder ($base+$verTag+'_before_'+$tag+'.zip')
    $partialZip=$previousZip+'.partial'
    # Short staging name under the existing temporary workspace.
    $stage=Join-Path $Work ('b_'+[Guid]::NewGuid().ToString('N').Substring(0,8))
    $null=New-Item -ItemType Directory -Path $stage
    $excluded=@('Agent4')
    $chrome=Join-Path $Root '.chrome-session'
    if(Test-Path -LiteralPath $chrome -PathType Container){
        $chromeItem=Get-Item -LiteralPath $chrome -Force
        if(-not ($chromeItem.Attributes -band [IO.FileAttributes]::ReparsePoint)){
            foreach($profile in @(Get-ChildItem -LiteralPath $chrome -Directory -Force)){
                if($profile.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
                $cache=Join-Path $profile.FullName 'Service Worker\CacheStorage'
                if(Test-Path -LiteralPath $cache -PathType Container){$excluded+=$cache}
            }
        }
    }
    Write-Host "Compressing current app folder (excluding Agent4 and Chrome CacheStorage only): $previousZip..." -ForegroundColor Cyan
    try{
        & robocopy.exe $Root $stage /E /COPY:DAT /DCOPY:DAT /XD @excluded /R:1 /W:1 /XJ /NP /NFL /NDL | Out-Null
        if($LASTEXITCODE -ge 8){throw "Backup staging robocopy failed (code $LASTEXITCODE)."}
        # ZipFile includes hidden files, unlike Compress-Archive.
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::CreateFromDirectory($stage,$partialZip,[IO.Compression.CompressionLevel]::Optimal,$false)
        $archive=[IO.Compression.ZipFile]::OpenRead($partialZip)
        try{if($archive.Entries.Count -eq 0){throw 'Old-folder ZIP is empty.'}}finally{$archive.Dispose()}
        Move-Item -LiteralPath $partialZip -Destination $previousZip -ErrorAction Stop
        Write-Host "Old files archived: $previousZip" -ForegroundColor Green
        return $previousZip
    }finally{
        if(Test-Path -LiteralPath $partialZip -PathType Leaf){Remove-Item -LiteralPath $partialZip -Force -ErrorAction SilentlyContinue}
    }
}
$previous = $null
$archiveWarning = $false
$wantArchive = if ($UiContext) { $UiContext.ContainsKey('ArchiveOldFolder') -and $UiContext.ArchiveOldFolder -eq $true } else { $ArchiveOldFolder.IsPresent }
$root = $null
$work = $null
$backup = $null
$zip = $null
$success = $false
try {
    Write-Host '=======================================================' -ForegroundColor DarkCyan
    Write-Host '                 MORABAA 7 UPDATER                     ' -ForegroundColor Cyan
    Write-Host '       BACKUP | UPDATE | ROLLBACK | LOCAL NETWORK       ' -ForegroundColor Green
    Write-Host '=======================================================' -ForegroundColor DarkCyan
    $exeName = 'Morabaa 7.exe'
    $installation = Invoke-UpdateStep 'Find installation' {
        $candidateExe = Find-MorabaaExe $exeName
        $candidateRoot = Split-Path -Parent $candidateExe
    $parent = Split-Path -Parent $candidateRoot
    if (-not $parent -or (Test-Within $candidateRoot $env:windir) -or
        $candidateRoot -ieq $env:ProgramFiles -or $candidateRoot -ieq ${env:ProgramFiles(x86)} -or
        $candidateRoot -ieq $env:USERPROFILE -or $candidateRoot -ieq $env:PUBLIC -or
        $candidateRoot -ieq $env:ProgramData -or $candidateRoot -ieq $env:LOCALAPPDATA -or
        $candidateRoot -ieq $env:APPDATA -or (Test-Within $PSScriptRoot $candidateRoot)) {
        throw 'Unsafe install folder, or updater is inside the app folder. Move updater outside it.'
    }

        [pscustomobject]@{ Exe=$candidateExe; Root=$candidateRoot }

    }
    $exePath = $installation.Exe
    $root = $installation.Root
    $configPath = Join-Path $root 'ServerName.txt'

    $mode = Invoke-UpdateStep 'Choose PC type' {
    $modeInput = (Read-UpdaterInput 'PC Type: Press Enter for MAIN, or type 0 for BRANCH').Trim()
    if ([string]::IsNullOrWhiteSpace($modeInput)) {
        $selectedMode = 'MAIN'
        Write-Host 'Selected: MAIN (SQL backup + update files)' -ForegroundColor Green
    } elseif ($modeInput -eq '0') {
        $selectedMode = 'BRANCH'
        Write-Host 'Selected: BRANCH (file rollback snapshot + update files)' -ForegroundColor Green
    } else {
        throw 'Invalid choice. Press Enter for MAIN or type 0 for BRANCH.'
    }

        $selectedMode
    }

    $script:LegacyInstall=$null
    $null=Get-InstalledRelease $exePath
    Invoke-UpdateStep 'Verify SQL server file' { Resolve-MorabaaServerFile $root $mode }
    $work = Invoke-UpdateStep 'Create temporary workspace' {
        $folder = Join-Path ([IO.Path]::GetTempPath()) ('AccountingUpdate_' + [Guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        $folder
    }
    $zip = Invoke-UpdateStep 'Download and verify update' { Get-UpdatePackage $work $mode $root }

    $payload = Invoke-UpdateStep 'Extract and validate package' {
    Write-Host 'Extracting update package...' -ForegroundColor Cyan
    $extract = Join-Path $work ('extracted_' + [Guid]::NewGuid().ToString('N'))
    Expand-UpdatePackage $zip $extract $work
    Assert-PlainTree $extract
    $exeMatches = @(Get-ChildItem -LiteralPath $extract -Recurse -File -Force | Where-Object { $_.Name -ieq $exeName })
    if ($exeMatches.Count -ne 1) { throw 'Package must contain exactly one matching EXE.' }
    $incoming=Get-MorabaaVersion $exeMatches[0].FullName
    Assert-MorabaaNotOlder (Get-InstalledRelease $exePath) $incoming 'package executable'
    if ((ConvertTo-MorabaaReleaseVersion $incoming) -ne [version]$script:SelectedPackageTag){throw "Package version $incoming does not match $script:SelectedPackageTag."}
    $payload = $exeMatches[0].DirectoryName
    $cursor = $extract
    while ($cursor -ine $payload) {
        $entries = @(Get-ChildItem -LiteralPath $cursor -Force)
        if ($entries.Count -ne 1 -or -not $entries[0].PSIsContainer) {
            throw 'Unexpected package layout. Package must contain the app files at its root or in a single wrapper folder.'
        }
        $cursor = $entries[0].FullName
    }

        $payload
    }

    # Build list of ONLY the .exe files present in the update package (leaves unrelated services like Agent alone)
    $payloadExes = @(Get-ChildItem -LiteralPath $payload -Recurse -File -Filter '*.exe' -Force | ForEach-Object { $_.Name } | Sort-Object -Unique)
    if ($payloadExes -notcontains $exeName) { $payloadExes += $exeName }

    Invoke-UpdateStep 'Close program processes' {
        Close-UpdateTargets $root $payloadExes ([bool]($UiContext -and $UiContext['WorkSaved']))
    }

    if ($mode -eq 'MAIN') {
        $appVersion = Get-InstalledRelease $exePath
        if ($appVersion) {
            Write-Host "Detected current Morabaa version: $appVersion" -ForegroundColor Cyan
        }
        $backup = Invoke-UpdateStep 'SQL backup (re-enter password on retry)' { New-VerifiedSqlBackup $root $appVersion }

        if ($wantArchive) {
            Write-Host 'STEP: Archive previous application folder' -ForegroundColor Cyan
            try {
                Test-StopUpdate
                $backupFolder = Join-Path ([IO.Path]::GetPathRoot($root)) 'Backup Before Update'
                $previous = New-PreviousAppArchive $root $work $appVersion $backupFolder
            } catch {
                $archiveWarning=$true
                if($UiContext){$UiContext.ArchiveWarning=$true}
                Write-Warning "Optional old-folder ZIP failed: $($_.Exception.Message). Continuing; the verified SQL backup and mandatory file rollback snapshot are still required."
            }
        } else {
            Write-Host 'Full folder ZIP is off. Keeping verified SQL backup and file rollback protection.' -ForegroundColor Cyan
        }
    } else {
        Write-Host 'BRANCH mode: Skipping SQL backup and full folder ZIP; keeping verified rollback copies of all affected files.' -ForegroundColor Cyan
    }

    Invoke-UpdateStep 'Update files (with automatic rollback)' {
        Assert-MorabaaNotOlder (Get-InstalledRelease $exePath) (Get-MorabaaVersion (Join-Path $payload $exeName)) 'actual package executable'
        Invoke-TransactionalUpdate $payload $root $work $configPath $payloadExes
    }

    $success = $true
    Write-Host 'Update completed successfully!' -ForegroundColor Green
    if ($previous) { Write-Host "Old files backup (ZIP): $previous" }
    if ($backup) { Write-Host "Verified SQL backup: $backup" }
    if ($mode -eq 'MAIN') { Start-LanDistribution $zip }
    Invoke-UpdateStep 'Clean temporary files' { Clear-SuccessTemp $work $zip } -Optional
    Invoke-UpdateStep 'Start Morabaa' { Start-UpdatedMorabaa $exePath $root } -Optional
} catch {
    if ($UiContext -and $_.Exception.Data.Contains('VersionBlocked')) { $UiContext.VersionBlocked = $_.Exception.Message }
    if ($UiContext -and $_.Exception.Data.Contains('OperatorStop')) {
        $UiContext['Stopped']=$true
        Write-Host 'Update stopped by operator.' -ForegroundColor Yellow
    } else {
        if ($UiContext -and $_.Exception.Data.Contains('RollbackIncomplete')) { $UiContext['RecoveryError']=$_.Exception.Message }
        Write-Host "UPDATE FAILED: $($_.Exception.Message)" -ForegroundColor Red
    }
    if ($previous -and (Test-Path -LiteralPath $previous)) { Write-Host "Old files backup (ZIP) retained: $previous" }
    if ($backup) { Write-Host "Verified SQL backup: $backup" }
} finally {
    if (-not $success -and $work) { Write-Host "Temporary workspace retained for troubleshooting: $work" }
    if (-not $success -and $zip) { Write-Host "Downloaded package retained for retry: $zip" }
    if ($UiContext) { $UiContext.Result = $success }
    else {
        if($success){
            try{
                Add-Type -AssemblyName System.Windows.Forms
                $body=if($archiveWarning){'Update completed; optional full-folder ZIP failed. See the log.'}else{'Morabaa 7 update completed. Verify the program opens correctly.'}
                $icon=if($archiveWarning){'Warning'}else{'Information'}
                [void][Windows.Forms.MessageBox]::Show($body,'Morabaa 7 Updater','OK',$icon)
            }catch{Write-Warning 'Completion popup unavailable; see the completion message above.'}
        }
        $null = Read-UpdaterInput 'Press Enter to exit'
    }
}
if (-not $success -and -not $UiContext) { exit 1 }
