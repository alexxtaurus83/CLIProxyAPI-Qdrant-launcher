# ================ CONFIGURATION VARIABLES ================
# Application paths
$CLIProxyPath = "D:\AI\CLIProxyAPI"
$CLIProxyExe = "cli-proxy-api.exe"
$CLIProxyWebFile = "$CLIProxyPath\static\management.html"
$CLIProxyVersionFile = "$CLIProxyPath\installed_version.txt"

$QdrantPath = "D:\AI\qdrant"
$QdrantExe = "qdrant.exe"
$QdrantVersionFile = "$QdrantPath\installed_version.txt"
$QdrantStaticPath = "$QdrantPath\static"
$QdrantUIVersionFile = "$QdrantStaticPath\installed_version.txt"

# Temp folder for downloads
$TempPath = "$env:TEMP\app_updates_$(Get-Date -Format 'yyyyMMdd_HHmmss')"

# GitHub repositories
$CLIProxyRepo = "router-for-me/CLIProxyAPI"
$QdrantRepo = "qdrant/qdrant"
$QdrantWebUIRepo = "qdrant/qdrant-web-ui"

# ================ FUNCTIONS ================
function Write-ColorOutput {
    param(
        [string]$Message,
        [string]$Color = "White"
    )
    Write-Host "$(Get-Date -Format 'HH:mm:ss') - " -NoNewline
    Write-Host $Message -ForegroundColor $Color
}

function Get-GitHubLatestRelease {
    param([string]$Repo)
    
    try {
        Write-ColorOutput "Fetching latest release info for $Repo..." "Cyan"
        $apiUrl = "https://api.github.com/repos/$Repo/releases/latest"
        $response = Invoke-RestMethod -Uri $apiUrl -Headers @{
            "User-Agent" = "PowerShell Script"
            "Accept" = "application/vnd.github.v3+json"
        }
        
        return @{
            Version = $response.tag_name
            VersionNumber = $response.tag_name -replace '^v', ''
            Assets = $response.assets
            ReleaseUrl = $response.html_url
        }
    }
    catch {
        Write-ColorOutput "Failed to fetch latest release for $Repo : $_" "Red"
        return $null
    }
}

function Get-AssetDownloadUrl {
    param(
        [array]$Assets,
        [string]$Pattern
    )
    
    $asset = $Assets | Where-Object { $_.name -like $Pattern }
    if ($asset) {
        return @{
            Url = $asset.browser_download_url
            Name = $asset.name
        }
    }
    return $null
}

function Get-AppReleaseInfo {
    param(
        [string]$AppName,
        [string]$Repo,
        [string]$AssetPattern
    )
    
    # Fetch release info
    $release = Get-GitHubLatestRelease -Repo $Repo
    if (-not $release) {
        Write-ColorOutput "Failed to get $AppName release info." "Red"
        return $null
    }
    
    # Find asset
    $asset = Get-AssetDownloadUrl -Assets $release.Assets -Pattern $AssetPattern
    if (-not $asset) {
        Write-ColorOutput "Could not find asset matching '$AssetPattern' for $AppName" "Red"
        return $null
    }
    
    return @{
        Release = $release
        Asset = $asset
    }
}

function Start-AppIfNotRunning {
    param(
        [string]$ProcessName,
        [string]$ExePath,
        [string]$Title,
        [string]$WorkingDirectory = "",
        [string]$WebUiUrl = ""
    )
    
    $running = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
    if (-not $running) {
        Write-ColorOutput "$Title is not running. Starting..." "Yellow"
        Start-Application -ExePath $ExePath -Title $Title -WorkingDirectory $WorkingDirectory -WebUiUrl $WebUiUrl
    }
    else {
        Write-ColorOutput "$Title is already running (PID: $($running.Id))" "Green"
    }
}

function Get-InstalledVersion {
    param([string]$VersionFilePath)
    
    if (Test-Path $VersionFilePath) {
        $content = Get-Content $VersionFilePath -ErrorAction SilentlyContinue
        if ($content -and $content.Count -gt 0 -and [string]::IsNullOrWhiteSpace($content[0]) -eq $false) {
            return @{
                Version = $content[0].Trim()
                DownloadUrl = if ($content.Count -gt 1) { $content[1].Trim() } else { $null }
            }
        }
    }
    # Return $null for missing, empty, or invalid version file
    return $null
}

