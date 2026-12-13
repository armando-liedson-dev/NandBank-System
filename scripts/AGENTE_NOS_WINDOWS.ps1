$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
$regions = @('af','eu','as','na','sa','oc')
$envLine = Get-Content -LiteralPath (Join-Path $root '.env') | Where-Object { $_ -match '^CONTROL_AGENT_KEY=' } | Select-Object -First 1
if (-not $envLine) { throw 'CONTROL_AGENT_KEY ausente' }
$key = $envLine.Substring('CONTROL_AGENT_KEY='.Length).Trim().Trim('"').Trim("'")
if ([string]::IsNullOrWhiteSpace($key)) { throw 'CONTROL_AGENT_KEY vazio' }
$gatewayPort = 8444
$portLine = Get-Content -LiteralPath (Join-Path $root '.env') | Where-Object { $_ -match '^GATEWAY_PORT=' } | Select-Object -First 1
if ($portLine) {
  $candidate = 0
  if ([int]::TryParse($portLine.Substring('GATEWAY_PORT='.Length).Trim(),[ref]$candidate) -and $candidate -ge 1024 -and $candidate -le 65535) {
    $gatewayPort = $candidate
  } else { throw 'GATEWAY_PORT inválida no .env' }
}
$base = "https://127.0.0.1:$gatewayPort/api/agent"
$logFile = Join-Path $root 'agente-nandbank.log'
function Log([string]$message) {
  Add-Content -LiteralPath $logFile -Encoding UTF8 -Value ("$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $message")
}
# IMPORTANTE: nao chamar parametro $args (variavel automatica do PowerShell).
function Invoke-CurlNandBank {
  param([Parameter(Mandatory=$true)][string[]]$CurlArguments)
  $response = & curl.exe @CurlArguments 2>&1
  $exit = $LASTEXITCODE
  $out = ($response | Out-String).Trim()
  if ($exit -ne 0) { throw "curl falhou codigo=$exit texto=$out" }
  return $out
}
function ContainerState([string]$service) {
  $cid = (& docker.exe compose -p nandbank-final ps -q -a $service 2>&1 | Out-String).Trim()
  if ($LASTEXITCODE -ne 0) { throw "Nao foi possivel consultar Docker $service" }
  if (-not $cid) { return 'missing' }
  $state = (& docker inspect --format '{{.State.Status}}' $cid 2>&1 | Out-String).Trim()
  if ($LASTEXITCODE -ne 0) { throw "Nao foi possivel inspeccionar $service" }
  return $state
}
Log 'NOVO AGENTE iniciado com parametros curl corrigidos'
while ($true) {
  try {
    $getParams = @('-k','-sS','--fail','--max-time','8','-H',("X-Agent-Key: " + $key),($base + '/jobs'))
    $raw = Invoke-CurlNandBank -CurlArguments $getParams
    $parsed = ConvertFrom-Json -InputObject $raw
    $jobs = @($parsed)
    foreach ($job in $jobs) {
      if ($null -eq $job -or $regions -notcontains $job.region -or $job.action -notin @('STOP_PRIMARY','START_PRIMARY','STOP_REGION','START_REGION')) { continue }
      $services = if ($job.action -in @('STOP_REGION','START_REGION')) {
        @(('db-' + [string]$job.region), ([string]$job.region + '-primary'), ([string]$job.region + '-standby'))
      } else { @([string]$job.region + '-primary') }
      # NB_JOB_HEARTBEAT_V1: real authenticated heartbeat while Docker is busy.
      $heartbeatJob = $null
      try {
        try {
          $heartbeatJob = Start-Job -ArgumentList $base,$key,$PID -ScriptBlock {
            param($endpoint,$agentKey,$parentPid)
            while (Get-Process -Id $parentPid -ErrorAction SilentlyContinue) {
              try {
                & curl.exe -k -sS --fail --max-time 5 -X POST -H ("X-Agent-Key: " + $agentKey) ($endpoint + '/heartbeat') 2>$null | Out-Null
              } catch {}
              Start-Sleep -Seconds 3
            }
          } -ErrorAction Stop
        } catch { Log 'Heartbeat auxiliar indisponivel; polling normal mantido.' }
      $ok = $false
      $result = ''
      try {
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
          if ($job.action -in @('STOP_PRIMARY','STOP_REGION')) {
            # Parar primeiro aplicações; depois a base de dados regional.
            $appServices = @($services | Where-Object { $_ -notlike 'db-*' })
            # Never call compose stop without exactly the intended regional services.
            $expectedApps = if ($job.action -eq 'STOP_REGION') { @(([string]$job.region + '-primary'), ([string]$job.region + '-standby')) } else { @(([string]$job.region + '-primary')) }
            if ($appServices.Count -ne $expectedApps.Count -or @($appServices | Where-Object { $_ -notin $expectedApps }).Count -ne 0 -or @($expectedApps | Where-Object { $_ -notin $appServices }).Count -ne 0) { throw 'Lista de servicos invalida; Docker stop bloqueado.' }
            $output = & docker.exe compose -p nandbank-final stop -t 20 @appServices 2>&1
            $exitApps = $LASTEXITCODE
            if ($exitApps -ne 0) { throw 'Falha ao parar os servicos aplicacionais da regiao.' }
            if ($job.action -eq 'STOP_REGION') {
              $dbOutput = & docker.exe compose -p nandbank-final stop -t 30 ('db-' + [string]$job.region) 2>&1
              $output = @($output) + @($dbOutput)
            }
            $exit = $LASTEXITCODE
            $desired = 'exited'
          } else {
            if ($job.action -eq 'START_REGION') {
              $output = & docker.exe compose -p nandbank-final up -d --no-build ('db-' + [string]$job.region) 2>&1
              $exit = $LASTEXITCODE
              $deadline = (Get-Date).AddMinutes(2)
              do {
                Start-Sleep -Seconds 3
                $cid = (& docker.exe compose -p nandbank-final ps -q -a ('db-' + [string]$job.region) 2>$null | Out-String).Trim()
                $health = if ($cid) { (& docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' $cid 2>$null | Out-String).Trim() } else { 'missing' }
              } while ($health -ne 'healthy' -and (Get-Date) -lt $deadline)
              if ($health -ne 'healthy') { throw "Base de dados regional nao ficou healthy: $health" }
              $appOutput = & docker.exe compose -p nandbank-final up -d --no-build ([string]$job.region + '-primary') ([string]$job.region + '-standby') 2>&1
              $output = @($output) + @($appOutput)
              $exit = $LASTEXITCODE
            } else {
              $output = & docker.exe compose -p nandbank-final up -d --no-build $services 2>&1
              $exit = $LASTEXITCODE
            }
            $desired = 'running'
          }
        } finally { $ErrorActionPreference = $previousPreference }
        $states = @()
        foreach ($service in $services) { $states += "$service=$(ContainerState $service)" }
        $ok = if ($job.action -in @('STOP_REGION','START_REGION')) {
          if ($desired -eq 'exited') { @($services | ForEach-Object { ContainerState $_ } | Where-Object { $_ -ne 'exited' }).Count -eq 0 }
          else { (ContainerState ('db-' + [string]$job.region)) -eq 'running' -and (ContainerState ([string]$job.region + '-primary')) -eq 'running' -and (ContainerState ([string]$job.region + '-standby')) -eq 'running' }
        } else { (ContainerState ([string]$job.region + '-primary')) -eq $desired }
        $result = "Docker exit=$exit; $($states -join '; '); saida=$(($output | Out-String).Trim())"
      } catch {
        $result = 'Falha Docker: ' + $_.Exception.Message
        Log $result
      }
      $body = @{ok=[bool]$ok; result=([string]$result).Substring(0,[Math]::Min(480,([string]$result).Length))} | ConvertTo-Json -Compress
      $jsonPath = Join-Path $env:TEMP ('nandbank-' + [guid]::NewGuid().ToString('N') + '.json')
      try {
        [System.IO.File]::WriteAllText($jsonPath,$body,(New-Object System.Text.UTF8Encoding($false)))
        $postParams = @('-k','-sS','--fail','--max-time','10','-X','POST','-H',('X-Agent-Key: ' + $key),'-H','Content-Type: application/json','--data-binary',('@' + $jsonPath),($base + '/jobs/' + $job.id + '/result'))
        $confirmed = $false
        for ($n=1; $n -le 3; $n++) {
          try {
            $reply = Invoke-CurlNandBank -CurlArguments $postParams
            Log "CONFIRMADO job=$($job.id) ok=$ok resposta=$reply"
            $confirmed = $true
            break
          } catch {
            Log "ERRO POST tentativa=$n job=$($job.id): $($_.Exception.Message)"
            Start-Sleep -Seconds 2
          }
        }
        if (-not $confirmed) { Log "FALHA FINAL job=$($job.id): permanece pendente" }
      } finally {
        Remove-Item -LiteralPath $jsonPath -Force -ErrorAction SilentlyContinue
      }
      } finally {
        if ($null -ne $heartbeatJob) {
          Stop-Job -Job $heartbeatJob -ErrorAction SilentlyContinue
          Remove-Job -Job $heartbeatJob -Force -ErrorAction SilentlyContinue
        }
      }
    }
  } catch {
    Log "ERRO CONSULTA: $($_.Exception.Message)"
  }
  Start-Sleep -Seconds 3
}
