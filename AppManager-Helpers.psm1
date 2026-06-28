# ================ FUNCTIONS ================
function Add-FirewallRule {
    param (
        [string]$ExePath,
        [string]$DisplayName
    )
    
    if (-not (Test-Path $ExePath)) {
        return
    }

    $existingRules = Get-NetFirewallRule -DisplayName $DisplayName -ErrorAction SilentlyContinue
    $ruleExists = $false

    if ($existingRules) {
        foreach ($rule in $existingRules) {
            $appFilter = Get-NetFirewallApplicationFilter -AssociatedNetFirewallRule $rule -ErrorAction SilentlyContinue
            if ($appFilter -and $appFilter.AppPath -eq $ExePath) {
                $ruleExists = $true
                break
            }
        }
    }

    if (-not $ruleExists) {
        Write-ColorOutput "Adding firewall rule for $DisplayName..." "Cyan"
        try {
            New-NetFirewallRule -DisplayName $DisplayName -Direction Inbound -Program $ExePath -Action Allow -Profile Any -ErrorAction Stop | Out-Null
            Write-ColorOutput "Firewall rule added successfully." "Green"
        } catch {
            Write-ColorOutput "Failed to add firewall rule for $DisplayName." "Red"
            Write-ColorOutput "Error: $_" "Red"
        }
    }
}

function Add-FirewallPortRule {
    param (
        [int]$Port,
        [string]$DisplayName
    )
    
    $existingRules = Get-NetFirewallRule -DisplayName $DisplayName -ErrorAction SilentlyContinue
    $ruleExists = $false
    
    if ($existingRules) {
        foreach ($rule in $existingRules) {
            $portFilter = Get-NetFirewallPortFilter -AssociatedNetFirewallRule $rule -ErrorAction SilentlyContinue
            if ($portFilter -and $portFilter.LocalPort -eq [string]$Port) {
                $ruleExists = $true
                break
            }
        }
    }
    
    if (-not $ruleExists) {
        Write-ColorOutput "Adding firewall rule for $DisplayName (Port $Port)..." "Cyan"
        try {
            New-NetFirewallRule -DisplayName $DisplayName -Direction Inbound -LocalPort $Port -Protocol TCP -Action Allow -Profile Any -ErrorAction Stop | Out-Null
            Write-ColorOutput "Firewall port rule added successfully." "Green"
        } catch {
            Write-ColorOutput "Failed to add firewall port rule for $DisplayName." "Red"
            Write-ColorOutput "Error: $_" "Red"
        }
    }
}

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
            ReleaseName = $response.name
            ReleaseNotes = $response.body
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

function Get-GitHubReleasesSince {
    param(
        [string]$Repo,
        [string]$InstalledVersion
    )
    
    try {
        $apiUrl = "https://api.github.com/repos/$Repo/releases"
        $response = Invoke-RestMethod -Uri $apiUrl -Headers @{
            "User-Agent" = "PowerShell Script"
            "Accept" = "application/vnd.github.v3+json"
        }
        
        $missedReleases = @()
        foreach ($release in $response) {
            if ($release.tag_name -eq $InstalledVersion) {
                break
            }
            $missedReleases += $release
        }
        
        return $missedReleases
    }
    catch {
        Write-ColorOutput "Failed to fetch releases for $Repo : $_" "Red"
        return @()
    }
}

