# Plano de testes e demonstração — NandBank FINAL

## 1. Preparação

1. Executar `INICIAR_WINDOWS.bat` na pasta nova do NandBank FINAL.
2. Abrir `https://localhost:8444`.
3. Consultar as credenciais locais em `.credentials`.
4. Executar `CONFIAR_CA_WINDOWS.bat` para confiar na CA académica do utilizador actual.
5. Confirmar `docker compose ps` e que os sete PostgreSQL estão `healthy`.

## 2. Teste de autenticação e perfis

- Entrar como gerente global.
- Confirmar visão global, clientes, operações, infraestrutura e auditoria.
- Entrar como gerente regional.
- Confirmar que só vê os dados e os nós da região autorizada.
- Entrar como gerente de filial e operador de balcão.
- Confirmar as operações de balcão e o âmbito da filial.
- Criar uma conta de cliente e confirmar a visão pessoal.

## 3. Teste de transferência

1. Criar uma conta na Europa (Madrid/EUR) e outra na Ásia (Xangai/CNY).
2. Como gerente europeu, efectuar um depósito fictício na conta de origem.
3. Entrar como cliente de origem e efectuar uma transferência para a conta de destino.
4. Confirmar cotação, comissão, débito, crédito, estado COMMITTED e comprovativo PDF.
5. Repetir o mesmo pedido com a mesma chave de idempotência e confirmar que não duplica o débito.
6. Tentar uma transferência superior ao saldo e confirmar ABORTED sem alteração dos saldos.

## 4. Teste de failover da aplicação

1. Confirmar que o `primary` e o `standby` da região estão disponíveis.
2. Entrar no painel Infraestrutura com um perfil autorizado.
3. Solicitar a paragem do serviço principal e acompanhar o estado do pedido do agente.
4. Confirmar que o HAProxy encaminha as chamadas para o serviço standby.
5. Observar o período de segurança e a indisponibilidade temporária de novas operações.
6. Repor o primary pela interface ou por `ferramentas\DEMO_FAILOVER_WINDOWS.bat`.
7. Confirmar que o primary regressa e que a região fica operacional após o período de segurança.

**O ensaio demonstra failover de aplicação.** Não demonstra promoção de uma réplica PostgreSQL, porque primary e standby partilham a mesma base regional.

## 5. Teste DFS (Fases 4 e 5)

Executar a instalação e os testes:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\INSTALAR_E_TESTAR_FASES_4_E_5.ps1 -Modo InstalarETestar
```

Repetir quando necessário:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\INSTALAR_E_TESTAR_FASES_4_E_5.ps1 -Modo Testar
```

Guardar os logs e as evidências produzidas em `.private-backups/`.

## 6. Testes automatizados

```powershell
.\TESTAR_TUDO_WINDOWS.bat
python .\ferramentas\VALIDAR_NANDBANK.py
python .\ferramentas\VALIDAR_CODIGO.py
```

## 7. Diagnóstico

```powershell
docker compose ps
docker compose logs --tail=80 gateway router legacy af-primary af-standby db-global db-af
```

Não executar `docker compose down -v` nem `docker volume rm` durante os testes.
