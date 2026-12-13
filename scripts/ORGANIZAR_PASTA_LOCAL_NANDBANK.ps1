# NandBank | Organizacao LOCAL e reversivel (Windows PowerShell 5.1+)
# Guardar em: NandBank\scripts\ORGANIZAR_PASTA_LOCAL_NANDBANK.ps1
# Pre-visualizar: powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\ORGANIZAR_PASTA_LOCAL_NANDBANK.ps1
# Aplicar:       powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\ORGANIZAR_PASTA_LOCAL_NANDBANK.ps1 -Aplicar
# Reverter:      powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\ORGANIZAR_PASTA_LOCAL_NANDBANK.ps1 -Reverter
[CmdletBinding()]
param(
    [switch]$Aplicar,
    [switch]$Reverter,
    [string]$Arquivo
)

$ErrorActionPreference = 'Stop'
if ($Aplicar -and $Reverter) { throw 'Escolha apenas -Aplicar OU -Reverter.' }
$raiz = (Get-Item -LiteralPath (Join-Path $PSScriptRoot "..")).FullName
$raiz = $raiz.TrimEnd('\', '/')
$baseArquivo = Join-Path $raiz '.private-backups\arquivo-local'

if (-not (Test-Path -LiteralPath (Join-Path $raiz 'docker-compose.yml'))) {
    throw "O script deve ficar em NandBank\scripts\. Pasta detectada: $raiz"
}
if (-not (Test-Path -LiteralPath (Join-Path $raiz '.git'))) {
    throw 'A pasta actual nao e o repositorio NandBank original: .git em falta.'
}
$gitRaiz = (& git -C $raiz rev-parse --is-inside-work-tree)
if ($LASTEXITCODE -ne 0 -or $gitRaiz.Trim() -ne "true") { throw "Repositorio Git invalido." }
# Validacao de caminhos Unicode substituida
# Raiz determinada directamente pelo PSScriptRoot
$branch = (& git -C $raiz branch --show-current)
if ($LASTEXITCODE -ne 0 -or $branch.Trim() -ne 'Parte2') {
    throw "Branch actual: $branch. Este procedimento so foi preparado para Parte2."
}

function Guardar-Manifesto {
    param([string]$Pasta, [System.Collections.ArrayList]$Movimentos)
    $manifesto = [ordered]@{
        versao = 1
        raiz = $raiz
        criado_em = (Get-Date).ToString('s')
        movimentos = @($Movimentos.ToArray())
    }
    $json = ConvertTo-Json -InputObject $manifesto -Depth 6
    [System.IO.File]::WriteAllText(
        (Join-Path $Pasta 'manifesto.json'), $json,
        (New-Object System.Text.UTF8Encoding($false))
    )
}

if ($Reverter) {
    if ($Arquivo) {
        if ([System.IO.Path]::IsPathRooted($Arquivo)) { $pasta = $Arquivo }
        else { $pasta = Join-Path $raiz $Arquivo }
    } else {
        $ultimo = Get-ChildItem -LiteralPath $baseArquivo -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'manifesto.json') } |
            Sort-Object Name -Descending | Select-Object -First 1
        if (-not $ultimo) { throw 'Nenhum arquivo local com manifesto foi encontrado.' }
        $pasta = $ultimo.FullName
    }
    $manifestoPath = Join-Path $pasta 'manifesto.json'
    if (-not (Test-Path -LiteralPath $manifestoPath)) { throw "Manifesto nao encontrado: $manifestoPath" }
    $dados = Get-Content -LiteralPath $manifestoPath -Raw | ConvertFrom-Json
    if ([System.IO.Path]::GetFullPath([string]$dados.raiz).TrimEnd('\', '/') -ine $raiz) {
        throw 'O manifesto foi criado para outra pasta NandBank.'
    }
    $lista = @($dados.movimentos)
    $recuperados = 0
    for ($i = $lista.Count - 1; $i -ge 0; $i--) {
        $m = $lista[$i]
        $origem = Join-Path $pasta ([string]$m.destino)
        $destino = Join-Path $raiz ([string]$m.origem)
        if (-not (Test-Path -LiteralPath $origem)) {
            Write-Host "[JA RECUPERADO/AUSENTE] $($m.origem)" -ForegroundColor DarkGray
            continue
        }
        if (Test-Path -LiteralPath $destino) {
            Write-Warning "Nao sobrescrevi ficheiro existente: $destino"
            continue
        }
        $dir = Split-Path -Parent $destino
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Move-Item -LiteralPath $origem -Destination $destino -ErrorAction Stop
        Write-Host "[REPOSTO] $($m.origem)" -ForegroundColor Green
        $recuperados++
    }
    Write-Host "`nReversao concluida: $recuperados itens recuperados. O manifesto foi preservado." -ForegroundColor Cyan
    exit 0
}

