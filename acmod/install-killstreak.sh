#!/usr/bin/env bash
# Frozen Cube / AC BROS: mensagens no chat (sequência de abates, avisos de bandeira, resumo da partida
# e boas-vindas individuais). Só mensagens: dano, armas, pontos e regras continuam iguais ao original.
# Compila o servidor oficial 1.3.0.2 com essa mudança uma vez e o coloca como bin_unix/native_server
# em cada servidor escolhido. Depois confere o registro no masterserver: o servidor que for recusado
# volta sozinho para o original.
#
# Uso, como root na VPS:
#   bash /home/ac/painel/acmod/install-killstreak.sh                 -> Public (/home/ac)
#   bash /home/ac/painel/acmod/install-killstreak.sh 2v2             -> 2v2 (também 1v1, 3v3)
#   bash /home/ac/painel/acmod/install-killstreak.sh todos           -> todos os servidores desta máquina
#   bash /home/ac/painel/acmod/install-killstreak.sh remover         -> volta o Public ao original
#   bash /home/ac/painel/acmod/install-killstreak.sh remover-2v2     -> (também remover-1v1, remover-3v3, remover-todos)
set -euo pipefail
ACUSER=ac
ACHOME=/home/ac
AC_REPO="https://github.com/assaultcube/AC.git"
AC_TAG="v1.3.0.2"
HERE="$(cd "$(dirname "$0")" && pwd)"

say()  { printf '\033[1;33m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m%s\033[0m\n' "$*"; }
warn() { printf '\033[1;31m%s\033[0m\n' "$*"; }
fail() { printf '\033[1;31mERRO: %s\033[0m\n' "$*"; exit 1; }
[ "$(id -u)" = 0 ] || fail "Rode como root (ou com sudo)."

# id -> pasta e serviço
dest_of()    { [ "$1" = public ] && echo "$ACHOME" || echo "$ACHOME/$1"; }
service_of() { [ "$1" = public ] && echo ac-server || echo "ac-$1"; }
name_of()    { case "$1" in public) echo Public ;; *) echo "$1" | tr a-z A-Z ;; esac; }
existe()     { [ -f "$(dest_of "$1")/server.sh" ]; }

ACTION=instalar; ALVO=public
case "${1:-}" in
  ""|public) ;;
  1v1|2v2|3v3|todos) ALVO="$1" ;;
  remover|remover-public) ACTION=remover ;;
  remover-1v1|remover-2v2|remover-3v3|remover-todos) ACTION=remover; ALVO="${1#remover-}" ;;
  *) fail "Opção desconhecida: $1 (use: public, 1v1, 2v2, 3v3, todos, ou remover-...)" ;;
esac

IDS=()
if [ "$ALVO" = todos ]; then
  for id in public 1v1 2v2 3v3; do existe "$id" && IDS+=("$id"); done
else
  existe "$ALVO" || fail "O servidor $(name_of "$ALVO") não está instalado nesta máquina ($(dest_of "$ALVO")/server.sh não existe)."
  IDS=("$ALVO")
fi
[ "${#IDS[@]}" -gt 0 ] || fail "Nenhum servidor encontrado nesta máquina."

restart() {
  local uid; uid="$(id -u "$ACUSER")"
  sudo -u "$ACUSER" XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user reset-failed "$(service_of "$1").service" 2>/dev/null || true
  sudo -u "$ACUSER" XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user restart "$(service_of "$1").service"
}
remover() {
  rm -f "$(dest_of "$1")/bin_unix/native_server"
  restart "$1"
}

if [ "$ACTION" = remover ]; then
  for id in "${IDS[@]}"; do
    remover "$id"
    ok "Pronto: o $(name_of "$id") voltou ao servidor original do AssaultCube."
  done
  exit 0
fi

say "Servidores: ${IDS[*]}"
say "Instalando ferramentas de compilação"
apt-get update -q >/dev/null
DEBIAN_FRONTEND=noninteractive apt-get install -y -q build-essential clang zlib1g-dev python3 git >/dev/null

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
say "Baixando o código oficial do AssaultCube 1.3.0.2"
git -c advice.detachedHead=false clone -q --depth 1 --branch "$AC_TAG" "$AC_REPO" "$WORK/ac"
SRC="$WORK/ac/source/src"
[ -d "$SRC" ] || fail "Não achei a pasta source/src no código baixado."