function Update-VersionFile {
    param(
        [string]$VersionFilePath,
        [string]$Version,
        [string]$DownloadUrl
    )
    
    $content = @($Version, $DownloadUrl) -join "`n"
    Set-Content -Path $VersionFilePath -Value $content -Force
    Write-ColorOutput "Updated version file: $VersionFilePath" "Green"
}

function Download-File {
    param(
        [string]$Url,
        [string]$OutputPath
    )
    
    try {
        Write-ColorOutput "Downloading: $Url" "Yellow"
        Invoke-WebRequest -Uri $Url -OutFile $OutputPath -UseBasicParsing
        Write-ColorOutput "Downloaded to: $OutputPath" "Green"
        return $true
    }
    catch {
        Write-ColorOutput "Download failed: $_" "Red"
        return $false
    }
}

function Stop-ProcessIfRunning {
    param([string]$ProcessName)
    
    $processes = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
    if ($processes) {
        Write-ColorOutput "Stopping $ProcessName process(es)..." "Yellow"
        $processes | Stop-Process -Force
        Start-Sleep -Seconds 2
        
        # Verify process stopped
        $stillRunning = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
        if (-not $stillRunning) {
            Write-ColorOutput "$ProcessName stopped successfully" "Green"
            return $true
        }
        else {
            Write-ColorOutput "Warning: $ProcessName may still be running" "Yellow"
            return $false
        }
    }
    else {
        Write-ColorOutput "$ProcessName is not running" "Cyan"
        return $false
    }
}

function Start-Application {
    param(
        [string]$ExePath,
        [string]$Title,
        [string]$Arguments = "",
        [string]$WorkingDirectory = "",
        [string]$WebUiUrl = ""
    )
    
    if (Test-Path $ExePath) {
        # Use WorkingDirectory if specified, otherwise use the directory of the exe
        if ([string]::IsNullOrWhiteSpace($WorkingDirectory)) {
            $WorkingDirectory = Split-Path -Parent $ExePath
        }
        
        Write-ColorOutput "Starting $Title from: $WorkingDirectory" "Cyan"
        Write-ColorOutput "Exe path: $ExePath" "Cyan"
        
        # Use cmd /c start for GUI apps - more reliable
        $cmdArgs = "/c start `"$Title`" `"$ExePath`""
        if ($Arguments) {
            $cmdArgs = "/c start `"$Title`" `"$ExePath`" $Arguments"
        }
        
        Start-Process -FilePath "cmd.exe" -ArgumentList $cmdArgs -WorkingDirectory $WorkingDirectory -NoNewWindow
        
        Start-Sleep -Seconds 1
        
        # Verify process started
        $processName = [System.IO.Path]::GetFileNameWithoutExtension($ExePath)
        $running = Get-Process -Name $processName -ErrorAction SilentlyContinue
        if ($running) {
            Write-ColorOutput "Started $Title (PID: $($running.Id))" "Green"
            
            # Open Web UI if URL provided
            if ($WebUiUrl) {
                Start-Sleep -Seconds 2
                Write-ColorOutput "Opening Web UI: $WebUiUrl" "Cyan"
                Start-Process -FilePath "cmd.exe" -ArgumentList "/c start $WebUiUrl"
            }
            
            return $true
        }
        else {
            Write-ColorOutput "Warning: Could not verify $Title started" "Yellow"
            return $true  # Still return true since no error was thrown
        }
    }
    else {
        Write-ColorOutput "Cannot start $Title - executable not found: $ExePath" "Red"
        return $false
    }
}

function Test-AndUpdateVersion {
    param(
        [string]$AppName,
        [hashtable]$InstalledVersion,
        [hashtable]$LatestRelease,
        [string]$VersionFilePath
    )
    
    $needsUpdate = $true
    
    if ($InstalledVersion) {
        if ($InstalledVersion.Version -eq $LatestRelease.Version) {
            Write-ColorOutput "$AppName version $($LatestRelease.Version) already installed. Skipping download." "Green"
            $needsUpdate = $false
        }
        else {
            Write-ColorOutput "$AppName needs update: Installed '$($InstalledVersion.Version)' -> Latest '$($LatestRelease.Version)'" "Yellow"
        }
    }
    else {
        Write-ColorOutput "$AppName version file missing or invalid. Will perform fresh install." "Yellow"
    }
    
    return $needsUpdate
}

