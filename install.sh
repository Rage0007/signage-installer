#!/usr/bin/env bash
# Signage — etkileşimli kurulum ve güncelleme betiği
#
# Kullanım (sunucuda, root olarak):
#   curl -fsSL https://raw.githubusercontent.com/Rage0007/signage-installer/main/install.sh | sudo bash
#
# Betik soruları terminalden (/dev/tty) okur, bu yüzden "curl | bash" ile çalışır.
# Aynı komut tekrar çalıştırıldığında kurulu sistemi algılar ve güncelleme menüsü açar.
#
# Ortam değişkenleri (isteğe bağlı):
#   SIGNAGE_REPO    Uygulama deposu        (varsayılan: Rage0007/signage)
#   SIGNAGE_BRANCH  Dal                    (varsayılan: main)
#   SIGNAGE_BASE    Kurulum kök dizini     (varsayılan: /srv/signage)

set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive

REPO="${SIGNAGE_REPO:-Rage0007/signage}"
BRANCH="${SIGNAGE_BRANCH:-main}"
BASE="${SIGNAGE_BASE:-/srv/signage}"
APP="$BASE/app"
ENV_FILE="$BASE/.env"
CONF_FILE="$BASE/installer.conf"
SECRETS="$BASE/secrets"
APK_DIR="$BASE/apk"
CONTAINER=signage
CONTAINER_UID=1000   # imajdaki "node" kullanıcısı; veri dizini ona ait olmalı

# ---------------------------------------------------------------- görünüm --
if [ -t 1 ]; then
  B=$'\e[1m'; D=$'\e[2m'; R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
else
  B=; D=; R=; G=; Y=; C=; N=
fi
STEP=0
step()  { STEP=$((STEP + 1)); printf '\n%s━━ %d. %s%s\n' "$C$B" "$STEP" "$1" "$N"; }
info()  { printf '   %s\n' "$*"; }
ok()    { printf '   %s✓%s %s\n' "$G" "$N" "$*"; }
warn()  { printf '   %s!%s %s\n' "$Y" "$N" "$*"; }
die()   { printf '\n%s✗ %s%s\n' "$R$B" "$*" "$N" >&2; exit 1; }
trap 'die "Beklenmeyen hata (satır $LINENO). Kurulum yarıda kaldı; sorunu giderip betiği yeniden çalıştırabilirsiniz."' ERR

# ------------------------------------------------------------ soru sorma --
[ -r /dev/tty ] || die "Etkileşimli terminal bulunamadı. Betiği bir SSH/konsol oturumunda çalıştırın."
exec 3</dev/tty

