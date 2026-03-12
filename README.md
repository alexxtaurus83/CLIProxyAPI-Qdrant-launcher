# proxyAndQdr.ps1

PowerShell script for automated updating and managing of CLIProxyAPI and Qdrant applications.

## Purpose

This script:
1. Checks for new releases from GitHub for CLIProxyAPI, Qdrant, and Qdrant Web UI
2. Downloads and updates applications only when newer versions are available
3. Starts applications if they are not running
4. Opens the web interface for each application automatically

## Usage

```powershell
.\proxyAndQdr.ps1
```

The script will:
- Check for updates from GitHub
- Download new versions if available
- Stop running applications before updating
- Extract and install new versions
- Restart applications and open their web UIs

## Configuration

Edit the variables at the top of the script to customize paths:

- `$CLIProxyPath` - CLIProxyAPI installation directory
- `$QdrantPath` - Qdrant installation directory
- `$CLIProxyRepo` - CLIProxyAPI GitHub repository
- `$QdrantRepo` - Qdrant GitHub repository
- `$QdrantWebUIRepo` - Qdrant Web UI GitHub repository

## Functions

| Function | Description |
|----------|-------------|
| `Write-ColorOutput` | Outputs timestamped messages with color coding (for console logging) |
| `Get-GitHubLatestRelease` | Fetches the latest release info from a GitHub repository |
| `Get-AssetDownloadUrl` | Finds a downloadable asset by pattern matching |
| `Get-AppReleaseInfo` | Combines fetching release and finding asset into one call |
| `Get-InstalledVersion` | Reads the installed version from a version file |
| `Update-VersionFile` | Saves version and download URL to a version file |
| `Download-File` | Downloads a file from URL to a local path |
| `Stop-ProcessIfRunning` | Stops a running process by name if it exists |
| `Start-Application` | Launches an application with optional working directory and Web UI |
| `Start-AppIfNotRunning` | Checks if process is running and starts it if not |
| `Test-AndUpdateVersion` | Compares installed vs latest version and determines if update is needed |
| `Expand-ZipAndCopyExe` | Extracts a zip archive and copies the exe to destination |
| `Write-UpdateSummary` | Prints a summary of what was updated |

## Web Interfaces

When applications start, their web interfaces are opened automatically:

- **CLIProxyAPI**: http://127.0.0.1:8080/management.html#/quota
- **Qdrant**: http://localhost:6333/dashboard#/collections
