#!/usr/bin/env bash
# Junta num arquivo só tudo o que importa dos servidores e do painel, para levar para outra máquina.
# Não inclui as chaves dos servidores (-Y): na máquina nova, cada servidor recebe uma chave nova.
# Uso, como root na máquina antiga:
#   bash /home/ac/painel/acmod/backup.sh
# Gera /root/cubeforge-backup.tar.gz
set -euo pipefail
ACHOME=/home/ac
OUT=/root/cubeforge-backup.tar.gz
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
[ "$(id -u)" = 0 ] || { echo "Rode como root."; exit 1; }

copy_server() {  # $1 = id, $2 = pasta
  local id="$1" dir="$2" dst="$WORK/servidores/$1"
  [ -f "$dir/server.sh" ] || return 0
  mkdir -p "$dst/config"
  for f in maprot.cfg serverpwd.cfg serverblacklist.cfg serverparameters.cfg servervita.cfg nicknameblacklist.cfg; do
    [ -f "$dir/config/$f" ] && cp -p "$dir/config/$f" "$dst/config/"
  done
  # linha de comando sem a chave do servidor
  [ -f "$dir/config/servercmdline.txt" ] && grep -v '^-Y' "$dir/config/servercmdline.txt" > "$dst/config/servercmdline.txt"
  if [ -d "$dir/packages/maps/servermaps" ]; then
    mkdir -p "$dst/servermaps"
    cp -rp "$dir/packages/maps/servermaps/." "$dst/servermaps/"
  fi
  echo "  $id: ok"
}

echo "Copiando os servidores:"
copy_server public "$ACHOME"
for id in pro mapas 1v1 2v2 3v3; do copy_server "$id" "$ACHOME/$id"; done

echo "Copiando o painel (login, site, ranking):"
mkdir -p "$WORK/painel"
for f in config.json site.json ranking_links.json ranking_hidden.json; do
  [ -f "$ACHOME/painel/$f" ] && cp -p "$ACHOME/painel/$f" "$WORK/painel/" && echo "  $f"
done

date '+%Y-%m-%d %H:%M' > "$WORK/data.txt"
tar -czf "$OUT" -C "$WORK" .
chmod 600 "$OUT"
printf '\n\033[1;32mBackup pronto: %s (%s)\033[0m\n' "$OUT" "$(du -h "$OUT" | cut -f1)"
echo "Para baixar no PC, no PowerShell do PC (não na VPS):"
echo "  scp root@$(hostname -I | awk '{print $1}'):$OUT \$env:USERPROFILE\\Desktop\\"
