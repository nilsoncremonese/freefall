# Freefall no Windows: kit de instalação e uso

Este kit usa o caminho que hoje está mais completo no Windows: o **CLI em Python**.
Ele captura a tela, ouve o microfone, planeja com o modelo que você escolher e age
com mouse e teclado de verdade (SendInput). **Esc duas vezes** para tudo, e mexer
no mouse ou no teclado pausa o agente. Não precisa compilar nada.

Não tem ícone na bandeja nem atalho de "segurar para falar" (push-to-talk) como no
Mac: no modo voz ele escuta o microfone o tempo todo numa janela do terminal.

## Instalar (uma vez)

1. Instale o uv (gerenciador de Python):

   ```powershell
   winget install --id astral-sh.uv -e
   ```

   Feche e abra o PowerShell.

2. Na pasta do repositório:

   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\windows\Install-Freefall.ps1
   ```

   Cria `.venv`, instala o Freefall com voz, grava `%USERPROFILE%\.config\freefall\config.toml`
   (modelo `anthropic:claude-haiku-5-5`, idioma `pt`, voz local `parakeet:v3`) e baixa o
   modelo de voz (cerca de 670 MB). Para pular a voz local: `-SemVozLocal`.

3. Guarde a chave da API (criptografada para o seu usuário, como o Keychain do Mac):

   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\windows\Set-FreefallKey.ps1 -Vendor anthropic
   ```

## Usar

Se a política de execução bloquear scripts, rode antes, uma vez por janela:
`Set-ExecutionPolicy -Scope Process Bypass`.

| Comando | O que faz |
|---|---|
| `scripts\windows\freefall.ps1 demo` | Ensaio com o modelo roteirizado, sem chave, sem clicar |
| `scripts\windows\freefall.ps1 doctor` | Diagnóstico: telas, chaves (só nomes), voz, modelos |
| `scripts\windows\freefall.ps1 ensaio "abra o bloco de notas e escreva oi"` | Planeja na sua tela e mostra o que faria, sem clicar |
| `scripts\windows\freefall.ps1 fazer "abra o bloco de notas e escreva oi"` | Faz de verdade (você digita `live` para confirmar) |
| `scripts\windows\freefall.ps1 ouvir` | Microfone, só ensaio; volta a ouvir após cada pedido |
| `scripts\windows\freefall.ps1 falar` | Microfone, faz de verdade; você digita `live` uma vez e ele volta a ouvir após cada pedido (bipe = pode falar; Ctrl+C sai) |
| `Freefall-Ensaio.cmd`, `Freefall-Falar.cmd` | Os dois acima com duplo clique |

Qualquer outro argumento vai direto para o `freefall` (por exemplo `freefall.ps1 run --help`).

Com vários monitores, ele trabalha no monitor onde está o mouse quando o pedido começa. Para fixar um, use `--display N` (por exemplo `freefall.ps1 run --display 1 --dry-run --text "..."`).

Antes de enviar, apagar, pagar ou digitar senha, ele pergunta. Uma janela aberta
"como administrador" não recebe as ações e pode não deixar o Esc duas vezes chegar:
use o Freefall em janelas normais.

## Primeira validação

```powershell
powershell -ExecutionPolicy Bypass -File scripts\windows\Test-FreefallWindows.ps1
```

Gera `freefall-windows-relatorio.txt` na raiz do repositório (sem chaves). Com `-Cliente`,
testa também o cliente Rust `freefall-windows` (precisa do Rust e do Visual Studio Build
Tools); esse teste abre uma janela de teste e digita nela, então não mexa no PC enquanto roda.

## O que sai do seu PC

Enquanto roda, a tela inteira e o texto do pedido vão para o provedor do modelo
(Anthropic, no padrão). Com `parakeet:v3`, o áudio fica no PC. Evite usar com
informação de cliente na tela se a política da empresa não permitir. Para nada
sair do PC, use um modelo local (Ollama) com `--provider ollama:<modelo com visão>`.