# ask "Soru" "varsayılan" → REPLY
ask() {
  local q="$1" def="${2-}"
  if [ -n "$def" ]; then printf '   %s?%s %s %s[%s]%s: ' "$B" "$N" "$q" "$D" "$def" "$N"
  else printf '   %s?%s %s: ' "$B" "$N" "$q"; fi
  IFS= read -r REPLY <&3 || die "Girdi okunamadı."
  [ -n "$REPLY" ] || REPLY="$def"
}
# ask_secret "Soru" → REPLY (ekrana yazılmaz)
ask_secret() {
  printf '   %s?%s %s: ' "$B" "$N" "$1"
  IFS= read -rs REPLY <&3 || die "Girdi okunamadı."
  printf '\n'
}
# confirm "Soru" E|H → 0 (evet) / 1 (hayır)
confirm() {
  local def="${2:-E}" hint
  [ "$def" = E ] && hint="E/h" || hint="e/H"
  while :; do
    printf '   %s?%s %s %s[%s]%s: ' "$B" "$N" "$1" "$D" "$hint" "$N"
    IFS= read -r REPLY <&3 || die "Girdi okunamadı."
    REPLY="${REPLY:-$def}"
    case "${REPLY,,}" in
      e|evet|y|yes) return 0 ;;
      h|hayır|hayir|n|no) return 1 ;;
    esac
  done
}
# choose "Başlık" seçenek1 seçenek2 … → REPLY = seçilen numara (1'den başlar)
choose() {
  local title="$1"; shift
  local i=1
  printf '   %s\n' "$title"
  for o in "$@"; do printf '     %s%d)%s %s\n' "$B" "$i" "$N" "$o"; i=$((i + 1)); done
  while :; do
    ask "Seçiminiz" "1"
    if [[ "$REPLY" =~ ^[0-9]+$ ]] && [ "$REPLY" -ge 1 ] && [ "$REPLY" -le $# ]; then return; fi
    warn "1 ile $# arasında bir numara girin."
  done
}

# ---------------------------------------------------------------- yardımcılar --
need_root() {
  [ "$(id -u)" -eq 0 ] || die "Bu betik root yetkisiyle çalışmalı. Komutu 'sudo bash' ile çalıştırın."
}

# .env dosyasından değer okur: env_get ANAHTAR [varsayılan]
env_get() {
  local v=""
  [ -f "$ENV_FILE" ] && v="$(sed -n "s/^$1=//p" "$ENV_FILE" | tail -1)"
  printf '%s' "${v:-${2-}}"
}

conf_get() {
  local v=""
  [ -f "$CONF_FILE" ] && v="$(sed -n "s/^$1=//p" "$CONF_FILE" | tail -1)"
  printf '%s' "${v:-${2-}}"
}

http_url() { # http_url adres port
  if [ "$2" = 80 ]; then printf 'http://%s' "$1"; else printf 'http://%s:%s' "$1" "$2"; fi
}

valid_ipv4() {
  local ip="$1" IFS=.
  [[ "$ip" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  for o in $ip; do [ "$o" -le 255 ] || return 1; done
}

# deploy.sh 'signage' kullanıcısıyla çalışır: kök dizin, ayarlar ve uygulama ona ait olmalı.
fix_owner() {
  id signage >/dev/null 2>&1 || return 0
  chown signage:signage "$BASE"
  local f; for f in "$ENV_FILE" "$CONF_FILE"; do [ ! -f "$f" ] || chown signage:signage "$f"; done
  [ ! -d "$APP" ] || chown -R signage:signage "$APP"
}

have_systemd() { [ -d /run/systemd/system ]; }

free_gb() { df -Pk "$1" 2>/dev/null | awk 'NR==2 {printf "%d", $4 / 1048576}'; }

# ------------------------------------------------------------ ön kontroller --
preflight() {
  step "Sistem kontrolü"
  need_root
  [ -f /etc/os-release ] || die "İşletim sistemi tanınamadı."
  # shellcheck disable=SC1091
  . /etc/os-release
  case "${ID:-}:${ID_LIKE:-}" in
    debian:*|ubuntu:*|*:*debian*) ok "İşletim sistemi: ${PRETTY_NAME:-$ID}" ;;
    *) warn "Bu betik Debian/Ubuntu için hazırlandı (${PRETTY_NAME:-bilinmiyor})."
       confirm "Yine de devam edilsin mi?" H || exit 1 ;;
  esac
  case "$(uname -m)" in
    x86_64|aarch64) ok "Mimari: $(uname -m)" ;;
    *) die "Desteklenmeyen mimari: $(uname -m) (x86_64 veya aarch64 gerekir)." ;;
  esac
  local mem
  mem=$(awk '/MemTotal/ {printf "%d", $2 / 1024}' /proc/meminfo)
  if [ "$mem" -lt 1800 ]; then warn "Bellek ${mem} MB; en az 2 GB, tercihen 3 GB önerilir."
  else ok "Bellek: ${mem} MB"; fi

  local missing=()
  for c in curl tar ip ss; do command -v "$c" >/dev/null || missing+=("$c"); done
  if [ ${#missing[@]} -gt 0 ]; then
    info "Eksik araçlar kuruluyor: ${missing[*]}"
    apt-get update -qq </dev/null >/dev/null
    apt-get install -y -qq curl tar iproute2 ca-certificates </dev/null >/dev/null 2>&1
  fi
  ok "Gerekli araçlar hazır"
}

# --------------------------------------------------------------- Docker --
ensure_docker() {
  step "Docker"
  if ! command -v docker >/dev/null; then
    info "Docker kurulu değil. Resmi kurulum betiğiyle (get.docker.com) kurulacak."
    confirm "Docker kurulsun mu?" E || die "Docker olmadan kurulum yapılamaz."
    curl -fsSL https://get.docker.com -o /tmp/get-docker.sh \
      || die "Docker kurulum betiği indirilemedi (get.docker.com)."
    sh /tmp/get-docker.sh </dev/null >/tmp/signage-docker-install.log 2>&1 \
      || die "Docker kurulamadı. Ayrıntılar: /tmp/signage-docker-install.log"
    rm -f /tmp/get-docker.sh
    ok "Docker kuruldu"
  fi
  if ! docker info >/dev/null 2>&1; then
    if have_systemd; then systemctl enable --now docker >/dev/null 2>&1 || true
    else service docker start >/dev/null 2>&1 || true; fi
    for _ in $(seq 1 20); do docker info >/dev/null 2>&1 && break; sleep 1; done
  fi
  docker info >/dev/null 2>&1 || die "Docker servisi çalışmıyor (docker info başarısız)."
  docker compose version >/dev/null 2>&1 || {
    info "Docker Compose eklentisi kuruluyor"
    apt-get install -y -qq docker-compose-plugin </dev/null >/dev/null 2>&1 \
      || die "Docker Compose eklentisi kurulamadı."
  }
  ok "$(docker --version | sed 's/,.*//'), $(docker compose version --short 2>/dev/null | sed 's/^/Compose /')"
}

# ------------------------------------------------------- GitHub erişimi --
TOKEN=""
ask_token() {
  step "Uygulama kodu erişimi (GitHub)"
  info "Uygulama kodu özel (private) ${B}$REPO${N} deposunda."
  info "Salt okunur bir GitHub erişim anahtarı (token) gerekiyor. Nasıl alınacağı:"
  info "${D}https://github.com/Rage0007/signage-installer#github-erişim-anahtarı${N}"
  info "Anahtar yalnızca indirme için kullanılır, sunucuya kaydedilmez."
  local code
  while :; do
    ask_secret "GitHub token (yazdığınız görünmez)"
    TOKEN="$REPLY"
    [ -n "$TOKEN" ] || { warn "Token boş olamaz."; continue; }
    code=$(curl -s -o /dev/null -w '%{http_code}' \
      -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" \
      "https://api.github.com/repos/$REPO") || code=000
    case "$code" in
      200) ok "Depoya erişim doğrulandı"; return ;;
      401) warn "Token geçersiz ya da süresi dolmuş." ;;
      403|404) warn "Bu token $REPO deposunu göremiyor (depo erişimi ve 'Contents: Read' izni gerekli)." ;;
      000) die "GitHub'a ulaşılamadı. Sunucunun internet bağlantısını kontrol edin." ;;
      *) warn "GitHub beklenmeyen yanıt verdi (HTTP $code)." ;;
    esac
    confirm "Tekrar denensin mi?" E || die "Kod indirilemeden kurulum sürdürülemez."
  done
}

