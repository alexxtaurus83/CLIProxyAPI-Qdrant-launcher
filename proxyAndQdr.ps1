# ================ ELEVATION CHECK ================
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "Requesting Administrator privileges..." -ForegroundColor Yellow
    Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
    exit 0
}

# ================ INITIALIZATION ================
Import-Module "$PSScriptRoot\AppManager-Helpers.psm1" -Force -DisableNameChecking
$Config = Import-LocalizedData -BaseDirectory $PSScriptRoot -FileName "proxyAndQdr-Config.psd1"

$BaseDir = $Config.BaseDir
$TempPath = "$env:TEMP\app_updates_$(Get-Date -Format 'yyyyMMdd_HHmmss')"

# We augment config with common variables expected by the script (or modify helpers later)
$OllamaHost = $Config.OllamaHost
$OllamaModel = $Config.OllamaModel
$OllamaModelsDir = "$BaseDir\ollama-models"

# Filter applications based on selected AIProxy
$AppsToProcess = @()
foreach ($app in $Config.Applications) {
    if ($app.Id -eq 'CLIProxyAPI' -and $Config.AIProxy -ne 'cliproxy') { continue }
    if ($app.Id -eq 'OmniRoute' -and $Config.AIProxy -ne 'omniroute') { continue }
    $AppsToProcess += $app
}

# ================ MAIN SCRIPT ================
Write-ColorOutput "========== UPDATE SCRIPT STARTED ==========" "Magenta"

# Create temp folder
if (Test-Path $TempPath) { Remove-Item -Path $TempPath -Recurse -Force }
New-Item -ItemType Directory -Path $TempPath -Force | Out-Null
Write-ColorOutput "Created temp folder: $TempPath" "Cyan"

# Phase 1: Check for updates and download
$NeedToStopApps = $false
foreach ($app in $AppsToProcess) {
    Write-ColorOutput "`n========== CHECKING $($app.Id) ==========" "Magenta"
    
    $fullPath = if ($app.Path -match "^[a-zA-Z]:\\") { $app.Path } else { "$BaseDir\$($app.Path)" }
    $versionFilePath = "$fullPath\installed_version.txt"
    
    $appInfo = Get-AppReleaseInfo -AppName $app.Id -Repo $app.Repo -AssetPattern $app.AssetPattern
    if (-not $appInfo) { continue }
    
    $installed = Get-InstalledVersion -VersionFilePath $versionFilePath
    $needsUpdate = Test-AndUpdateVersion -AppName $app.Id -InstalledVersion $installed -LatestRelease $appInfo.Release -VersionFilePath $versionFilePath
    
    # Store state on the object
    $app | Add-Member -NotePropertyName 'NeedsUpdate' -NotePropertyValue $needsUpdate
    $app | Add-Member -NotePropertyName 'UpdateAssetUrl' -NotePropertyValue $appInfo.Asset.Url
    $app | Add-Member -NotePropertyName 'ReleaseInfo' -NotePropertyValue $appInfo.Release
    $app | Add-Member -NotePropertyName 'LatestVersion' -NotePropertyValue $appInfo.Release.Version
    $app | Add-Member -NotePropertyName 'InstalledVersion' -NotePropertyValue $installed.Version
    $app | Add-Member -NotePropertyName 'FullPath' -NotePropertyValue $fullPath
    $app | Add-Member -NotePropertyName 'VersionFilePath' -NotePropertyValue $versionFilePath
    $app | Add-Member -NotePropertyName 'ZipPath' -NotePropertyValue "$TempPath\$($app.Id).zip"
    $app | Add-Member -NotePropertyName 'Updated' -NotePropertyValue $false

    if ($needsUpdate) {
        $NeedToStopApps = $true
        # Download
        Write-ColorOutput "`n========== DOWNLOADING $($app.Id) ==========" "Magenta"
        if (-not (Download-File -Url $app.UpdateAssetUrl -OutputPath $app.ZipPath)) {
            Write-ColorOutput "Failed to download $($app.Id). Will skip update." "Red"
            $app.NeedsUpdate = $false
        }
    }
}

