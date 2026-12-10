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
if [ -f .env ] && ! grep -q '^ELEVENLABS_API_KEY=.\+' .env; then
  echo "== voz no ElevenLabs"
  read -r -p "Cole a chave da API do ElevenLabs (ou só Enter pra continuar com a voz do Google): " ELK </dev/tty || ELK=""
  ELK=$(echo "$ELK" | tr -d '[:space:]')
  if [ -n "$ELK" ]; then
    sed -i '/^ELEVENLABS_API_KEY=/d;/^ELEVEN_MODELO=/d;/^ELEVEN_ACELERAR=/d' .env
    printf '\nELEVENLABS_API_KEY=%s\nELEVEN_MODELO=eleven_v3\nELEVEN_ACELERAR=1\n' "$ELK" >> .env
    echo "   chave do ElevenLabs salva"
  fi
fi
echo "== abrindo a porta do Estúdio ao vivo (8080)"
command -v ufw >/dev/null && ufw allow 8080/tcp >/dev/null 2>&1 || true
echo "== agenda: 2 vídeos por canal por dia (4h e 12h)"
( { crontab -l 2>/dev/null || true; } | { grep -v desmontei || true; } ; \
  echo "0 4 * * * cd $PASTA && bash pipeline/rodar-todos.sh  # desmontei: rodada da manhã"; \
  echo "0 12 * * * cd $PASTA && bash pipeline/rodar-todos.sh  # desmontei: rodada da tarde"; \
  echo "0 3 * * 1 cd $PASTA && node pipeline/semanal.mjs >> logs/semanal.log 2>&1  # desmontei: termômetro"; \
  echo "20 3 * * * cd $PASTA && node pipeline/renovar-tokens.mjs >> logs/tokens.log 2>&1  # desmontei: tokens do Instagram" ) | crontab -
sed "s#__PASTA__#$PASTA#g" deploy/desmontei-bot.service > /etc/systemd/system/desmontei-bot.service
systemctl daemon-reload
if grep -q '^TELEGRAM_BOT_TOKEN=.\+' .env 2>/dev/null; then
  systemctl enable desmontei-bot >/dev/null 2>&1 || true
  systemctl restart desmontei-bot
  CHAVE=""
  for i in $(seq 1 15); do
    sleep 1
    CHAVE=$( { grep '^PAINEL_CHAVE=' .env || true; } | cut -d= -f2)
    [ -n "$CHAVE" ] && break
  done
  IP=$( { curl -fsS --max-time 8 https://api.ipify.org || hostname -I | awk '{print $1}'; } 2>/dev/null || true)
  echo
  if systemctl is-active --quiet desmontei-bot; then echo "== robô do Telegram: LIGADO"; else
    echo "== ATENÇÃO: o robô do Telegram não subiu. Últimas linhas:"; journalctl -u desmontei-bot -n 25 --no-pager || true; fi
  if [ -n "$CHAVE" ]; then echo "Pronto! Estúdio ao vivo:  http://$IP:8080/?k=$CHAVE"
  else echo "Pronto! (o link do Estúdio chega no Telegram quando o robô ligar: mande /painel)"; fi
  echo "(a qualquer hora mande /painel no Telegram)"
else
  echo
  echo "Pronto. Agora rode o configurador:  bash $PASTA/deploy/configurar-chaves.sh"
fi
echo "== agenda gravada:"; crontab -l | grep desmontei | sed 's/^/   /'
rm -rf "$TMP"
