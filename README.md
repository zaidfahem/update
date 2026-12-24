# Morabaa 7 Updates

Public release repository for Morabaa 7 update packages.

## Publish an update

1. Create a GitHub Release with a new version tag (for example, `v7.0.1`).
2. Attach the ZIP containing the approved program update files, named exactly `Morabaa7.zip`.
3. Publish the release only after confirming the package is safe to deploy.
4. Update the main computer first; use the same exact release tag on branch computers.

Never upload customer databases, backups, credentials, personal access tokens, or customer-specific connection configuration to this repository. This repository is public; never store secrets here.

## Run the updater (Windows PowerShell)

Open Windows PowerShell as Administrator on an authorized customer computer. Run the following command after confirming the launcher is trusted:

```powershell
$u="$env:TEMP\u.ps1"; Set-ExecutionPolicy RemoteSigned -Scope Process -Force -EA Stop; irm https://raw.githubusercontent.com/zaidfahem/update/main/u.ps1 -OutFile $u -EA Stop; Unblock-File $u -EA Stop; & $u
```

The `RemoteSigned` execution policy applies only to the current PowerShell process and does not change the machine-wide policy. If a managed Group Policy prevents execution, consult the administrator. The existing launcher retains its pinned updater revision and SHA-256 verification.

## Optional Arabic graphical updater

Open Windows PowerShell as Administrator and run:

```powershell
$u="$env:TEMP\u.ps1"; Set-ExecutionPolicy RemoteSigned -Scope Process -Force -EA Stop; irm https://raw.githubusercontent.com/zaidfahem/update/main/u.ps1 -OutFile $u -EA Stop; Unblock-File $u -EA Stop; & $u -Gui
```

The normal console command still works without `-Gui`. On MAIN computers, the SQL password is saved only after successful authentication, protected by Windows DPAPI for the current Windows user and server. The graphical access code is a convenience lock, not an authentication boundary for this public repository. Never publish SQL credentials.
