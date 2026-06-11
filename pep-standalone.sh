#!/usr/bin/env bash
# PEP Crawler — Bağımsız Kurulum Sihirbazı
# Tek script ile kur: docker-compose.pep-standalone.yml, Makefile ve .env.pep oluşturulur.
# Kullanım: bash setup/pep-standalone.sh [--version v1.2.3] [--skip-login] [--dir /hedef/dizin]

set -euo pipefail
IFS=$'\n\t'

# ── Renk sabitleri ─────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; BOLD='\033[1m'; RESET='\033[0m'

info()   { echo -e "${BLUE}  →${RESET} $*"; }
ok()     { echo -e "${GREEN}  ✓${RESET} $*"; }
warn()   { echo -e "${YELLOW}  !${RESET} $*"; }
die()    { echo -e "${RED}  ✗ HATA:${RESET} $*" >&2; exit 1; }
header() { echo -e "\n${BOLD}[$1/$TOTAL_STEPS] $2${RESET}"; }
ask()    { printf "${BOLD}  %-40s${RESET}" "$1"; }

# ── Parmak izi hesaplama (Go fp.go ile aynı mantık) ───────────────────────────
_primary_mac() {
  if command -v ip &>/dev/null; then
    local _up=false _lo=false _l
    while IFS= read -r _l; do
      if [[ "$_l" =~ ^[0-9]+:[[:space:]] ]]; then
        _lo=false; _up=false
        [[ "$_l" == *LOOPBACK* ]] && _lo=true
        [[ "$_l" =~ [,\<]UP[,\>] ]] && _up=true
      elif [[ "$_up" == true && "$_lo" == false ]] \
        && [[ "$_l" =~ link/ether[[:space:]]([0-9a-fA-F:]+) ]]; then
        echo "${BASH_REMATCH[1]}"; return
      fi
    done < <(ip link show 2>/dev/null)
  fi
  if command -v ifconfig &>/dev/null; then
    local _up=false _lo=false _l
    while IFS= read -r _l; do
      if [[ "$_l" =~ ^[a-zA-Z0-9] ]]; then
        _lo=false; _up=false
        [[ "$_l" == *LOOPBACK* ]] && _lo=true
        [[ "$_l" =~ [,\<]UP[,\>] ]] && _up=true
      elif [[ "$_up" == true && "$_lo" == false ]] \
        && [[ "$_l" =~ ether[[:space:]]([0-9a-fA-F:]+) ]]; then
        echo "${BASH_REMATCH[1]}"; return
      fi
    done < <(ifconfig 2>/dev/null)
  fi
  echo "00:00:00:00:00:00"
}
_compute_fp() {
  local _hn _mac _raw
  _hn="$(hostname 2>/dev/null)" || _hn="unknown"
  _mac="$(_primary_mac)"
  _raw="hostname=${_hn}|mac=${_mac}"
  FP_RAW="$_raw"
  if command -v sha256sum &>/dev/null; then
    FP_HASH="$(printf '%s' "$_raw" | sha256sum | awk '{print $1}')"
  elif command -v shasum &>/dev/null; then
    FP_HASH="$(printf '%s' "$_raw" | shasum -a 256 | awk '{print $1}')"
  else
    FP_HASH="(sha256 komutu bulunamadi — openssl veya coreutils kurun)"
  fi
}

# ── Sabitler ──────────────────────────────────────────────────────────────────
TOTAL_STEPS=6
REGISTRY="registry.gitlab.com/lenatech1/kyt"
VERSION="latest"
SKIP_LOGIN=false
INSTALL_DIR="$(pwd)"
REGISTRY_TOKEN="gldt-GsFhhWcQz8-NHmWuQmzF"
REGISTRY_USER="gitlab+deploy-token-13705770"

