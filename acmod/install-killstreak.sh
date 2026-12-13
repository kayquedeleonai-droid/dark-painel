#!/usr/bin/env bash
# AC BROS: mensagens de sequência de abates (killing spree, rampage, double kill, "parou a sequência").
# Só mensagens: dano, armas, pontos e regras do jogo continuam iguais ao original.
# Compila o servidor oficial 1.3.0.2 com essa mudança e o coloca como bin_unix/native_server.
# Depois confere o registro no masterserver: se for recusado, volta sozinho para o servidor original.
#
# Uso, como root na VPS:
#   bash /home/ac/painel/acmod/install-killstreak.sh            -> instala no Public (/home/ac)
#   bash /home/ac/painel/acmod/install-killstreak.sh remover    -> volta o Public ao servidor original
set -euo pipefail
ACUSER=ac
ACHOME=/home/ac
AC_REPO="https://github.com/assaultcube/AC.git"
AC_TAG="v1.3.0.2"
HERE="$(cd "$(dirname "$0")" && pwd)"

say()  { printf '\033[1;33m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m%s\033[0m\n' "$*"; }
fail() { printf '\033[1;31mERRO: %s\033[0m\n' "$*"; exit 1; }
[ "$(id -u)" = 0 ] || fail "Rode como root (ou com sudo)."

DEST="$ACHOME"; SERVICE=ac-server; NAME="Public"; ACTION=instalar
case "${1:-}" in
  ""|public) ;;
  remover|remover-public) ACTION=remover ;;
  *) fail "Opção desconhecida: $1 (use: public ou remover)" ;;
esac
[ -f "$DEST/server.sh" ] || fail "Não achei $DEST/server.sh"
LOG="$DEST/logs/console.log"

restart() {
  local uid; uid="$(id -u "$ACUSER")"
  sudo -u "$ACUSER" XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user restart "$SERVICE.service"
}
remover() {
  rm -f "$DEST/bin_unix/native_server"
  restart
}

if [ "$ACTION" = remover ]; then
  remover
  ok "Pronto: o $NAME voltou ao servidor original do AssaultCube."
  exit 0
fi

say "Instalando ferramentas de compilação"
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get install -y -q build-essential clang zlib1g-dev python3 git >/dev/null

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
say "Baixando o código oficial do AssaultCube 1.3.0.2"
git -c advice.detachedHead=false clone -q --depth 1 --branch "$AC_TAG" "$AC_REPO" "$WORK/ac"
SRC="$WORK/ac/source/src"
[ -d "$SRC" ] || fail "Não achei a pasta source/src no código baixado."

say "Aplicando as mensagens de sequência de abates"
python3 "$HERE/apply-killstreak.py" "$SRC"

say "Compilando o servidor (leva de 2 a 5 minutos)"
if ! make -C "$SRC" server -j"$(nproc)" >"$WORK/build.log" 2>&1; then
  tail -40 "$WORK/build.log"
  fail "A compilação falhou. Nada foi trocado no servidor."
fi

install -o "$ACUSER" -g "$ACUSER" -m 755 "$SRC/ac_server" "$DEST/bin_unix/native_server"
# texto das boas-vindas individuais (pode editar quando quiser; vale na próxima entrada, sem reiniciar)
if [ ! -f "$DEST/config/joinmessage.txt" ]; then
  cat > "$DEST/config/joinmessage.txt" <<'TXT'
\fMMerry Christmas \f5and \f2Happy New Year \f5from \fMFrozen Cube\f5, \f2{name}\f5!
\f4Kill streaks, flag alerts and a match summary are ON.
TXT
  chown "$ACUSER:$ACUSER" "$DEST/config/joinmessage.txt"
fi
# o systemd zera o console.log a cada início do servidor, então tudo nele é da execução nova
novo() { cat "$LOG" 2>/dev/null || true; }
restart
say "$NAME reiniciado com as mensagens de abates. Conferindo o registro no masterserver (até 2 minutos)..."

for _ in $(seq 1 24); do
  sleep 5
  if novo | grep "master server registration succeeded" >/dev/null; then
    ok "Registro no masterserver: OK. O $NAME continua na lista, com as mensagens de abates ligadas."
    exit 0
  fi
  if novo | grep -E "could not connect|registration failed|blacklisted|could not open socket" >/dev/null; then
    novo | grep -E "could not connect|registration failed|blacklisted|could not open socket" | tail -2
    say "O masterserver recusou. Voltando o $NAME para o servidor original..."
    remover
    sleep 20
    if novo | grep "master server registration succeeded" >/dev/null; then
      ok "O servidor original registrou normal. Então o problema é a versão modificada: me avise."
    else
      echo "O original também ainda não registrou: pode ser o masterserver fora do ar agora. Veja a aba Log do painel."
    fi
    exit 1
  fi
done
echo "Nenhuma resposta do masterserver em 2 minutos (nem sucesso nem erro)."
echo "O servidor ficou com as mensagens de abates. Confira na lista do jogo; se não aparecer, rode:"
echo "  bash $HERE/install-killstreak.sh remover"