function Expand-ZipAndCopyExe {
    param(
        [string]$ZipPath,
        [string]$ExtractPath,
        [string]$DestExePath,
        [string]$AppName,
        [string]$WebFilePath
    )
    
    # Extract zip
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($ZipPath, $ExtractPath)
    
    # Find exe
    $exeFile = Get-ChildItem -Path $ExtractPath -Filter "*.exe" -Recurse | Select-Object -First 1
    if (-not $exeFile) {
        Write-ColorOutput "No exe found in $AppName archive" "Red"
        return $null
    }
    
    # Delete old web file if exists
    if ($WebFilePath -and (Test-Path $WebFilePath)) {
        Remove-Item -Path $WebFilePath -Force
        Write-ColorOutput "Deleted: $WebFilePath" "Green"
    }
    
    # Delete old exe if exists
    if (Test-Path $DestExePath) {
        Remove-Item -Path $DestExePath -Force
    }
    
    # Copy new exe
    Copy-Item -Path $exeFile.FullName -Destination $DestExePath -Force
    Write-ColorOutput "Copied $AppName exe to: $DestExePath" "Green"
    
    return $exeFile
}

function Write-UpdateSummary {
    param(
        [bool]$CLIProxyUpdated,
        [bool]$QdrantUpdated,
        [bool]$QdrantUIUpdated,
        [string]$CLIProxyVersion,
        [string]$QdrantVersion,
        [string]$QdrantUIVersion
    )
    
    if ($CLIProxyUpdated) { Write-ColorOutput "✓ CLIProxyAPI updated to $CLIProxyVersion" "Green" }
    if ($QdrantUpdated) { Write-ColorOutput "✓ Qdrant updated to $QdrantVersion" "Green" }
    if ($QdrantUIUpdated) { Write-ColorOutput "✓ Qdrant Web UI updated to $QdrantUIVersion" "Green" }
    if (-not $CLIProxyUpdated -and -not $QdrantUpdated -and -not $QdrantUIUpdated) { 
        Write-ColorOutput "All applications are already at the latest versions" "Green" 
    }
}

# ================ MAIN SCRIPT ================
Write-ColorOutput "========== UPDATE SCRIPT STARTED ==========" "Magenta"

# Create temp folder
if (Test-Path $TempPath) {
    Remove-Item -Path $TempPath -Recurse -Force
}
New-Item -ItemType Directory -Path $TempPath -Force | Out-Null
Write-ColorOutput "Created temp folder: $TempPath" "Cyan"

# Track if any updates were performed
$cliProxyUpdated = $false
$qdrantUpdated = $false
$qdrantUIUpdated = $false

# ================ CHECK CLIProxyAPI ================
Write-ColorOutput "`n========== CHECKING CLIProxyAPI ==========" "Magenta"

$cliProxyInfo = Get-AppReleaseInfo -AppName "CLIProxyAPI" -Repo $CLIProxyRepo -AssetPattern "*windows_amd64.zip"
if (-not $cliProxyInfo) { exit 1 }

$cliProxyRelease = $cliProxyInfo.Release
$cliProxyAsset = $cliProxyInfo.Asset
$installedCLIProxy = Get-InstalledVersion -VersionFilePath $CLIProxyVersionFile
$needsCLIProxyUpdate = Test-AndUpdateVersion -AppName "CLIProxyAPI" -InstalledVersion $installedCLIProxy -LatestRelease $cliProxyRelease -VersionFilePath $CLIProxyVersionFile

# ================ CHECK Qdrant ================
Write-ColorOutput "`n========== CHECKING Qdrant ==========" "Magenta"

$qdrantInfo = Get-AppReleaseInfo -AppName "Qdrant" -Repo $QdrantRepo -AssetPattern "*x86_64-pc-windows-msvc.zip"
if (-not $qdrantInfo) { exit 1 }

$qdrantRelease = $qdrantInfo.Release
$qdrantAsset = $qdrantInfo.Asset
$installedQdrant = Get-InstalledVersion -VersionFilePath $QdrantVersionFile
$needsQdrantUpdate = Test-AndUpdateVersion -AppName "Qdrant" -InstalledVersion $installedQdrant -LatestRelease $qdrantRelease -VersionFilePath $QdrantVersionFile

