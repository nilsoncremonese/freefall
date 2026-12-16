<#
.SYNOPSIS
  Primeira validação do Freefall num Windows de verdade. Gera um relatório em texto.

.DESCRIPTION
  Nada aqui clica nem digita na sua tela: são testes automáticos, o diagnóstico
  e um ensaio (dry-run). Ao final, o relatório fica em freefall-windows-relatorio.txt
  na raiz do repositório. Ele não contém chaves (o doctor mostra só os nomes das variáveis).

  -Cliente também testa o cliente Rust (freefall-windows): compila, roda os testes
  e o teste ponta a ponta com o app de teste (precisa do Rust e do Visual Studio
  Build Tools com "Desenvolvimento para desktop com C++"). Esse teste abre uma janela
  de teste e digita nela; não mexa no PC enquanto ele roda (cerca de 1 minuto).

.EXAMPLE
  scripts\windows\Test-FreefallWindows.ps1
.EXAMPLE
  scripts\windows\Test-FreefallWindows.ps1 -Cliente
#>
[CmdletBinding()]
param([switch]$Cliente)

$Repo = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
$py = Join-Path $Repo ".venv\Scripts\python.exe"
$report = Join-Path $Repo "freefall-windows-relatorio.txt"
$launcher = Join-Path $PSScriptRoot "freefall.ps1"
if (-not (Test-Path $py)) { Write-Host "Rode antes scripts\windows\Install-Freefall.ps1" -ForegroundColor Yellow; exit 1 }

$results = [ordered]@{}
"Freefall no Windows - relatorio de $(Get-Date -Format 'yyyy-MM-dd HH:mm')" | Set-Content -Path $report -Encoding UTF8

function Step([string]$Name, [scriptblock]$Body) {
    Write-Host "== $Name" -ForegroundColor Cyan
    Add-Content -Path $report -Value "`r`n===== $Name =====" -Encoding UTF8
    $out = & $Body 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $out | Add-Content -Path $report -Encoding UTF8
    $out | Select-Object -Last 15 | ForEach-Object { Write-Host "   $_" }
    $status = if ($code -eq 0) { "OK" } else { "FALHOU ($code)" }
    $script:results[$Name] = $status
    Add-Content -Path $report -Value "--> $status" -Encoding UTF8
}

Push-Location $Repo
try {
    Step "Sistema" {
        $os = Get-CimInstance Win32_OperatingSystem
        "Windows: $($os.Caption) $($os.Version) build $($os.BuildNumber)"
        "PowerShell: $($PSVersionTable.PSVersion)"
        & $py --version
        Get-CimInstance Win32_DesktopMonitor | ForEach-Object { "Monitor: $($_.Name) $($_.ScreenWidth)x$($_.ScreenHeight)" }
        $global:LASTEXITCODE = 0
    }
    Step "Testes Python especificos do Windows" {
        & $py -m pytest -p no:cacheprovider -q tests/test_windows_display.py tests/test_windows_hook.py `
            tests/test_windows_input.py tests/test_windows_policy.py tests/test_windows_control.py tests/test_platform.py
    }
    Step "Suite Python completa" { & $py -m pytest -p no:cacheprovider -q }
    Step "Diagnostico (doctor)" { & $launcher doctor }
    Step "Ensaio com o modelo roteirizado" { & $launcher demo }

    if ($Cliente) {
        if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
            Add-Content -Path $report -Value "`r`nCliente Rust: cargo nao encontrado (instale o Rust pelo rustup)." -Encoding UTF8
            $results["Cliente Rust"] = "PULADO (sem cargo)"
        } else {
            # Caminhos longos quebram o linker (LNK1104); uma pasta curta resolve.
            $env:CARGO_TARGET_DIR = "C:\ft"
            $env:FREEFALL_PYTHON = $py
            $manifest = Join-Path $Repo "clients\Cargo.toml"
            Step "Cliente Rust: testes" { cargo test --locked --manifest-path $manifest -p freefall-windows }
            $env:FREEFALL_WINDOWS_E2E = "1"
            $list = cargo test --locked --manifest-path $manifest -p freefall-windows --test e2e_windows -- --list --format terse 2>$null
            $tests = @($list | Where-Object { $_ -match ': test$' } | ForEach-Object { $_ -replace ': test$', '' })
            foreach ($t in $tests) {
                Step "Cliente Rust ponta a ponta: $t" {
                    cargo test --locked --manifest-path $manifest -p freefall-windows --test e2e_windows -- --exact $t --test-threads=1 --nocapture
                }
            }
            Remove-Item Env:FREEFALL_WINDOWS_E2E -ErrorAction SilentlyContinue
        }
    }
} finally {
    Pop-Location
}

Add-Content -Path $report -Value "`r`n===== Resumo =====" -Encoding UTF8
foreach ($k in $results.Keys) {
    $line = "{0,-55} {1}" -f $k, $results[$k]
    Add-Content -Path $report -Value $line -Encoding UTF8
    $color = if ($results[$k] -eq "OK") { "Green" } else { "Yellow" }
    Write-Host $line -ForegroundColor $color
}
Write-Host ""
Write-Host "Relatorio: $report" -ForegroundColor Green
