# KYT AML — Kurulum Kılavuzu

Bu repoda iki bağımsız kurulum scripti bulunur. Hangisini kullanacağınız satın aldığınız ürüne göre belirlenir:

| Script | Ürün | İçerik |
|--------|------|--------|
| `setup.sh` | **KYT Platform** | Tam AML platformu: karar motoru, PEP tarama, ŞİT raporlama, ML servisi, admin paneli |
| `pep-standalone.sh` | **PEP Crawler** | Yalnızca yaptırım / PEP tarama servisi — hafif, bağımsız kurulum |

---

## İçindekiler

- [1. KYT Platform — Tam Kurulum (setup.sh)](#1-kyt-platform--tam-kurulum)
- [2. PEP Crawler — Bağımsız Kurulum (pep-standalone.sh)](#2-pep-crawler--bağımsız-kurulum)

---

## 1. KYT Platform — Tam Kurulum

`setup.sh` altı servisi tek seferde kurar ve yapılandırır.

### Ön Koşullar

| Gereksinim | Sürüm | Kurulum |
|---|---|---|
| Docker Engine | 20.10+ | https://docs.docker.com/engine/install/ |
| Docker Compose | v2 (plugin) | Docker Engine ile birlikte gelir |
| curl | herhangi | `apt install curl` |

> **Minimum sistem gereksinimleri:** 4 vCPU · 8 GB RAM · 40 GB disk

### Lisans

Script çalıştırıldığında ilk adım olarak sunucunun **parmak izini** hesaplar ve ekranda gösterir:

```
  Sunucu Parmak İzi
  Girdi : hostname=sunucu|mac=aa:bb:cc:dd:ee:ff
  Hash  : 3f7a9c2b1d...

  Lisans tokenınız var mı? [e/H]:
```

1. `Hash` değerini kopyalayıp satıcıya gönderin.
2. Satıcı size bir `LICENSE_TOKEN` (JWT formatında) iletir.
3. Token elinizde varsa `e` yazarak yapıştırın — `.env.prod` dosyasına otomatik kaydedilir.
4. Token henüz gelmemişse `H` ile kuruluma devam edin; lisansı sonradan aktive edebilirsiniz.

**Lisansı sonradan aktive etmek için:**

```bash
# .env.prod dosyasını düzenleyin:
LICENSE_TOKEN=<satıcıdan alınan jwt değeri>

# Servisleri yeniden başlatın:
make prod-down && make prod-up
```

### Adım Adım Kurulum

Scripti dağıtım paketinin kök dizininde çalıştırın:

```bash
bash setup/setup.sh
```

| Adım | İşlem |
|------|-------|
| 1 | Docker ve Docker Compose varlığını kontrol eder |
| 2 | Kurulacak versiyonu belirler |
| 3 | Container Registry'ye giriş yapar |
| 4 | `.env.prod` yapılandırma dosyasını interaktif oluşturur |
| 5 | 6 servisin Docker image'larını çeker |
| 6 | Servisleri başlatır ve sağlık kontrolü yapar |

**Script seçenekleri:**

```bash
# Belirli bir versiyon kur
bash setup/setup.sh --version v1.2.0

# Registry girişini atla (token zaten aktifse)
bash setup/setup.sh --skip-login

# Her ikisi birden
bash setup/setup.sh --version v1.2.0 --skip-login
```

### İlk Kurulum Sonrası

Servisler ayağa kalktıktan sonra PEP listelerini yükleyin:

```bash
make prod-sync
```

İlk senkron OpenSanctions verisini de içerdiğinden 5–20 dakika sürebilir. Sonraki senkronlar yalnızca delta değişiklikleri çeker. İlerlemeyi izlemek için:

```bash
make prod-logs
```

### Yönetim Komutları

Dağıtım paketinin kök dizininde çalıştırın:

| Komut | Açıklama |
|-------|----------|
| `make prod-up` | Tüm servisleri başlat |
| `make prod-down` | Tüm servisleri durdur |
| `make prod-sync` | PEP listelerini senkronize et |
| `make prod-logs` | Tüm servis loglarını canlı izle |
| `make prod-status` | Container durumlarını göster |

Makefile olmadan doğrudan Docker Compose ile de yönetebilirsiniz:

```bash
# Başlat
docker compose -f docker-compose.prod.yml --env-file .env.prod up -d

# Durdur
docker compose -f docker-compose.prod.yml --env-file .env.prod down

# Belirli servisin logları
docker compose -f docker-compose.prod.yml --env-file .env.prod logs -f kyt-decision

# Durum
docker compose -f docker-compose.prod.yml --env-file .env.prod ps
```

### Versiyon Güncelleme

```bash
bash setup/setup.sh --version v2.0.0 --skip-login
```

Script `.env.prod` üzerine yazmak isteyip istemediğinizi sorar. **H (Hayır)** seçerek mevcut yapılandırmayı koruyun — yalnızca image'lar güncellenir.

### Servisler ve Portlar

| Servis | Varsayılan Port | Açıklama |
|--------|-----------------|----------|
| `pep-crawler` | `8081` | PEP / yaptırım tarama API |
| `kyt-decision` | `8080` | AML karar motoru API |
| `kyt-sar` | `8083` | Şüpheli işlem bildirimi (ŞİT) API |
| `kyt-worker` | — | Arka plan arşivleme ve webhook işçisi |
| `kyt-ml` | `8082` | LightGBM fraud skoru API |
| `kyt-admin` | `3000` | Yönetim paneli |

Port numaraları `.env.prod` içinde değiştirilebilir: `PEP_API_PORT`, `DEC_API_PORT`, `SAR_API_PORT`, `ML_API_PORT`, `ADMIN_PORT`.

### Yapılandırma Referansı (`.env.prod`)

| Değişken | Açıklama | Varsayılan |
|---|---|---|
| `PEP_PG_USER / PASSWORD / DB` | pep-crawler PostgreSQL bağlantısı | Script tarafından üretilir |
| `DEC_PG_USER / PASSWORD / DB` | kyt-decision PostgreSQL bağlantısı | Script tarafından üretilir |
| `SAR_PG_USER / PASSWORD / DB` | kyt-sar PostgreSQL bağlantısı | Script tarafından üretilir |
| `PEP_API_KEYS` | pep-crawler API anahtarları (virgülle ayrılmış) | Script tarafından üretilir |
| `DEC_API_KEYS` | kyt-decision API anahtarları | Script tarafından üretilir |
| `SAR_API_KEY` | kyt-sar API anahtarı | Script tarafından üretilir |
| `ADMIN_API_KEY` | Yönetim paneli API anahtarı | Script tarafından üretilir |
| `PEP_API_PORT` | pep-crawler dış portu | `8081` |
| `DEC_API_PORT` | kyt-decision dış portu | `8080` |
| `SAR_API_PORT` | kyt-sar dış portu | `8083` |
| `ML_API_PORT` | kyt-ml dış portu | `8082` |
| `ADMIN_PORT` | Yönetim paneli dış portu | `3000` |
| `FINGERPRINT` | Sunucu parmak izi hash | Script tarafından hesaplanır |
| `LICENSE_TOKEN` | Lisans JWT token | Satıcıdan alınır |

> **Güvenlik:** `.env.prod` gizli bilgiler içerir. Git'e eklemeyin, dosya izinlerini kısıtlayın: `chmod 600 .env.prod`

### Sorun Giderme

**Registry'ye erişilemiyor:**
```bash
# Token'ı manuel test edin
echo "TOKEN_DEGERI" | docker login registry.gitlab.com -u "KULLANICI_ADI" --password-stdin
```

**Servis başlamıyor:**
```bash
docker compose -f docker-compose.prod.yml --env-file .env.prod logs <servis-adı>
# Örnek: ... logs kyt-decision
```

**Migration hatası:**
Migration container'ları (`pep-migrate`, `dec-migrate`, `sar-migrate`) servis başlamadan önce otomatik çalışır:
```bash
docker compose -f docker-compose.prod.yml --env-file .env.prod logs pep-migrate
docker compose -f docker-compose.prod.yml --env-file .env.prod logs dec-migrate
```

**Servis "healthy" durumuna geçmiyor:**
```bash
docker inspect --format='{{.State.Health.Status}}' <container-adı>
make prod-logs
```

---

## 2. PEP Crawler — Bağımsız Kurulum

`pep-standalone.sh` scripti, MASAK · SPK · TBMM · OpenSanctions listelerini tarayarak **MATCH / REVIEW / CLEAR** kararı üreten bağımsız bir AML servisi kurar. KYT platformunun geri kalanını gerektirmez.

### Ön Koşullar

| Gereksinim | Sürüm | Kurulum |
|---|---|---|
| Docker Engine | 20.10+ | https://docs.docker.com/engine/install/ |
| Docker Compose | v2 (plugin) | Docker Engine ile birlikte gelir |
| curl | herhangi | `apt install curl` / `brew install curl` |

> **Minimum sistem gereksinimleri:** 2 vCPU · 4 GB RAM · 20 GB disk

### Lisans

Script çalıştırıldığında ilk adım olarak sunucunun **parmak izini** hesaplar:

```
  Sunucu Parmak İzi
  Girdi : hostname=sunucu|mac=aa:bb:cc:dd:ee:ff
  Hash  : 3f7a9c2b1d...

  Lisans tokenınız var mı? [e/H]:
```

1. `Hash` değerini kopyalayıp satıcıya gönderin.
2. Satıcıdan `LICENSE_TOKEN` alındığında `e` yazarak yapıştırın.
3. Token henüz yoksa `H` ile devam edin; sonradan aktive edebilirsiniz.

**Lisansı sonradan aktive etmek için:**

```bash
# .env.pep dosyasını düzenleyin:
LICENSE_TOKEN=<satıcıdan alınan jwt değeri>

# Servisleri yeniden başlatın:
make down && make up
```

### Adım Adım Kurulum

```bash
bash pep-standalone.sh
```

| Adım | İşlem |
|------|-------|
| 1 | Docker ve Docker Compose varlığını kontrol eder |
| 2 | Kurulacak versiyonu belirler |
| 3 | Container Registry'ye giriş yapar |
| 4 | Kurulum dizininde `docker-compose.pep-standalone.yml` ve `Makefile` oluşturur |
| 5 | `.env.pep` yapılandırma dosyasını interaktif oluşturur |
| 6 | Image'ı çeker ve servisleri başlatır |

**Script seçenekleri:**

```bash
# Belirli bir versiyon kur
bash pep-standalone.sh --version v1.2.0

# Registry girişini atla
bash pep-standalone.sh --skip-login

# Farklı bir dizine kur
bash pep-standalone.sh --dir /opt/pep-crawler

# Hepsini birden
bash pep-standalone.sh --version v1.2.0 --skip-login --dir /opt/pep-crawler
```

### Oluşturulan Dosyalar

Script tamamlandıktan sonra kurulum dizininde şu dosyalar oluşur:

```
.
├── docker-compose.pep-standalone.yml   # Servis tanımları (PostgreSQL, Redis Stack, API)
├── Makefile                            # Yönetim kısayolları
└── .env.pep                            # Gizli yapılandırma (git'e eklemeyin!)
```

### İlk Kurulum Sonrası

Servisler başladıktan sonra PEP listelerini yükleyin:

```bash
make sync
```

İlk senkron 5–15 dakika sürebilir. İlerlemeyi izlemek için:

```bash
make logs-api
```

### Yönetim Komutları

Kurulum dizininde `make <komut>` ile çalıştırın:

| Komut | Açıklama |
|-------|----------|
| `make up` | Servisleri başlat |
| `make down` | Servisleri durdur (veriler korunur) |
| `make down-clean` | Servisleri durdur ve **tüm verileri sil** (sıfırlama) |
| `make restart` | pep-api'yi yeniden başlat |
| `make sync` | PEP listelerini senkronize et (MASAK / SPK / TBMM / OpenSanctions) |
| `make logs` | Tüm servis loglarını canlı izle |
| `make logs-api` | Sadece pep-api loglarını izle |
| `make status` | Container durumlarını göster |
| `make login` | Container registry'ye giriş yap (token yenileme) |
| `make update VERSION=v2.0.0` | Yeni versiyona güncelle |
| `make shell-pg` | PostgreSQL shell'e bağlan |
| `make help` | Tüm komutları listele |

### API Hızlı Başvurusu

Tüm isteklerde `X-API-Key` başlığı zorunludur (`.env.pep` içindeki `PEP_API_KEYS` değeri):

```bash
export PEP_API_KEY="<PEP_API_KEYS değeri>"
```

#### Tekil Sorgulama

```bash
curl -X POST http://localhost:8081/v1/screen/entity \
  -H "X-API-Key: $PEP_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Ahmet Yılmaz",
    "birth_date": "1975-03-15",
    "nationality": "TR",
    "client_ref": "MUSTERI001"
  }'
```

Yanıt:

```json
{
  "status": "CLEAR",
  "score": 42,
  "matches": [],
  "screened_at": "2026-01-01T10:00:00Z"
}
```

| `status` | Skor | Açıklama |
|----------|------|----------|
| `MATCH` | ≥ 95 | Kesin eşleşme — manuel inceleme gerekli |
| `REVIEW` | 75–94 | Olası eşleşme — gözden geçirilmeli |
| `CLEAR` | < 75 | Eşleşme yok |

#### Toplu Sorgulama

```bash
curl -X POST http://localhost:8081/v1/screen/batch \
  -H "X-API-Key: $PEP_API_KEY" \
  -H "Content-Type: application/json" \
  -d '[
    {"name": "Mehmet Kaya", "client_ref": "C001"},
    {"name": "Fatma Demir", "client_ref": "C002"}
  ]'
```

#### Sürekli İzleme

```bash
# İzlemeye al — liste değişince webhook ile bildirim gelir
curl -X POST http://localhost:8081/v1/screen/monitor \
  -H "X-API-Key: $PEP_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Ahmet Yılmaz",
    "client_ref": "MUSTERI001",
    "webhook_url": "https://sizin-servisiniz.com/webhook/pep"
  }'

# İzlemeden çıkar
curl -X DELETE http://localhost:8081/v1/screen/monitor/<id> \
  -H "X-API-Key: $PEP_API_KEY"
```

#### Servis URL'leri

| URL | Açıklama |
|-----|----------|
| `http://<host>:8081/healthz` | Sağlık kontrolü |
| `http://<host>:8081/admin` | Admin UI (tarayıcıda açın) |
| `http://<host>:8081/docs` | Swagger UI — interaktif API dökümantasyonu |
| `http://<host>:8081/openapi.yaml` | OpenAPI şeması |
| `http://<host>:8081/metrics` | Prometheus metrikleri |

### Versiyon Güncelleme

```bash
make update VERSION=v2.0.0
```

`.env.pep` içindeki `PEP_IMAGE_TAG` güncellenir, yeni image çekilir, servisler yeniden başlatılır. Tüm veriler ve yapılandırma korunur.

### Veri Kaynakları

#### Türkiye — Yaptırım Listeleri

| Kaynak | Güncelleme | Kapsam |
|--------|-----------|--------|
| MASAK | Günlük | Malvarlığı dondurma ve yaptırım kararları |
| SPK | Haftalık | Sermaye piyasaları idari yaptırımları |
| Rekabet Kurumu | Haftalık | Rekabet ihlali soruşturmaları, cezalandırılan kurumlar |

#### Türkiye — PEP (Siyasi Açıdan Tanınmış Kişiler)

| Kaynak | Güncelleme | Kapsam |
|--------|-----------|--------|
| TBMM | Günlük | Milletvekilleri |
| İçişleri Bakanlığı | Günlük | Vali ve kaymakam atamaları |
| Belediye Başkanları | Haftalık | 2024 yerel seçim kazananları (81 il) |
| Resmi Gazete | Günlük | Üst düzey atama ve kararlar |
| Düzenleyici Kurum Yöneticileri | Haftalık | BDDK, SPK, EPDK vb. kurum yöneticileri |

#### Uluslararası — Temel Yaptırım Listeleri

| Kaynak | Güncelleme | Kapsam |
|--------|-----------|--------|
| ABD OFAC SDN | Günlük | Özel Olarak Belirlenen Uyruklular listesi |
| ABD OFAC Konsolide | Günlük | Tüm OFAC programları (SDN dahil geniş kapsam) |
| ABD BIS İhracat Reddi | Günlük | İhracat Reddi Kişiler Listesi (Ticaret Bakanlığı) |
| AB Konsolide Yaptırımlar | Günlük | Avrupa Birliği yaptırım listesi |
| BM Güvenlik Konseyi | Haftalık | BM yaptırım kararları |
| İngiltere OFSI / HMT | Günlük | HM Treasury — Mali yaptırımlar |
| İngiltere FCDO | Günlük | Foreign Office — Dışişleri Bakanlığı yaptırımları |
| İsviçre SECO | 12 saatte bir | İsviçre yaptırım listeleri |
| Kanada SEMA | Günlük | Özel Ekonomik Tedbirler Kanunu yaptırımları |
| Avustralya DFAT | Günlük | Dışişleri ve Ticaret Bakanlığı yaptırımları |
| Japonya MOF | Günlük | Ekonomik yaptırımlar (FEFTL) |
| Güney Kore MOF | Günlük | Ekonomik yaptırımlar |
| Hollanda EVD | Günlük | İhracat kısıtlamaları |
| BAE Yerel Terör Listesi | Günlük | BAE terör ve yaptırım listesi |
| Ukrayna NSDC | Günlük | Ukrayna Ulusal Güvenlik Konseyi yaptırımları |
| Singapur MAS | Günlük | Para Otoritesi yaptırım listesi |
| Belarus FRP | Haftalık | Yaptırım listesi |
| Fransa AMF | Günlük | İdari yaptırımlar (Finansal Piyasalar Otoritesi) |

#### Uluslararası — Diğer Riskli Kişi Listeleri

| Kaynak | Güncelleme | Kapsam |
|--------|-----------|--------|
| Interpol Kırmızı Bültenler | Günlük | Uluslararası tutuklama talepleri |
| Dünya Bankası Yaptırımları | Haftalık | Dünya Bankası projelerinden men edilen kişi/kurumlar |
| ICIJ Offshore Leaks | Aylık | Panama Papers, Pandora Papers ve diğer sızıntılar |

> **Not:** Wikidata PEP DB (~800K+ kayıt) ve Every Politician (~6M+ kayıt) kaynakları varsayılan olarak kapalıdır; Admin UI üzerinden etkinleştirilebilir. EPDK kaynağı teknik geliştirme tamamlandıktan sonra aktive edilecektir.

### Yapılandırma Referansı (`.env.pep`)

| Değişken | Açıklama | Varsayılan |
|---|---|---|
| `PEP_IMAGE_TAG` | Kurulu image versiyonu | Script tarafından belirlenir |
| `PEP_PG_USER` | PostgreSQL kullanıcı adı | `pep_user` |
| `PEP_PG_PASSWORD` | PostgreSQL şifresi | Otomatik üretilir |
| `PEP_PG_DB` | Veritabanı adı | `pep_crawler` |
| `PEP_API_PORT` | API dış portu | `8081` |
| `PEP_API_KEYS` | API anahtarları (virgülle ayrılmış) | Otomatik üretilir |
| `ADMIN_PASSWORD` | Admin UI şifresi | Otomatik üretilir |
| `FINGERPRINT` | Sunucu parmak izi hash | Script tarafından hesaplanır |
| `LICENSE_TOKEN` | Lisans JWT token | Satıcıdan alınır |

> **Güvenlik:** `.env.pep` gizli bilgiler içerir. Git'e eklemeyin, dosya izinlerini kısıtlayın: `chmod 600 .env.pep`

### Sorun Giderme

**Registry'ye erişilemiyor:**
```bash
make login
```

**pep-api başlamıyor:**
```bash
make logs-api
```

**Migration hatası:**
```bash
docker compose -f docker-compose.pep-standalone.yml logs pep-migrate
```

**Redis Stack hatası:**
Standart Redis yeterli değildir. Bloom Filter (`BF.*`) komutları için **Redis Stack** gereklidir. `docker-compose.pep-standalone.yml` içindeki `redis/redis-stack-server` image'ını değiştirmeyin.

**İlk senkron çok uzun sürüyor:**
İlk senkron OpenSanctions verisini de indirdiğinden 5–15 dakika sürebilir. Sonraki senkronlar yalnızca delta değişiklikleri çeker.
```bash
make logs-api   # ilerlemeyi izle
```
