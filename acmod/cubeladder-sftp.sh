#!/usr/bin/env bash
# Acesso só de leitura aos logs dos servidores para o cubeLadder, por SFTP com chave.
# Cria o usuário "cubeladder", que só enxerga /logs/<servidor> (cópias só de leitura das pastas
# de log), não tem shell, não tem senha e não consegue mudar nada.
#
# Uso, como root na VPS:
#   bash /home/ac/painel/acmod/cubeladder-sftp.sh "ssh-ed25519 AAAA... pola"   -> cria/atualiza com a chave
#   bash /home/ac/painel/acmod/cubeladder-sftp.sh remover                      -> tira o acesso
set -euo pipefail
U=cubeladder
ROOT=/srv/cubeladder
ACHOME=/home/ac
KEYDIR=/etc/ssh/authorized_keys
CONF=/etc/ssh/sshd_config
MARK_INI="# >>> cubeladder (acesso só de leitura aos logs)"
MARK_FIM="# <<< cubeladder"

ok()   { printf '\033[1;32m%s\033[0m\n' "$*"; }
say()  { printf '\033[1;33m==> %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31mERRO: %s\033[0m\n' "$*"; exit 1; }
[ "$(id -u)" = 0 ] || fail "Rode como root."
[ -n "${1:-}" ] || fail 'Passe a chave pública do cubeLadder entre aspas: bash cubeladder-sftp.sh "ssh-ed25519 AAAA..."'

sshd_reload() { sshd -t || fail "Configuração do SSH inválida; nada foi recarregado."; systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true; }
tirar_bloco() { sed -i "/^$MARK_INI\$/,/^$MARK_FIM\$/d" "$CONF"; }

if [ "$1" = remover ]; then
  for d in "$ROOT"/logs/*; do [ -d "$d" ] && { umount "$d" 2>/dev/null || true; rmdir "$d" 2>/dev/null || true; }; done
  sed -i "\# $ROOT/logs/#d" /etc/fstab
  tirar_bloco; rm -f "$KEYDIR/$U"; sshd_reload
  id "$U" >/dev/null 2>&1 && userdel "$U"
  ok "Acesso do cubeLadder removido."
  exit 0
fi

KEY="$1"
case "$KEY" in ssh-ed25519\ *|ssh-rsa\ *|ecdsa-sha2-*\ *) ;; *) fail "Isso não parece uma chave pública SSH (deve começar com ssh-ed25519, ssh-rsa ou ecdsa-sha2)." ;; esac

say "Criando o usuário $U (sem shell e sem senha)"
id "$U" >/dev/null 2>&1 || useradd --system --no-create-home --home-dir / --shell /usr/sbin/nologin "$U"
passwd -l "$U" >/dev/null 2>&1 || true

say "Montando as pastas de log, só de leitura, em $ROOT/logs"
mkdir -p "$ROOT/logs"
chown root:root "$ROOT" "$ROOT/logs"; chmod 755 "$ROOT" "$ROOT/logs"
for id in public 1v1 2v2 3v3; do
  if [ "$id" = public ]; then src="$ACHOME/logs"; else src="$ACHOME/$id/logs"; fi
  [ -d "$src" ] || continue
  dst="$ROOT/logs/$id"
  mkdir -p "$dst"
  # o usuário precisa conseguir entrar na pasta e ler os arquivos (que já são legíveis por todos)
  chmod o+rx "$src"
  grep -q " $dst " /etc/fstab || echo "$src $dst none bind,ro 0 0" >> /etc/fstab
  systemctl daemon-reload 2>/dev/null || true
  mountpoint -q "$dst" || mount "$dst"
  echo "   $id: $src -> /logs/$id"
done

say "Colocando a chave e configurando o SSH"
mkdir -p "$KEYDIR"; chmod 755 "$KEYDIR"
printf '%s\n' "$KEY" > "$KEYDIR/$U"; chown root:root "$KEYDIR/$U"; chmod 644 "$KEYDIR/$U"
tirar_bloco
cat >> "$CONF" <<EOF
$MARK_INI
Match User $U
    ChrootDirectory $ROOT
    ForceCommand internal-sftp -R
    AuthorizedKeysFile $KEYDIR/%u
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    AllowTcpForwarding no
    AllowAgentForwarding no
    X11Forwarding no
    PermitTTY no
$MARK_FIM
EOF
sshd_reload

IP="$(curl -fsS4 --max-time 5 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
ok "Pronto. O cubeLadder entra com:  sftp $U@$IP   (porta 22, só a chave dele, só leitura)"
echo "Pastas que ele vê:"; ls -1 "$ROOT/logs" | sed 's#^#   /logs/#'
