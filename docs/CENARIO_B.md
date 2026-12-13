# Cenário B — Recuperação intercontinental (13/12/2026)

## Arquitectura

Seis clusters regionais PostgreSQL 16 alojam seis bases originais `globalscale` e trinta cópias remotas `nandbank_<regiao>`. Cada região lógica tem cinco candidatos remotos. A base global mantém o diário 2PC, identidades, auditoria e rotas `region_failover_routes` (região de dados, região activa, host, base, epoch, estado). Os serviços regionais validam o encaminhamento e o epoch. As subscrições lógicas são assíncronas, com suporte a transacções preparadas.

## Promoção e falha controlada

O Administrador Global selecciona uma réplica elegível ou a selecção automática. O Gateway drena as transacções, valida a barreira quando a origem responde, muda a rota e reconfigura as cópias. Em `FAILOVER`, o continente alternativo processa as operações da região lógica. A falha completa da origem é simulada pelo agente Windows, que pára a base original e os dois serviços aplicacionais. O teste de falha simultânea de África e América do Sul utilizou Europa como continente activo para ambas.

## Reintegração e manutenção

1. Ligar a origem e verificar os serviços e a base de dados.
2. Solicitar sincronização e reintegração. `DRAINING` bloqueia novas escritas afectadas; `RECOVERING` mantém a região protegida enquanto sincroniza.
3. Tratar slots órfãos apenas após verificar que não existe subscrição local correspondente e que o slot lógico correcto está inactivo. Verificar a subscrição e os dados da origem antes de mudar a rota.
4. Reconfigurar as cópias remotas, verificar a consistência e regressar a `LOCAL` quando os critérios de recuperação são satisfeitos. A recuperação interrompida pode ser retomada pelo painel.
5. O endpoint de manutenção informa o frontend; as transferências que envolvem regiões em manutenção são bloqueadas também no Gateway. As restantes regiões continuam operacionais. O aviso desaparece quando a região volta a aceitar escritas.

## Evidência de 13/12/2026

A recuperação da América do Sul terminou com `LOCAL`, dados iguais ao snapshot, cinco réplicas regionais validadas, 30/30 réplicas verificadas no conjunto e agente ligado. Os saldos anteriores e o histórico foram confirmados na interface. O utilizador confirmou os dez critérios do ensaio de manutenção e bloqueio regional.

## Limites

A promoção automática de uma réplica sem intervenção do administrador perante falha abrupta ainda não foi validada. A replicação assíncrona não garante RPO zero. O plano global e os seis clusters partilham um único Docker host; não existe prova de tolerância a perda física do host ou de centros de dados geograficamente independentes. A instalação limpa e o reinício completo desta revisão ainda carecem de validação. Consultar o README para a matriz de testes e as restantes limitações.
