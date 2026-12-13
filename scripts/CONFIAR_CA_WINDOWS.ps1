$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Docker Desktop não encontrado.' }
$running = (& docker compose ps --status running --services gateway 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $running) { throw 'O Gateway não está em execução. Inicie primeiro o NandBank.' }
$certDir = Join-Path $root 'certs'
New-Item -ItemType Directory -Path $certDir -Force | Out-Null
$certPath = Join-Path $certDir 'nandbank-local-ca.crt'
& docker compose cp 'gateway:/certs/ca.crt' $certPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $certPath)) { throw 'Não foi possível copiar a CA do contentor Gateway.' }
Import-Certificate -FilePath $certPath -CertStoreLocation 'Cert:\CurrentUser\Root' | Out-Null
Write-Host 'CA local NandBank adicionada ao repositório de certificados do utilizador actual.' -ForegroundColor Green
Write-Host 'Fecha e reabre o navegador e acede a https://localhost:8444.'
Write-Host 'Esta CA é apenas para o laboratório local. Não a partilhes nem a uses noutros sistemas.' -ForegroundColor Yellow