# ── Argümanlar ────────────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --version)    VERSION="$2"; shift 2 ;;
    --skip-login) SKIP_LOGIN=true; shift ;;
    --dir)        INSTALL_DIR="$2"; shift 2 ;;
    --token)      REGISTRY_TOKEN="$2"; shift 2 ;;
    --token-user) REGISTRY_USER="$2"; shift 2 ;;
    --help|-h)
      echo "Kullanım: bash setup/pep-standalone.sh [seçenekler]"
      echo ""
      echo "  --version v1.2.3        Kurulacak image versiyonu (varsayılan: son git tag)"
      echo "  --skip-login            Registry login adımını atla"
      echo "  --dir /hedef            Dosyaların oluşturulacağı dizin (varsayılan: .)"
      echo "  --token TOKEN           GitLab deploy token değeri"
      echo "  --token-user KULLANICI  Deploy token kullanıcı adı"
      echo ""
      exit 0 ;;
    *) die "Bilinmeyen argüman: $1. Yardım için --help kullanın." ;;
  esac
done

mkdir -p "$INSTALL_DIR"
cd "$INSTALL_DIR"

COMPOSE_FILE="docker-compose.pep-standalone.yml"
MAKEFILE_FILE="Makefile"
ENV_FILE=".env.pep"

# Mevcut .env.pep varsa kayıtlı token'ı oku (CLI argümanı önceliklidir)
if [[ -f "$ENV_FILE" ]]; then
  [[ -z "$REGISTRY_TOKEN" ]] && REGISTRY_TOKEN="$(grep '^REGISTRY_TOKEN=' "$ENV_FILE" 2>/dev/null | cut -d= -f2-)" || true
  [[ -z "$REGISTRY_USER"  ]] && REGISTRY_USER="$(grep '^REGISTRY_USER='  "$ENV_FILE" 2>/dev/null | cut -d= -f2-)" || true
fi

# ── Başlık ────────────────────────────────────────────────────────────────────
tput clear 2>/dev/null || printf '\033c' 2>/dev/null || true
echo ""
echo -e "${BOLD}╔══════════════════════════════════════════════════╗${RESET}"
echo -e "${BOLD}║     PEP Crawler — Bağımsız Kurulum Sihirbazı    ║${RESET}"
echo -e "${BOLD}║     MASAK / SPK / TBMM / OpenSanctions Tarama   ║${RESET}"
echo -e "${BOLD}╚══════════════════════════════════════════════════╝${RESET}"
echo ""
[[ "$INSTALL_DIR" != "$(pwd -P)" ]] && info "Kurulum dizini: ${BOLD}$INSTALL_DIR${RESET}" || true

# ── Parmak izi + Lisans ────────────────────────────────────────────────────────
FP_HASH="" FP_RAW=""
_compute_fp

echo -e "  ${BOLD}Sunucu Parmak İzi${RESET}"
echo -e "  Girdi : $FP_RAW"
echo -e "  ${GREEN}${BOLD}Hash  : $FP_HASH${RESET}"
echo ""
echo -e "  ${YELLOW}Lisans almak için bu hash'i satıcıya gönderin.${RESET}"
echo ""

LICENSE_TOKEN=""
ask "Lisans tokenınız var mı? [e/H]: "
read -r _HAS_LIC
if [[ "$_HAS_LIC" =~ ^[Ee]$ ]]; then
  ask "LICENSE_TOKEN (gizli): "
  read -rs LICENSE_TOKEN
  echo ""
  ok "Lisans token alındı"
else
  warn "Lisans token girilmedi — kurulum lisanssız devam edecek."
fi
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 1 — Ön koşul kontrolü
# ═══════════════════════════════════════════════════════════════════════════════
header 1 "Ön koşullar kontrol ediliyor"

need_cmd() {
  command -v "$1" &>/dev/null && ok "$1 mevcut" || die "$1 bulunamadı — kurun: $2"
}

need_cmd docker "https://docs.docker.com/engine/install/"
need_cmd curl   "apt install curl  /  brew install curl"

