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
    @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        try {
            $p = $_.Path
            $p -and (Test-Within $p $Root)
        } catch { $false }
    })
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
    Add-Type -AssemblyName System.Net.Http
    $repo = Ask 'Private GitHub repository (owner/Morabaa-Updates)'
    if ($repo -notmatch '^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$') { throw 'Enter owner/repository only.' }
    $tag = (Read-Host 'Release tag (e.g. v7.1.0; Enter for latest on MAIN)').Trim()
    if ($Mode -eq 'BRANCH' -and -not $tag) { throw 'BRANCH requires the exact tag used on MAIN.' }
    $assetName = (Read-Host 'Release ZIP asset name (Enter for Morabaa7.zip)').Trim()
    if (-not $assetName) { $assetName = 'Morabaa7.zip' }
    if ($assetName -notmatch '^[^\\/:*?"<>|]+\.zip$') { throw 'Enter a ZIP asset filename only.' }
    $secret = Read-Host 'GitHub fine-grained token (Contents: Read-only, repo-specific)' -AsSecureString
    if ($secret.Length -eq 0) { throw 'A token is required for private GitHub releases.' }
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    $plain = $null
    $authClient = $null
    $downloadClient = $null
    $response = $null
    try {
        $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
        $handler = New-Object System.Net.Http.HttpClientHandler
        $handler.AllowAutoRedirect = $false
        $authClient = New-Object System.Net.Http.HttpClient($handler)
        $authClient.Timeout = [TimeSpan]::FromMinutes(60)
        $authClient.DefaultRequestHeaders.UserAgent.ParseAdd('MorabaaUpdater/2.0')
        $authClient.DefaultRequestHeaders.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer', $plain)
        $authClient.DefaultRequestHeaders.Add('X-GitHub-Api-Version','2022-11-28')
        $authClient.DefaultRequestHeaders.Accept.ParseAdd('application/vnd.github+json')
        $api = "https://api.github.com/repos/$repo/releases"
        $lookup = if ($tag) { "$api/tags/$([Uri]::EscapeDataString($tag))" } else { "$api/latest" }
        $response = $authClient.GetAsync($lookup).GetAwaiter().GetResult()
        if (-not $response.IsSuccessStatusCode) { throw "GitHub release lookup failed (HTTP $([int]$response.StatusCode)). Check repo, tag, token." }
        $release = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
        $response.Dispose(); $response = $null
        if ($release.draft -or $release.prerelease) { throw 'Draft and prerelease builds are not permitted.' }
        $assets = @($release.assets | Where-Object { $_.name -ceq $assetName -and $_.state -eq 'uploaded' })
        if ($assets.Count -ne 1) { throw "No unique uploaded asset named $assetName." }
        $asset = $assets[0]
        $expectedHash = ''
        if ($asset.PSObject.Properties['digest'] -and $asset.digest -match '^sha256:([a-fA-F0-9]{64})$') {
            $expectedHash = $Matches[1].ToUpperInvariant()
        } else {
            $expectedHash = (Ask 'Trusted SHA256 of release ZIP (64 hex characters)').ToUpperInvariant()
            if ($expectedHash -notmatch '^[A-F0-9]{64}$') { throw 'Invalid SHA256.' }
        }
        Write-Host "GitHub release: $($release.tag_name); asset: $assetName; bytes: $($asset.size)"
        Write-Host 'Use this exact tag on every branch computer.'
        Confirm-Exact 'Verify the release tag and asset before downloading.' 'DOWNLOAD'
        $authClient.DefaultRequestHeaders.Accept.Clear()
        $authClient.DefaultRequestHeaders.Accept.ParseAdd('application/octet-stream')
        $response = $authClient.GetAsync("$api/assets/$($asset.id)", [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
        if ([int]$response.StatusCode -eq 302) {
            $destinationUri = $response.Headers.Location
            if (-not $destinationUri -or -not $destinationUri.IsAbsoluteUri -or $destinationUri.Scheme -ne 'https') {
                throw 'Invalid GitHub download redirect.'
            }
            $response.Dispose(); $response = $null
            # Use a fresh client WITHOUT GitHub credentials for the signed asset URL.
            $downloadHandler = New-Object System.Net.Http.HttpClientHandler
            $downloadHandler.AllowAutoRedirect = $false
            $downloadClient = New-Object System.Net.Http.HttpClient($downloadHandler)
            $downloadClient.Timeout = [TimeSpan]::FromMinutes(60)
            $response = $downloadClient.GetAsync($destinationUri, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
        }
        if ([int]$response.StatusCode -ne 200) { throw "GitHub asset download failed (HTTP $([int]$response.StatusCode))." }
        $zipPath = Join-Path $WorkFolder 'github-update.zip'
        $out = [IO.File]::Open($zipPath,[IO.FileMode]::CreateNew)
        try { $response.Content.CopyToAsync($out).GetAwaiter().GetResult() } finally { $out.Dispose() }
        if ((Get-Item -LiteralPath $zipPath).Length -ne [long]$asset.size) { throw 'GitHub asset size mismatch.' }
        if ((Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash -ne $expectedHash) { throw 'GitHub asset SHA256 mismatch.' }
        Write-Host "Verified GitHub download: $($release.tag_name)" -ForegroundColor Green
        return $zipPath
    } finally {
        if ($response) { $response.Dispose() }
        if ($authClient) { $authClient.Dispose() }
        if ($downloadClient) { $downloadClient.Dispose() }
        $plain = $null
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
        $secret.Dispose()
    }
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
    Write-Host 'MORABAA 7 UPDATER - PILOT V2' -ForegroundColor Cyan
    Write-Host 'Run on a TEST computer first. Close the application on ALL client PCs before updating.'
    $exeName = 'Morabaa 7.exe'
    Write-Host "Looking for running process: $exeName"
    $processName = [IO.Path]::GetFileNameWithoutExtension($exeName)
    $running = @(Get-Process -Name $processName -ErrorAction SilentlyContinue | Where-Object { $_.Path })
    $paths = @($running | ForEach-Object { $_.Path } | Sort-Object -Unique)
    if ($paths.Count -ne 1) { throw 'Could not identify a unique running EXE. Open the app and run the updater with appropriate privileges.' }
    $exePath = $paths[0]
    $root = Split-Path -Parent $exePath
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
    $choice = Ask 'Update package: LOCAL, GITHUB (private Release) or HTTPS (direct URL)'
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
