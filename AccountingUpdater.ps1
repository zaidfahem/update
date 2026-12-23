# Accounting updater - pilot version for Windows PowerShell 5.1.
# Run from a folder OUTSIDE the installed application. Do not put the ZIP there.
# No database migration or automatic database restore is performed.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Ask([string]$Message) {
    $value = (Read-Host $Message).Trim()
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
    $ids = @()
    $targetLower = @($TargetExeNames | ForEach-Object { $_.ToLowerInvariant() })
    foreach ($proc in Get-Process -ErrorAction SilentlyContinue) {
        try {
            if ($proc.Path -and (Test-Within $proc.Path $Root)) {
                $fileName = [IO.Path]::GetFileName($proc.Path).ToLowerInvariant()
                if ($targetLower -contains $fileName) { $ids += $proc.Id }
            }
        } catch {}
    }
    try {
        foreach ($proc in Get-CimInstance -ClassName Win32_Process -ErrorAction Stop) {
            if ($proc.ExecutablePath -and (Test-Within $proc.ExecutablePath $Root)) {
                $fileName = [IO.Path]::GetFileName($proc.ExecutablePath).ToLowerInvariant()
                if ($targetLower -contains $fileName) { $ids += [int]$proc.ProcessId }
            }
        }
    } catch {}
    if ($ids.Count -gt 0) { Get-Process -Id ($ids | Sort-Object -Unique) -ErrorAction SilentlyContinue }
}
function Find-MorabaaExe([string]$ExeName) {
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
    $name = (Get-Content -LiteralPath $config -Raw).Trim()
    if ([string]::IsNullOrWhiteSpace($name) -or $name -match '[\r\n;=]' -or $name.Length -gt 255) {
        throw 'ServerName.txt must contain only the SQL Server name on a single line.'
    }
    return $name
}
function Get-MorabaaVersion([string]$ExePath) {
    try {
        $info = (Get-Item -LiteralPath $ExePath -Force).VersionInfo
        $ver = if (-not [string]::IsNullOrWhiteSpace($info.FileVersion)) { $info.FileVersion } else { $info.ProductVersion }
        if (-not [string]::IsNullOrWhiteSpace($ver)) {
            $clean = ($ver.Trim() -replace '[^a-zA-Z0-9._-]', '_')
            return $clean
        }
    } catch {}
    return ''
}
function Get-GitHubZip([string]$WorkFolder, [string]$Mode) {
    $repo = 'zaidfahem/update'
    $tag = (Read-Host 'Release tag (e.g. 684.5; Enter for latest)').Trim()
    $assetName = 'Morabaa7.zip'
    $api = "https://api.github.com/repos/$repo/releases"
    $lookup = if ($tag) { "$api/tags/$([Uri]::EscapeDataString($tag))" } else { "$api/latest" }
    $headers = @{ 'Accept'='application/vnd.github+json'; 'X-GitHub-Api-Version'='2022-11-28' }
    $release = Invoke-RestMethod -Uri $lookup -Headers $headers -UserAgent 'MorabaaUpdater/3.0' -UseBasicParsing -TimeoutSec 60
    if ($release.draft -or $release.prerelease) { throw 'Draft and prerelease builds are not permitted.' }
    $assets = @($release.assets | Where-Object { $_.name -ceq $assetName -and $_.state -eq 'uploaded' })
    if ($assets.Count -ne 1) { throw "No unique uploaded asset named $assetName." }
    $asset = $assets[0]
    if (-not $asset.PSObject.Properties['digest'] -or $asset.digest -notmatch '^sha256:([a-fA-F0-9]{64})$') {
        throw 'The release asset is missing its SHA256 digest.'
    }
    $expectedHash = $Matches[1].ToUpperInvariant()
    $expectedSize = [long]$asset.size
    $actualTag = [string]$release.tag_name
    $downloadUrl = "https://github.com/$repo/releases/download/$([Uri]::EscapeDataString($actualTag))/$assetName"

    # Fixed cache folder so resumed or completed downloads are always found
    $downloadDir = Join-Path ([IO.Path]::GetTempPath()) 'MorabaaUpdates'
    if (-not (Test-Path -LiteralPath $downloadDir -PathType Container)) {
        $null = New-Item -ItemType Directory -Path $downloadDir -Force
    }
    $safeTag = $actualTag -replace '[^a-zA-Z0-9._-]', '_'
    $zipPath = Join-Path $downloadDir "Morabaa7_$safeTag.zip"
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

    # Open-ended timeout with automatic resume and retry loop
    $curl = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if (-not $curl) {
        throw 'curl.exe is required for resumable downloads with unlimited timeout.'
    }

    $attempt = 0
    while ($true) {
        $attempt++
        & $curl.Source -L -C - --progress-bar --fail --max-time 0 --connect-timeout 30 --speed-time 30 --speed-limit 1024 -o $zipPath $downloadUrl
        $exitCode = $LASTEXITCODE

        if (Test-Path -LiteralPath $zipPath -PathType Leaf) {
            $currentSize = (Get-Item -LiteralPath $zipPath).Length
            if ($currentSize -eq $expectedSize) {
                break
            }
        }

        Write-Host "Download interrupted (code $exitCode). Retrying & resuming in 5 seconds (attempt $attempt)..." -ForegroundColor Yellow
        Start-Sleep -Seconds 5
    }

    Write-Host 'Verifying SHA256 hash...' -ForegroundColor Cyan
    if ((Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash -ne $expectedHash) {
        throw 'GitHub asset SHA256 mismatch after download.'
    }
    Write-Host "Verified GitHub download: $actualTag" -ForegroundColor Green
    return $zipPath
}
function New-VerifiedSqlBackup([string]$InstallRoot, [string]$AppVersion) {
    Add-Type -AssemblyName System.Data
    $server = Get-MorabaaServer $InstallRoot
    $database = 'MorabaaDB'
    $login = 'sa'
    Write-Host "SQL Server: $server | DB: $database | Login: $login"
    $password = Read-Host 'SQL password (not saved)' -AsSecureString
    if ($password.Length -eq 0) { throw 'Password is required.' }
    $password.MakeReadOnly()
    $builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $builder['Data Source'] = $server
    $builder['Initial Catalog'] = 'master'
    $builder['Encrypt'] = $true
    $builder['TrustServerCertificate'] = $true
    $builder['Connect Timeout'] = 15
    $builder['Pooling'] = $false
    $builder['Application Name'] = 'AccountingUpdater'
    $credential = New-Object System.Data.SqlClient.SqlCredential($login, $password)
    $conn = New-Object System.Data.SqlClient.SqlConnection($builder.ConnectionString, $credential)
    try {
        $conn.Open()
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
    } finally { $conn.Dispose(); $password.Dispose() }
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
                $zip.Name -match '^Morabaa7_[A-Za-z0-9._-]+\.zip$' -and
                -not ($zip.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                Remove-Item -LiteralPath $zip.FullName -Force -ErrorAction Stop
                Write-Host 'Downloaded ZIP cleaned.' -ForegroundColor Cyan
            } else { Write-Warning 'ZIP path did not pass the cleanup safety checks. Left untouched.' }
        }
    } catch { Write-Warning "Could not remove downloaded ZIP: $($_.Exception.Message)" }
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
    } catch { Write-Warning "Could not clean temporary workspace: $($_.Exception.Message)" }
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
    } catch { Write-Warning "Files were updated successfully, but automatic launch failed: $($_.Exception.Message). Open Morabaa manually." }
}

