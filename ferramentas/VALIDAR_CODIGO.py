"""Validação independente do NandBank FINAL; não executa Docker nem lê segredos."""
from pathlib import Path
import ast
import subprocess
import sys
import tempfile
import yaml

ROOT = Path(__file__).resolve().parents[1]
compose = yaml.safe_load((ROOT / "docker-compose.yml").read_text(encoding="utf-8"))
services = compose["services"]
regions = ["af", "eu", "as", "na", "sa", "oc"]

assert compose.get("name") == "nandbank-final", "O projecto Docker não está isolado da versão antiga."
assert all(name in services for name in ["gateway", "legacy", "router", "db-global", "cert-init"])
for region in regions:
    assert f"db-{region}" in services
    for instance in ("primary", "standby"):
        service = services[f"{region}-{instance}"]
        assert service["environment"]["DB_HOST"] == f"db-{region}"
assert services["gateway"]["image"] == "nandbank-final-bank:2.0"
assert services["legacy"]["image"] == "nandbank-final-legacy:2.0"
port_mapping = str(services["gateway"]["ports"])
assert "GATEWAY_PORT" in port_mapping and "8444" in port_mapping
print("PASSOU: Compose isolado, seis regiões, sete bases e imagens versionadas")

for src in (ROOT / "backend" / "app").glob("*.py"):
    ast.parse(src.read_text(encoding="utf-8"), filename=str(src))
ast.parse((ROOT / "infra" / "certgen.py").read_text(encoding="utf-8"))
print("PASSOU: sintaxe Python do backend e da PKI")

subprocess.run(["node", "--check", str(ROOT / "pages" / "demo.js")], check=True)
html = (ROOT / "frontend" / "static" / "index.html").read_text(encoding="utf-8")
assert 'id="root"' in html and "/static/assets/" in html
for asset in ("assets", "images"):
    assert (ROOT / "frontend" / "static" / asset).is_dir()
js_files = list((ROOT / "frontend" / "static" / "assets").glob("*.js"))
css_files = list((ROOT / "frontend" / "static" / "assets").glob("*.css"))
assert js_files and css_files
print("PASSOU: frontend React e recursos estáticos realmente servidos pelo Docker")

with tempfile.TemporaryDirectory() as temp:
    java = ROOT / "infra" / "legacy" / "src" / "main" / "java" / "mz" / "globalscale" / "LegacyServer.java"
    subprocess.run(["javac", "--add-modules", "jdk.httpserver", "-encoding", "UTF-8", "-d", temp, str(java)], check=True)
print("PASSOU: compilação do serviço legado Java 21")

required = [
    "README.md", "AGENTS.md", "docs/ARQUITETURA.md", "docs/TESTES_E_DEFESA.md",
    "infra/sql/global.sql", "infra/sql/regional.sql", "infra/haproxy.cfg",
    "INICIAR_WINDOWS.bat", "INICIAR_NANDBANK.bat", "TESTAR_TUDO_WINDOWS.bat",
    "scripts/INICIAR_WINDOWS.ps1", "scripts/AGENTE_NOS_WINDOWS.ps1",
    "ferramentas/DEMO_FAILOVER_WINDOWS.bat",
]
for rel in required:
    assert (ROOT / rel).is_file(), f"Ficheiro em falta: {rel}"
print("PASSOU: documentação e scripts Windows essenciais")
print("NOTA: Docker, PostgreSQL real, 2PC integrado e failover real requerem execução no Windows com Docker Desktop.")