# ================ CHECK Qdrant Web UI ================
Write-ColorOutput "`n========== CHECKING Qdrant Web UI ==========" "Magenta"

$qdrantWebUIInfo = Get-AppReleaseInfo -AppName "Qdrant Web UI" -Repo $QdrantWebUIRepo -AssetPattern "*dist-qdrant.zip"
if (-not $qdrantWebUIInfo) { exit 1 }

$qdrantWebUIRelease = $qdrantWebUIInfo.Release
$qdrantWebUIAsset = $qdrantWebUIInfo.Asset
$installedQdrantUI = Get-InstalledVersion -VersionFilePath $QdrantUIVersionFile
$needsQdrantUIUpdate = Test-AndUpdateVersion -AppName "Qdrant Web UI" -InstalledVersion $installedQdrantUI -LatestRelease $qdrantWebUIRelease -VersionFilePath $QdrantUIVersionFile

# ================ DOWNLOAD FILES (IF NEEDED) ================
if ($needsCLIProxyUpdate -or $needsQdrantUpdate -or $needsQdrantUIUpdate) {
    Write-ColorOutput "`n========== DOWNLOADING FILES ==========" "Magenta"
    
    # Download CLIProxyAPI if needed
    if ($needsCLIProxyUpdate) {
        $cliProxyZipPath = "$TempPath\CLIProxyAPI.zip"
        if (-not (Download-File -Url $cliProxyAsset.Url -OutputPath $cliProxyZipPath)) {
            exit 1
        }
    }
    
    # Download Qdrant if needed
    if ($needsQdrantUpdate) {
        $qdrantZipPath = "$TempPath\qdrant.zip"
        if (-not (Download-File -Url $qdrantAsset.Url -OutputPath $qdrantZipPath)) {
            exit 1
        }
    }
    
    # Download Qdrant Web UI if needed
    if ($needsQdrantUIUpdate) {
        $qdrantWebUIZipPath = "$TempPath\qdrant-webui.zip"
        if (-not (Download-File -Url $qdrantWebUIAsset.Url -OutputPath $qdrantWebUIZipPath)) {
            exit 1
        }
    }
}
else {
    Write-ColorOutput "`nAll applications are up to date. No downloads needed." "Green"
}

# ================ STOP APPLICATIONS (IF NEEDED) ================
$needToStopApps = $needsCLIProxyUpdate -or $needsQdrantUpdate -or $needsQdrantUIUpdate

if ($needToStopApps) {
    Write-ColorOutput "`n========== STOPPING APPLICATIONS ==========" "Magenta"
    
    # Only stop CLIProxyAPI if it's being updated
    if ($needsCLIProxyUpdate) {
        Stop-ProcessIfRunning -ProcessName "cli-proxy-api"
    }
    
    # Stop Qdrant if either Qdrant exe or UI is being updated (UI requires restart)
    if ($needsQdrantUpdate -or $needsQdrantUIUpdate) {
        Stop-ProcessIfRunning -ProcessName "qdrant"
    }
}