# Phase 2: Stop applications if needed
if ($NeedToStopApps) {
    Write-ColorOutput "`n========== STOPPING APPLICATIONS ==========" "Magenta"
    foreach ($app in $AppsToProcess) {
        if ($app.NeedsUpdate -and $app.ProcessName) {
            if ($app.Id -eq 'OmniRoute') {
                $omniProcesses = Get-Process -Name "$($app.ProcessName)*" -ErrorAction SilentlyContinue
                if ($omniProcesses) {
                    Write-ColorOutput "Stopping all OmniRoute processes ($($omniProcesses.Count) found)..." "Yellow"
                    $omniProcesses | Stop-Process -Force -ErrorAction SilentlyContinue
                    Start-Sleep -Seconds 2
                }
            } else {
                Stop-ProcessIfRunning -ProcessName $app.ProcessName
                if ($app.Id -eq 'Ollama') {
                    Stop-ProcessIfRunning -ProcessName "ollama_llama_server"
                }
            }
        }
    }
}

# Phase 3: Process Updates
if ($NeedToStopApps) {
    Write-ColorOutput "`n========== PROCESSING UPDATES ==========" "Magenta"
    foreach ($app in $AppsToProcess | Where-Object { $_.NeedsUpdate }) {
        Write-ColorOutput "--- Updating $($app.Id) ---" "Cyan"
        
        if (-not (Test-Path $app.FullPath)) {
            New-Item -ItemType Directory -Path $app.FullPath -Force | Out-Null
            Write-ColorOutput "Created folder: $($app.FullPath)" "Green"
        }
        
        if ($app.Type -eq 'StandardZip' -or $app.Type -eq 'Standard') {
            $extractPath = "$TempPath\$($app.Id)"
            $destExe = "$($app.FullPath)\$($app.Exe)"
            $webFilePath = if ($app.WebFile) { "$($app.FullPath)\$($app.WebFile)" } else { $null }
            
            $extractedExe = Expand-ZipAndCopyExe -ZipPath $app.ZipPath -ExtractPath $extractPath -DestExePath $destExe -AppName $app.Id -WebFilePath $webFilePath
            if ($extractedExe) {
                Update-VersionFile -VersionFilePath $app.VersionFilePath -Version $app.LatestVersion -DownloadUrl $app.UpdateAssetUrl
                $app.Updated = $true
            }
        }
        elseif ($app.Type -eq 'ExeDownload') {
            $destExe = "$($app.FullPath)\$($app.Exe)"
            Copy-Item -Path $app.ZipPath -Destination $destExe -Force
            Unblock-File -Path $destExe
            Update-VersionFile -VersionFilePath $app.VersionFilePath -Version $app.LatestVersion -DownloadUrl $app.UpdateAssetUrl
            $app.Updated = $true
        }
        elseif ($app.Type -eq 'WebUIZip') {
            $extractPath = "$TempPath\$($app.Id)"
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [System.IO.Compression.ZipFile]::ExtractToDirectory($app.ZipPath, $extractPath)
            
            $distFolder = Get-ChildItem -Path $extractPath -Directory -Filter "dist" | Select-Object -First 1
            if (-not $distFolder) { $distFolder = $extractPath }
            
            $files = Get-ChildItem -Path $app.FullPath -File
            if ($files) { Remove-Item -Path "$($app.FullPath)\*.*" -Force }
            
            Copy-Item -Path "$($distFolder.FullName)\*" -Destination $app.FullPath -Recurse -Force
            Update-VersionFile -VersionFilePath $app.VersionFilePath -Version $app.LatestVersion -DownloadUrl $app.UpdateAssetUrl
            $app.Updated = $true
        }
        elseif ($app.Type -eq 'OllamaZip') {
            if (Test-Path $app.FullPath) {
                Get-ChildItem -Path $app.FullPath -Exclude "installed_version.txt" | Remove-Item -Recurse -Force
            }
            $extractPath = "$TempPath\$($app.Id)"
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [System.IO.Compression.ZipFile]::ExtractToDirectory($app.ZipPath, $extractPath)
            
            Copy-Item -Path "$extractPath\*" -Destination $app.FullPath -Recurse -Force
            Update-VersionFile -VersionFilePath $app.VersionFilePath -Version $app.LatestVersion -DownloadUrl $app.UpdateAssetUrl
            $app.Updated = $true
        }
    }
}

