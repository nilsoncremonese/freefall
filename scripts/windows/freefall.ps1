<#
  Lançador do Freefall no Windows.

  Abre as chaves guardadas por Set-FreefallKey.ps1 só para este processo,
  roda o freefall da .venv do repositório e apaga as variáveis ao terminar.

  Atalhos em português (qualquer outra coisa vai direto para o freefall):
    demo                  ensaio com o modelo roteirizado, sem chave e sem clicar
    ensaio "pedido"       planeja na sua tela e mostra o que faria, sem clicar
    fazer "pedido"        faz de verdade (pede confirmação "live" antes)
    ouvir                 escuta o microfone, só ensaio; volta a ouvir após cada pedido
    falar                 escuta o microfone e faz de verdade; confirma "live" uma vez
                          e volta a ouvir após cada pedido (Ctrl+C sai)
    doctor                diagnóstico (permissões, chaves, voz, modelos)

  Esc duas vezes em menos de um segundo para tudo. Mexer no mouse ou no
  teclado pausa o agente.
#>

$ErrorActionPreference = "Stop"
$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$exe = Join-Path $Repo ".venv\Scripts\freefall.exe"
if (-not (Test-Path $exe)) {
    Write-Host "Freefall ainda não instalado. Rode primeiro: scripts\windows\Install-Freefall.ps1" -ForegroundColor Yellow
    exit 1
}

$envNames = [ordered]@{
    anthropic  = "ANTHROPIC_API_KEY"
    openai     = "OPENAI_API_KEY"
    gemini     = "GEMINI_API_KEY"
    openrouter = "OPENROUTER_API_KEY"
    deepseek   = "DEEPSEEK_API_KEY"
}

function Expand-Shortcut([object[]]$a) {
    if ($a.Count -eq 0) { return @("--help") }
    $first = [string]$a[0]
    $rest = @()
    if ($a.Count -gt 1) { $rest = @($a[1..($a.Count - 1)] | ForEach-Object { [string]$_ }) }
    switch ($first) {
        "demo"   { return @("run", "--provider", "fake:demo", "--decider", "local", "--text", "show me a dry run") + $rest }
        "ensaio" {
            if ($rest.Count -eq 0) { throw 'Uso: freefall.ps1 ensaio "o que fazer"' }
            return @("run", "--dry-run", "--text", ($rest -join " "))
        }
        "fazer"  {
            if ($rest.Count -eq 0) { throw 'Uso: freefall.ps1 fazer "o que fazer"' }
            return @("run", "--live", "--text", ($rest -join " "))
        }
        "ouvir"  { return @("run", "--voice", "--dry-run") + $rest }
        "falar"  { return @("run", "--voice", "--live", "--yes-live") + $rest }
        default  { return @($a | ForEach-Object { [string]$_ }) }
    }
}

# @() mantém uma lista mesmo com um só argumento (o PowerShell desembrulha retornos).
$argv = @(Expand-Shortcut $args)
$setHere = @()
$code = 1
try {
    foreach ($vendor in $envNames.Keys) {
        $name = $envNames[$vendor]
        $file = Join-Path $env:APPDATA "Freefall\keys\$vendor.key"
        if ((Test-Path $file) -and -not [Environment]::GetEnvironmentVariable($name, "Process")) {
            $secure = Get-Content -Path $file -Raw | ForEach-Object { $_.Trim() } | ConvertTo-SecureString
            $plain = (New-Object System.Net.NetworkCredential("", $secure)).Password
            [Environment]::SetEnvironmentVariable($name, $plain, "Process")
            $plain = $null
            $setHere += $name
        }
    }
    $voiceLoop = ($args.Count -gt 0) -and (@("falar", "ouvir") -contains [string]$args[0])
    if (-not $voiceLoop) {
        & $exe @argv
        $code = $LASTEXITCODE
    } else {
        # Por voz: cada pedido falado é uma execução do freefall; este laço volta
        # a ouvir depois de cada uma. "live" é confirmado uma vez, aqui.
        if ([string]$args[0] -eq "falar") {
            Write-Host "Modo LIVE por voz: o Freefall vai mexer no mouse e digitar neste PC. Esc duas vezes para o pedido em andamento." -ForegroundColor Yellow
            if ((Read-Host "Digite 'live' para continuar") -ne "live") { Write-Host "Cancelado."; exit 1 }
        }
        Write-Host "Fale um pedido depois do bipe. Ctrl+C sai." -ForegroundColor Cyan
        while ($true) {
            [Console]::Beep(880, 150)
            Write-Host ""
            Write-Host ">> Ouvindo..." -ForegroundColor Green
            & $exe @argv
            $code = $LASTEXITCODE
            if ($code -eq 2) { Write-Host "Parou com erro (código 2). Veja a mensagem acima." -ForegroundColor Yellow; break }
            Start-Sleep -Milliseconds 300
        }
    }
} finally {
    # O script roda dentro do seu PowerShell: não deixe a chave na sessão.
    foreach ($name in $setHere) { [Environment]::SetEnvironmentVariable($name, $null, "Process") }
}
exit $code