# Lista intencionalmente conservadora: so materiais historicos/localmente duplicados.
# Nunca movimentar `.git`, `.env`, `.credentials`, Docker, frontend, backend,
# scripts actuais, ficheiro PID, logs do agente activo ou a pasta de evidencias.
$candidatos = @(
    [pscustomobject]@{ caminho='CORRECAO_NANDBANK'; classe='01_correcoes_antigas' },
    [pscustomobject]@{ caminho='NandBank_FINAL'; classe='01_correcoes_antigas' },
    [pscustomobject]@{ caminho='NandBank_PATCH'; classe='01_correcoes_antigas' },
    [pscustomobject]@{ caminho='VISUAL_NOVO'; classe='02_visuais_antigos' },
    [pscustomobject]@{ caminho='documentacao'; classe='03_documentacao_antiga' },
    [pscustomobject]@{ caminho='CORRECAO_DEFINITIVA_AGENTE_NANDBANK.ps1'; classe='04_scripts_historicos' },
    [pscustomobject]@{ caminho='CORRIGIR_AGENTE_NANDBANK.ps1'; classe='04_scripts_historicos' },
    [pscustomobject]@{ caminho='FASES_3_4_CORRIGIDAS.ps1'; classe='04_scripts_historicos' },
    [pscustomobject]@{ caminho='FASES_3_4_SEGURAS.ps1'; classe='04_scripts_historicos' },
    [pscustomobject]@{ caminho='INSTALAR_AGENTE_AUTOMATICO_NANDBANK.ps1'; classe='04_scripts_historicos' },
    [pscustomobject]@{ caminho='LIMPEZA_COMPLETA_CLIENTES.ps1'; classe='04_scripts_historicos' },
    [pscustomobject]@{ caminho='APLICAR_VISUAL_NANDBANK.bat'; classe='05_atalhos_antigos' },
    [pscustomobject]@{ caminho='CORRIGIR_E_INICIAR_NANDBANK.bat'; classe='05_atalhos_antigos' },
    [pscustomobject]@{ caminho='REVERTER_VISUAL_NANDBANK.bat'; classe='05_atalhos_antigos' },
    [pscustomobject]@{ caminho='DEMO_FAILOVER_WINDOWS.bat'; classe='05_atalhos_antigos' },
    [pscustomobject]@{ caminho='TESTAR_NANDBANK.bat'; classe='05_atalhos_antigos' },
    [pscustomobject]@{ caminho='MEDIR_LATENCIA_WINDOWS.bat'; classe='05_atalhos_antigos' },
    [pscustomobject]@{ caminho='LEIA_ME.txt'; classe='06_notas_antigas' },
    [pscustomobject]@{ caminho='NandBank_CORRECAO_FINAL.zip'; classe='07_pacotes' },
    [pscustomobject]@{ caminho='pacote-organizacao'; classe='07_pacotes' },
    [pscustomobject]@{ caminho='nandbank_arranque_diagnostico.log'; classe='08_diagnosticos_antigos' },
    [pscustomobject]@{ caminho='scripts\AGENTE_NOS_WINDOWS.ps1.bak'; classe='09_backups_scripts' },
    [pscustomobject]@{ caminho='scripts\AGENTE_NOS_WINDOWS.ps1.bak-20261123-194808'; classe='09_backups_scripts' },
    [pscustomobject]@{ caminho='scripts\AGENTE_NOS_WINDOWS.ps1.bak-20261123-195653'; classe='09_backups_scripts' },
    [pscustomobject]@{ caminho='scripts\AGENTE_NOS_WINDOWS.ps1.bak-tls'; classe='09_backups_scripts' }
)

# Arranques e configuracoes vivas que podem depender de caminhos fixos.
$operacionais = @(
    'INICIAR_NANDBANK.bat',
    'INICIAR_WINDOWS.bat',
    'TESTAR_TUDO_WINDOWS.bat',
    'INSTALAR_AGENTE_AUTOMATICO.ps1',
    'INSTALAR_E_TESTAR_FASES_4_E_5.ps1',
    'VERIFICAR_FASES_NANDBANK.ps1',
    'scripts\INICIAR_WINDOWS.ps1',
    'scripts\AGENTE_NOS_WINDOWS.ps1',
    'scripts\ARRANCAR_AGENTE_AUTOMATICO.ps1',
    'docker-compose.yml',
    'docker-compose.fases45.yml'
)
$conteudosOperacionais = @()
foreach ($rel in $operacionais) {
    $caminho = Join-Path $raiz $rel
    if (Test-Path -LiteralPath $caminho -PathType Leaf) {
        try { $conteudosOperacionais += [System.IO.File]::ReadAllText($caminho) } catch { }
    }
}

Write-Host "`n=== NandBank | Organizar somente a pasta LOCAL ===" -ForegroundColor Cyan
Write-Host "Raiz: $raiz"
Write-Host "Branch: $($branch.Trim())"
Write-Host 'Sem mexer no GitHub, Docker, bases de dados, credenciais ou no codigo actual.' -ForegroundColor Green
Write-Host 'Os ficheiros serao GUARDADOS (movidos), nunca eliminados.' -ForegroundColor Green

