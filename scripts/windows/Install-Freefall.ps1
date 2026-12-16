<#
.SYNOPSIS
  Instala o cérebro do Freefall (Python) neste PC Windows, pronto para usar pelo terminal.

.DESCRIPTION
  Usa o caminho que hoje é o mais completo no Windows: o CLI em Python
  (captura com mss, mouse e teclado com SendInput, Esc duas vezes pelos
  hooks de baixo nível, voz pelo microfone). Não compila nada e não precisa
  de Visual Studio.

  O que faz, tudo dentro da pasta do repositório:
    1. Confere o uv (gerenciador de Python da Astral). Se faltar, mostra o comando e para.
    2. Instala o Python 3.13 pelo uv e cria .venv na raiz do repositório.
    3. Instala o Freefall com os extras de voz (microfone) e, se não usar -SemVozLocal,
       de voz local (transcrição neste PC, sem mandar áudio para fora).
    4. Cria %USERPROFILE%\.config\freefall\config.toml se ainda não existir.
    5. Baixa o modelo de voz local (parakeet:v3, cerca de 670 MB), se pedido.
    6. Roda "freefall doctor" pelo lançador.

.PARAMETER Provider
  Modelo que planeja as ações. Padrão: anthropic:claude-haiku-5-5.

.PARAMETER Language
  Código ISO 639-1 da sua fala. Padrão: pt.

.PARAMETER SemVozLocal
  Não instala a transcrição local nem baixa o modelo de voz.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\windows\Install-Freefall.ps1
#>
[CmdletBinding()]
param(
    [string]$Provider = "anthropic:claude-haiku-5-5",
    [string]$Language = "pt",
    [string]$PythonVersion = "3.13",
    [switch]$SemVozLocal
)

$ErrorActionPreference = "Stop"

function Invoke-Native {
    # Programas externos não disparam erro no PowerShell 5.1; o código de saída sim.
    param([Parameter(Mandatory)][string]$Exe, [string[]]$Arguments = @())
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Falhou ($LASTEXITCODE): $Exe $($Arguments -join ' ')" }
}

$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
if (-not (Test-Path (Join-Path $Repo "pyproject.toml"))) {
    throw "Não achei pyproject.toml em $Repo. Rode este script de dentro de scripts\windows do repositório freefall."
}

if ([Environment]::OSVersion.Version.Major -lt 10) {
    throw "O Freefall precisa do Windows 10 ou 11."
}

if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
    Write-Host ""
    Write-Host "O uv não está instalado. Instale com o comando abaixo, feche e abra o PowerShell, e rode este script de novo:" -ForegroundColor Yellow
    Write-Host "  winget install --id astral-sh.uv -e"
    exit 1
}

Push-Location $Repo
try {
    Write-Host "== Python $PythonVersion" -ForegroundColor Cyan
    Invoke-Native uv @("python", "install", $PythonVersion)

    $py = Join-Path $Repo ".venv\Scripts\python.exe"
    if (-not (Test-Path $py)) {
        Write-Host "== Criando .venv" -ForegroundColor Cyan
        Invoke-Native uv @("venv", ".venv", "--python", $PythonVersion)
    }

    $extras = "voice,dev"
    if (-not $SemVozLocal) { $extras = "voice,local-stt,dev" }
    Write-Host "== Instalando o Freefall [$extras]" -ForegroundColor Cyan
    Invoke-Native uv @("pip", "install", "--python", $py, "-e", ".[$extras]")

    $cfgDir = Join-Path $env:USERPROFILE ".config\freefall"
    $cfgFile = Join-Path $cfgDir "config.toml"
    if (Test-Path $cfgFile) {
        Write-Host "== Configuração já existe, mantida: $cfgFile" -ForegroundColor Cyan
    } else {
        New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
        $stt = if ($SemVozLocal) { "openai:gpt-4o-mini-transcribe" } else { "parakeet:v3" }
        $toml = @(
            "# Criado por scripts\windows\Install-Freefall.ps1. Edite à vontade."
            "provider = `"$Provider`""
            "# local = heurísticas offline, sem chave e sem custo. Alternativa: structured:$Provider"
            "decider = `"local`""
            "stt = `"$stt`""
            "stt_language = `"$Language`""
        ) -join "`n"
        # UTF-8 sem BOM, como o Python espera.
        [System.IO.File]::WriteAllText($cfgFile, $toml + "`n", (New-Object System.Text.UTF8Encoding $false))
        Write-Host "== Configuração criada: $cfgFile" -ForegroundColor Cyan
    }

    if (-not $SemVozLocal) {
        Write-Host "== Modelo de voz local parakeet:v3 (cerca de 670 MB, uma vez só)" -ForegroundColor Cyan
        Invoke-Native (Join-Path $Repo ".venv\Scripts\freefall.exe") @("speech-model", "install", "parakeet:v3")
    }
} finally {
    Pop-Location
}

Write-Host ""
Write-Host "Pronto. Próximos passos:" -ForegroundColor Green
Write-Host "  1. Guarde a chave do modelo:   scripts\windows\Set-FreefallKey.ps1 -Vendor anthropic"
Write-Host "  2. Ensaio sem chave:          scripts\windows\freefall.ps1 demo"
Write-Host "  3. Diagnóstico:               scripts\windows\freefall.ps1 doctor"
Write-Host ""
& (Join-Path $PSScriptRoot "freefall.ps1") doctor
