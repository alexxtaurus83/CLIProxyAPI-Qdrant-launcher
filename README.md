# Proxy, Qdrant, and Ollama Auto-Updater (proxyAndQdr.ps1)

A PowerShell script for automating the deployment, updating, and management of AI proxy tools (CLIProxyAPI or OmniRoute), Qdrant (vector database), and Ollama (local LLM runner).

## Purpose

This script streamlines your local AI stack management by automating several tasks:
1. **Requires Administrator Privileges**: Automatically prompts for elevation to manage firewall rules and system processes.
2. **Checks for GitHub Releases**: Fetches the latest releases for your configured applications directly from GitHub.
3. **Smart Updating**: Downloads and applies updates only when newer versions are available, saving time and bandwidth.
4. **Application Management**: Gracefully stops running applications before updating, and extracts/installs the new versions.
5. **Auto-Start & Setup**: Starts the applications, adds necessary firewall rules, opens Web UIs, and even automatically pulls required Ollama models (like `mxbai-embed-large`).

## Usage

Simply run the script in PowerShell:

```powershell
.\proxyAndQdr.ps1
```

*Note: If you are not running as an Administrator, a prompt will appear requesting elevated privileges.*

## Configuration (`proxyAndQdr-Config.psd1`)

All configuration is managed via the `proxyAndQdr-Config.psd1` file. This allows you to easily customize the script's behavior without needing to edit the main script code.

Key settings include:
- `BaseDir`: The root directory where applications will be installed (default: `D:\AI`).
- `AIProxy`: Choose your preferred AI proxy. Set to `"omniroute"` or `"cliproxy"`. The script will dynamically update and run only the proxy you select.
- `OllamaModel`: The default model to pull into Ollama on startup (default: `mxbai-embed-large`).
- `OllamaHost`: Host IP for Ollama (default: `127.0.0.1`).

You can also modify the `Applications` array in the config file to change repositories, ports, executable names, or adjust update behavior.

## Managed Applications

Depending on your configuration, the script handles:
- **OmniRoute** or **CLIProxyAPI** (AI Routing/Proxy tools)
- **Qdrant** (Vector Database)
- **Qdrant Web UI** (Dashboard for Qdrant)
- **Ollama** (Local Large Language Model runner)

## Web Interfaces

When the applications start, their web interfaces (if applicable) are opened automatically in your default browser:

- **CLIProxyAPI**: `http://localhost:8080/management.html#/quota`
- **Qdrant**: `http://localhost:6333/dashboard#/collections`

## Included Files

- `proxyAndQdr.ps1`: The main execution script.
- `proxyAndQdr-Config.psd1`: The configuration file holding all settings and app definitions.
- `AppManager-Helpers.psm1`: A PowerShell module containing the reusable helper functions for downloading, extracting, version checking, and process management.