function Write-ReleaseDetails {
    param(
        [string]$AppName,
        [hashtable]$ReleaseInfo,
        [string]$InstalledVersion,
        [string]$Repo
    )
    
    if ($ReleaseInfo) {
        Write-ColorOutput "`n--- Release Details for $AppName ---" "Cyan"
        
        if ($InstalledVersion -eq $ReleaseInfo.Version) {
            Write-Host "Version: $($ReleaseInfo.Version) (Latest)"
            Write-Host "Title: $($ReleaseInfo.ReleaseName)"
            Write-Host "URL: $($ReleaseInfo.ReleaseUrl)"
            Write-Host "Notes:"
            Write-Host "$($ReleaseInfo.ReleaseNotes)"
        }
        else {
            Write-Host "Updating from $InstalledVersion to $($ReleaseInfo.Version)"
            $missedReleases = Get-GitHubReleasesSince -Repo $Repo -InstalledVersion $InstalledVersion
            
            if ($missedReleases.Count -gt 0) {
                Write-Host "`nMissed Releases:"
                foreach ($release in $missedReleases) {
                    Write-Host "`n========================================"
                    Write-Host "Version: $($release.tag_name)"
                    Write-Host "Title: $($release.name)"
                    Write-Host "URL: $($release.html_url)"
                    Write-Host "Notes:"
                    Write-Host "$($release.body)"
                }
            } else {
                # Fallback if we couldn't fetch missed releases for some reason
                Write-Host "`nVersion: $($ReleaseInfo.Version)"
                Write-Host "Title: $($ReleaseInfo.ReleaseName)"
                Write-Host "URL: $($ReleaseInfo.ReleaseUrl)"
                Write-Host "Notes:"
                Write-Host "$($ReleaseInfo.ReleaseNotes)"
            }
        }
        
        Write-Host "----------------------------------------`n"
    }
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
        [string]$Arguments = "",
        [string]$WorkingDirectory = "",
        [string]$WebUiUrl = "",
        [bool]$Hidden = $false,
        [string]$OllamaHost = "127.0.0.1",
        [int]$OllamaPort = 11434
    )
    
    # Quick API check for Ollama to avoid matching random CLI instances
    if ($ProcessName -eq "ollama") {
        try {
            $response = Invoke-RestMethod -Uri "http://${OllamaHost}:${OllamaPort}/api/tags" -TimeoutSec 2 -ErrorAction Stop
            Write-ColorOutput "Ollama is already running and API is responding on $OllamaPort" "Green"
            return
        } catch {
            Write-ColorOutput "Ollama API not responding. Starting..." "Yellow"
        }
        
        # When starting Ollama explicitly, force Hidden to $false if we want a visible window
        $Hidden = $false
    } else {
        # Use -like "*$ProcessName*" to catch processes like "ollama app.exe" or "ollama runner.exe"
        # But try to match the exact name first if possible.
        $running = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
        
        # If the exact name isn't found, try a wildcard match
        if (-not $running) {
            $running = Get-Process -Name "$ProcessName*" -ErrorAction SilentlyContinue
        }
        
        if ($running) {
            $pidToShow = if ($running -is [array]) { $running[0].Id } else { $running.Id }
            Write-ColorOutput "$Title is already running (PID: $pidToShow)" "Green"
            return
        }
        
        Write-ColorOutput "$Title is not running. Starting..." "Yellow"
    }

    Start-Application -ExePath $ExePath -Title $Title -Arguments $Arguments -WorkingDirectory $WorkingDirectory -WebUiUrl $WebUiUrl -Hidden $Hidden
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
        & curl.exe -L -o $OutputPath $Url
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
        [string]$WebUiUrl = "",
        [bool]$Hidden = $false
    )
    
    if (Test-Path $ExePath) {
        Add-FirewallRule -ExePath $ExePath -DisplayName $Title
        
        # Use WorkingDirectory if specified, otherwise use the directory of the exe
        if ([string]::IsNullOrWhiteSpace($WorkingDirectory)) {
            $WorkingDirectory = Split-Path -Parent $ExePath
        }
        
        Write-ColorOutput "Starting $Title from: $WorkingDirectory" "Cyan"
        Write-ColorOutput "Exe path: $ExePath" "Cyan"
        
        # Build the command string
        if ($Hidden) {
            # Start process in the background, fully hidden window
            $processArgs = @{
                FilePath = $ExePath
                WorkingDirectory = $WorkingDirectory
                WindowStyle = "Hidden"
            }
            if ($Arguments) {
                $processArgs.ArgumentList = $Arguments
            }
            Start-Process @processArgs
        } else {
            # Start process in a new visible cmd window so output can be seen
            $cmdArgs = "/c start `"$Title`" `"$ExePath`""
            if ($Arguments) {
                $cmdArgs += " $Arguments"
            }
            Start-Process -FilePath "cmd.exe" -ArgumentList $cmdArgs -WorkingDirectory $WorkingDirectory -WindowStyle Normal
        }
        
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
        [bool]$OmniRouteUpdated,
        [bool]$QdrantUpdated,
        [bool]$QdrantUIUpdated,
        [bool]$OllamaUpdated,
        [string]$CLIProxyVersion,
        [string]$OmniRouteVersion,
        [string]$QdrantVersion,
        [string]$QdrantUIVersion,
        [string]$OllamaVersion
    )
    
    if ($CLIProxyUpdated) { Write-ColorOutput "+ CLIProxyAPI updated to $CLIProxyVersion" "Green" }
    if ($OmniRouteUpdated) { Write-ColorOutput "+ OmniRoute updated to $OmniRouteVersion" "Green" }
    if ($QdrantUpdated) { Write-ColorOutput "+ Qdrant updated to $QdrantVersion" "Green" }
    if ($QdrantUIUpdated) { Write-ColorOutput "+ Qdrant Web UI updated to $QdrantUIVersion" "Green" }
    if ($OllamaUpdated) { Write-ColorOutput "+ Ollama updated to $OllamaVersion" "Green" }
    if (-not $CLIProxyUpdated -and -not $OmniRouteUpdated -and -not $QdrantUpdated -and -not $QdrantUIUpdated -and -not $OllamaUpdated) { 
        Write-ColorOutput "All applications are already at the latest versions" "Green" 
    }
}