$previous = $null
$root = $null
$work = $null
$backup = $null
$zip = $null
$success = $false
try {
    Write-Host 'MORABAA 7 UPDATER - FAST MODE' -ForegroundColor Cyan
    $exeName = 'Morabaa 7.exe'
    $exePath = Find-MorabaaExe $exeName
    $root = Split-Path -Parent $exePath
    $parent = Split-Path -Parent $root
    if (-not $parent -or (Test-Within $root $env:windir) -or
        $root -ieq $env:ProgramFiles -or $root -ieq ${env:ProgramFiles(x86)} -or
        $root -ieq $env:USERPROFILE -or $root -ieq $env:PUBLIC -or
        $root -ieq $env:ProgramData -or $root -ieq $env:LOCALAPPDATA -or
        $root -ieq $env:APPDATA -or (Test-Within $PSScriptRoot $root)) {
        throw 'Unsafe install folder, or updater is inside the app folder. Move updater outside it.'
    }
    $null = Get-MorabaaServer $root
    $configPath = Join-Path $root 'ServerName.txt'

    $modeInput = (Read-Host 'PC Type: Press Enter for MAIN, or type 0 for BRANCH').Trim()
    if ([string]::IsNullOrWhiteSpace($modeInput)) {
        $mode = 'MAIN'
        Write-Host 'Selected: MAIN (SQL backup + ZIP old folder + update files)' -ForegroundColor Green
    } elseif ($modeInput -eq '0') {
        $mode = 'BRANCH'
        Write-Host 'Selected: BRANCH (update files only)' -ForegroundColor Green
    } else {
        throw 'Invalid choice. Press Enter for MAIN or type 0 for BRANCH.'
    }

    $work = Join-Path ([IO.Path]::GetTempPath()) ('AccountingUpdate_' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $work
    $zip = Get-GitHubZip $work $mode

    Write-Host 'Extracting update package...' -ForegroundColor Cyan
    $extract = Join-Path $work 'extracted'
    Expand-Archive -LiteralPath $zip -DestinationPath $extract
    Assert-PlainTree $extract
    $exeMatches = @(Get-ChildItem -LiteralPath $extract -Recurse -File -Force | Where-Object { $_.Name -ieq $exeName })
    if ($exeMatches.Count -ne 1) { throw 'ZIP must contain exactly one matching EXE.' }
    $payload = $exeMatches[0].DirectoryName
    $cursor = $extract
    while ($cursor -ine $payload) {
        $entries = @(Get-ChildItem -LiteralPath $cursor -Force)
        if ($entries.Count -ne 1 -or -not $entries[0].PSIsContainer) {
            throw 'Unexpected ZIP layout. ZIP must contain the app files at its root or in a single wrapper folder.'
        }
        $cursor = $entries[0].FullName
    }

    # Build list of ONLY the .exe files present in the update package (leaves unrelated services like Agent alone)
    $payloadExes = @(Get-ChildItem -LiteralPath $payload -Recurse -File -Filter '*.exe' -Force | ForEach-Object { $_.Name } | Sort-Object -Unique)
    if ($payloadExes -notcontains $exeName) { $payloadExes += $exeName }

    # 1. Request graceful closure first and wait up to 10 seconds
    $running = @(Get-TargetProcesses $root $payloadExes)
    foreach ($p in $running) {
        if (-not $p.HasExited) {
            $null = $p.CloseMainWindow()
            $null = $p.WaitForExit(10000)
        }
    }

    # 2. Force close any remaining target processes from the update package
    $stillRunning = @(Get-TargetProcesses $root $payloadExes)
    if ($stillRunning.Count -gt 0) {
        Write-Host "Closing target processes forcefully..." -ForegroundColor Yellow
        foreach ($p in $stillRunning) {
            try {
                Write-Host "  Stopping: $($p.ProcessName) (PID: $($p.Id))" -ForegroundColor Yellow
                Stop-Process -Id $p.Id -Force -ErrorAction Stop
            } catch {
                Write-Host "  Could not stop $($p.ProcessName) (PID: $($p.Id)): $($_.Exception.Message)" -ForegroundColor Red
            }
        }
        Start-Sleep -Seconds 2
    }

    # 3. Verify no target processes remain running
    $finalCheck = @(Get-TargetProcesses $root $payloadExes)
    if ($finalCheck.Count -gt 0) {
        $names = ($finalCheck | ForEach-Object { "$($_.ProcessName) (PID: $($_.Id))" }) -join ', '
        throw "Target applications still running from install folder: $names"
    }

    if ($mode -eq 'MAIN') {
        $appVersion = Get-MorabaaVersion $exePath
        if ($appVersion) {
            Write-Host "Detected current Morabaa version: $appVersion" -ForegroundColor Cyan
        }
        $backup = New-VerifiedSqlBackup $root $appVersion

        # Compress existing app folder BEFORE overwriting files (excluding Agent4)
        $driveRoot = [IO.Path]::GetPathRoot($root)
        $backupFolder = Join-Path $driveRoot 'Backup Before Update'
        if (-not (Test-Path -LiteralPath $backupFolder -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $backupFolder -Force
        }
        $tag = Get-Date -Format 'yyyyMMdd_HHmmss'
        $base = Split-Path -Leaf $root
        $verTag = if ($appVersion) { "_v$appVersion" } else { '' }
        $previousZip = Join-Path $backupFolder ($base + $verTag + '_before_' + $tag + '.zip')
        Write-Host "Compressing current app folder (excluding Agent4) to: $previousZip..." -ForegroundColor Cyan
        $zipStage = Join-Path $work 'backup_stage'
        $null = New-Item -ItemType Directory -Path $zipStage -Force
        & robocopy.exe $root $zipStage /E /COPY:DAT /DCOPY:DAT /XD "Agent4" /R:1 /W:1 /XJ /NP /NFL /NDL | Out-Null
        if ($LASTEXITCODE -ge 8) { throw "Backup staging robocopy failed (code $LASTEXITCODE)." }
        Compress-Archive -Path (Join-Path $zipStage '*') -DestinationPath $previousZip -Force
        $previous = $previousZip
        Write-Host "Old files archived: $previousZip" -ForegroundColor Green
    } else {
        Write-Host 'BRANCH mode: Skipping SQL backup and folder compression.' -ForegroundColor Cyan
    }

    # Replace files directly inside the existing folder while preserving ServerName.txt
    Assert-PlainTree $root
    $savedServerName = Get-Content -LiteralPath $configPath -Raw
    Write-Host "Updating files directly inside: $root..." -ForegroundColor Cyan
    Invoke-FileCopy $payload $root -Overlay
    [IO.File]::WriteAllText($configPath, $savedServerName)

    # Verify updated files were copied correctly
    foreach ($f in Get-ChildItem -LiteralPath $payload -Recurse -File -Force) {
        $rel = $f.FullName.Substring($payload.Length).TrimStart('\')
        if ($rel -ieq 'ServerName.txt') { continue }
        $dest = Join-Path $root $rel
        if (-not (Test-Path -LiteralPath $dest -PathType Leaf)) { throw "Missing updated file: $rel" }
        if ((Get-FileHash -LiteralPath $f.FullName).Hash -ne (Get-FileHash -LiteralPath $dest).Hash) {
            throw "Updated file hash mismatch: $rel"
        }
    }

    $success = $true
    Write-Host 'Update completed successfully!' -ForegroundColor Green
    if ($previous) { Write-Host "Old files backup (ZIP): $previous" }
    if ($backup) { Write-Host "Verified SQL backup: $backup" }
    Clear-SuccessTemp $work $zip
    Start-UpdatedMorabaa $exePath $root
} catch {
    Write-Host "UPDATE FAILED: $($_.Exception.Message)" -ForegroundColor Red
    if ($previous -and (Test-Path -LiteralPath $previous)) { Write-Host "Old files backup (ZIP) retained: $previous" }
    if ($backup) { Write-Host "Verified SQL backup: $backup" }
} finally {
    if (-not $success -and $work) { Write-Host "Temporary workspace retained for troubleshooting: $work" }
    if (-not $success -and $zip) { Write-Host "Downloaded ZIP retained for retry: $zip" }
    $null = Read-Host 'Press Enter to exit'
}
if (-not $success) { exit 1 }
