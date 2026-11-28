#!/usr/bin/env bash
# Troca o usuário (opcional) e a senha do painel. Vale na hora, sem reiniciar,
# e libera qualquer bloqueio por tentativas erradas.
# Uso, como root na VPS:  bash /home/ac/painel/trocar-senha.sh
set -euo pipefail
CFG="$(dirname "$(readlink -f "$0")")/config.json"
[ -f "$CFG" ] || { echo "Não achei $CFG"; exit 1; }
OWNER="$(stat -c %U "$CFG")"
sudo -u "$OWNER" CFG="$CFG" python3 - <<'PY'
import getpass, json, os
from werkzeug.security import generate_password_hash
p = os.environ["CFG"]
c = json.load(open(p))
print("Usuário atual do painel:", c["username"])
with open("/dev/tty") as tty:
    print("Novo nome de usuário (Enter para manter " + c["username"] + "): ", end="", flush=True)
    u = tty.readline().strip()
if u:
    c["username"] = u
while True:
    a = getpass.getpass("Nova senha (mínimo 10 caracteres, não aparece na tela): ")
    b = getpass.getpass("Repita a senha: ")
    if len(a) < 10:
        print("Senha muito curta.")
    elif a != b:
        print("As senhas não conferem.")
    else:
        break
c["password_hash"] = generate_password_hash(a)
tmp = p + ".tmp"
with open(tmp, "w") as f:
    json.dump(c, f)
os.chmod(tmp, 0o600)
os.replace(tmp, p)
print("Senha trocada. Já pode entrar no painel com o usuário", c["username"])
PY