docker compose version &>/dev/null 2>&1 \
  && ok "docker compose v2 mevcut" \
  || die "docker compose v2 bulunamadı. Docker Engine 20.10+ kurun."

docker info &>/dev/null 2>&1 \
  && ok "Docker daemon çalışıyor" \
  || die "Docker daemon çalışmıyor. 'sudo systemctl start docker' deneyin."

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 2 — Versiyon
# ═══════════════════════════════════════════════════════════════════════════════
header 2 "Kurulacak versiyon belirleniyor"

ok "Kurulacak versiyon: ${BOLD}$VERSION${RESET}"

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 3 — Registry login
# ═══════════════════════════════════════════════════════════════════════════════
header 3 "GitLab Container Registry"

if [[ "$SKIP_LOGIN" == "true" ]]; then
  info "--skip-login belirtildi, giriş atlanıyor"
elif docker pull --platform linux/amd64 "${REGISTRY}/pep-crawler:${VERSION}" --quiet &>/dev/null 2>&1; then
  ok "Registry erişimi aktif (yeniden giriş gerekmez)"
elif [[ -n "$REGISTRY_TOKEN" ]]; then
  info "Deploy token ile giriş yapılıyor..."
  echo "$REGISTRY_TOKEN" | docker login registry.gitlab.com \
    -u "${REGISTRY_USER:-deploy-token}" --password-stdin \
    && ok "Registry girişi başarılı" \
    || die "Deploy token geçersiz. REGISTRY_TOKEN değerini kontrol edin."
else
  echo ""
  echo -e "  ${BOLD}read_registry${RESET} yetkili GitLab deploy token girin."
  echo -e "  Oluşturmak için: GitLab → Settings → Repository → Deploy tokens"
  echo ""
  ask "Deploy token kullanıcı adı: "
  read -r GL_USER
  ask "Deploy token değeri (gizli): "
  read -rs GL_TOKEN
  echo ""
  echo "$GL_TOKEN" | docker login registry.gitlab.com -u "$GL_USER" --password-stdin \
    && ok "Registry girişi başarılı" \
    || die "Registry girişi başarısız. Token'ı kontrol edin."
  REGISTRY_USER="$GL_USER"
  REGISTRY_TOKEN="$GL_TOKEN"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 4 — docker-compose.pep-standalone.yml ve Makefile oluştur
# ═══════════════════════════════════════════════════════════════════════════════
header 4 "Yapılandırma dosyaları oluşturuluyor"

# docker-compose.pep-standalone.yml
cat > "$COMPOSE_FILE" <<'COMPOSE_EOF'
# PEP Crawler — Bağımsız Kurulum
# Bu dosya setup/pep-standalone.sh tarafından otomatik oluşturulmuştur.
# Düzenlemek için scripti yeniden çalıştırın.
name: aml-pep

networks:
  pep-network:
    driver: bridge

volumes:
  pep_pg_data:
  pep_pg_wal:
  pep_redis_data:

