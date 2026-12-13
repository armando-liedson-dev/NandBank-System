#requires -Version 5.1
<# Activa acesso apenas na LAN privada e limita a Firewall à sub-rede local. #>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
$principal=New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  throw 'Abra o PowerShell como Administrador para configurar a Firewall.'
}
if (-not (Test-Path -LiteralPath '.env')) { throw '.env não encontrado. Inicie primeiro o NandBank.' }
$connections=@(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.IPv4Address -and $_.InterfaceAlias -notmatch 'WSL|vEthernet|Docker|VirtualBox|Loopback' })
if ($connections.Count -eq 0) { throw 'Nenhuma interface de rede local com gateway activo.' }
$chosen=$null
foreach ($adapter in $connections) {
  $profile=Get-NetConnectionProfile -InterfaceIndex $adapter.InterfaceIndex -ErrorAction SilentlyContinue
  if ($profile -and $profile.NetworkCategory -eq 'Private') { $chosen=$adapter; break }
}
if (-not $chosen) { throw 'A rede actual não está marcada como Privada. Não vou abrir uma porta numa rede Pública.' }
$ip=($chosen.IPv4Address | Select-Object -First 1).IPAddress
$envText=Get-Content -Raw '.env'
$port=8444
$portMatch=[regex]::Match($envText,'(?m)^GATEWAY_PORT=(\d+)')
if ($portMatch.Success) { $port=[int]$portMatch.Groups[1].Value }
if ($port -lt 1024 -or $port -gt 65535) { throw 'GATEWAY_PORT inválida no .env.' }
$oldLan=[regex]::Match($envText,'(?m)^LAN_IP=([^\r\n]*)')
$oldIp=if($oldLan.Success){$oldLan.Groups[1].Value.Trim()}else{''}
if ($envText -match '(?m)^BIND_IP=.*$') { $envText=[regex]::Replace($envText,'(?m)^BIND_IP=.*$','BIND_IP=0.0.0.0') } else { $envText += "`nBIND_IP=0.0.0.0`n" }
if ($oldLan.Success) { $envText=[regex]::Replace($envText,'(?m)^LAN_IP=.*$',"LAN_IP=$ip") } else { $envText += "`nLAN_IP=$ip`n" }
[System.IO.File]::WriteAllText((Join-Path $root '.env'),$envText,(New-Object System.Text.UTF8Encoding($false)))
if ($oldIp -ne $ip) {
  & docker compose run --rm --no-deps cert-init
  if ($LASTEXITCODE -ne 0) { throw 'Não foi possível renovar o certificado com o IP da LAN.' }
}
& docker compose up -d --no-deps --force-recreate gateway
if ($LASTEXITCODE -ne 0) { throw 'Não foi possível recriar o Gateway com acesso LAN.' }
$name="NandBank FINAL - HTTPS $port (apenas rede privada e sub-rede local)"
if (-not (Get-NetFirewallRule -DisplayName $name -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -DisplayName $name -Direction Inbound -Action Allow -Protocol TCP -LocalPort $port -Profile Private -RemoteAddress LocalSubnet | Out-Null
}
Write-Host ('Acesso LAN activado na rede privada: ' + $ip) -ForegroundColor Green
Write-Host ('Use no telemóvel da mesma LAN: https://' + $ip + ':' + $port)
Write-Host 'Se o navegador recusar o certificado, confie apenas na CA académica deste laboratório. Não desactive TLS.'
