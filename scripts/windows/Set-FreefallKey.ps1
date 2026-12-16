<#
.SYNOPSIS
  Guarda a chave de API de um provedor, criptografada para o seu usuário do Windows.

.DESCRIPTION
  É o equivalente ao Keychain do Mac: a chave vai para %APPDATA%\Freefall\keys\<provedor>.key
  criptografada com DPAPI (só o seu usuário, neste PC, consegue abrir). Nunca fica em texto
  puro em disco nem em variável de ambiente permanente. O lançador freefall.ps1 abre a chave
  só para o processo do Freefall e apaga a variável ao terminar.

.EXAMPLE
  scripts\windows\Set-FreefallKey.ps1 -Vendor anthropic
.EXAMPLE
  scripts\windows\Set-FreefallKey.ps1 -Vendor anthropic -Remove
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet("anthropic", "openai", "gemini", "openrouter", "deepseek")]
    [string]$Vendor,
    [switch]$Remove
)

$ErrorActionPreference = "Stop"
$dir = Join-Path $env:APPDATA "Freefall\keys"
$file = Join-Path $dir "$Vendor.key"

if ($Remove) {
    if (Test-Path $file) { Remove-Item -Force $file; Write-Host "Chave de $Vendor removida." }
    else { Write-Host "Não havia chave de $Vendor guardada." }
    return
}

New-Item -ItemType Directory -Force -Path $dir | Out-Null
$secure = Read-Host "Cole a chave de $Vendor (ela não aparece na tela) e tecle Enter" -AsSecureString
if ($secure.Length -eq 0) { throw "Nenhuma chave digitada; nada foi guardado." }

# Sem -Key, ConvertFrom-SecureString usa DPAPI no escopo do usuário atual.
ConvertFrom-SecureString -SecureString $secure | Set-Content -Path $file -Encoding ASCII
Write-Host "Chave de $Vendor guardada em $file (criptografada para o usuário $env:USERNAME)." -ForegroundColor Green
