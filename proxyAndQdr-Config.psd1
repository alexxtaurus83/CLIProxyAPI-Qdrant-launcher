@{
    BaseDir = "D:\AI"
    AIProxy = "omniroute" # "cliproxy" or "omniroute"
    OllamaModel = "mxbai-embed-large"
    OllamaHost = "127.0.0.1"
    
    # We define the array of applications to manage
    Applications = @(
        @{
            Id = "CLIProxyAPI"
            Repo = "router-for-me/CLIProxyAPI"
            AssetPattern = "*windows_amd64.zip"
            Path = "CLIProxyAPI"
            Exe = "cli-proxy-api.exe"
            WebFile = "static\management.html"
            Port = 8080
            ProcessName = "cli-proxy-api"
            Title = "CLIProxyAPI"
            WebUiUrl = "http://localhost:8080/management.html#/quota"
            Type = "StandardZip"
        },
        @{
            Id = "OmniRoute"
            Repo = "diegosouzapw/OmniRoute"
            AssetPattern = "OmniRoute.exe"
            Path = "OmniRoute"
            Exe = "OmniRoute.exe"
            Port = 20128
            ProcessName = "OmniRoute"
            Title = "OmniRoute"
            Type = "ExeDownload"
        },
        @{
            Id = "Qdrant"
            Repo = "qdrant/qdrant"
            AssetPattern = "*x86_64-pc-windows-msvc.zip"
            Path = "qdrant"
            Exe = "qdrant.exe"
            Port = 6333
            ProcessName = "qdrant"
            Title = "Qdrant"
            WebUiUrl = "http://localhost:6333/dashboard#/collections"
            Type = "StandardZip"
        },
        @{
            Id = "Qdrant Web UI"
            Repo = "qdrant/qdrant-web-ui"
            AssetPattern = "*dist-qdrant.zip"
            Path = "qdrant\static"
            ProcessName = "qdrant" # Needs to stop Qdrant to update
            Type = "WebUIZip"
        },
        @{
            Id = "Ollama"
            Repo = "ollama/ollama"
            AssetPattern = "*windows-amd64.zip"
            Path = "ollama"
            Exe = "ollama.exe"
            Port = 11434
            ProcessName = "ollama"
            Title = "Ollama"
            Arguments = "serve"
            Type = "OllamaZip"
        }
    )
}