say "Aplicando as mensagens"
python3 "$HERE/apply-killstreak.py" "$SRC"

say "Compilando o servidor (leva de 2 a 5 minutos)"
if ! make -C "$SRC" server -j"$(nproc)" >"$WORK/build.log" 2>&1; then
  tail -40 "$WORK/build.log"
  fail "A compilação falhou. Nada foi trocado nos servidores."
fi

# texto das boas-vindas individuais (pode editar quando quiser; vale na próxima entrada, sem reiniciar)
JM_ANTIGO='\fMMerry Christmas \f5and \f2Happy New Year \f5from \fMFrozen Cube\f5, \f2{name}\f5!
\f4Kill streaks, flag alerts and a match summary are ON.'
JM_PADRAO='\fMMerry Christmas \f5and \f2Happy New Year \f5from \fMFrozen Cube\f5, \f2{name}\f5!
?ranked \f5You are \f2#{rank} \f5of {total} \f4| \f0K {kills} \f3D {deaths} \f2K/D {kd} \f4| \f1{played} played
?new \f4Play {togo} more minutes to enter the ranking.
\f4Kill streaks, flag alerts and a match summary are ON.'

# instala e reinicia todos, depois confere cada um
for id in "${IDS[@]}"; do
  DEST="$(dest_of "$id")"
  install -o "$ACUSER" -g "$ACUSER" -m 755 "$SRC/ac_server" "$DEST/bin_unix/native_server"
  # texto das boas-vindas individuais (pode editar quando quiser; vale na próxima entrada, sem reiniciar)
  mkdir -p "$DEST/config"
  JM="$DEST/config/joinmessage.txt"
  # texto antigo, sem rank: troca pelo novo (texto editado à mão fica como está)
  if [ -f "$JM" ] && [ "$(md5sum < "$JM" | cut -c1-32)" = "$(printf '%s\n' "$JM_ANTIGO" | md5sum | cut -c1-32)" ]; then rm -f "$JM"; fi
  if [ ! -f "$JM" ]; then
    printf '%s\n' "$JM_PADRAO" > "$JM"
    chown "$ACUSER:$ACUSER" "$JM"
  fi
  restart "$id"
  say "$(name_of "$id") reiniciado com as mensagens."
done

say "Conferindo o registro no masterserver de cada servidor (até 2 minutos)..."
# o systemd zera o console.log a cada início do servidor, então tudo nele é da execução nova
log_of() { cat "$(dest_of "$1")/logs/console.log" 2>/dev/null || true; }
PEND=("${IDS[@]}"); FALHOU=0
for _ in $(seq 1 24); do
  [ "${#PEND[@]}" -eq 0 ] && break
  sleep 5
  RESTO=()
  for id in "${PEND[@]}"; do
    if log_of "$id" | grep "master server registration succeeded" >/dev/null; then
      ok "$(name_of "$id"): registro no masterserver OK, mensagens ligadas."
    elif log_of "$id" | grep -E "could not connect|registration failed|blacklisted|could not open socket" >/dev/null; then
      log_of "$id" | grep -E "could not connect|registration failed|blacklisted|could not open socket" | tail -2
      warn "$(name_of "$id"): o masterserver recusou. Voltando para o servidor original..."
      remover "$id"; FALHOU=1
    else
      RESTO+=("$id")
    fi
  done
  PEND=("${RESTO[@]+"${RESTO[@]}"}")
done
for id in "${PEND[@]+"${PEND[@]}"}"; do
  echo "$(name_of "$id"): nenhuma resposta do masterserver em 2 minutos. Ficou com as mensagens; confira na lista do jogo."
  echo "  Para voltar ao original: bash $HERE/install-killstreak.sh remover-$id"
done
[ "$FALHOU" = 0 ] || { warn "Algum servidor voltou ao original. Me mande um print desta tela."; exit 1; }