# ================ PROCESS UPDATES ================
if ($needToStopApps) {
    Write-ColorOutput "`n========== PROCESSING UPDATES ==========" "Magenta"
    
    # ================ UPDATE CLIProxyAPI ================
    if ($needsCLIProxyUpdate) {
        Write-ColorOutput "--- Updating CLIProxyAPI ---" "Cyan"
        
        # Extract and copy exe
        $cliProxyExtractPath = "$TempPath\CLIProxyAPI"
        $cliProxyDestExe = "$CLIProxyPath\$CLIProxyExe"
        $cliProxyExeFile = Expand-ZipAndCopyExe -ZipPath $cliProxyZipPath -ExtractPath $cliProxyExtractPath -DestExePath $cliProxyDestExe -AppName "CLIProxyAPI" -WebFilePath $CLIProxyWebFile
        
        if (-not $cliProxyExeFile) {
            exit 1
        }
        
        # Update version file
        Update-VersionFile -VersionFilePath $CLIProxyVersionFile -Version $cliProxyRelease.Version -DownloadUrl $cliProxyAsset.Url
        $cliProxyUpdated = $true
    }
    
    # ================ UPDATE Qdrant ================
    if ($needsQdrantUpdate) {
        Write-ColorOutput "--- Updating Qdrant ---" "Cyan"
        
        # Extract and copy exe
        $qdrantExtractPath = "$TempPath\qdrant"
        $qdrantDestExe = "$QdrantPath\$QdrantExe"
        $qdrantExeFile = Expand-ZipAndCopyExe -ZipPath $qdrantZipPath -ExtractPath $qdrantExtractPath -DestExePath $qdrantDestExe -AppName "Qdrant" -WebFilePath $null
        
        if (-not $qdrantExeFile) {
            exit 1
        }
        
        # Update version file
        Update-VersionFile -VersionFilePath $QdrantVersionFile -Version $qdrantRelease.Version -DownloadUrl $qdrantAsset.Url
        $qdrantUpdated = $true
    }
    
    # ================ UPDATE Qdrant Web UI ================
    if ($needsQdrantUIUpdate) {
        Write-ColorOutput "--- Updating Qdrant Web UI ---" "Cyan"
        
        # Extract Qdrant Web UI
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $qdrantWebUIExtractPath = "$TempPath\qdrant-webui"
        [System.IO.Compression.ZipFile]::ExtractToDirectory($qdrantWebUIZipPath, $qdrantWebUIExtractPath)
        
        # Find the dist folder
        $distFolder = Get-ChildItem -Path $qdrantWebUIExtractPath -Directory -Filter "dist" | Select-Object -First 1
        if (-not $distFolder) {
            $distFolder = $qdrantWebUIExtractPath
        }
        
        # Create static folder if it doesn't exist
        if (-not (Test-Path $QdrantStaticPath)) {
            New-Item -ItemType Directory -Path $QdrantStaticPath -Force | Out-Null
            Write-ColorOutput "Created folder: $QdrantStaticPath" "Green"
        }
        
        # Delete old UI files
        $files = Get-ChildItem -Path $QdrantStaticPath -File
        if ($files) {
            Remove-Item -Path "$QdrantStaticPath\*.*" -Force
            Write-ColorOutput "Deleted all files from: $QdrantStaticPath" "Green"
        }
        
        # Copy new UI files
        Copy-Item -Path "$($distFolder.FullName)\*" -Destination $QdrantStaticPath -Recurse -Force
        Write-ColorOutput "Copied Web UI files to: $QdrantStaticPath" "Green"
        
        # Update version file
        Update-VersionFile -VersionFilePath $QdrantUIVersionFile -Version $qdrantWebUIRelease.Version -DownloadUrl $qdrantWebUIAsset.Url
        $qdrantUIUpdated = $true
    }
}

# ================ START APPLICATIONS ================
# Always check if apps need to be started (regardless of whether updates occurred)
Write-ColorOutput "`n========== CHECKING APPLICATION STATUS ==========" "Magenta"

# ================ START APPLICATIONS ================
# Always check if apps need to be started (regardless of whether updates occurred)
Write-ColorOutput "`n========== CHECKING APPLICATION STATUS ==========" "Magenta"

# CLIProxyAPI
Start-AppIfNotRunning -ProcessName "cli-proxy-api" -ExePath "$CLIProxyPath\$CLIProxyExe" -Title "CLIProxyAPI" -WorkingDirectory $CLIProxyPath -WebUiUrl "http://localhost:8080/management.html#/quota"

# Qdrant
Start-AppIfNotRunning -ProcessName "qdrant" -ExePath "$QdrantPath\$QdrantExe" -Title "Qdrant" -WebUiUrl "http://localhost:6333/dashboard#/collections"

# ================ CLEANUP ================
if (Test-Path $TempPath) {
    Write-ColorOutput "`n========== CLEANING UP ==========" "Magenta"
    Remove-Item -Path $TempPath -Recurse -Force
    Write-ColorOutput "Removed temp folder: $TempPath" "Green"
}

# ================ SUMMARY ================
Write-ColorOutput "`n========== UPDATE SUMMARY ==========" "Magenta"
Write-UpdateSummary -CLIProxyUpdated $cliProxyUpdated -QdrantUpdated $qdrantUpdated -QdrantUIUpdated $qdrantUIUpdated -CLIProxyVersion $cliProxyRelease.Version -QdrantVersion $qdrantRelease.Version -QdrantUIVersion $qdrantWebUIRelease.Version

Write-ColorOutput "========== UPDATE SCRIPT COMPLETED ==========" "Magenta"
Write-ColorOutput "PowerShell will now exit..." "Cyan"

# Exit PowerShell
exit 0