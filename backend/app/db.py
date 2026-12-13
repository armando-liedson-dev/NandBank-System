from __future__ import annotations
import os
import psycopg
from psycopg.rows import dict_row

def connect(db_host=None, dbname=None, autocommit=True, *, connect_timeout=6, options=None):
    host = db_host or os.getenv('DB_HOST','db-global')
    database = dbname or os.getenv('POSTGRES_DB','globalscale')
    return psycopg.connect(
        host=host, port=5432,
        dbname=database,
        user=os.getenv('POSTGRES_USER','globalscale'),
        password=os.environ['PG_PASSWORD'],
        sslmode='verify-full',sslrootcert='/certs/ca.crt',
        connect_timeout=connect_timeout,autocommit=autocommit,row_factory=dict_row,
        **({"options": options} if options else {}))

def one(query, args=(),db_host=None,dbname=None):
    with connect(db_host,dbname) as c:
        return c.execute(query,args).fetchone()

def all_rows(query,args=(),db_host=None,dbname=None):
    with connect(db_host,dbname) as c:
        return c.execute(query,args).fetchall()
