#!/usr/bin/env bash
# KYT Platform — Otomatik Kurulum Sihirbazı
# Kullanım: bash setup.sh [--version v1.2.3] [--skip-login]

set -euo pipefail
IFS=$'\n\t'

# ── Renk sabitleri ─────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; BOLD='\033[1m'; RESET='\033[0m'

info()    { echo -e "${BLUE}  →${RESET} $*"; }
ok()      { echo -e "${GREEN}  ✓${RESET} $*"; }
warn()    { echo -e "${YELLOW}  !${RESET} $*"; }
die()     { echo -e "${RED}  ✗ HATA:${RESET} $*" >&2; exit 1; }
header()  { echo -e "\n${BOLD}[$1/$TOTAL_STEPS] $2${RESET}"; }
ask()     { printf "${BOLD}  %-40s${RESET}" "$1"; }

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

# ── Repo kökü ─────────────────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$SCRIPT_DIR/README.md" ]]; then
  ROOT_DIR="$SCRIPT_DIR"
else
  ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
fi
cd "$ROOT_DIR"

# ── Sabitler ──────────────────────────────────────────────────────────────────
REGISTRY="registry.gitlab.com/lenatech1/kyt"
COMPOSE_FILE="docker-compose.prod.yml"
MAKEFILE_FILE="Makefile"
ENV_FILE=".env.prod"
TOTAL_STEPS=7
VERSION="latest"
SKIP_LOGIN=false
REGISTRY_TOKEN="gldt-GsFhhWcQz8-NHmWuQmzF"
REGISTRY_USER="gitlab+deploy-token-13705770"

# Tüm servis image'ları
IMAGES=(pep-crawler kyt-decision kyt-sar kyt-worker kyt-ml kyt-admin)

# Sağlık kontrolü yapılacak container'lar (compose servis adı → beklenen durum)
HEALTH_CHECKS=(pep-api kyt-decision kyt-sar kyt-ml)

# ── Argümanlar ────────────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --version)    VERSION="$2"; shift 2 ;;
    --skip-login) SKIP_LOGIN=true; shift ;;
    --token)      REGISTRY_TOKEN="$2"; shift 2 ;;
    --token-user) REGISTRY_USER="$2"; shift 2 ;;
    --help|-h)
      echo "Kullanım: bash setup.sh [seçenekler]"
      echo ""
      echo "  --version v1.2.3        Kurulacak image versiyonu (varsayılan: son git tag)"
      echo "  --skip-login            Registry login adımını atla (token zaten aktifse)"
      echo "  --token TOKEN           GitLab deploy token değeri"
      echo "  --token-user KULLANICI  Deploy token kullanıcı adı"
      echo ""
      exit 0 ;;
    *) die "Bilinmeyen argüman: $1. Yardım için --help kullanın." ;;
  esac
done

# Mevcut .env.prod varsa kayıtlı token'ı oku (CLI argümanı önceliklidir)
if [[ -f "$ENV_FILE" ]]; then
  [[ -z "$REGISTRY_TOKEN" ]] && REGISTRY_TOKEN="$(grep '^REGISTRY_TOKEN=' "$ENV_FILE" 2>/dev/null | cut -d= -f2-)" || true
  [[ -z "$REGISTRY_USER"  ]] && REGISTRY_USER="$(grep '^REGISTRY_USER='  "$ENV_FILE" 2>/dev/null | cut -d= -f2-)" || true
fi

# ── Başlık ─────────────────────────────────────────────────────────────────────
tput clear 2>/dev/null || printf '\033c' 2>/dev/null || true
echo ""
echo -e "${BOLD}╔══════════════════════════════════════════════════╗${RESET}"
echo -e "${BOLD}║       KYT Platform — Kurulum Sihirbazı          ║${RESET}"
echo -e "${BOLD}║       TCMB/MASAK Uyumlu AML Karar Motoru        ║${RESET}"
echo -e "${BOLD}╚══════════════════════════════════════════════════╝${RESET}"
echo ""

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
  if command -v "$1" &>/dev/null; then
    ok "$1 mevcut"
  else
    die "$1 bulunamadı — lütfen kurun: $2"
  fi
}

