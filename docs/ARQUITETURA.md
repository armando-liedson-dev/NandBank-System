# Arquitectura implementada do NandBank FINAL

## 1. Topologia lógica

```mermaid
flowchart TB
  U[Clientes e administradores] -->|HTTPS host 8444 / container 8443| G[Gateway FastAPI]
  G -->|mTLS + REST| H[HAProxy regional]
  G -->|mTLS + HMAC| J[Serviço legado Java 21]
  G -->|TLS PostgreSQL| DB0[(PostgreSQL global)]
  H --> AF[África: primary / standby]
  H --> EU[Europa: primary / standby]
  H --> AS[Ásia: primary / standby]
  H --> NA[América do Norte: primary / standby]
  H --> SA[América do Sul: primary / standby]
  H --> OC[Oceânia: primary / standby]
  AF --> DBA[(PostgreSQL África)]
  EU --> DBE[(PostgreSQL Europa)]
  AS --> DBS[(PostgreSQL Ásia)]
  NA --> DBN[(PostgreSQL América do Norte)]
  SA --> DBSA[(PostgreSQL América do Sul)]
  OC --> DBO[(PostgreSQL Oceânia)]
```

## 2. Componentes e responsabilidades

| Componente | Responsabilidade |
|---|---|
| React / TypeScript | Landing page, autenticação e painéis por perfil |
| Gateway FastAPI | API pública, autenticação, autorização, operações e coordenação |
| PostgreSQL global | Utilizadores, registo de contas, taxas, transferências, decisões 2PC e auditoria |
| PostgreSQL regional | Contas, saldos e ledger de cada região |
| Aplicações regionais | PREPARE/RESOLVE, estatísticas e operações regionais |
| HAProxy | Encaminhamento entre serviço primary e standby da mesma região |
| Serviço Java | Validação de mensagens JSON com mTLS e HMAC-SHA-256 |
| Agente Windows | Executa pedidos autorizados de STOP/START dos serviços primary |
| SeaweedFS | Armazenamento de logs e ficheiros partilhados nas Fases 4/5 |

## 3. Distribuição de serviços

- 6 regiões lógicas: `af`, `eu`, `as`, `na`, `sa`, `oc`.
- 12 serviços de aplicação: um `primary` e um `standby` por região.
- 7 instâncias PostgreSQL: uma global e seis regionais.
- O `primary` e o `standby` de uma região usam o mesmo `DB_HOST` regional.
- O Docker Compose executa todos os componentes no mesmo anfitrião, ligados pela rede privada `mesh`.

**Importante:** as regiões são simulações lógicas. Não são seis servidores físicos em continentes diferentes. Também não existe nesta versão replicação PostgreSQL intercontinental, Patroni, etcd/Raft ou failover automático de base de dados.

## 4. Portas

| Serviço | Porta no contentor/rede | Porta no Windows |
|---|---:|---:|
| Gateway HTTPS | 8443 | 8444 (configurável por `GATEWAY_PORT`) |
| Aplicações regionais | 9443 | Não publicada |
| HAProxy regional | 9501–9506 | Não publicada |
| Serviço Java legado | 8090 | Não publicada |
| PostgreSQL | 5432 | Não publicada |
| SeaweedFS | 9333 / 8080 / 8888 | Rede DFS interna |

A porta 8444 e o nome Compose `nandbank-final` permitem executar esta versão ao lado da antiga, que utiliza a porta 8443 e o projecto `globalscale`.

## 5. Fluxo de transferência inter-regional (2PC)

```mermaid
sequenceDiagram
  participant C as Cliente
  participant G as Gateway / Coordenador
  participant D as PostgreSQL global
  participant A as Região de origem
  participant B as Região de destino
  C->>G: POST /api/transfers + JWT + idempotency_key
  G->>D: Criar transferência NEW
  G->>G: Cotação e validação Java
  G->>D: Estado PREPARING
  G->>A: PREPARE débito
  A-->>G: PREPARED
  G->>B: PREPARE crédito
  B-->>G: PREPARED
  G->>D: Persistir DECISION_COMMIT
  G->>A: COMMIT PREPARED
  G->>B: COMMIT PREPARED
  G->>D: Marcar COMMITTED
  G-->>C: Estado da transferência
```

O coordenador grava a decisão durável no PostgreSQL global antes de enviar `COMMIT PREPARED`. Se a decisão for COMMIT e um participante estiver indisponível, a transferência permanece pendente e o reconciliador tenta concluir a decisão. Um COMMIT durável nunca é convertido em ABORT.

O fluxo local utiliza uma transacção ACID na base regional. As chaves de idempotência impedem que a repetição de um pedido execute novamente a mesma operação.

## 6. Failover implementado

O Gateway monitoriza os serviços `primary` e `standby`. Se o serviço principal falhar e o standby responder, o HAProxy encaminha as chamadas para o standby. O período de segurança bloqueia temporariamente novas operações durante a transição.

O agente Windows recebe pedidos autenticados e pode parar/iniciar apenas os seis serviços `*-primary` através do Docker Compose.

**Limite:** como ambos os serviços usam a mesma base regional, este mecanismo não recupera a falha do PostgreSQL regional nem demonstra perda de um continente físico. Se a base regional ficar indisponível, as operações dessa região ficam indisponíveis.

## 7. Segurança

- JWT RS256 com emissor e expiração.
- PBKDF2-HMAC-SHA-256 para palavras-passe.
- TLS na API, PostgreSQL, HAProxy, aplicações regionais e Java.
- mTLS entre Gateway, regiões e Java.
- HMAC-SHA-256 nas mensagens enviadas ao legado.
- RBAC por perfil, região e filial.
- Chaves e certificados gerados localmente por instalação.

## 8. Limites e trabalho futuro

A versão actual não implementa:

- 5 réplicas PostgreSQL remotas por cada base regional;
- eleição de líder distribuída por etcd/Raft;
- fencing de Primary de bases de dados intercontinentais;
- controlador global de failover de PostgreSQL;
- replicação síncrona intercontinental com quorum;
- garantia de RPO zero perante perda de regiões físicas.

Esses componentes exigem desenho, infraestrutura e ensaios próprios. Não devem ser descritos como funcionalidades concluídas nesta versão.


## Failover intercontinental (laboratório local)

A atualização Cenário B usa seis clusters PostgreSQL (um por continente). Cada cluster aloja
a base local `globalscale` e cinco bases remotas `nandbank_<regiao>`. As 30 cópias remotas
são alimentadas por replicação lógica PostgreSQL com `two_phase=true`.

O Gateway mantém `region_failover_routes`, com continente activo, database remoto e epoch.
O coordenador 2PC resolve a rota antes de contactar o participante. O serviço regional só
aceita o cabeçalho interno `X-NandBank-Data-Region` quando o token de serviço, o epoch e o
continente líder coincidem. A promoção desactiva a subscrição da réplica, sincroniza a sequência
do ledger e actualiza a rota. Depois, tenta reconfigurar as outras cópias para seguirem o novo
líder. A reintegração bloqueia escritas, sincroniza a base original a partir do líder actual e
só depois volta a publicar a rota local.

Limites: a replicação lógica é assíncrona. A promoção só deve ser executada depois de a
subscrição estar sincronizada; não equivale a replicação síncrona física nem garante RPO=0
numa falha abrupta. A base global continua a ser o plano de controlo deste laboratório local.
Para produção multi-região são necessários quorum independente, fencing externo, certificados
e redes por continente, monitorização de lag e testes de desastre em anfitriões separados.
