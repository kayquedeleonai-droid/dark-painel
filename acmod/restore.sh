#!/usr/bin/env bash
# Coloca o backup da máquina antiga (feito com backup.sh) na máquina nova.
# Restaura só os servidores que já existem aqui. Para restaurar o Map Lab ou o 1VS1/2VS2/3VS3,
# instale o servidor primeiro (install-mapas.sh / install-duelo.sh) e rode este script de novo.
# Uso, como root na máquina nova, com o arquivo enviado para /root:
#   bash /home/ac/painel/acmod/restore.sh /root/cubeforge-backup.tar.gz
set -euo pipefail
ACUSER=ac
ACHOME=/home/ac
ARQ="${1:-/root/cubeforge-backup.tar.gz}"
[ "$(id -u)" = 0 ] || { echo "Rode como root."; exit 1; }
[ -f "$ARQ" ] || { echo "Não achei $ARQ. Envie o backup para a VPS primeiro."; exit 1; }
ACUID="$(id -u "$ACUSER")"
asac() { sudo -u "$ACUSER" XDG_RUNTIME_DIR="/run/user/$ACUID" "$@"; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
tar -xzf "$ARQ" -C "$WORK"
echo "Backup de $(cat "$WORK/data.txt" 2>/dev/null || echo '?')"

restore_server() {  # $1 = id, $2 = pasta, $3 = serviço
  local id="$1" dir="$2" svc="$3" src="$WORK/servidores/$1"
  [ -d "$src" ] || return 0
  if [ ! -f "$dir/server.sh" ]; then
    echo "  $id: não instalado aqui, pulando"
    return 0
  fi
  for f in maprot.cfg serverpwd.cfg serverblacklist.cfg serverparameters.cfg servervita.cfg nicknameblacklist.cfg; do
    [ -f "$src/config/$f" ] && cp -p "$src/config/$f" "$dir/config/$f"
  done
  # Linha de comando: mantém a chave nova (se já colada) e o resto vem do backup.
  # O Map Lab mantém a da instalação nova (fora da lista pública).
  if [ "$id" != mapas ] && [ -f "$src/config/servercmdline.txt" ]; then
    local key=""
    [ -f "$dir/config/servercmdline.txt" ] && key="$(grep '^-Y' "$dir/config/servercmdline.txt" | head -1 || true)"
    cp "$src/config/servercmdline.txt" "$dir/config/servercmdline.txt"
    [ -n "$key" ] && echo "$key" >> "$dir/config/servercmdline.txt"
  fi
  if [ -d "$src/servermaps" ]; then
    mkdir -p "$dir/packages/maps/servermaps"
    cp -rp "$src/servermaps/." "$dir/packages/maps/servermaps/"
  fi
  mkdir -p "$dir/packages/maps/servermaps"
  chown -R "$ACUSER:$ACUSER" "$dir/config" "$dir/packages/maps/servermaps"
  rm -f "$dir/bin_unix/native_server"   # sempre o servidor original
  asac systemctl --user restart "$svc.service" 2>/dev/null || true
  echo "  $id: restaurado"
}

echo "Servidores:"
restore_server public "$ACHOME" ac-server
restore_server pro "$ACHOME/pro" ac-pro
for id in mapas 1v1 2v2 3v3; do restore_server "$id" "$ACHOME/$id" "ac-$id"; done

echo "Painel:"
# O login do painel (config.json) fica o desta máquina, criado no instalador.
for f in ranking_links.json ranking_hidden.json; do
  if [ -f "$WORK/painel/$f" ]; then
    cp -p "$WORK/painel/$f" "$ACHOME/painel/$f"
    chown "$ACUSER:$ACUSER" "$ACHOME/painel/$f"
    echo "  $f"
  fi
done
chmod 600 "$ACHOME/painel/config.json"
# site.json: mantém o Discord do backup, mas com o IP desta máquina
if [ -f "$WORK/painel/site.json" ]; then
  NEWIP="$(hostname -I | awk '{print $1}')" python3 - "$WORK/painel/site.json" "$ACHOME/painel/site.json" <<'PY'
import json, os, sys
d = json.load(open(sys.argv[1]))
d["host"] = os.environ["NEWIP"]
json.dump(d, open(sys.argv[2], "w"))
PY
  chown "$ACUSER:$ACUSER" "$ACHOME/painel/site.json"
  echo "  site.json (endereço trocado para o IP novo)"
fi
asac systemctl --user restart ac-painel.service 2>/dev/null || true
printf '\n\033[1;32mPronto.\033[0m O login do painel continua o que você criou no instalador.\n'
echo "Agora cole uma chave NOVA em cada servidor no painel (Configurações)."
