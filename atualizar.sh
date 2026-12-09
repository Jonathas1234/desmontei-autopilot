#!/usr/bin/env bash
# Atualiza o piloto automático na VPS sem perder nada (chaves, vídeos, roteiros, logs).
# Na VPS:  curl -fsSL https://raw.githubusercontent.com/jonathas1234/desmontei-autopilot/main/atualizar.sh | bash
set -euo pipefail
PASTA=/root/desmontei-autopilot
[ -d "$PASTA" ] || { echo "Não achei $PASTA. A instalação terminou?"; exit 1; }
command -v rsync >/dev/null || apt-get install -y rsync unzip >/dev/null
TMP=$(mktemp -d)
echo "== baixando a versão nova"
curl -fsSL -o "$TMP/p.zip" https://raw.githubusercontent.com/jonathas1234/desmontei-autopilot/main/desmontei-autopilot.zip
unzip -q -o "$TMP/p.zip" -d "$TMP"
NOVO="$TMP/desmontei-autopilot"
MUDOU_PACOTE=0
cmp -s "$NOVO/package.json" "$PASTA/package.json" || MUDOU_PACOTE=1
echo "== copiando (mantém .env, data, out, logs, roteiros, áudios e objetos 3D criados)"
rsync -a \
  --exclude '.env' --exclude 'data/' --exclude 'out/' --exclude 'logs/' --exclude 'node_modules/' --exclude '.venv/' \
  --exclude 'public/audio/' --exclude 'src/3d/extras3d.tsx' --exclude 'roteiros/*-[0-9][0-9][0-9]*' \
  "$NOVO/" "$PASTA/"
cd "$PASTA"
if [ "$MUDOU_PACOTE" = 1 ]; then echo "== dependências novas"; npm install --no-audit --no-fund; fi
echo "== abrindo a porta do Estúdio ao vivo (8080)"
command -v ufw >/dev/null && ufw allow 8080/tcp >/dev/null 2>&1 || true
sed "s#__PASTA__#$PASTA#g" deploy/desmontei-bot.service > /etc/systemd/system/desmontei-bot.service
systemctl daemon-reload
if grep -q '^TELEGRAM_BOT_TOKEN=.\+' .env 2>/dev/null; then
  systemctl enable desmontei-bot >/dev/null 2>&1 || true
  systemctl restart desmontei-bot
  sleep 4
  CHAVE=$(grep '^PAINEL_CHAVE=' .env | cut -d= -f2)
  IP=$(curl -fsS https://api.ipify.org || hostname -I | awk '{print $1}')
  echo
  echo "Pronto! Estúdio ao vivo:  http://$IP:8080/?k=$CHAVE"
  echo "(o bot também mandou esse link no seu Telegram; a qualquer hora mande /painel)"
else
  echo
  echo "Pronto. Agora rode o configurador:  bash $PASTA/deploy/configurar-chaves.sh"
fi
rm -rf "$TMP"
