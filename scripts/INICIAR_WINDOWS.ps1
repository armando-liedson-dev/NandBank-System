param([string]$LanIP='', [switch]$Rebuild)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)

function Secret([int]$count=24) {
    $bytes=New-Object byte[] $count
    $random=[System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {$random.GetBytes($bytes)} finally {$random.Dispose()}
    return ([Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+','-').Replace('/','_') + 'Aa1')
}
function Run-Docker([string]$step,[string[]]$cmd){
    Write-Host "`n=== $step ===" -ForegroundColor Cyan
    & docker @cmd
    if ($LASTEXITCODE -ne 0){throw "$step falhou (exit $LASTEXITCODE)."}
}
function Read-EnvValue([string]$Text,[string]$Name,[string]$Default='') {
    $match=[regex]::Match($Text,"(?m)^$([regex]::Escape($Name))=(.*)$")
    if ($match.Success) { return $match.Groups[1].Value.Trim().Trim('"').Trim("'") }
    return $Default
}
function Ensure-EnvValue([ref]$Text,[string]$Name,[string]$Value) {
    $pattern="(?m)^$([regex]::Escape($Name))=.*$"
    if ([regex]::IsMatch($Text.Value,$pattern)) { return $false }
    if ($Text.Value.Length -gt 0 -and -not $Text.Value.EndsWith("`n")) { $Text.Value += "`n" }
    $Text.Value += "$Name=$Value`n"
    return $true
}
function Set-EnvValue([ref]$Text,[string]$Name,[string]$Value) {
    $pattern="(?m)^$([regex]::Escape($Name))=.*$"
    if ([regex]::IsMatch($Text.Value,$pattern)) {
        $Text.Value=[regex]::Replace($Text.Value,$pattern,[System.Text.RegularExpressions.MatchEvaluator]{ param($m) "$Name=$Value" })
    } else {
        if ($Text.Value.Length -gt 0 -and -not $Text.Value.EndsWith("`n")) { $Text.Value += "`n" }
        $Text.Value += "$Name=$Value`n"
    }
}

try {
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {throw 'Docker Desktop nao encontrado.'}
    Run-Docker 'Verificar Docker Desktop' @('info','--format','{{.ServerVersion}}')

    if (-not $LanIP) {
        try {
            $adapters=Get-NetIPConfiguration | Where-Object {
              $_.IPv4DefaultGateway -and $_.IPv4Address -and
              $_.InterfaceAlias -notmatch 'vEthernet|WSL|Docker|VirtualBox|Loopback'
            }
            foreach ($adapter in $adapters) {
              $candidate=($adapter.IPv4Address | Select-Object -First 1).IPAddress
              if ($candidate -and $candidate -notmatch '^169\.254\.') { $LanIP=$candidate; break }
            }
        } catch {}
    }
    if (-not $LanIP){$LanIP='127.0.0.1'}

    $changedIP=$false
    if (-not (Test-Path .env)) {
        $pg=Secret;$admin=Secret;$regional=Secret;$teller=Secret;$branch=Secret;$integrity=Secret 48;$cert=Secret
        $managerAF=Secret;$managerAS=Secret;$managerNA=Secret;$managerSA=Secret;$managerOC=Secret
        @(
          "PG_PASSWORD=$pg", "ADMIN_PASSWORD=$admin", "REGIONAL_PASSWORD=$regional",
          "TELLER_PASSWORD=$teller", "BRANCH_PASSWORD=$branch",
          "MANAGER_AF_PASSWORD=$managerAF", "MANAGER_AS_PASSWORD=$managerAS",
          "MANAGER_NA_PASSWORD=$managerNA", "MANAGER_SA_PASSWORD=$managerSA", "MANAGER_OC_PASSWORD=$managerOC",
          "INTEGRITY_KEY=$integrity", "CERT_PASSWORD=$cert", "CONTROL_AGENT_KEY=$(Secret 48)",
          "LAN_IP=$LanIP", 'POSTGRES_DB=globalscale', 'POSTGRES_USER=globalscale',
          'BIND_IP=127.0.0.1', 'GATEWAY_PORT=8444'
        ) | Set-Content -Encoding ASCII .env
        @(
          'NandBank FINAL - Credenciais iniciais (NAO PARTILHAR NEM PUBLICAR)',
          'Painel: https://localhost:8444',
          'Acesso remoto: desactivado por defeito; activar apenas na rede privada.',
          "Gerente global: admin@nandbank.local / $admin",
          "Gerente Europa: regional.eu@nandbank.local / $regional",
          "Gerente Africa: regional.af@nandbank.local / $managerAF",
          "Gerente Asia: regional.as@nandbank.local / $managerAS",
          "Gerente America do Norte: regional.na@nandbank.local / $managerNA",
          "Gerente America do Sul: regional.sa@nandbank.local / $managerSA",
          "Gerente Oceania: regional.oc@nandbank.local / $managerOC",
          "Gerente Filial Maputo: filial.maputo@nandbank.local / $branch",
          "Operador Maputo: balcao.maputo@nandbank.local / $teller",
          'Clientes: criar conta atraves da interface web (saldo inicial zero).'
        ) | Set-Content -Encoding UTF8 .credentials
        $changedIP=$true
    } else {
        $envtxt=Get-Content -Raw .env
        $oldIP=Read-EnvValue $envtxt 'LAN_IP' ''
        if ($oldIP -ne $LanIP) {
            if ($oldIP) {$envtxt=[regex]::Replace($envtxt,'(?m)^LAN_IP=.*$',"LAN_IP=$LanIP")}
            else {$envtxt += "`nLAN_IP=$LanIP`n"}
            $changedIP=$true
        }
        $null=Ensure-EnvValue ([ref]$envtxt) 'BIND_IP' '127.0.0.1'
        $null=Ensure-EnvValue ([ref]$envtxt) 'GATEWAY_PORT' '8444'
        $null=Ensure-EnvValue ([ref]$envtxt) 'POSTGRES_DB' 'globalscale'
        $null=Ensure-EnvValue ([ref]$envtxt) 'POSTGRES_USER' 'globalscale'
        $null=Ensure-EnvValue ([ref]$envtxt) 'CONTROL_AGENT_KEY' (Secret 48)
        Set-Content -Path .env -Value $envtxt -Encoding ASCII
    }

    # Completar uma configuração copiada de .env.example sem substituir segredos reais já existentes.
    $envtxt=Get-Content -Raw .env
    $secretDefaults = @(
      @('PG_PASSWORD',24), @('ADMIN_PASSWORD',24), @('REGIONAL_PASSWORD',24),
      @('TELLER_PASSWORD',24), @('BRANCH_PASSWORD',24),
      @('MANAGER_AF_PASSWORD',24), @('MANAGER_AS_PASSWORD',24), @('MANAGER_NA_PASSWORD',24),
      @('MANAGER_SA_PASSWORD',24), @('MANAGER_OC_PASSWORD',24),
      @('INTEGRITY_KEY',48), @('CERT_PASSWORD',24), @('CONTROL_AGENT_KEY',48), @('REPLICATION_PASSWORD',48)
    )
    foreach ($entry in $secretDefaults) {
        $secretName=[string]$entry[0]
        $secretValue=Read-EnvValue $envtxt $secretName ''
        if (-not $secretValue -or $secretValue -match '^SUBSTITUIR_|^replace-with-a-long-random-secret$') {
            Set-EnvValue ([ref]$envtxt) $secretName (Secret ([int]$entry[1]))
        }
    }
    $null=Ensure-EnvValue ([ref]$envtxt) 'BIND_IP' '127.0.0.1'
    $null=Ensure-EnvValue ([ref]$envtxt) 'GATEWAY_PORT' '8444'
    $null=Ensure-EnvValue ([ref]$envtxt) 'POSTGRES_DB' 'globalscale'
    $null=Ensure-EnvValue ([ref]$envtxt) 'POSTGRES_USER' 'globalscale'
    Set-Content -Path .env -Value $envtxt -Encoding ASCII
    $envtxt=Get-Content -Raw .env
    if (-not (Test-Path .credentials)) {
        $admin=Read-EnvValue $envtxt 'ADMIN_PASSWORD' ''
        $regional=Read-EnvValue $envtxt 'REGIONAL_PASSWORD' ''
        $managerAF=Read-EnvValue $envtxt 'MANAGER_AF_PASSWORD' ''
        $managerAS=Read-EnvValue $envtxt 'MANAGER_AS_PASSWORD' ''
        $managerNA=Read-EnvValue $envtxt 'MANAGER_NA_PASSWORD' ''
        $managerSA=Read-EnvValue $envtxt 'MANAGER_SA_PASSWORD' ''
        $managerOC=Read-EnvValue $envtxt 'MANAGER_OC_PASSWORD' ''
        $branch=Read-EnvValue $envtxt 'BRANCH_PASSWORD' ''
        $teller=Read-EnvValue $envtxt 'TELLER_PASSWORD' ''
        @(
          'NandBank FINAL - Credenciais iniciais (NAO PARTILHAR NEM PUBLICAR)',
          'Painel: https://localhost:8444',
          'Acesso remoto: desactivado por defeito; activar apenas na rede privada.',
          "Gerente global: admin@nandbank.local / $admin",
          "Gerente Europa: regional.eu@nandbank.local / $regional",
          "Gerente Africa: regional.af@nandbank.local / $managerAF",
          "Gerente Asia: regional.as@nandbank.local / $managerAS",
          "Gerente America do Norte: regional.na@nandbank.local / $managerNA",
          "Gerente America do Sul: regional.sa@nandbank.local / $managerSA",
          "Gerente Oceania: regional.oc@nandbank.local / $managerOC",
          "Gerente Filial Maputo: filial.maputo@nandbank.local / $branch",
          "Operador Maputo: balcao.maputo@nandbank.local / $teller",
          'Clientes: criar conta atraves da interface web (saldo inicial zero).'
        ) | Set-Content -Encoding UTF8 .credentials
    }
    $GatewayPortText=Read-EnvValue $envtxt 'GATEWAY_PORT' '8444'
    $GatewayPort=0
    if (-not [int]::TryParse($GatewayPortText,[ref]$GatewayPort) -or $GatewayPort -lt 1024 -or $GatewayPort -gt 65535) {
        throw "GATEWAY_PORT invalida: $GatewayPortText. Usa uma porta entre 1024 e 65535."
    }
    $BindIP=Read-EnvValue $envtxt 'BIND_IP' '127.0.0.1'

    if (Test-Path .credentials) {
        $lines=Get-Content .credentials
        $lines=@($lines | ForEach-Object {
            if ($_ -match '^Painel:') { "Painel: https://localhost:$GatewayPort" }
            elseif ($_ -match '^Telemoveis:') { "Telemoveis: https://${LanIP}:$GatewayPort (apenas se BIND_IP=0.0.0.0 e firewall autorizada)" }
            else { $_ }
        })
        $lines | Set-Content -Encoding UTF8 .credentials
    }

    $env:COMPOSE_PARALLEL_LIMIT='1'
    Run-Docker 'Validar Compose isolado' @('compose','config','--quiet')
    $images = ((& docker image ls --format '{{.Repository}}:{{.Tag}}') -join "`n")
    $buildBank=($images -notmatch '(?m)^nandbank-final-bank:2\.0$') -or $Rebuild
    $buildLegacy=($images -notmatch '(?m)^nandbank-final-legacy:2\.0$') -or $Rebuild
    if ($buildBank){Run-Docker 'Construir backend e frontend NandBank FINAL' @('compose','build','gateway')}
    if ($buildLegacy){Run-Docker 'Construir modulo legado Java 21' @('compose','build','legacy')}
    if ($changedIP){Run-Docker 'Emitir/actualizar certificados locais' @('compose','run','--rm','--no-deps','cert-init')}
    Run-Docker 'Iniciar os serviços bancários' @('compose','up','-d','--no-build')
    if ($changedIP){Run-Docker 'Reiniciar Gateway com os certificados actualizados' @('compose','restart','gateway')}
    Run-Docker 'Estado dos contentores' @('compose','ps')

    # Agente no host: comandos limitados aos seis serviços primary. Nunca expor docker.sock ao Gateway.
    $agentPidFile = Join-Path (Get-Location) '.nandbank-agent.pid'
    $running=$false
    if (Test-Path $agentPidFile) {
        $oldPid=0
        if ([int]::TryParse(((Get-Content $agentPidFile -ErrorAction SilentlyContinue) -join ''),[ref]$oldPid)) {
            $process=Get-CimInstance Win32_Process -Filter "ProcessId = $oldPid" -ErrorAction SilentlyContinue
            if ($process -and $process.CommandLine -match 'AGENTE_NOS_WINDOWS\.ps1') {$running=$true}
        }
    }
    if (-not $running) {
        $agentScript = Join-Path $PSScriptRoot 'AGENTE_NOS_WINDOWS.ps1'
        $proc=Start-Process -FilePath powershell.exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+$agentScript+'"')) -PassThru -WindowStyle Hidden
        Set-Content -Path $agentPidFile -Value $proc.Id
        Write-Host ('Agente de nós iniciado (PID '+$proc.Id+').') -ForegroundColor Green
    }

    Write-Host "`nNandBank FINAL pronto no PC: https://localhost:$GatewayPort" -ForegroundColor Green
    Write-Host 'Credenciais locais: Get-Content .credentials' -ForegroundColor Yellow
    if ($BindIP -eq '0.0.0.0' -or $BindIP -eq $LanIP) {
        Write-Host "Acesso LAN: https://${LanIP}:$GatewayPort (configure a Firewall apenas para rede privada)." -ForegroundColor Yellow
    } else {
        Write-Host 'Acesso por telemóvel está desactivado por segurança. O painel funciona no próprio PC.' -ForegroundColor Yellow
        Write-Host 'Para activar LAN mais tarde: altere BIND_IP=0.0.0.0 e execute o script de Firewall.' -ForegroundColor Yellow
    }
    Write-Host 'A versão antiga mantém-se em https://localhost:8443 e não é alterada por esta instalação.' -ForegroundColor Cyan
} catch {
    Write-Host "`nERRO: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Diagnóstico: docker compose ps; docker compose logs --tail=40 gateway router db-global' -ForegroundColor Yellow
    Write-Host 'Não execute docker compose down -v nem docker volume rm.' -ForegroundColor Yellow
    exit 1
}
