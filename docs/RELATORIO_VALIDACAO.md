# NandBank FINAL — Relatório de auditoria e validação do pacote

Data da preparação: **12 de Dezembro de 2026**.

## 1. Testes executados neste ambiente

| Verificação | Resultado | Observação |
|---|---|---|
| Validador estrutural | **37/37 PASSOU** | Estrutura, regiões, bases, imagens, porta e frontend |
| Validador independente | **PASSOU** | Compose YAML, AST Python, assets React, Java e scripts |
| Testes da demonstração Pages | **PASSOU** | Landing, acesso demo, cliente, cartões, transferências, failover e recuperação |
| Contrato do frontend servido pelo Docker | **PASSOU** | HTML, JS, CSS, React root, rotas e operações |
| Testes de contrato FastAPI | **13/13 PASSOU** | TestClient com DB/coordenador simulados; não usa PostgreSQL real |
| Testes React/Vitest | **6/6 PASSOU** | Regras, idempotência, estados 2PC e routing |
| TypeScript | **PASSOU** | `tsc --noEmit` sem erros |
| ESLint | **PASSOU COM AVISOS** | 0 erros; 6 avisos `react-refresh/only-export-components` em componentes UI partilhados |
| Compilação Java 21 | **PASSOU** | `javac` compilou `LegacyServer.java` |
| Build React de produção neste Linux | **NÃO REGERADO** | Os node_modules recebidos eram da plataforma Windows; o pacote já contém o bundle estático React compilado e executável |
| Docker Compose runtime | **NÃO EXECUTADO** | O ambiente de auditoria não tem Docker Engine |
| Integração PostgreSQL real | **NÃO EXECUTADO** | Exige Docker Desktop no Windows |
| Transferência 2PC real | **NÃO EXECUTADO** | O teste integrado está disponível em `TESTAR_TUDO_WINDOWS.bat` |
| Failover via agente Windows | **NÃO EXECUTADO** | Exige Docker Desktop e PowerShell no PC do utilizador |
| SeaweedFS real | **NÃO EXECUTADO** | Exige executar a extensão Fases 4/5 |

## 2. Alterações feitas no pacote

1. Isolado o projecto Docker como `nandbank-final`.
2. Criadas tags próprias `nandbank-final-bank:2.0` e `nandbank-final-legacy:2.0`.
3. Separada a porta Windows `8444` da porta interna `8443` e da instalação antiga.
4. Definido bind local `127.0.0.1` por defeito; acesso LAN é opt-in.
5. Reduzido `max_connections` dos PostgreSQL de 85 para 40 para controlar consumo de recursos de laboratório.
6. Actualizado o agente Windows para ler `GATEWAY_PORT` do `.env`.
7. Corrigidos wrappers antigos na pasta `ferramentas` e o caminho do validador independente.
8. Adicionado script para confiar na CA local apenas no perfil Windows actual.
9. Corrigida a tarefa de build React para sincronizar os assets compilados com `frontend/static`, que é o conteúdo realmente copiado para a imagem Docker.
10. Melhoradas as verificações CI, lint e TypeScript.
11. Removidos do pacote os segredos locais, backups privados, `.git`, `node_modules` e ficheiros de estado do agente.

## 3. O que estes testes não provam

Os testes unitários, de contrato e estruturais não provam o funcionamento conjunto dos contentores. Não provam replicação PostgreSQL intercontinental, tolerância à perda de um centro de dados, RPO zero ou failover de base de dados. A arquitectura executável continua a ter seis regiões lógicas, sete PostgreSQL e failover de aplicação sobre a mesma base regional.

## 4. Validação obrigatória no PC Windows

1. Extrair para uma pasta nova, sem substituir a versão antiga.
2. Iniciar Docker Desktop e executar `INICIAR_WINDOWS.bat`.
3. Confirmar `docker compose ps` e `https://localhost:8444`.
4. Executar `CONFIAR_CA_WINDOWS.bat` e reabrir o browser.
5. Executar `TESTAR_TUDO_WINDOWS.bat` e guardar o resultado completo.
6. Executar a extensão DFS e os seus testes.
7. Simular a falha de um `primary` pelo painel ou script e confirmar o `standby`.
8. Confirmar que os dados antigos continuam intactos na instalação `globalscale`.

**Não eliminar volumes PostgreSQL durante a validação.**