$elegiveis = New-Object System.Collections.ArrayList
$ignorados = New-Object System.Collections.ArrayList
foreach ($item in $candidatos) {
    $rel = [string]$item.caminho
    $local = Join-Path $raiz $rel
    if (-not (Test-Path -LiteralPath $local)) { continue }

    $relGit = $rel.Replace('\', '/')
    $rastreados = @(& git -C $raiz ls-files -- $relGit)
    if ($LASTEXITCODE -ne 0) { throw "Erro ao consultar Git para $relGit" }
    if ($rastreados.Count -gt 0) {
        Write-Host "[PRESERVADO: versionado] $rel" -ForegroundColor Yellow
        [void]$ignorados.Add($rel)
        continue
    }

    $nome = Split-Path -Leaf $rel
    $referenciado = $false
    foreach ($codigo in $conteudosOperacionais) {
        if ($codigo.IndexOf($nome, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $referenciado = $true
            break
        }
    }
    if ($referenciado) {
        Write-Host "[PRESERVADO: referenciado num arranque/configuracao] $rel" -ForegroundColor Yellow
        [void]$ignorados.Add($rel)
        continue
    }
    Write-Host "[ARQUIVAR] $rel -> $($item.classe)" -ForegroundColor White
    [void]$elegiveis.Add($item)
}

if (-not $Aplicar) {
    Write-Host "`nPRE-VISUALIZACAO: $($elegiveis.Count) itens elegiveis. NADA FOI ALTERADO." -ForegroundColor Cyan
    Write-Host 'Para aplicar, execute novamente com -Aplicar.'
    exit 0
}
if ($elegiveis.Count -eq 0) {
    Write-Host 'Nao ha ficheiros historicos elegiveis para mover.' -ForegroundColor Green
    exit 0
}

$carimbo = Get-Date -Format 'yyyyMMdd-HHmmss'
$pastaArquivo = Join-Path $baseArquivo $carimbo
if (Test-Path -LiteralPath $pastaArquivo) { throw 'Ja existe um arquivo com este identificador. Repita o comando.' }
New-Item -ItemType Directory -Path $pastaArquivo -Force | Out-Null
$movimentos = New-Object System.Collections.ArrayList
Guardar-Manifesto -Pasta $pastaArquivo -Movimentos $movimentos

foreach ($item in $elegiveis) {
    $rel = [string]$item.caminho
    $original = Join-Path $raiz $rel
    if (-not (Test-Path -LiteralPath $original)) { continue }
    $destinoRel = Join-Path ([string]$item.classe) (Split-Path -Leaf $rel)
    $destino = Join-Path $pastaArquivo $destinoRel
    if (Test-Path -LiteralPath $destino) { throw "Destino ja existente, parei para evitar perda: $destino" }
    $dirDest = Split-Path -Parent $destino
    if (-not (Test-Path -LiteralPath $dirDest)) { New-Item -ItemType Directory -Path $dirDest -Force | Out-Null }
    try {
        Move-Item -LiteralPath $original -Destination $destino -ErrorAction Stop
        [void]$movimentos.Add([pscustomobject]@{ origem=$rel; destino=$destinoRel })
        Guardar-Manifesto -Pasta $pastaArquivo -Movimentos $movimentos
        Write-Host "[OK] $rel" -ForegroundColor Green
    } catch {
        Write-Warning "Nao consegui mover '$rel': $($_.Exception.Message)"
        Write-Warning 'Os itens ja arquivados estao registados no manifesto e podem ser repostos com -Reverter.'
    }
}

# Impede que este script local apareca num futuro 'git add -A'.
$exclusoes = Join-Path $raiz '.git\info\exclude'
$linha = '/scripts/ORGANIZAR_PASTA_LOCAL_NANDBANK.ps1'
if (Test-Path -LiteralPath $exclusoes) {
    $actual = [System.IO.File]::ReadAllText($exclusoes)
    if ($actual -notmatch '(?m)^/scripts/ORGANIZAR_PASTA_LOCAL_NANDBANK\.ps1\s*$') {
        [System.IO.File]::AppendAllText($exclusoes, "`r`n$linha`r`n")
    }
}

Write-Host "`n=== ORGANIZACAO LOCAL CONCLUIDA ===" -ForegroundColor Cyan
Write-Host "Itens arquivados: $($movimentos.Count)" -ForegroundColor Green
Write-Host "Arquivo: $pastaArquivo" -ForegroundColor Green
Write-Host 'Para reverter: powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\ORGANIZAR_PASTA_LOCAL_NANDBANK.ps1 -Reverter'
Write-Host "`nEstado Git (deve continuar limpo):"
& git -C $raiz status --short

