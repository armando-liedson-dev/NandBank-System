"""Bootstrap de replicacao logica intercontinental para o laboratorio NandBank.

Cada cluster PostgreSQL regional aloja a sua BD primaria (globalscale) e cinco BDs
remotas (nandbank_<regiao>). Isto usa 6 instancias PostgreSQL e 36 databases,
em vez de 36 processos PostgreSQL.
"""
from __future__ import annotations
import os, time, logging
from pathlib import Path
import psycopg
from psycopg import sql
from psycopg.conninfo import make_conninfo

LOG=logging.getLogger("nandbank.replication")
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
REGIONS=("af","eu","as","na","sa","oc")
PASSWORD=os.environ["PG_PASSWORD"]
REPL_PASSWORD=os.environ["REPLICATION_PASSWORD"]
USER=os.getenv("POSTGRES_USER","globalscale")
CA="/certs/ca.crt"
SCHEMA=Path("/app/regional.sql").read_text(encoding="utf-8")

def conn(host, db="globalscale", user=USER, password=PASSWORD, autocommit=True):
    return psycopg.connect(host=host,port=5432,dbname=db,user=user,password=password,
        sslmode="verify-full",sslrootcert=CA,connect_timeout=8,autocommit=autocommit)

def wait_ready():
    deadline=time.time()+240
    pending=set(REGIONS)
    while pending and time.time()<deadline:
        for code in list(pending):
            try:
                with conn("db-"+code) as c: c.execute("SELECT 1")
                pending.remove(code)
            except Exception: pass
        if pending: time.sleep(3)
    if pending: raise RuntimeError("Bases regionais indisponiveis: "+",".join(sorted(pending)))

def ensure_role_and_publication(code):
    host="db-"+code
    with conn(host,"postgres") as c:
        found=c.execute("SELECT 1 FROM pg_roles WHERE rolname='nandbank_repl'").fetchone()
        if not found:
            c.execute(sql.SQL("CREATE ROLE nandbank_repl WITH LOGIN REPLICATION PASSWORD {}").format(sql.Literal(REPL_PASSWORD)))
        else:
            c.execute(sql.SQL("ALTER ROLE nandbank_repl WITH LOGIN REPLICATION PASSWORD {}").format(sql.Literal(REPL_PASSWORD)))
    with conn(host) as c:
        c.execute(SCHEMA)
        c.execute("GRANT CONNECT ON DATABASE globalscale TO nandbank_repl")
        c.execute("GRANT USAGE ON SCHEMA public TO nandbank_repl")
        c.execute("GRANT SELECT ON ALL TABLES IN SCHEMA public TO nandbank_repl")
        c.execute("ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO nandbank_repl")
        pub=c.execute("SELECT 1 FROM pg_publication WHERE pubname='nandbank_pub'").fetchone()
        if not pub:
            c.execute("CREATE PUBLICATION nandbank_pub FOR ALL TABLES")

def ensure_database(host_code, dbname):
    host="db-"+host_code
    with conn(host,"postgres") as c:
        exists=c.execute("SELECT 1 FROM pg_database WHERE datname=%s",(dbname,)).fetchone()
        if not exists:
            c.execute(sql.SQL("CREATE DATABASE {} OWNER {}").format(sql.Identifier(dbname),sql.Identifier(USER)))
    with conn(host,dbname) as c:
        c.execute(SCHEMA)
        c.execute("GRANT CONNECT ON DATABASE "+'"'+dbname.replace('"','""')+'"'+" TO nandbank_repl")
        c.execute("GRANT USAGE ON SCHEMA public TO nandbank_repl")
        c.execute("GRANT SELECT ON ALL TABLES IN SCHEMA public TO nandbank_repl")
        c.execute("ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO nandbank_repl")

def subscription_name(source,target):
    return f"sub_{source}_{target}"

def ensure_subscription(source,target):
    if source==target: return
    target_db=f"nandbank_{source}"
    with conn("db-"+target,target_db) as c:
        name=subscription_name(source,target)
        found=c.execute("SELECT subenabled FROM pg_subscription WHERE subname=%s",(name,)).fetchone()
        if found:
            # Uma subscricao desactivada pode representar a replica que foi promovida.
            # Nunca a reactivar automaticamente durante um restart do projecto.
            return
        conninfo=make_conninfo(host="db-"+source,port=5432,dbname="globalscale",
            user="nandbank_repl",password=REPL_PASSWORD,sslmode="verify-full",sslrootcert=CA,
            connect_timeout=8)
        c.execute(sql.SQL("CREATE SUBSCRIPTION {} CONNECTION {} PUBLICATION nandbank_pub WITH (copy_data=true, enabled=true, two_phase=true, create_slot=true)").format(
            sql.Identifier(name),sql.Literal(conninfo)))
        LOG.info("Subscricao %s criada: db-%s -> db-%s/%s",name,source,target,target_db)

def wait_sync(timeout=900):
    deadline=time.time()+timeout
    while time.time()<deadline:
        pending=[]
        for source in REGIONS:
            for target in REGIONS:
                if source==target: continue
                dbname=f"nandbank_{source}"
                try:
                    with conn("db-"+target,dbname) as c:
                        row=c.execute("""SELECT count(*) AS pending
                          FROM pg_subscription_rel r JOIN pg_subscription s ON s.oid=r.srsubid
                          WHERE s.subname=%s AND r.srsubstate<>'r'""",(subscription_name(source,target),)).fetchone()
                        sub=c.execute("SELECT subenabled,subtwophasestate FROM pg_subscription WHERE subname=%s",(subscription_name(source,target),)).fetchone()
                        # Subscricoes desactivadas sao intencionais quando a copia
                        # foi promovida a lider; nao devem bloquear o bootstrap.
                        if not sub or (sub[0] and (sub[1]!='e' or row[0]>0)):
                            pending.append(f"{source}->{target}")
                except Exception:
                    pending.append(f"{source}->{target}")
        if not pending:
            LOG.info("As 30 subscricoes intercontinentais estao sincronizadas.")
            return
        LOG.info("A aguardar sincronizacao (%d/30 pendentes)",len(pending))
        time.sleep(5)
    raise TimeoutError("Replicacao inicial excedeu o tempo; pendentes: "+", ".join(pending[:20]))

def main():
    LOG.info("A validar seis clusters PostgreSQL...")
    wait_ready()
    for code in REGIONS:
        ensure_role_and_publication(code)
    for source in REGIONS:
        for target in REGIONS:
            if source==target: continue
            ensure_database(target,f"nandbank_{source}")
    for source in REGIONS:
        for target in REGIONS:
            if source==target: continue
            ensure_subscription(source,target)
    wait_sync()
    LOG.info("Bootstrap concluido: 6 primarias regionais + 30 copias logicas remotas.")
if __name__=="__main__":
    main()
