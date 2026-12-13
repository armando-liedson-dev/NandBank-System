<div align="center">

<img src="pages/lion-mark.png" alt="NandBank" width="105" />

# NandBank

### Banco digital distribuído · Seis continentes. Uma rede.

**Protótipo académico de banca distribuída com transacções 2PC, replicação lógica intercontinental, failover controlado e reintegração regional.**

[![Python](https://img.shields.io/badge/Backend-FastAPI-009688?style=for-the-badge&logo=python&logoColor=white)](https://fastapi.tiangolo.com/)
[![React](https://img.shields.io/badge/Frontend-React%20%7C%20TypeScript-149eca?style=for-the-badge&logo=react&logoColor=white)](https://react.dev/)
[![PostgreSQL](https://img.shields.io/badge/Database-PostgreSQL%2016-336791?style=for-the-badge&logo=postgresql&logoColor=white)](https://www.postgresql.org/)
[![Docker](https://img.shields.io/badge/Infraestrutura-Docker-2496ed?style=for-the-badge&logo=docker&logoColor=white)](https://www.docker.com/)

**ISUTC · Sistemas Distribuídos e Paralelos · 2026**

[Arquitectura](#arquitectura) · [Instalação](#instalação) · [Testes](#testes-e-evidências) · [Limitações](#limitações)

</div>

> [!IMPORTANT]
> Sistema académico. As contas, cartões, moedas e operações são fictícios. Não movimenta dinheiro real nem constitui um serviço financeiro de produção.

## Visão geral

O NandBank simula seis regiões bancárias: África (AF), Europa (EU), Ásia (AS), América do Norte (NA), América do Sul (SA) e Oceânia (OC). Cada região dispõe de dois serviços aplicacionais, uma base de dados regional e cinco cópias lógicas noutros continentes. O plano de controlo global mantém identidades, registos de contas, diário de transacções, rotas e auditoria.

| Ambiente | Acesso |
|---|---|
| Protótipo funcional (Docker Desktop) | https://localhost:8444 |
| Demonstração estática | [GitHub Pages](https://armando-liedson-dev.github.io/NandBank-System/) |
| Código oficial | [main](https://github.com/armando-liedson-dev/NandBank-System/tree/main) |

O GitHub Pages é uma simulação visual autónoma em JavaScript; não executa PostgreSQL, 2PC, replicação ou comandos Docker. O acesso funcional está limitado a localhost por defeito.

## Funcionalidades

| Área | Implementação |
|---|---|
| Banca | Contas, depósitos, levantamentos, transferências, câmbio, cartões académicos e comprovativos |
| Aplicação | React/TypeScript, FastAPI, HAProxy, 6 pares primary/standby |
| Dados | PostgreSQL 16, 7 instâncias, 30 subscrições lógicas intercontinentais |
| Transacções | Two-Phase Commit (2PC), diário de decisões, idempotência |
| Recuperação | Promoção manual ou selecção automática de candidato, rotas com epoch, barreira de sincronização |
| Reintegração | Verificação de origem, drenagem, recuperação de subscrições, comparação de dados e reconstrução de réplicas |
| Manutenção | Notificação ao cliente, bloqueio de operações nas regiões em recuperação e desbloqueio após reintegração |
| Gestão | Administrador global, gerência regional, filial, balcão, cliente; agente Windows para controlo de nós e regiões |
| Segurança | JWT RS256, permissões, TLS/mTLS, HMAC e palavras-passe protegidas |
| Interoperabilidade | Serviço legado Java 21, troca de mensagens JSON |
| DFS (extensão) | SeaweedFS, agentes regionais, exportação de auditoria e verificação SHA-256 |

## Arquitectura

```mermaid
flowchart TB
    U[Clientes e gestores] -->|HTTPS| G[Gateway FastAPI]
    G --> C[Coordenador 2PC e controlador de rotas]
    C --> DB0[(PostgreSQL global)]
    C --> H[HAProxy e serviços regionais]
    H --> A[AF: primary / standby]
    H --> E[EU: primary / standby]
    H --> X[AS: primary / standby]
    H --> N[NA: primary / standby]
    H --> S[SA: primary / standby]
    H --> O[OC: primary / standby]
    A & E & X & N & S & O --> D[(6 clusters PostgreSQL regionais)]
    D --> R[30 subscrições lógicas entre clusters]
    C -->|JSON / mTLS / HMAC| J[Legado Java 21]
    G -->|Ordens autorizadas| W[Agente Windows / Docker]
```

Cada cluster regional aloja a base original `globalscale` e cinco bases `nandbank_<regiao>`. Existem 36 bases de dados regionais lógicas (6 originais e 30 cópias), distribuídas por seis contentores PostgreSQL, mais a instância global. Não são 36 servidores físicos. A replicação lógica é assíncrona; o plano de controlo mantém a região activa e o epoch para encaminhar os pedidos para o continente responsável pelos dados.

### Recuperação intercontinental

```mermaid
flowchart LR
    L[LOCAL] --> D[DRAINING]
    D --> R[RECOVERING]
    R --> F[FAILOVER]
    F --> D2[DRAINING]
    D2 --> R2[RECOVERING]
    R2 --> L
```

- `LOCAL`: operações na região original.
- `DRAINING`: bloquear novas escritas e concluir operações pendentes.
- `RECOVERING`: sincronizar e validar dados; escritas afectadas temporariamente bloqueadas.
- `FAILOVER`: continente alternativo assume as operações da região lógica.

O administrador pode seleccionar um candidato elegível ou pedir a selecção automática. A promoção planeada valida uma barreira de replicação quando a origem está acessível. A reintegração verifica a disponibilidade da origem, as subscrições, as operações pendentes e a igualdade dos dados antes de reabrir as escritas. O mecanismo inclui tratamento de slots de replicação órfãos e possibilidade de retomar uma recuperação interrompida.

## Instalação

Pré-requisitos: Windows 10/11, Git, Docker Desktop com motor Linux/WSL2 e recursos suficientes. Node.js é necessário para reconstruir o frontend; os assets compilados também são versionados. Recomenda-se espaço livre suficiente para imagens, volumes e WAL.

```powershell
git clone --branch main https://github.com/armando-liedson-dev/NandBank-System.git
cd NandBank-System
.\INICIAR_WINDOWS.bat
```

O instalador prepara `.env` e `.credentials` localmente. A configuração utiliza o projecto Compose `nandbank-final` e a porta `8444`. O bootstrap `replication-init` prepara as subscrições lógicas antes do Gateway. A primeira inicialização pode demorar vários minutos.

Se necessário, confiar na CA de laboratório na máquina autorizada:

```powershell
.\CONFIAR_CA_WINDOWS.bat
```

Abrir https://localhost:8444. Consultar as credenciais apenas localmente (`Get-Content .credentials`). Para configurar o arranque automático do agente Windows, utilizar `INSTALAR_AGENTE_AUTOMATICO.ps1` conforme as permissões do utilizador. Não expor a aplicação directamente à Internet.

> [!NOTE]
> A instalação limpa a partir desta revisão e a uniformização de todas as imagens Docker ainda precisam de validação integrada. Não substituir a instalação funcional da defesa por uma instalação nova sem backup.

### Extensão DFS

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\INSTALAR_E_TESTAR_FASES_4_E_5.ps1 -Modo InstalarETestar
```

A extensão SeaweedFS inclui master, filer, volumes, agentes regionais e exportador de auditoria. Os seis percursos de ficheiros foram validados em Novembro com SHA-256; o ensaio não foi repetido nesta revisão. O perfil NFS não funcionou no kernel Docker Desktop utilizado.

### Demonstração pela interface

1. Administrador Global → Infraestrutura: verificar as cinco réplicas elegíveis de cada região.
2. Promover África para Europa enquanto a origem está acessível; confirmar a rota alternativa.
3. Simular falha completa da origem pelo painel; o agente pára os dois serviços e a base de dados original.
4. Realizar transferências académicas e confirmar os saldos e o histórico.
5. Ligar a região original; aguardar a disponibilidade dos serviços.
6. Sincronizar e reintegrar; confirmar `LOCAL`, réplicas e saldos. Durante a recuperação, verificar o aviso de manutenção e o isolamento das regiões não afectadas.

## Testes e evidências

**Validação local de 13/12/2026:** 30/30 réplicas verificadas, sete instâncias PostgreSQL saudáveis, doze nós regionais operacionais, Gateway HTTP 200 e agente Windows ligado após a recuperação da América do Sul.

| Nº | Ensaio | Resultado registado |
|---|---|---|
| 01 | Disponibilidade das 30 réplicas | Aprovado |
| 02 | Promoção intercontinental | Aprovado |
| 03 | Falha completa de África após promoção | Aprovado |
| 04 | Transferência interna na região afectada | Aprovado |
| 05 | Transferência de outra região para África afectada | Parcial: cenário específico Ásia → África não demonstrado |
| 06 | Transferência da região afectada para outra região | Aprovado |
| 07 | Consistência dos saldos e histórico | Aprovado nos ensaios efectuados |
| 08 | Selecção automática de candidato, iniciada pelo administrador | Aprovado |
| 09 | Falha simultânea de África e América do Sul | Aprovado; ambas servidas pela Europa |
| 10 | Recuperação e reintegração | Aprovado; comparação de dados e 30/30 réplicas |
| 11 | Aviso de manutenção, bloqueio regional e desbloqueio | Aprovado segundo confirmação do utilizador na interface |

No ensaio de falha simultânea, uma transferência de 1 000 MZN de África para América do Sul foi confirmada com crédito de 15,69 USD. Após a reintegração, os saldos e movimentos anteriores foram preservados. A comparação de dados da América do Sul com o snapshot anterior à recuperação e a verificação das 30 subscrições terminaram com sucesso. Os resultados dizem respeito a falhas controladas no laboratório; não demonstram ausência de perda de dados em qualquer falha possível.

```powershell
python .\ferramentas\VALIDAR_NANDBANK.py
docker compose -p nandbank-final config --quiet
docker compose -p nandbank-final ps
```

Os workflows GitHub Actions verificam código, contratos, frontend, compilação Java e Compose; o Pages publica exclusivamente `pages/`. Os testes de contrato com stubs não substituem ensaios reais de integração.

## Segurança e limitações

- A replicação é assíncrona: não se garante RPO zero numa falha abrupta. A promoção planeada utiliza uma barreira quando a origem está disponível.
- A promoção totalmente autónoma sem intervenção humana e a persistência após reinício desta revisão ainda não foram demonstradas.
- Os seis continentes são lógicos e executam num único computador; o plano de controlo global não possui redundância física independente.
- Não se comprovou cifragem integral dos dados em repouso nem tolerância à perda de um servidor DFS. A rotação de credenciais de laboratório e a uniformização das imagens regionais permanecem tarefas de validação final.
- Não publicar `.env`, `.credentials`, certificados, chaves, dumps, logs ou backups. Nunca executar `docker compose down -v` ou eliminar volumes durante a preparação da defesa.

## Organização e documentação

| Caminho | Finalidade |
|---|---|
| `backend/` | Gateway, serviços regionais, 2PC, segurança e replicação |
| `frontend-premium-source/` | Código React/TypeScript |
| `frontend/static/` | Interface compilada servida pelo Gateway |
| `infra/` | PostgreSQL, certificados, HAProxy e Java |
| `fases45/` | Agentes DFS e exportação de auditoria |
| `scripts/` | Arranque, agente Windows e testes |
| `pages/` | Demonstração estática |
| `tests/`, `ferramentas/` | Testes e validadores |
| [Cenário B](docs/CENARIO_B.md) | Arquitectura e recuperação intercontinental actualizadas |
| [DFS](docs/DFS.md) | Extensão de armazenamento distribuído |
| [Documentação](docs/) | Guias e registos históricos; documentos anteriores a Dezembro podem descrever a arquitectura anterior |

## Contexto académico

Projecto desenvolvido no Instituto Superior de Transportes e Comunicações (ISUTC), Moçambique, no âmbito de Sistemas Distribuídos e Paralelos, 2026. A fotografia da landing page tem como [fonte original o Unsplash](https://unsplash.com/photos/young-woman-smiling-while-holding-phone-and-credit-card-BKq_7oEvFN4), sujeita à respectiva licença. A identidade gráfica deve ter os seus direitos verificados antes de utilização comercial.

---
<div align="center"><strong>NandBank · Seis continentes. Uma rede.</strong></div>