# Phase 4: Start applications
Write-ColorOutput "`n========== CHECKING APPLICATION STATUS ==========" "Magenta"
foreach ($app in $AppsToProcess) {
    if (-not $app.Exe) { continue }
    
    $fullExe = "$($app.FullPath)\$($app.Exe)"
    if (-not (Test-Path $fullExe)) {
        Write-ColorOutput "$($app.Id) not installed at $fullExe" "Yellow"
        continue
    }
    
    Write-ReleaseDetails -AppName $app.Id -ReleaseInfo $app.ReleaseInfo -InstalledVersion $app.InstalledVersion -Repo $app.Repo
    
    if ($app.Port) {
        Add-FirewallPortRule -Port $app.Port -DisplayName "$($app.Id) Port"
    }

    if ($app.Id -eq 'OmniRoute') {
        $omniRunning = Get-Process -Name "$($app.ProcessName)*" -ErrorAction SilentlyContinue
        if (-not $omniRunning) {
            Write-ColorOutput "Starting OmniRoute..." "Yellow"
            Add-FirewallRule -ExePath $fullExe -DisplayName $app.Id
            $env:DENO_DIR = "$($app.FullPath)\deno_dir"
            Start-Process -FilePath $fullExe -WorkingDirectory $app.FullPath
            Start-Sleep -Seconds 3
        } else {
            Write-ColorOutput "+ OmniRoute is already running" "Green"
        }
    }
    elseif ($app.Id -eq 'Ollama') {
        $env:OLLAMA_MODELS = $OllamaModelsDir
        $env:OLLAMA_HOST = "${OllamaHost}:11434"
        
        Start-AppIfNotRunning -ProcessName $app.ProcessName -ExePath $fullExe -Title $app.Title -Arguments "serve" -WorkingDirectory $app.FullPath -Hidden $false -OllamaHost $OllamaHost -OllamaPort $app.Port
        Start-Sleep -Seconds 4
        
        # Pull model if missing
        $modelManifestPath = "$OllamaModelsDir\manifests\registry.ollama.ai\library\$OllamaModel"
        if (-not (Test-Path $modelManifestPath)) {
            Write-ColorOutput "Model '$OllamaModel' not found locally. Pulling..." "Yellow"
            Add-FirewallRule -ExePath $fullExe -DisplayName "Ollama"
            $pullProcess = Start-Process -FilePath $fullExe -ArgumentList "pull $OllamaModel" -NoNewWindow -PassThru -Wait
            if ($pullProcess.ExitCode -eq 0) { Write-ColorOutput "Successfully pulled model '$OllamaModel'." "Green" }
        } else {
            Write-ColorOutput "Model '$OllamaModel' is already downloaded." "Green"
        }
    }
    else {
        Start-AppIfNotRunning -ProcessName $app.ProcessName -ExePath $fullExe -Title $app.Title -WorkingDirectory $app.FullPath -WebUiUrl $app.WebUiUrl
    }
}

# ================ CLEANUP ================
if (Test-Path $TempPath) {
    Write-ColorOutput "`n========== CLEANING UP ==========" "Magenta"
    Remove-Item -Path $TempPath -Recurse -Force
    Write-ColorOutput "Removed temp folder: $TempPath" "Green"
}

# ================ SUMMARY ================
Write-ColorOutput "`n========== UPDATE SUMMARY ==========" "Magenta"
foreach ($app in $AppsToProcess) {
    if ($app.Updated) {
        Write-ColorOutput "+ $($app.Id) updated to $($app.LatestVersion)" "Green"
    }
}
if (-not ($AppsToProcess | Where-Object { $_.Updated })) {
    Write-ColorOutput "All applications are already at the latest versions" "Green"
}

Write-ColorOutput "========== UPDATE SCRIPT COMPLETED ==========" "Magenta"
Write-ColorOutput "Press any key to exit..." "Cyan"
$null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
exit 0