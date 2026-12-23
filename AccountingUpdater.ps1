# Accounting updater - pilot version for Windows PowerShell 5.1.
# Run from a folder OUTSIDE the installed application. Do not put the ZIP there.
# On the first run, use a test computer and a test database.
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
function Confirm-Exact([string]$Message, [string]$Word) {
    if ((Read-Host "$Message Type $Word to continue") -cne $Word) {
        throw 'Cancelled by operator.'
    }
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
    & robocopy.exe $Source $Destination /E $copy /DCOPY:DAT /R:1 /W:1 /XJ /NP /NFL /NDL @extra
    if ($LASTEXITCODE -ge 8) { throw "Robocopy failed (code $LASTEXITCODE)." }
}
function Get-AppProcesses([string]$Root) {
    $ids = @()
    foreach ($proc in Get-Process -ErrorAction SilentlyContinue) {
        try { if ($proc.Path -and (Test-Within $proc.Path $Root)) { $ids += $proc.Id } } catch {}
    }
    try {
        foreach ($proc in Get-CimInstance -ClassName Win32_Process -ErrorAction Stop) {
            if ($proc.ExecutablePath -and (Test-Within $proc.ExecutablePath $Root)) {
                $ids += [int]$proc.ProcessId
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
        Write-Host 'Use Task Manager > Details > Open file location, or shortcut > Properties > Target.'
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
function Get-GitHubZip([string]$WorkFolder, [string]$Mode) {
    $repo = 'zaidfahem/update'
    Write-Host "Public GitHub repository: $repo"
    $tag = (Read-Host 'Release tag (e.g. 684.5; Enter for latest on MAIN)').Trim()
    if ($Mode -eq 'BRANCH' -and -not $tag) { throw 'BRANCH requires the exact tag used on MAIN.' }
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
        throw 'The release asset is missing its SHA256 digest. Do not install an unverified update.'
    }
    $expectedHash = $Matches[1].ToUpperInvariant()
    $actualTag = [string]$release.tag_name
    $downloadUrl = "https://github.com/$repo/releases/download/$([Uri]::EscapeDataString($actualTag))/$assetName"
    Write-Host "GitHub release: $actualTag; asset: $assetName; bytes: $($asset.size)"
    Write-Host 'Use this exact tag on every branch computer.'
    Confirm-Exact 'Verify the release tag and asset before downloading.' 'DOWNLOAD'
    $zipPath = Join-Path $WorkFolder 'github-update.zip'
    $previousProgress = $ProgressPreference
    try {
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $downloadUrl -OutFile $zipPath -UseBasicParsing -TimeoutSec 3600
    } finally { $ProgressPreference = $previousProgress }
    if ((Get-Item -LiteralPath $zipPath).Length -ne [long]$asset.size) { throw 'GitHub asset size mismatch.' }
    if ((Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash -ne $expectedHash) { throw 'GitHub asset SHA256 mismatch.' }
    Write-Host "Verified GitHub download: $actualTag" -ForegroundColor Green
    return $zipPath
}
function New-VerifiedSqlBackup([string]$InstallRoot) {
    Add-Type -AssemblyName System.Data
    $server = Get-MorabaaServer $InstallRoot
    $database = 'MorabaaDB'
    $login = 'sa'
    Write-Host "SQL Server from ServerName.txt: $server"
    Write-Host "Database: $database; login: $login"
    $password = Read-Host 'SQL password (not saved)' -AsSecureString
    if ($password.Length -eq 0) { throw 'Password is required.' }
    $password.MakeReadOnly()
    $builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
    $builder.DataSource = $server
    $builder.InitialCatalog = 'master'
    $builder.Encrypt = $true
    $builder.TrustServerCertificate = $false
    $builder.ConnectTimeout = 15
    $builder.Pooling = $false
    $builder.ApplicationName = 'AccountingUpdater'
    Write-Host 'Default: encrypted SQL connection with certificate validation.'
    if ((Read-Host 'For a known local/controlled SQL server with an untrusted certificate only, type TRUST to skip certificate validation; otherwise press Enter') -ceq 'TRUST') {
        $builder.TrustServerCertificate = $true
    }
    $credential = New-Object System.Data.SqlClient.SqlCredential($login, $password)
    $conn = New-Object System.Data.SqlClient.SqlConnection($builder.ConnectionString, $credential)
    try {
        $conn.Open()
        $cmd = $conn.CreateCommand()
        try {
            $cmd.CommandTimeout = 0
            $cmd.CommandText = "SELECT CONVERT(nvarchar(128), SERVERPROPERTY('ServerName')), CONVERT(nvarchar(4000), SERVERPROPERTY('InstanceDefaultBackupPath'))"
            $reader = $cmd.ExecuteReader()
            try {
                if (-not $reader.Read()) { throw 'SQL server identity could not be read.' }
                $actualServer = [string]$reader.GetValue(0)
                $defaultFolder = if ($reader.IsDBNull(1)) { '' } else { [string]$reader.GetValue(1) }
            } finally { $reader.Dispose() }
            Write-Host "Connected to SQL server: $actualServer"
            $cmd.CommandText = "SELECT COUNT(*) FROM sys.databases WHERE name = @db AND state_desc = 'ONLINE' AND database_id > 4"
            $null = $cmd.Parameters.Add('@db', [System.Data.SqlDbType]::NVarChar, 128)
            $cmd.Parameters['@db'].Value = $database
            if ([int]$cmd.ExecuteScalar() -ne 1) { throw 'Database is not an accessible, online user database.' }
            $folder = (Read-Host "Backup folder on SQL SERVER (Enter for: $defaultFolder)").Trim()
            if (-not $folder) { $folder = $defaultFolder }
            if (-not $folder -or $folder -notmatch '^(?:[A-Za-z]:\\|\\\\[^\\]+\\[^\\]+)') {
                throw 'Enter an absolute Windows path accessible to the SQL Server service.'
            }
            if (Test-Within $folder $InstallRoot) { throw 'SQL backup folder must be outside the app folder.' }
            $safeName = $database -replace '[^a-zA-Z0-9_-]', '_'
            $suffix = [Guid]::NewGuid().ToString('N').Substring(0,8)
            $backup = $folder.TrimEnd('\') + '\' + $safeName + '_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '_' + $suffix + '.bak'
            Write-Host "Database: $database"
            Write-Host "Backup destination on SQL server: $backup"
            Confirm-Exact 'Verify database and destination.' 'BACKUP'
            $null = $cmd.Parameters.Add('@file', [System.Data.SqlDbType]::NVarChar, 4000)
            $cmd.Parameters['@file'].Value = $backup
            $cmd.CommandText = 'BACKUP DATABASE @db TO DISK = @file WITH COPY_ONLY, CHECKSUM, STOP_ON_ERROR'
            Write-Host 'Creating a full SQL backup...'
            $null = $cmd.ExecuteNonQuery()
            $cmd.CommandText = 'RESTORE VERIFYONLY FROM DISK = @file WITH CHECKSUM, STOP_ON_ERROR'
            $null = $cmd.ExecuteNonQuery()
            Write-Host "SQL backup verified: $backup" -ForegroundColor Green
            return $backup
        } finally { $cmd.Dispose() }
    } finally { $conn.Dispose(); $password.Dispose() }
}

$stage = $null
$previous = $null
$root = $null
$work = $null
$backup = $null
$success = $false
try {
    Write-Host 'MORABAA 7 UPDATER - PILOT V5 (PUBLIC)' -ForegroundColor Cyan
    Write-Host 'Run on a TEST computer first. Close the application on ALL client PCs before updating.'
    $exeName = 'Morabaa 7.exe'
    Write-Host "Looking for running process: $exeName"
    $processName = [IO.Path]::GetFileNameWithoutExtension($exeName)
    $exePath = Find-MorabaaExe $exeName
    $root = Split-Path -Parent $exePath
    $running = @(Get-AppProcesses $root | Where-Object { $_.ProcessName -ieq $processName })
    $parent = Split-Path -Parent $root
    if (-not $parent -or (Test-Within $root $env:windir) -or
        $root -ieq $env:ProgramFiles -or $root -ieq ${env:ProgramFiles(x86)} -or
        $root -ieq $env:USERPROFILE -or $root -ieq $env:PUBLIC -or
        $root -ieq $env:ProgramData -or $root -ieq $env:LOCALAPPDATA -or
        $root -ieq $env:APPDATA -or (Test-Within $PSScriptRoot $root)) {
        throw 'Unsafe install folder, or updater is inside the app folder. Move updater outside it.'
    }
    Write-Host "Detected app EXE: $exePath"
    Write-Host "Detected install folder: $root"
    $null = Get-MorabaaServer $root
    $configPath = Join-Path $root 'ServerName.txt'
    $mode = Ask 'This computer: MAIN (SQL backup + files) or BRANCH (files only)'
    $mode = $mode.ToUpperInvariant()
    if ($mode -notin @('MAIN','BRANCH')) { throw 'Choose MAIN or BRANCH.' }
    $work = Join-Path ([IO.Path]::GetTempPath()) ('AccountingUpdate_' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $work
    $choice = (Read-Host 'Update source: Enter for GITHUB, or type LOCAL/HTTPS').Trim()
    if (-not $choice) { $choice = 'GITHUB' }
    if ($choice -ieq 'LOCAL') {
        $zip = (Ask 'Full path to ZIP').Trim('"')
        $zip = (Get-Item -LiteralPath $zip).FullName
        if (Test-Within $zip $root) { throw 'Move the ZIP outside the install folder.' }
    } elseif ($choice -ieq 'GITHUB') {
        $zip = Get-GitHubZip $work $mode
    } elseif ($choice -ieq 'HTTPS') {
        $url = [Uri](Ask 'Direct HTTPS URL to ZIP')
        if (-not $url.IsAbsoluteUri -or $url.Scheme -ne 'https') { throw 'An HTTPS URL is required.' }
        $expectedHash = (Ask 'Trusted SHA256 hash of ZIP (64 hex characters)').ToUpperInvariant()
        if ($expectedHash -notmatch '^[A-F0-9]{64}$') { throw 'Invalid SHA256 hash.' }
        $zip = Join-Path $work 'update.zip'
        Invoke-WebRequest -Uri $url.AbsoluteUri -OutFile $zip -UseBasicParsing -MaximumRedirection 0
        if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $expectedHash) { throw 'ZIP hash mismatch.' }
    } else { throw 'Choose LOCAL, GITHUB or HTTPS.' }
    if ([IO.Path]::GetExtension($zip) -ine '.zip') { throw 'Only ZIP packages are supported.' }
    $extract = Join-Path $work 'extracted'
    Expand-Archive -LiteralPath $zip -DestinationPath $extract
    Assert-PlainTree $extract
    $exeMatches = @(Get-ChildItem -LiteralPath $extract -Recurse -File -Force | Where-Object { $_.Name -ieq $exeName })
    if ($exeMatches.Count -ne 1) { throw 'ZIP must contain exactly one matching EXE.' }
    $payload = $exeMatches[0].DirectoryName
    # Support either flat ZIP or one wrapper folder. Do not silently ignore other payloads.
    $cursor = $extract
    while ($cursor -ine $payload) {
        $entries = @(Get-ChildItem -LiteralPath $cursor -Force)
        if ($entries.Count -ne 1 -or -not $entries[0].PSIsContainer) {
            throw 'Unexpected ZIP layout. ZIP must contain the app files at its root or in a single wrapper folder.'
        }
        $cursor = $entries[0].FullName
    }
    Write-Host "ZIP payload: $payload"
    Write-Host 'All files provided in the ZIP overwrite matching files EXCEPT ServerName.txt, which is preserved.'
    Write-Host 'Files absent from ZIP will be kept. The old app folder will be retained.'
    Confirm-Exact 'Confirm trusted package, correct install path, and that users on all other PCs have closed the program.' 'UPDATE'
    if ($mode -eq 'BRANCH') {
        Confirm-Exact 'Confirm MAIN was already backed up and updated for this same release.' 'MAINOK'
    }

    # Request graceful closure only. Never forcibly terminate the accounting EXE.
    foreach ($p in $running) {
        if (-not $p.HasExited) {
            $null = $p.CloseMainWindow()
            $null = $p.WaitForExit(20000)
        }
    }
    if (@(Get-AppProcesses $root).Count -gt 0) {
        throw 'Applications still running from install folder. Close them normally and try again.'
    }
    if ($mode -eq 'MAIN') { $backup = New-VerifiedSqlBackup $root }

    Assert-PlainTree $root
    $tag = (Get-Date -Format 'yyyyMMdd_HHmmss') + '_' + [Guid]::NewGuid().ToString('N').Substring(0,8)
    $base = Split-Path -Leaf $root
    $stage = Join-Path $parent ($base + '.update_' + $tag)
    $previous = Join-Path $parent ($base + '.before_' + $tag)
    $null = New-Item -ItemType Directory -Path $stage
    Write-Host 'Staging files...'
    Invoke-FileCopy $root $stage
    Invoke-FileCopy $payload $stage -Overlay
    Copy-Item -LiteralPath $configPath -Destination (Join-Path $stage 'ServerName.txt') -Force
    if ((Get-FileHash -LiteralPath $configPath).Hash -ne (Get-FileHash -LiteralPath (Join-Path $stage 'ServerName.txt')).Hash) { throw 'ServerName.txt preservation failed.' }
    Set-Acl -LiteralPath $stage -AclObject (Get-Acl -LiteralPath $root)
    foreach ($f in Get-ChildItem -LiteralPath $payload -Recurse -File -Force) {
        $rel = $f.FullName.Substring($payload.Length).TrimStart('\')
        if ($rel -ieq 'ServerName.txt') { continue }
        $dest = Join-Path $stage $rel
        if (-not (Test-Path -LiteralPath $dest -PathType Leaf)) { throw "Missing staged file: $rel" }
        if ((Get-FileHash -LiteralPath $f.FullName).Hash -ne (Get-FileHash -LiteralPath $dest).Hash) {
            throw "Staged file hash mismatch: $rel"
        }
    }
    if (@(Get-AppProcesses $root).Count -gt 0) { throw 'App was reopened. Update cancelled.' }
    Set-Location -LiteralPath $parent
    # Both directories are siblings on the same volume. Keep old files intact.
    [IO.Directory]::Move($root, $previous)
    try {
        [IO.Directory]::Move($stage, $root)
    } catch {
        if (-not (Test-Path -LiteralPath $root)) {
            [IO.Directory]::Move($previous, $root)
        }
        throw
    }
    $success = $true
    Write-Host 'File update completed. Launch the app manually and test with the customer.' -ForegroundColor Green
    Write-Host "Original files: $previous"
    if ($backup) { Write-Host "Verified SQL backup: $backup" }
    Write-Host 'Keep both backups until application behavior has been validated.'
} catch {
    Write-Host "UPDATE FAILED: $($_.Exception.Message)" -ForegroundColor Red
    if ($previous -and (Test-Path -LiteralPath $previous)) { Write-Host "Original files retained: $previous" }
    if ($stage -and (Test-Path -LiteralPath $stage)) { Write-Host "Staging files retained: $stage" }
    if ($backup) { Write-Host "Verified SQL backup: $backup" }
    Write-Host 'Do not manually restore SQL backup without checking for newer customer transactions.'
} finally {
    # Leave staging and extraction files available for manual troubleshooting; no recursive deletes.
    if ($work) { Write-Host "Temporary workspace: $work" }
    $null = Read-Host 'Press Enter to exit'
}
if (-not $success) { exit 1 }