services:

  pep-pg:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: ${PEP_PG_USER}
      POSTGRES_PASSWORD: ${PEP_PG_PASSWORD}
      POSTGRES_DB: ${PEP_PG_DB}
    volumes:
      - pep_pg_data:/var/lib/postgresql/data
      - pep_pg_wal:/backup/wal
    networks: [pep-network]
    healthcheck:
      test: ["CMD-SHELL", "psql -U ${PEP_PG_USER} -d ${PEP_PG_DB} -c 'SELECT 1' > /dev/null 2>&1"]
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 10s
    restart: unless-stopped

  pep-redis:
    image: redis/redis-stack-server:7.4.0-v0
    entrypoint: ["/entrypoint.sh"]
    command: ["--save", "3600 1", "--save", "300 100", "--appendonly", "yes", "--appendfsync", "everysec"]
    volumes:
      - pep_redis_data:/data
    networks: [pep-network]
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 5s
      timeout: 3s
      retries: 10
    restart: unless-stopped

  pep-migrate:
    image: ${REGISTRY}/pep-crawler:${PEP_IMAGE_TAG:-latest}
    platform: linux/amd64
    entrypoint: ["/app/pep-migrate"]
    environment:
      DATABASE_URL: postgres://${PEP_PG_USER}:${PEP_PG_PASSWORD}@pep-pg:5432/${PEP_PG_DB}?sslmode=disable
    networks: [pep-network]
    depends_on:
      pep-pg:
        condition: service_healthy
    restart: "no"

  pep-api:
    image: ${REGISTRY}/pep-crawler:${PEP_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      DATABASE_URL: postgres://${PEP_PG_USER}:${PEP_PG_PASSWORD}@pep-pg:5432/${PEP_PG_DB}?sslmode=disable
      REDIS_ADDR: pep-redis:6379
      PORT: "8081"
      ADMIN_PASSWORD: ${ADMIN_PASSWORD:-}
    ports:
      - "${PEP_API_PORT:-8081}:8081"
    networks: [pep-network]
    depends_on:
      pep-pg:
        condition: service_healthy
      pep-redis:
        condition: service_healthy
      pep-migrate:
        condition: service_completed_successfully
    healthcheck:
      test: ["CMD-SHELL", "wget -qO- http://localhost:8081/healthz || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s
    restart: unless-stopped

  # PEP liste senkronu — sadece `sync` profiliyle çalışır
  # Kullanım: make sync
  pep-sync:
    image: ${REGISTRY}/pep-crawler:${PEP_IMAGE_TAG:-latest}
    platform: linux/amd64
    entrypoint: ["/app/pep-crawler"]
    environment:
      DATABASE_URL: postgres://${PEP_PG_USER}:${PEP_PG_PASSWORD}@pep-pg:5432/${PEP_PG_DB}?sslmode=disable
      REDIS_ADDR: pep-redis:6379
    networks: [pep-network]
    depends_on:
      pep-pg:
        condition: service_healthy
      pep-redis:
        condition: service_healthy
      pep-migrate:
        condition: service_completed_successfully
    restart: "no"
    profiles: ["sync"]
COMPOSE_EOF

ok "$COMPOSE_FILE oluşturuldu"

# Makefile — printf '\t' ile oluşturulur; TAB karakteri garanti altındadır
write_makefile() {
  local T=$'\t'
  printf '%s\n' \
    "# PEP Crawler — Yönetim Makefile" \
    "# Bu dosya setup/pep-standalone.sh tarafından otomatik oluşturulmuştur." \
    "" \
    "COMPOSE   = docker compose -f docker-compose.pep-standalone.yml --env-file .env.pep" \
    "SYNC_ARGS = --profile sync run --rm pep-sync" \
    "" \
    ".PHONY: up down down-clean restart logs logs-api sync status update login shell-pg help" \
    "" \
    "up: ## Servisleri başlat" \
    "${T}\$(COMPOSE) up -d" \
    "" \
    "down: ## Servisleri durdur" \
    "${T}\$(COMPOSE) down" \
    "" \
    "down-clean: ## Servisleri durdur ve tüm verileri sil (sıfırdan kurulum için)" \
    "${T}\$(COMPOSE) down -v" \
    "" \
    "login: ## GitLab registry'ye deploy token ile giriş yap" \
    "${T}@REGISTRY_TOKEN=\$\$(grep '^REGISTRY_TOKEN=' .env.pep | cut -d= -f2-); \\" \
    "${T}REGISTRY_USER=\$\$(grep '^REGISTRY_USER=' .env.pep | cut -d= -f2-); \\" \
    "${T}if [ -z \"\$\$REGISTRY_TOKEN\" ]; then echo '  HATA: .env.pep içinde REGISTRY_TOKEN tanımlı değil'; exit 1; fi; \\" \
    "${T}echo \"\$\$REGISTRY_TOKEN\" | docker login registry.gitlab.com -u \"\$\$REGISTRY_USER\" --password-stdin" \
    "" \
    "restart: ## pep-api servisini yeniden başlat" \
    "${T}\$(COMPOSE) restart pep-api" \
    "" \
    "logs: ## Tüm servis loglarını canlı izle" \
    "${T}\$(COMPOSE) logs -f" \
    "" \
    "logs-api: ## Sadece pep-api loglarını izle" \
    "${T}\$(COMPOSE) logs -f pep-api" \
    "" \
    "sync: ## PEP listelerini senkronize et (MASAK/SPK/TBMM/OpenSanctions)" \
    "${T}\$(COMPOSE) \$(SYNC_ARGS)" \
    "" \
    "status: ## Servis durumlarını göster" \
    "${T}\$(COMPOSE) ps" \
    "" \
    "update: ## Yeni versiyona güncelle — kullanım: make update VERSION=v2.0.0" \
    "${T}@[ -n \"\$(VERSION)\" ] || (echo \"  Kullanım: make update VERSION=v2.0.0\" && exit 1)" \
    "${T}\$(MAKE) login" \
    "${T}sed -i.bak \"s/^PEP_IMAGE_TAG=.*/PEP_IMAGE_TAG=\$(VERSION)/\" .env.pep && rm -f .env.pep.bak" \
    "${T}\$(COMPOSE) pull pep-api pep-migrate pep-sync" \
    "${T}\$(COMPOSE) up -d" \
    "" \
    "shell-pg: ## PostgreSQL shell'e bağlan" \
    "${T}\$(COMPOSE) exec pep-pg psql -U \$\$(grep PEP_PG_USER .env.pep | cut -d= -f2) \$\$(grep PEP_PG_DB .env.pep | cut -d= -f2)" \
    "" \
    "help: ## Kullanılabilir komutları listele" \
    "${T}@echo \"\"" \
    "${T}@echo \"  PEP Crawler — Kullanılabilir Komutlar\"" \
    "${T}@echo \"\"" \
    "${T}@grep -E '^[a-zA-Z_-]+:.*?## .*\$\$' \$(MAKEFILE_LIST) | awk 'BEGIN {FS = \":.*?## \"}; {printf \"  \\033[36m%-15s\\033[0m %s\\n\", \$\$1, \$\$2}'" \
    "${T}@echo \"\""
}

write_makefile > "$MAKEFILE_FILE"
ok "$MAKEFILE_FILE oluşturuldu"

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 5 — .env.pep yapılandırması
# ═══════════════════════════════════════════════════════════════════════════════
header 5 "Ortam yapılandırması (.env.pep)"

SKIP_ENV=false
PG_VOLUME_EXISTS=false
docker volume inspect aml-pep_pep_pg_data &>/dev/null 2>&1 && PG_VOLUME_EXISTS=true || true

if [[ -f "$ENV_FILE" ]]; then
  if [[ "$PG_VOLUME_EXISTS" == "true" ]]; then
    # PostgreSQL verisi mevcut: şifre değiştirilirse auth hatası olur.
    warn "$ENV_FILE ve PostgreSQL verisi zaten mevcut — mevcut yapılandırma korunuyor."
    warn "Sıfırdan başlamak için: docker compose -f $COMPOSE_FILE --env-file $ENV_FILE down -v"
    SKIP_ENV=true
  else
    warn "$ENV_FILE zaten mevcut."
    ask "Üzerine yaz ve yeniden yapılandır? [e/H]: "
    read -r OVERWRITE
    [[ "$OVERWRITE" =~ ^[Ee]$ ]] || SKIP_ENV=true
  fi
fi

if [[ "$SKIP_ENV" == "true" ]]; then
  info "Mevcut $ENV_FILE kullanılıyor"
  if [[ -n "$LICENSE_TOKEN" ]]; then
    if grep -q '^LICENSE_TOKEN=' "$ENV_FILE" 2>/dev/null; then
      sed -i.bak "s|^LICENSE_TOKEN=.*|LICENSE_TOKEN=$LICENSE_TOKEN|" "$ENV_FILE" && rm -f "${ENV_FILE}.bak"
    else
      printf '\nLICENSE_TOKEN=%s\n' "$LICENSE_TOKEN" >> "$ENV_FILE"
    fi
    ok "LICENSE_TOKEN .env.pep dosyasına yazıldı"
  fi
else
  gen_pass() { openssl rand -hex 20 2>/dev/null || echo "CHANGE_ME_$(date +%s)"; }
  gen_key()  { openssl rand -hex 32 2>/dev/null || echo "CHANGE_ME_KEY_$(date +%s)"; }

  echo ""
  echo -e "  ${YELLOW}Enter'a basarsanız parantez içindeki değer kullanılır.${RESET}"
  echo ""

  rval() {
    local label="$1" default="$2" secret="${3:-}" VAL=""
    ask "$label [$default]: " >&2
    if [[ "$secret" == "s" ]]; then read -rs VAL || true; echo "" >&2; else read -r VAL || true; fi
    echo "${VAL:-$default}"
  }

  echo -e "  ${BOLD}— Veritabanı —${RESET}"
  PG_USER="$(rval  'Kullanıcı adı'  'pep_user')"
  PG_PASS="$(rval  'Şifre'          "$(gen_pass)" s)"
  PG_DB="$(rval    'DB adı'         'pep_crawler')"

  echo -e "\n  ${BOLD}— Servis —${RESET}"
  API_PORT="$(rval 'API port'        '8081')"

  echo -e "\n  ${BOLD}— Admin UI —${RESET}"
  ADMIN_PASS="$(rval 'Admin şifresi' "$(gen_pass)" s)"

  cat > "$ENV_FILE" <<ENVEOF
# PEP Crawler — Bağımsız Kurulum Değişkenleri
# Oluşturulma tarihi : $(date '+%Y-%m-%d %H:%M:%S')
# Versiyon           : $VERSION
# UYARI: Bu dosyayı asla git'e eklemeyin!

REGISTRY=$REGISTRY
PEP_IMAGE_TAG=$VERSION

# GitLab deploy token — make login / make update komutları bu değerleri kullanır
REGISTRY_USER=$REGISTRY_USER
REGISTRY_TOKEN=$REGISTRY_TOKEN

PEP_PG_USER=$PG_USER
PEP_PG_PASSWORD=$PG_PASS
PEP_PG_DB=$PG_DB

PEP_API_PORT=$API_PORT

ADMIN_PASSWORD=$ADMIN_PASS

# ── Lisans ────────────────────────────────────────────────────
FINGERPRINT=$FP_HASH
LICENSE_TOKEN=$LICENSE_TOKEN
ENVEOF

  ok ".env.pep oluşturuldu"
fi

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 6 — Image çek + servisleri başlat
# ═══════════════════════════════════════════════════════════════════════════════
header 6 "Image çekiliyor ve servisler başlatılıyor"

info "${REGISTRY}/pep-crawler:${VERSION} çekiliyor..."
docker pull --platform linux/amd64 "${REGISTRY}/pep-crawler:${VERSION}" \
  || die "Image çekilemedi. Versiyon mevcut mu? Registry token'ını kontrol edin."
ok "pep-crawler:${VERSION} hazır"

echo ""
docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" up -d \
  || die "Servisler başlatılamadı. Migration hatası için: docker compose -f $COMPOSE_FILE logs pep-migrate"
echo ""

info "Servis hazır olana kadar bekleniyor (maks 60 saniye)..."
elapsed=0
status="missing"
while [[ $elapsed -lt 60 ]]; do
  CONTAINER_ID="$(docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" ps -q pep-api 2>/dev/null | head -1 || true)"
  if [[ -n "$CONTAINER_ID" ]]; then
    status="$(docker inspect --format='{{.State.Health.Status}}' "$CONTAINER_ID" 2>/dev/null || echo "missing")"
    [[ "$status" == "healthy" ]] && break
  fi
  sleep 3; elapsed=$((elapsed + 3))
done

if [[ "$status" == "healthy" ]]; then
  ok "pep-api sağlıklı"
else
  warn "pep-api henüz 'healthy' değil — log için: make logs-api"
fi

# ── Sonuç raporu ──────────────────────────────────────────────────────────────
HOST_IP="$(ip route get 1 2>/dev/null | awk 'NR==1{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' \
  || hostname -I 2>/dev/null | awk '{print $1}' \
  || hostname -i 2>/dev/null | awk '{print $1}' \
  || echo "localhost")"
API_PORT_VAL="$(grep '^PEP_API_PORT' "$ENV_FILE" 2>/dev/null | cut -d= -f2 || echo 8081)"

echo ""
echo -e "${BOLD}╔══════════════════════════════════════════════════════════╗${RESET}"
echo -e "${BOLD}║         PEP Crawler kurulumu tamamlandı ✓               ║${RESET}"
echo -e "${BOLD}╠══════════════════════════════════════════════════════════╣${RESET}"
printf "${BOLD}║  %-54s ║${RESET}\n" "Versiyon  : $VERSION"
printf "${BOLD}║  %-54s ║${RESET}\n" "API       : http://${HOST_IP}:${API_PORT_VAL}"
printf "${BOLD}║  %-54s ║${RESET}\n" "Sağlık    : http://${HOST_IP}:${API_PORT_VAL}/healthz"
printf "${BOLD}║  %-54s ║${RESET}\n" "Admin UI  : http://${HOST_IP}:${API_PORT_VAL}/admin"
printf "${BOLD}║  %-54s ║${RESET}\n" "Tarama    : POST /v1/screen"
echo -e "${BOLD}╠══════════════════════════════════════════════════════════╣${RESET}"
echo -e "${BOLD}║  Komutlar (kurulum dizininde make ile çalıştırın):      ║${RESET}"
echo -e "${BOLD}║    make sync              PEP listelerini senkronize et  ║${RESET}"
echo -e "${BOLD}║    make logs              Logları canlı izle             ║${RESET}"
echo -e "${BOLD}║    make status            Servis durumlarını göster      ║${RESET}"
echo -e "${BOLD}║    make down              Servisleri durdur              ║${RESET}"
echo -e "${BOLD}║    make update VERSION=v2 Yeni versiyona güncelle        ║${RESET}"
echo -e "${BOLD}║    make help              Tüm komutları listele          ║${RESET}"
echo -e "${BOLD}╚══════════════════════════════════════════════════════════╝${RESET}"

echo ""
echo -e "${BOLD}  ══════════════════════════════════════════════════════════${RESET}"
echo -e "${BOLD}  Lisans Durumu${RESET}"
echo -e "${BOLD}  ══════════════════════════════════════════════════════════${RESET}"
echo ""
echo -e "  Parmak izi : ${GREEN}${BOLD}$FP_HASH${RESET}"
echo ""
if [[ -n "$LICENSE_TOKEN" ]]; then
  ok "LICENSE_TOKEN .env.pep dosyasına kaydedildi"
  warn "Servisleri yeniden başlatın: make down && make up"
else
  warn "Lisans token girilmedi. Parmak izini satıcıya göndererek lisans alın."
  echo -e "  Lisans alındıktan sonra .env.pep dosyasına ekleyin:"
  echo -e "    ${YELLOW}LICENSE_TOKEN${RESET}=<jwt değeri>"
  echo -e "  Ardından: ${BOLD}make down && make up${RESET}"
fi
echo ""