# Kodu $1 dizinine indirir (dizin boş/yeni olmalı)
download_code() {
  local dest="$1"
  mkdir -p "$dest"
  curl -fsSL -H "Authorization: Bearer $TOKEN" \
    "https://api.github.com/repos/$REPO/tarball/$BRANCH" \
    | tar -xz -C "$dest" --strip-components=1 \
    || die "Kod indirilemedi ($REPO, dal: $BRANCH)."
}

# -------------------------------------------------------------- ayarlar --
ADDR=""; PORT=""; DATA=""; TZONE=""; APPNAME=""
ask_settings() {
  step "Ayarlar"

  # Panel adı
  while :; do
    ask "Panelin adı (sol menüde ve giriş ekranında görünür)" "$(env_get APP_NAME Signage)"
    [[ "$REPLY" =~ ^[^\$\`\"\\]{1,60}$ ]] && { APPNAME="$REPLY"; break; }
    warn "1-60 karakter olmalı; \$, \`, \" ve \\ kullanılamaz."
  done
  ok "Panel adı: $APPNAME"

  # Sunucu adresi: ekranların bağlanacağı IP
  local lines=() opts=()
  mapfile -t lines < <(ip -4 -o addr show scope global 2>/dev/null | awk '$2 !~ /^(docker|br-|veth|virbr|cni|flannel|tailscale|zt)/ {split($4,a,"/"); d=($0 ~ / dynamic /) ? "dynamic" : "static"; print a[1] "|" $2 "|" d}')
  local current; current="$(conf_get SERVER_ADDR)"
  info "Ekranların (oynatıcıların) sunucuya bağlanacağı IP adresini seçin."
  info "Ekranlar misafir ağındaysa, sunucunun o ağdaki adresini seçin."
  for l in "${lines[@]}"; do
    IFS='|' read -r ip dev kind <<<"$l"
    local note=""; [ "$kind" = dynamic ] && note=" ${Y}(DHCP — statik yapılması önerilir)${N}"
    [ "$ip" = "$current" ] && note="$note ${G}(şu anki)${N}"
    opts+=("$ip  ${D}$dev${N}$note")
  done
  opts+=("Başka bir adres yazacağım")
  choose "Sunucunun ekranlara görünen adresi:" "${opts[@]}"
  if [ "$REPLY" -le ${#lines[@]} ]; then
    ADDR="${lines[$((REPLY - 1))]%%|*}"
  else
    while :; do
      ask "IP adresi" "$current"
      valid_ipv4 "$REPLY" && { ADDR="$REPLY"; break; }
      warn "Geçerli bir IPv4 adresi girin (ör. 192.168.1.10)."
    done
  fi
  for l in "${lines[@]}"; do
    [[ "$l" == "$ADDR|"*"|dynamic" ]] && warn "$ADDR adresi DHCP'den alınmış. Değişirse tüm ekranlar bağlantıyı kaybeder; statik yapın ya da DHCP'de rezerve edin."
  done
  ok "Sunucu adresi: $ADDR"

  # Port
  while :; do
    ask "Panel ve oynatıcılar için HTTP portu" "$(env_get HTTP_PORT 80)"
    if [[ "$REPLY" =~ ^[0-9]+$ ]] && [ "$REPLY" -ge 1 ] && [ "$REPLY" -le 65535 ]; then
      PORT="$REPLY"
      if [ -n "$(ss -ltnH "sport = :$PORT" 2>/dev/null)" ] && ! grep -qx "$CONTAINER" <<<"$(docker ps --format '{{.Names}}' 2>/dev/null)"; then
        warn "$PORT portu başka bir program tarafından kullanılıyor."
        confirm "Başka bir port seçilsin mi?" E && continue
      fi
      break
    fi
    warn "1-65535 arasında bir sayı girin."
  done
  [ "$PORT" = 80 ] || warn "80 dışındaki portlarda adreslerin sonuna :$PORT eklenmelidir."
  ok "Port: $PORT"

  # Veri dizini
  ask "Veri dizini (veritabanı ve medya)" "$(env_get DATA_PATH "$BASE/data")"
  DATA="$REPLY"
  [[ "$DATA" = /* ]] || die "Veri dizini mutlak yol olmalı (/ ile başlamalı)."
  mkdir -p "$DATA"
  local gb; gb=$(free_gb "$DATA")
  if [ "${gb:-0}" -lt 20 ]; then warn "$DATA üzerinde yalnızca ${gb} GB boş alan var. Medya için 100 GB ve üzeri önerilir."
  else ok "Veri dizini: $DATA (${gb} GB boş)"; fi

  # Saat dilimi
  while :; do
    ask "Saat dilimi" "$(env_get TZ Europe/Istanbul)"
    [ -f "/usr/share/zoneinfo/$REPLY" ] || [ ! -d /usr/share/zoneinfo ] && { TZONE="$REPLY"; break; }
    warn "Bilinmeyen saat dilimi: $REPLY (ör. Europe/Istanbul)."
  done
  ok "Saat dilimi: $TZONE"
}

write_config() {
  mkdir -p "$BASE"
  if [ -f "$ENV_FILE" ]; then cp "$ENV_FILE" "$ENV_FILE.bak"; fi
  cat >"$ENV_FILE" <<EOF
# Signage sunucu ayarları — install.sh tarafından yazıldı ($(date '+%Y-%m-%d %H:%M'))
# deploy.sh ve install.sh her yayında bu dosyayı $APP/.env konumuna kopyalar.
APP_NAME=$APPNAME
HTTP_PORT=$PORT
DATA_PATH=$DATA
PLAYER_URL=$(http_url "$ADDR" "$PORT")/player
TZ=$TZONE
EOF
  cat >"$CONF_FILE" <<EOF
SERVER_ADDR=$ADDR
REPO=$REPO
BRANCH=$BRANCH
INSTALLED_AT=$(conf_get INSTALLED_AT "$(date -Is)")
UPDATED_AT=$(date -Is)
EOF
  chmod 600 "$ENV_FILE" "$CONF_FILE"
  # deploy.sh 'signage' kullanıcısıyla çalışır ve .env'i okuyabilmelidir.
  fix_owner
  chown "$CONTAINER_UID:$CONTAINER_UID" "$DATA"
  ok "Ayarlar kaydedildi: $ENV_FILE"
}

# ------------------------------------------------------ uygulamayı kur --
deploy_app() {
  step "Uygulamanın indirilmesi ve derlenmesi"
  local new="$BASE/app.new"
  rm -rf "$new"
  info "Kod indiriliyor ($REPO @ $BRANCH)"
  download_code "$new"
  [ -f "$new/docker-compose.yml" ] || die "İndirilen kodda docker-compose.yml yok; depo/dal doğru mu?"
  cp "$ENV_FILE" "$new/.env"
  ok "Kod indirildi"

  info "Docker imajı derleniyor. İlk kurulumda 3-10 dakika sürebilir…"
  if ! (cd "$new" && docker compose build >"$BASE/build.log" 2>&1); then
    rm -rf "$new"
    die "Derleme başarısız. Ayrıntılar: $BASE/build.log (çalışan sürüm varsa etkilenmedi)."
  fi
  ok "İmaj derlendi"

  rm -rf "$BASE/app.old"
  [ -d "$APP" ] && mv "$APP" "$BASE/app.old"
  mv "$new" "$APP"
  (cd "$APP" && docker compose up -d >>"$BASE/build.log" 2>&1) \
    || die "Konteyner başlatılamadı. Ayrıntılar: $BASE/build.log"
  docker image prune -f >/dev/null 2>&1 || true

  info "Uygulamanın açılması bekleniyor"
  local url; url="http://127.0.0.1:$PORT/api/health"
  for _ in $(seq 1 60); do
    if curl -fs "$url" >/dev/null 2>&1; then
      ok "Uygulama çalışıyor ($url)"; rm -rf "$BASE/app.old"; fix_owner; return
    fi
    sleep 2
  done
  warn "Uygulama 2 dakika içinde yanıt vermedi. Son kayıtlar:"
  docker logs --tail 20 "$CONTAINER" 2>&1 | sed 's/^/     /'
  die "Sağlık kontrolü başarısız. 'docker logs $CONTAINER' ile inceleyin."
}

# ------------------------------------------ yayın kullanıcısı (deploy.sh) --
setup_deploy_user() {
  step "Yayın kullanıcısı (isteğe bağlı)"
  info "Geliştirme bilgisayarından ./deploy.sh ile güncelleme yapmak için 'signage' adlı"
  info "bir SSH kullanıcısı gerekir. Güncellemeleri yalnızca bu betikle yapacaksanız gerekmez."
  if id signage >/dev/null 2>&1; then
    ok "'signage' kullanıcısı zaten var"
  elif confirm "'signage' kullanıcısı oluşturulsun mu?" E; then
    useradd -m -s /bin/bash -G docker signage
    info "'signage' kullanıcısı için bir parola belirleyin (ilk SSH bağlantısında gerekir)."
    local p1
    while :; do
      ask_secret "Parola (en az 8 karakter)"; p1="$REPLY"
      [ ${#p1} -ge 8 ] || { warn "Parola en az 8 karakter olmalı."; continue; }
      ask_secret "Parola (tekrar)"
      [ "$p1" = "$REPLY" ] || { warn "Parolalar aynı değil."; continue; }
      printf 'signage:%s\n' "$p1" | chpasswd && break
      warn "Parola ayarlanamadı, tekrar deneyin."
    done
    p1=""
    ok "'signage' kullanıcısı oluşturuldu"
  else
    return
  fi
  usermod -aG docker signage
  fix_owner
  ok "$BASE dizini 'signage' kullanıcısına verildi"
}

# ------------------------------------------------------------ yedekleme --
setup_backup() {
  step "Otomatik veritabanı yedeği"
  if ! have_systemd; then warn "systemd bulunamadı; otomatik yedek kurulmadı."; return; fi
  if [ -f /etc/systemd/system/signage-backup.timer ]; then ok "Otomatik yedek zaten kurulu"; return; fi
  info "Her gece 03:30'da veritabanının tutarlı bir kopyası alınır: $DATA/backups/"
  info "Haftanın her günü için bir dosya tutulur (7 yedek, eskisinin üzerine yazılır)."
  confirm "Otomatik yedek kurulsun mu?" E || return
  cat >/usr/local/sbin/signage-backup <<'EOF'
#!/bin/sh
# Signage veritabanı yedeği (install.sh tarafından kuruldu)
set -eu
docker exec signage node -e '
  const fs = require("node:fs");
  const { DatabaseSync } = require("node:sqlite");
  fs.mkdirSync("/data/backups", { recursive: true });
  const f = "/data/backups/signage-" + process.argv[1] + ".db";
  fs.rmSync(f, { force: true });
  new DatabaseSync("/data/signage.db").exec("VACUUM INTO \x27" + f + "\x27");
  console.log("Yedek alındı: " + f);
' "$(date +%u)"
EOF
  chmod 755 /usr/local/sbin/signage-backup
  cat >/etc/systemd/system/signage-backup.service <<'EOF'
[Unit]
Description=Signage veritabanı yedeği
After=docker.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/signage-backup
EOF
  cat >/etc/systemd/system/signage-backup.timer <<'EOF'
[Unit]
Description=Signage gecelik veritabanı yedeği

[Timer]
OnCalendar=*-*-* 03:30:00
Persistent=true

[Install]
WantedBy=timers.target
EOF
  systemctl daemon-reload
  systemctl enable --now signage-backup.timer >/dev/null 2>&1
  if /usr/local/sbin/signage-backup >/dev/null 2>&1; then ok "Otomatik yedek kuruldu; ilk yedek alındı"
  else warn "Zamanlayıcı kuruldu ama deneme yedeği alınamadı ('signage-backup' komutuyla deneyin)."; fi
}

# ------------------------------------------------------------- güvenlik duvarı --
setup_firewall() {
  if command -v ufw >/dev/null && grep -q 'Status: active' <<<"$(ufw status 2>/dev/null)"; then
    step "Güvenlik duvarı (ufw)"
    if confirm "ufw'de $PORT/tcp portu açılsın mı?" E; then
      ufw allow "$PORT/tcp" >/dev/null && ok "$PORT/tcp açıldı"
    fi
  fi
}

# ------------------------------------------------------- Android APK --
APK_FILE=""
build_apk() {
  step "Android oynatıcı (APK)"
  info "Android kutular için oynatıcı uygulaması, varsayılan sunucu adresi"
  info "$(http_url "$ADDR" "$PORT") olacak şekilde bu sunucuda derlenebilir."
  info "İlk derleme Android SDK'yı indirir: ~10-15 dakika ve ~4 GB disk."
  confirm "APK derlensin mi?" "${1:-E}" || return 0

  local gb; gb=$(free_gb /var/lib/docker)
  [ "${gb:-0}" -ge 6 ] || { warn "Docker diskinde ${gb} GB boş alan var, en az 6 GB gerekir. APK derlenmedi."; return 0; }
  [ -d "$APP/android" ] || { warn "Uygulama kodunda android/ dizini yok."; return 0; }

  local work="$BASE/build/android"
  rm -rf "$work"; mkdir -p "$work" "$SECRETS/android" "$APK_DIR"
  cp -a "$APP/android/." "$work/"

  # İmza anahtarı uygulama dizini dışında saklanır (yayınlarda silinmesin diye).
  local new_key=0
  if [ -f "$SECRETS/android/keystore.properties" ]; then
    cp -a "$SECRETS/android/keystore" "$SECRETS/android/keystore.properties" "$work/"
    ok "Mevcut imza anahtarı kullanılıyor ($SECRETS/android)"
  else
    new_key=1
    info "Bu sunucu için yeni bir imza anahtarı üretilecek."
  fi

  # Varsayılan sunucu adresi
  if grep -q '^signage.server=' "$work/gradle.properties" 2>/dev/null; then
    sed -i "s|^signage.server=.*|signage.server=$(http_url "$ADDR" "$PORT")|" "$work/gradle.properties"
  else
    printf '\nsignage.server=%s\n' "$(http_url "$ADDR" "$PORT")" >>"$work/gradle.properties"
  fi

  info "Derleniyor… (kayıt: $BASE/apk-build.log)"
  if ! (cd "$work" && sh ./build.sh >"$BASE/apk-build.log" 2>&1); then
    warn "APK derlenemedi. Ayrıntılar: $BASE/apk-build.log"
    return 0
  fi
  if [ "$new_key" = 1 ]; then
    cp -a "$work/keystore" "$work/keystore.properties" "$SECRETS/android/"
  fi
  chmod -R go-rwx "$SECRETS"
  APK_FILE="$(ls -t "$work"/dist/*.apk | head -1)"
  cp "$APK_FILE" "$APK_DIR/"
  APK_FILE="$APK_DIR/$(basename "$APK_FILE")"
  rm -rf "$BASE/build"
  ok "APK hazır: $APK_FILE"
  if [ "$new_key" = 1 ]; then
    printf '\n   %s%sÖNEMLİ:%s İmza anahtarı %s içinde.\n' "$Y" "$B" "$N" "$SECRETS/android"
    info "Bu klasörü hemen sunucu dışına yedekleyin. Kaybolursa kutulardaki uygulama"
    info "güncellenemez; her kutuda kaldırılıp yeniden kurulması gerekir."
  fi
}

# --------------------------------------------------------------- özet --
summary() {
  local title="${1:-Kurulum tamamlandı}"
  local url; url="$(http_url "$ADDR" "$PORT")"
  local ips; ips="$(ip -4 -o addr show scope global | awk '$2 !~ /^(docker|br-|veth|virbr|cni|flannel)/ {split($4,a,"/"); print a[1]}' | { grep -vx "$ADDR" || true; } | tr '\n' ' ')"
  printf '\n%s━━ %s ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%s\n\n' "$G$B" "$title" "$N"
  printf '  %sYönetim paneli%s     %s/\n' "$B" "$N" "$url"
  [ -z "$ips" ] || printf '                     %s(sunucunun diğer adresleri: %s)%s\n' "$D" "$ips" "$N"
  printf '  %sWeb oynatıcı%s       %s/player\n' "$B" "$N" "$url"
  printf '  %sSamsung (Tizen)%s    %s/tizen\n' "$B" "$N" "$url"
  [ -n "$APK_FILE" ] && printf '  %sAndroid APK%s        %s\n' "$B" "$N" "$APK_FILE"
  printf '  %sAyarlar%s            %s\n' "$B" "$N" "$ENV_FILE"
  printf '  %sVeri%s               %s\n\n' "$B" "$N" "$DATA"
  printf '  %sSonraki adımlar%s\n' "$B" "$N"
  printf '   1. Paneli açın. İlk oluşturduğunuz hesap süper yönetici olur.\n'
  printf '   2. Şirketler sayfasından tesisi ve departmanları oluşturun.\n'
  printf '   3. Ekranları bağlayın (ayrıntılar: README → "Ekranların bağlanması").\n'
  [ -n "$APK_FILE" ] && printf '   4. APK'"'"'yı bilgisayarınıza alın:  scp root@%s:%s .\n' "$ADDR" "$APK_FILE"
  printf '\n  %sGüncellemek için%s aynı kurulum komutunu yeniden çalıştırın.\n\n' "$B" "$N"
}

# ----------------------------------------------------------------- akışlar --
fresh_install() {
  ask_settings
  ensure_docker
  ask_token
  write_config
  deploy_app
  setup_firewall
  setup_deploy_user
  setup_backup
  build_apk E
  summary
}

load_existing() {
  ADDR="$(conf_get SERVER_ADDR)"
  PORT="$(env_get HTTP_PORT 80)"
  DATA="$(env_get DATA_PATH "$BASE/data")"
  TZONE="$(env_get TZ Europe/Istanbul)"
  APPNAME="$(env_get APP_NAME Signage)"
  if [ -z "$ADDR" ]; then
    ADDR="$(env_get PLAYER_URL | sed -E 's|^https?://([^:/]+).*|\1|')"
  fi
}

menu_existing() {
  load_existing
  printf '\n   Bu sunucuda kurulu bir Signage bulundu (%s).\n' "$APP"
  [ -n "$ADDR" ] && printf '   Adres: %s   Veri: %s\n\n' "$(http_url "$ADDR" "$PORT")" "$DATA"
  choose "Ne yapmak istiyorsunuz?" \
    "Güncelle — en son kodu indir ve yeniden derle (ayarlar ve veriler korunur)" \
    "Ayarları değiştir — panel adı, adres, port, veri dizini, saat dilimi" \
    "Android APK derle" \
    "Çıkış"
  case "$REPLY" in
    1) ensure_docker; ask_token; deploy_app; summary "Güncelleme tamamlandı" ;;
    2) ask_settings; ensure_docker; ask_token; write_config; deploy_app; setup_firewall; summary "Ayarlar güncellendi"
       warn "Sunucu adresi değiştiyse ekranlardaki adresleri ve APK'yı da güncellemeyi unutmayın." ;;
    3) [ -n "$ADDR" ] || ask_settings; build_apk E; summary "APK derlemesi bitti" ;;
    *) exit 0 ;;
  esac
}

main() {
  printf '\n%s  Signage kurulumu%s\n' "$B" "$N"
  printf '  %sDepo: %s (%s)  ·  Kurulum dizini: %s%s\n' "$D" "$REPO" "$BRANCH" "$BASE" "$N"
  preflight
  if [ -f "$APP/docker-compose.yml" ]; then
    menu_existing
  else
    info ""
    info "Kurulum size birkaç soru soracak. Köşeli parantez içindeki değerler varsayılandır;"
    info "kabul etmek için Enter'a basın. İstediğiniz an Ctrl+C ile çıkabilirsiniz."
    confirm "Kuruluma başlansın mı?" E || exit 0
    fresh_install
  fi
}

main "$@"
