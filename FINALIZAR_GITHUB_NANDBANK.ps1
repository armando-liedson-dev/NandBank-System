# Run from any folder; README.md must be next to this script.
$ErrorActionPreference = 'Stop'
$gh = 'C:\Program Files\GitHub CLI\gh.exe'
$repo = 'armando-liedson-dev/NandBank-System'
if (-not (Test-Path -LiteralPath $gh)) { throw 'GitHub CLI nao encontrado.' }
function Invoke-GH {
    $result = & $gh @args
    if ($LASTEXITCODE -ne 0) { throw "Falha GitHub CLI: $($args[0])" }
    $result
}
$null = Invoke-GH auth status
$info = Invoke-GH api "repos/$repo" | ConvertFrom-Json
if ($info.full_name -ne $repo -or $info.default_branch -ne 'main' -or -not $info.permissions.admin) { throw 'Repositorio ou permissoes incorrectas.' }
$pr = Invoke-GH pr view 1 --repo $repo --json state,baseRefName,headRefName | ConvertFrom-Json
if ($pr.state -ne 'MERGED' -or $pr.baseRefName -ne 'main' -or $pr.headRefName -ne 'Parte2') { throw 'PR #1 nao corresponde ao merge esperado.' }
$workflow = Invoke-GH api "repos/$repo/contents/.github/workflows/pages.yml?ref=main" | ConvertFrom-Json
$code = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($workflow.content))
if ($code -notmatch 'actions/deploy-pages@' -or $code -notmatch 'path:\s*pages') { throw 'Workflow inesperado: verificar manualmente.' }
$null = Invoke-GH api "repos/$repo/contents/pages/index.html?ref=main"
$readmePath = Join-Path $PSScriptRoot 'README.md'
if (-not (Test-Path -LiteralPath $readmePath)) { throw 'README.md nao encontrado ao lado do script.' }
Write-Host 'Activar Pages em modo GitHub Actions e actualizar apenas README.md na main.' -ForegroundColor Cyan
if ((Read-Host 'Confirmar publicacao (S/N)') -ne 'S') { return }
# Configure Pages before committing README, so the subsequent push deploys correctly.
if ($info.has_pages) {
    $existing = Invoke-GH api "repos/$repo/pages" | ConvertFrom-Json
    if ($existing.build_type -ne 'workflow') {
        Invoke-GH api --method PUT "repos/$repo/pages" -f 'build_type=workflow' | Out-Null
    }
} else {
    Invoke-GH api --method POST "repos/$repo/pages" -f 'build_type=workflow' | Out-Null
}
$pages = Invoke-GH api "repos/$repo/pages" | ConvertFrom-Json
if ($pages.build_type -ne 'workflow') { throw 'Pages nao configurado em modo Actions.' }
Write-Host '[OK] Pages configurado para GitHub Actions.' -ForegroundColor Green
# Read current blob SHA and update only README, directly on main (no local checkout).
$current = Invoke-GH api "repos/$repo/contents/README.md?ref=main" | ConvertFrom-Json
$bytes = [IO.File]::ReadAllBytes($readmePath)
$b64 = [Convert]::ToBase64String($bytes)
if (($current.content -replace '\s','') -ne $b64) {
    $payload = @{message='docs: finalizar README e documentar GitHub Pages'; content=$b64; sha=$current.sha; branch='main'} | ConvertTo-Json -Compress
    $tmp = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($tmp,$payload,(New-Object Text.UTF8Encoding($false)))
        $updated = Invoke-GH api --method PUT "repos/$repo/contents/README.md" --input $tmp | ConvertFrom-Json
        Write-Host "[OK] README actualizado: $($updated.commit.sha)" -ForegroundColor Green
        Write-Host 'O push na main deve iniciar automaticamente o workflow Pages.'
    } finally { Remove-Item -LiteralPath $tmp -Force }
} else {
    Write-Host 'README ja actualizado; nenhuma nova alteracao necessaria.'
}
Write-Host "URL: $($pages.html_url)"
Invoke-GH run list --repo $repo --workflow pages.yml --branch main --limit 5 --json databaseId,status,conclusion,url,headSha
Write-Host 'Verificar o novo workflow ate success e abrir o site. Docker e dados locais nao foram alterados.' -ForegroundColor Cyan