need_cmd docker "https://docs.docker.com/engine/install/"
need_cmd curl   "apt install curl  /  brew install curl"

if docker compose version &>/dev/null 2>&1; then
  ok "docker compose v2 mevcut"
else
  die "docker compose v2 bulunamadı. Docker Engine 20.10+ kurun."
fi

if ! docker info &>/dev/null 2>&1; then
  die "Docker daemon çalışmıyor. 'sudo systemctl start docker' komutunu deneyin."
fi

ok "Tüm ön koşullar sağlandı"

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
elif docker pull "${REGISTRY}/pep-crawler:${VERSION}" --quiet &>/dev/null 2>&1; then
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
# ADIM 4 — docker-compose.prod.yml ve Makefile oluştur
# ═══════════════════════════════════════════════════════════════════════════════
header 4 "Yapılandırma dosyaları oluşturuluyor"

cat > "$COMPOSE_FILE" <<'COMPOSE_EOF'
# KYT Platform — Prod Kurulum
# Bu dosya setup.sh tarafından otomatik oluşturulmuştur.
name: kyt-prod

networks:
  kyt-network:
    driver: bridge

volumes:
  pep_pg_data:
  pep_pg_wal:
  pep_redis_data:
  dec_pg_data:
  sar_pg_data:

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
    networks: [kyt-network]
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
    networks: [kyt-network]
    healthcheck:
      test: ["CMD", "redis-cli", "ping"]
      interval: 5s
      timeout: 3s
      retries: 10
    restart: unless-stopped

  dec-pg:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: ${DEC_PG_USER}
      POSTGRES_PASSWORD: ${DEC_PG_PASSWORD}
      POSTGRES_DB: ${DEC_PG_DB}
    volumes:
      - dec_pg_data:/var/lib/postgresql/data
    networks: [kyt-network]
    healthcheck:
      test: ["CMD-SHELL", "psql -U ${DEC_PG_USER} -d ${DEC_PG_DB} -c 'SELECT 1' > /dev/null 2>&1"]
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 10s
    restart: unless-stopped

  sar-pg:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: ${SAR_PG_USER}
      POSTGRES_PASSWORD: ${SAR_PG_PASSWORD}
      POSTGRES_DB: ${SAR_PG_DB}
    volumes:
      - sar_pg_data:/var/lib/postgresql/data
    networks: [kyt-network]
    healthcheck:
      test: ["CMD-SHELL", "psql -U ${SAR_PG_USER} -d ${SAR_PG_DB} -c 'SELECT 1' > /dev/null 2>&1"]
      interval: 5s
      timeout: 5s
      retries: 20
      start_period: 10s
    restart: unless-stopped

  pep-migrate:
    image: ${REGISTRY}/pep-crawler:${PEP_IMAGE_TAG:-latest}
    platform: linux/amd64
    entrypoint: ["/app/pep-migrate"]
    environment:
      DATABASE_URL: postgres://${PEP_PG_USER}:${PEP_PG_PASSWORD}@pep-pg:5432/${PEP_PG_DB}?sslmode=disable
    networks: [kyt-network]
    depends_on:
      pep-pg:
        condition: service_healthy
    restart: "no"

  dec-migrate:
    image: ${REGISTRY}/kyt-decision:${DEC_IMAGE_TAG:-latest}
    platform: linux/amd64
    entrypoint: ["/app/dec-migrate"]
    environment:
      DATABASE_URL: postgres://${DEC_PG_USER}:${DEC_PG_PASSWORD}@dec-pg:5432/${DEC_PG_DB}?sslmode=disable
    networks: [kyt-network]
    depends_on:
      dec-pg:
        condition: service_healthy
    restart: "no"

  sar-migrate:
    image: ${REGISTRY}/kyt-sar:${SAR_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      DATABASE_URL: postgres://${SAR_PG_USER}:${SAR_PG_PASSWORD}@sar-pg:5432/${SAR_PG_DB}?sslmode=disable
    networks: [kyt-network]
    depends_on:
      sar-pg:
        condition: service_healthy
    restart: "no"

  pep-api:
    image: ${REGISTRY}/pep-crawler:${PEP_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      DATABASE_URL: postgres://${PEP_PG_USER}:${PEP_PG_PASSWORD}@pep-pg:5432/${PEP_PG_DB}?sslmode=disable
      REDIS_ADDR: pep-redis:6379
      PORT: "8081"
      API_KEYS: ${PEP_API_KEYS}
      LICENSE_TOKEN: ${LICENSE_TOKEN:-}
      FINGERPRINT: ${FINGERPRINT:-}
    ports:
      - "${PEP_API_PORT:-8081}:8081"
    networks: [kyt-network]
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

  kyt-decision:
    image: ${REGISTRY}/kyt-decision:${DEC_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      DATABASE_URL: postgres://${DEC_PG_USER}:${DEC_PG_PASSWORD}@dec-pg:5432/${DEC_PG_DB}?sslmode=disable
      PEP_API_URL: http://pep-api:8081
      PEP_API_KEYS: ${PEP_API_KEYS}
      DEC_API_KEYS: ${DEC_API_KEYS}
      LICENSE_TOKEN: ${LICENSE_TOKEN:-}
      FINGERPRINT: ${FINGERPRINT:-}
      PORT: "8080"
    ports:
      - "${DEC_API_PORT:-8080}:8080"
    networks: [kyt-network]
    depends_on:
      dec-pg:
        condition: service_healthy
      pep-api:
        condition: service_healthy
      dec-migrate:
        condition: service_completed_successfully
    healthcheck:
      test: ["CMD-SHELL", "wget -qO- http://localhost:8080/healthz || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s
    restart: unless-stopped

  kyt-sar:
    image: ${REGISTRY}/kyt-sar:${SAR_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      DATABASE_URL: postgres://${SAR_PG_USER}:${SAR_PG_PASSWORD}@sar-pg:5432/${SAR_PG_DB}?sslmode=disable
      DECISION_API_URL: http://kyt-decision:8080
      SAR_API_KEY: ${SAR_API_KEY}
      LICENSE_TOKEN: ${LICENSE_TOKEN:-}
      FINGERPRINT: ${FINGERPRINT:-}
      PORT: "8083"
    ports:
      - "${SAR_API_PORT:-8083}:8083"
    networks: [kyt-network]
    depends_on:
      sar-pg:
        condition: service_healthy
      kyt-decision:
        condition: service_healthy
      sar-migrate:
        condition: service_completed_successfully
    healthcheck:
      test: ["CMD-SHELL", "wget -qO- http://localhost:8083/healthz || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s
    restart: unless-stopped

  kyt-worker:
    image: ${REGISTRY}/kyt-worker:${WORKER_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      DECISION_API_URL: http://kyt-decision:8080
      SAR_API_URL: http://kyt-sar:8083
      DEC_API_KEYS: ${DEC_API_KEYS}
      SAR_API_KEY: ${SAR_API_KEY}
      LICENSE_TOKEN: ${LICENSE_TOKEN:-}
      FINGERPRINT: ${FINGERPRINT:-}
    networks: [kyt-network]
    depends_on:
      kyt-decision:
        condition: service_healthy
      kyt-sar:
        condition: service_healthy
    restart: unless-stopped

  kyt-ml:
    image: ${REGISTRY}/kyt-ml:${ML_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      PORT: "8082"
      LICENSE_TOKEN: ${LICENSE_TOKEN:-}
      FINGERPRINT: ${FINGERPRINT:-}
    ports:
      - "${ML_API_PORT:-8082}:8082"
    networks: [kyt-network]
    healthcheck:
      test: ["CMD-SHELL", "wget -qO- http://localhost:8082/healthz || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s
    restart: unless-stopped

  kyt-admin:
    image: ${REGISTRY}/kyt-admin:${ADMIN_IMAGE_TAG:-latest}
    platform: linux/amd64
    environment:
      DECISION_API_URL: http://kyt-decision:8080
      SAR_API_URL: http://kyt-sar:8083
      PEP_API_URL: http://pep-api:8081
      ML_API_URL: http://kyt-ml:8082
      ADMIN_API_KEY: ${ADMIN_API_KEY}
      LICENSE_TOKEN: ${LICENSE_TOKEN:-}
      FINGERPRINT: ${FINGERPRINT:-}
      PORT: "3000"
    ports:
      - "${ADMIN_PORT:-3000}:3000"
    networks: [kyt-network]
    depends_on:
      pep-api:
        condition: service_healthy
      kyt-decision:
        condition: service_healthy
      kyt-sar:
        condition: service_healthy
      kyt-ml:
        condition: service_healthy
    restart: unless-stopped

  pep-sync:
    image: ${REGISTRY}/pep-crawler:${PEP_IMAGE_TAG:-latest}
    platform: linux/amd64
    entrypoint: ["/app/pep-crawler"]
    environment:
      DATABASE_URL: postgres://${PEP_PG_USER}:${PEP_PG_PASSWORD}@pep-pg:5432/${PEP_PG_DB}?sslmode=disable
      REDIS_ADDR: pep-redis:6379
    networks: [kyt-network]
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

write_makefile() {
  local T=$'\t'
  printf '%s\n' \
    "# KYT Platform — Yönetim Makefile" \
    "# Bu dosya setup.sh tarafından otomatik oluşturulmuştur." \
    "" \
    "COMPOSE = docker compose -f docker-compose.prod.yml --env-file .env.prod" \
    "" \
    ".PHONY: prod-up prod-down prod-sync prod-logs prod-status prod-login prod-update help" \
    "" \
    "prod-up: ## Tüm servisleri başlat" \
    "${T}\$(COMPOSE) up -d" \
    "" \
    "prod-down: ## Tüm servisleri durdur" \
    "${T}\$(COMPOSE) down" \
    "" \
    "prod-sync: ## PEP listelerini senkronize et" \
    "${T}\$(COMPOSE) --profile sync run --rm pep-sync" \
    "" \
    "prod-logs: ## Tüm servis loglarını canlı izle" \
    "${T}\$(COMPOSE) logs -f" \
    "" \
    "prod-status: ## Container durumlarını göster" \
    "${T}\$(COMPOSE) ps" \
    "" \
    "prod-login: ## GitLab registry'ye giriş yap" \
    "${T}@REGISTRY_TOKEN=\$\$(grep '^REGISTRY_TOKEN=' .env.prod | cut -d= -f2-); \\" \
    "${T}REGISTRY_USER=\$\$(grep '^REGISTRY_USER=' .env.prod | cut -d= -f2-); \\" \
    "${T}if [ -z \"\$\$REGISTRY_TOKEN\" ]; then echo '  HATA: .env.prod içinde REGISTRY_TOKEN tanımlı değil'; exit 1; fi; \\" \
    "${T}echo \"\$\$REGISTRY_TOKEN\" | docker login registry.gitlab.com -u \"\$\$REGISTRY_USER\" --password-stdin" \
    "" \
    "prod-update: ## Yeni versiyona güncelle — kullanım: make prod-update VERSION=v2.0.0" \
    "${T}@[ -n \"\$(VERSION)\" ] || (echo \"  Kullanım: make prod-update VERSION=v2.0.0\" && exit 1)" \
    "${T}\$(MAKE) prod-login" \
    "${T}sed -i.bak -e \"s/^PEP_IMAGE_TAG=.*/PEP_IMAGE_TAG=\$(VERSION)/\" -e \"s/^DEC_IMAGE_TAG=.*/DEC_IMAGE_TAG=\$(VERSION)/\" -e \"s/^SAR_IMAGE_TAG=.*/SAR_IMAGE_TAG=\$(VERSION)/\" -e \"s/^WORKER_IMAGE_TAG=.*/WORKER_IMAGE_TAG=\$(VERSION)/\" -e \"s/^ML_IMAGE_TAG=.*/ML_IMAGE_TAG=\$(VERSION)/\" -e \"s/^ADMIN_IMAGE_TAG=.*/ADMIN_IMAGE_TAG=\$(VERSION)/\" .env.prod && rm -f .env.prod.bak" \
    "${T}\$(COMPOSE) pull" \
    "${T}\$(COMPOSE) up -d" \
    "" \
    "help: ## Kullanılabilir komutları listele" \
    "${T}@grep -E '^[a-zA-Z_-]+:.*?## .*\$\$' \$(MAKEFILE_LIST) | awk 'BEGIN {FS = \":.*?## \"}; {printf \"  \\033[36m%-15s\\033[0m %s\\n\", \$\$1, \$\$2}'"
}

write_makefile > "$MAKEFILE_FILE"
ok "$MAKEFILE_FILE oluşturuldu"

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 5 — .env.prod yapılandırması
# ═══════════════════════════════════════════════════════════════════════════════
header 5 "Ortam yapılandırması (.env.prod)"

SKIP_ENV=false
PG_VOLUME_EXISTS=false
docker volume inspect kyt-prod_pep_pg_data &>/dev/null 2>&1 && PG_VOLUME_EXISTS=true || true

if [[ -f "$ENV_FILE" ]]; then
  if [[ "$PG_VOLUME_EXISTS" == "true" ]]; then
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
    ok "LICENSE_TOKEN .env.prod dosyasına yazıldı"
  fi
else
  gen_pass() { openssl rand -hex 20 2>/dev/null || echo "CHANGE_ME_$(date +%s)"; }
  gen_key()  { openssl rand -hex 32 2>/dev/null || echo "CHANGE_ME_KEY_$(date +%s)"; }

  echo ""
  echo -e "  ${YELLOW}Veritabanı kullanıcı adları, şifreler ve API anahtarları girilecek.${RESET}"
  echo -e "  ${YELLOW}Enter'a basarsanız parantez içindeki otomatik değer kullanılır.${RESET}"
  echo ""

  rval() {
    local label="$1" default="$2" secret="${3:-}" VAL=""
    ask "$label [$default]: " >&2
    if [[ "$secret" == "s" ]]; then read -rs VAL || true; echo "" >&2; else read -r VAL || true; fi
    echo "${VAL:-$default}"
  }

  echo -e "  ${BOLD}— pep-crawler veritabanı —${RESET}"
  PEP_PG_USER="$(rval  'Kullanıcı adı'  'pep_user')"
  PEP_PG_PASS="$(rval  'Şifre'          "$(gen_pass)" s)"
  PEP_PG_DB="$(rval    'DB adı'         'pep_crawler')"

  echo -e "\n  ${BOLD}— kyt-decision veritabanı —${RESET}"
  DEC_PG_USER="$(rval  'Kullanıcı adı'  'dec_user')"
  DEC_PG_PASS="$(rval  'Şifre'          "$(gen_pass)" s)"
  DEC_PG_DB="$(rval    'DB adı'         'kyt_decision')"

  echo -e "\n  ${BOLD}— kyt-sar veritabanı —${RESET}"
  SAR_PG_USER="$(rval  'Kullanıcı adı'  'sar_user')"
  SAR_PG_PASS="$(rval  'Şifre'          "$(gen_pass)" s)"
  SAR_PG_DB="$(rval    'DB adı'         'kyt_sar')"

  echo -e "\n  ${BOLD}— API anahtarları (boş → otomatik üretilir) —${RESET}"
  PEP_KEYS="$(rval     'pep-crawler API key'   "$(gen_key)" s)"
  DEC_KEYS="$(rval     'kyt-decision API key'  "$(gen_key)" s)"
  SAR_KEY="$(rval      'kyt-sar API key'        "$(gen_key)" s)"
  ADMIN_KEY="$(rval    'kyt-admin API key'      "$(gen_key)" s)"

  echo -e "\n  ${BOLD}— Host portları —${RESET}"
  PEP_PORT="$(rval     'pep-crawler port'   '8081')"
  DEC_PORT="$(rval     'kyt-decision port'  '8080')"
  SAR_PORT="$(rval     'kyt-sar port'       '8083')"
  ML_PORT="$(rval      'kyt-ml port'        '8082')"
  ADMIN_PORT="$(rval   'kyt-admin port'     '3000')"

  cat > "$ENV_FILE" <<ENVEOF
# KYT Platform — Prod Ortam Değişkenleri
# Oluşturulma tarihi : $(date '+%Y-%m-%d %H:%M:%S')
# Kurulum versiyonu  : $VERSION
# UYARI: Bu dosyayı asla git'e eklemeyin!

# ── Container Registry ────────────────────────────────────────
REGISTRY=$REGISTRY

# GitLab deploy token — make login / versiyon güncelleme komutları bu değerleri kullanır
REGISTRY_USER=$REGISTRY_USER
REGISTRY_TOKEN=$REGISTRY_TOKEN

# ── Docker image tag'leri ─────────────────────────────────────
PEP_IMAGE_TAG=$VERSION
DEC_IMAGE_TAG=$VERSION
SAR_IMAGE_TAG=$VERSION
WORKER_IMAGE_TAG=$VERSION
ML_IMAGE_TAG=$VERSION
ADMIN_IMAGE_TAG=$VERSION

# ── pep-crawler veritabanı ────────────────────────────────────
PEP_PG_USER=$PEP_PG_USER
PEP_PG_PASSWORD=$PEP_PG_PASS
PEP_PG_DB=$PEP_PG_DB

# ── kyt-decision veritabanı ───────────────────────────────────
DEC_PG_USER=$DEC_PG_USER
DEC_PG_PASSWORD=$DEC_PG_PASS
DEC_PG_DB=$DEC_PG_DB

# ── kyt-sar veritabanı ────────────────────────────────────────
SAR_PG_USER=$SAR_PG_USER
SAR_PG_PASSWORD=$SAR_PG_PASS
SAR_PG_DB=$SAR_PG_DB

# ── Host portları ─────────────────────────────────────────────
PEP_API_PORT=$PEP_PORT
DEC_API_PORT=$DEC_PORT
SAR_API_PORT=$SAR_PORT
ML_API_PORT=$ML_PORT
ADMIN_PORT=$ADMIN_PORT

# ── API anahtarları ───────────────────────────────────────────
PEP_API_KEYS=$PEP_KEYS
DEC_API_KEYS=$DEC_KEYS
SAR_API_KEY=$SAR_KEY
ADMIN_API_KEY=$ADMIN_KEY

# ── Lisans ────────────────────────────────────────────────────
FINGERPRINT=$FP_HASH
LICENSE_TOKEN=$LICENSE_TOKEN
ENVEOF

  ok ".env.prod oluşturuldu"
fi

# ── Env değerlerini oku (ister yeni oluşturduk, ister mevcutu kullandık)
_env() { grep "^$1=" "$ENV_FILE" 2>/dev/null | cut -d= -f2 || echo "${2:-}"; }

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 6 — Image'ları çek
# ═══════════════════════════════════════════════════════════════════════════════
header 6 "Image'lar registry'den çekiliyor (${#IMAGES[@]} servis)"

for img in "${IMAGES[@]}"; do
  info "${REGISTRY}/${img}:${VERSION} çekiliyor..."
  if docker pull "${REGISTRY}/${img}:${VERSION}"; then
    ok "${img}:${VERSION} hazır"
  else
    die "${img}:${VERSION} çekilemedi. 'make tag' ile bu versiyon oluşturuldu mu?"
  fi
done

# ═══════════════════════════════════════════════════════════════════════════════
# ADIM 7 — Servisleri başlat
# ═══════════════════════════════════════════════════════════════════════════════
header 7 "Servisler başlatılıyor"

docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" up -d \
  || die "Servisler başlatılamadı. Loglar için: docker compose -f $COMPOSE_FILE --env-file $ENV_FILE logs"
echo ""

info "Servisler hazır olana kadar bekleniyor (maks 90 saniye)..."

wait_healthy() {
  local svc="$1" timeout=90 elapsed=0
  local container="kyt-prod-${svc}-1"
  while [[ $elapsed -lt $timeout ]]; do
    local status
    status="$(docker inspect --format='{{.State.Health.Status}}' "$container" 2>/dev/null || echo "missing")"
    case "$status" in
      healthy) return 0 ;;
      missing) sleep 3; elapsed=$((elapsed+3)) ;;
      *)       sleep 3; elapsed=$((elapsed+3)) ;;
    esac
  done
  return 1
}

ALL_HEALTHY=true
for svc in "${HEALTH_CHECKS[@]}"; do
  if wait_healthy "$svc"; then
    ok "$svc sağlıklı"
  else
    warn "$svc henüz 'healthy' değil — loglar: docker compose -f $COMPOSE_FILE logs $svc"
    ALL_HEALTHY=false
  fi
done

# ── PEP senkron önerisi ───────────────────────────────────────────────────────
echo ""
if [[ "$ALL_HEALTHY" == "true" ]]; then
  warn "İlk kurulumda PEP listelerini senkronize etmeyi unutmayın:"
  echo "       make prod-sync"
fi

# ── Sonuç raporu ──────────────────────────────────────────────────────────────
HOST_IP="$(ip route get 1 2>/dev/null | awk 'NR==1{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' \
  || hostname -I 2>/dev/null | awk '{print $1}' \
  || hostname -i 2>/dev/null | awk '{print $1}' \
  || echo "localhost")"
P_PEP="$(_env PEP_API_PORT 8081)"
P_DEC="$(_env DEC_API_PORT 8080)"
P_SAR="$(_env SAR_API_PORT 8083)"
P_ML="$(_env ML_API_PORT 8082)"
P_ADM="$(_env ADMIN_PORT 3000)"

echo ""
echo -e "${BOLD}╔══════════════════════════════════════════════════════════╗${RESET}"
echo -e "${BOLD}║        KYT Platform kurulumu tamamlandı ✓               ║${RESET}"
echo -e "${BOLD}╠══════════════════════════════════════════════════════════╣${RESET}"
printf "${BOLD}║  %-54s ║${RESET}\n" "Versiyon     : $VERSION"
printf "${BOLD}║  %-54s ║${RESET}\n" "pep-crawler  : http://${HOST_IP}:${P_PEP}"
printf "${BOLD}║  %-54s ║${RESET}\n" "kyt-decision : http://${HOST_IP}:${P_DEC}"
printf "${BOLD}║  %-54s ║${RESET}\n" "kyt-sar      : http://${HOST_IP}:${P_SAR}"
printf "${BOLD}║  %-54s ║${RESET}\n" "kyt-ml       : http://${HOST_IP}:${P_ML}"
printf "${BOLD}║  %-54s ║${RESET}\n" "kyt-admin    : http://${HOST_IP}:${P_ADM}"
echo -e "${BOLD}╠══════════════════════════════════════════════════════════╣${RESET}"
echo -e "${BOLD}║  Loglar  : docker compose -f docker-compose.prod.yml \\ ║${RESET}"
echo -e "${BOLD}║            --env-file .env.prod logs -f                 ║${RESET}"
echo -e "${BOLD}║  Durdur  : make prod-down                               ║${RESET}"
echo -e "${BOLD}║  PEP sync: make prod-sync                               ║${RESET}"
echo -e "${BOLD}║  Güncelle: bash setup/setup.sh --version v2.0.0         ║${RESET}"
echo -e "${BOLD}╚══════════════════════════════════════════════════════════╝${RESET}"

echo ""
echo -e "${BOLD}  ══════════════════════════════════════════════════════════${RESET}"
echo -e "${BOLD}  Lisans Durumu${RESET}"
echo -e "${BOLD}  ══════════════════════════════════════════════════════════${RESET}"
echo ""
echo -e "  Parmak izi : ${GREEN}${BOLD}$FP_HASH${RESET}"
echo ""
if [[ -n "$LICENSE_TOKEN" ]]; then
  ok "LICENSE_TOKEN .env.prod dosyasına kaydedildi"
  warn "Servisleri yeniden başlatın: make prod-down && make prod-up"
else
  warn "Lisans token girilmedi. Parmak izini satıcıya göndererek lisans alın."
  echo -e "  Lisans alındıktan sonra .env.prod dosyasına ekleyin:"
  echo -e "    ${YELLOW}LICENSE_TOKEN${RESET}=<jwt değeri>"
  echo -e "  Ardından: ${BOLD}make prod-down && make prod-up${RESET}"
fi
echo ""
