# PEP Crawler — Bağımsız Kurulum Kılavuzu

MASAK · SPK · TBMM · OpenSanctions ve daha fazlasını tarayarak kişi ve kuruluş sorguları için **MATCH / REVIEW / CLEAR** kararı üreten bağımsız AML tarama servisi. KYT platformunun geri kalanını gerektirmez.

---

## Ön Koşullar

| Gereksinim | Sürüm | Kurulum |
|---|---|---|
| Docker Engine | 20.10+ | https://docs.docker.com/engine/install/ |
| Docker Compose | v2 (plugin) | Docker Engine ile birlikte gelir |
| curl | herhangi | `apt install curl` / `brew install curl` |

> **Minimum sistem gereksinimleri:** 2 vCPU · 4 GB RAM · 20 GB disk

---

## Lisans

Script çalıştırıldığında ilk adım olarak sunucunun **parmak izini** hesaplar ve ekranda gösterir:

```
  Sunucu Parmak İzi
  Girdi : hostname=sunucu|mac=aa:bb:cc:dd:ee:ff
  Hash  : 3f7a9c2b1d...

  Lisans tokenınız var mı? [e/H]:
```

1. `Hash` değerini kopyalayıp satıcıya gönderin.
2. Satıcıdan `LICENSE_TOKEN` (JWT formatında) alındığında `e` yazarak yapıştırın — `.env.pep` dosyasına otomatik kaydedilir.
3. Token henüz gelmemişse `H` ile kuruluma devam edin; lisansı sonradan aktive edebilirsiniz.

**Lisansı sonradan aktive etmek için:**

```bash
# .env.pep dosyasını düzenleyin:
LICENSE_TOKEN=<satıcıdan alınan jwt değeri>

# Servisleri yeniden başlatın:
make down && make up
```

---

## Hızlı Başlangıç

```bash
bash pep-standalone.sh
```

Script sırasıyla şunları yapar:

| Adım | İşlem |
|------|-------|
| 1 | Docker ve Docker Compose varlığını kontrol eder |
| 2 | Kurulacak versiyonu belirler |
| 3 | Container Registry'ye giriş yapar |
| 4 | Kurulum dizininde `docker-compose.pep-standalone.yml` ve `Makefile` oluşturur |
| 5 | `.env.pep` yapılandırma dosyasını interaktif oluşturur |
| 6 | Image'ı çeker ve servisleri başlatır |

### Seçenekler

```bash
# Belirli bir versiyon kur
bash pep-standalone.sh --version v1.2.0

# Registry girişini atla (token zaten aktifse)
bash pep-standalone.sh --skip-login

# Farklı bir dizine kur
bash pep-standalone.sh --dir /opt/pep-crawler

# Birlikte kullanım
bash pep-standalone.sh --version v1.2.0 --skip-login --dir /opt/pep-crawler
```

---

## Oluşturulan Dosyalar

Script tamamlandıktan sonra kurulum dizininde şu dosyalar oluşur:

```
.
├── docker-compose.pep-standalone.yml   # Servis tanımları (PostgreSQL, Redis Stack, API)
├── Makefile                            # Yönetim kısayolları
└── .env.pep                            # Gizli yapılandırma (git'e eklemeyin!)
```

---

## İlk Kurulum Sonrası

Servisler başladıktan sonra PEP listelerini yükleyin:

```bash
make sync
```

İlk senkron OpenSanctions ve diğer uluslararası veri setlerini de indirdiğinden **5–15 dakika** sürebilir. Sonraki senkronlar yalnızca delta değişiklikleri çeker. İlerlemeyi izlemek için:

```bash
make logs-api
```

---

## Yönetim Komutları

Kurulum dizininde `make <komut>` ile çalıştırın:

| Komut | Açıklama |
|-------|----------|
| `make up` | Servisleri başlat |
| `make down` | Servisleri durdur (veriler korunur) |
| `make down-clean` | Servisleri durdur ve **tüm verileri sil** (sıfırlama) |
| `make restart` | pep-api'yi yeniden başlat |
| `make sync` | PEP listelerini senkronize et |
| `make logs` | Tüm servis loglarını canlı izle |
| `make logs-api` | Sadece pep-api loglarını izle |
| `make status` | Container durumlarını göster |
| `make login` | Container registry'ye giriş yap (token yenileme) |
| `make update VERSION=v2.0.0` | Yeni versiyona güncelle |
| `make shell-pg` | PostgreSQL shell'e bağlan |
| `make help` | Tüm komutları listele |

---

## Servis URL'leri

Varsayılan port `8081`'dir (`.env.pep` içindeki `PEP_API_PORT` ile değiştirilebilir).

| URL | Açıklama |
|-----|----------|
| `http://<host>:8081/healthz` | Sağlık kontrolü |
| `http://<host>:8081/admin` | Admin UI (tarayıcıda açın) |
| `http://<host>:8081/docs` | Swagger UI — interaktif API dökümantasyonu |
| `http://<host>:8081/openapi.yaml` | OpenAPI şeması |
| `http://<host>:8081/metrics` | Prometheus metrikleri |

---

## API Referansı

Tüm isteklerde `X-API-Key` başlığı zorunludur (`.env.pep` içindeki `PEP_API_KEYS` değeri):

```bash
export PEP_API_KEY="<PEP_API_KEYS değeri>"
```

### Tarama

#### `POST /v1/screen/entity` — Tekil sorgulama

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

#### `POST /v1/screen/batch` — Toplu sorgulama

```bash
curl -X POST http://localhost:8081/v1/screen/batch \
  -H "X-API-Key: $PEP_API_KEY" \
  -H "Content-Type: application/json" \
  -d '[
    {"name": "Mehmet Kaya", "client_ref": "C001"},
    {"name": "Fatma Demir", "client_ref": "C002"}
  ]'
```

#### `GET /v1/screen/history` — Tarama geçmişi

```
GET /v1/screen/history?client_ref=C001&limit=20&offset=0
```

### Sürekli İzleme (Monitor)

#### `POST /v1/screen/monitor` — İzlemeye al

```bash
curl -X POST http://localhost:8081/v1/screen/monitor \
  -H "X-API-Key: $PEP_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "name": "Ahmet Yılmaz",
    "birth_date": "1975-03-15",
    "client_ref": "MUSTERI001",
    "webhook_url": "https://sizin-servisiniz.com/webhook/pep"
  }'
```

Liste güncellendiğinde `webhook_url`'e `POST` bildirim gönderilir.

#### `GET /v1/screen/monitor/{id}` — İzleme detayı

#### `PATCH /v1/screen/monitor/{id}` — İzlemeyi güncelle

#### `DELETE /v1/screen/monitor/{id}` — İzlemeden çıkar

```bash
curl -X DELETE http://localhost:8081/v1/screen/monitor/<id> \
  -H "X-API-Key: $PEP_API_KEY"
```

### Zenginleştirme ve Varlık

#### `POST /v1/enrich/entity` — İlişkili kişi/kuruluş bilgilerini getir

#### `GET /v1/entities/{id}` — Varlık detayı

### Admin Endpoint'leri

> Bu endpoint'ler Admin UI tarafından kullanılır; doğrudan da çağrılabilir.

| Endpoint | Açıklama |
|---|---|
| `GET /v1/admin/sources` | Veri kaynağı listesi ve durumu |
| `PATCH /v1/admin/sources/{source}` | Kaynak etkinleştir / devre dışı bırak |
| `GET /v1/admin/sync/logs` | Senkronizasyon geçmişi |
| `POST /v1/admin/sync` | Tüm kaynakları senkronize et |
| `POST /v1/admin/sync/{source}` | Belirli kaynağı senkronize et |
| `GET /v1/admin/sync/{source}` | Belirli kaynak durumu |
| `GET /v1/admin/monitors` | Tüm izleme kayıtları |
| `GET /v1/admin/monitors/{id}/history` | İzleme geçmişi |
| `GET /v1/admin/webhooks` | Webhook gönderim logları |
| `GET /v1/admin/ubo` | UBO (Nihai Fayda Sahibi) bağlantıları |
| `POST /v1/admin/ubo` | UBO bağlantısı ekle |
| `DELETE /v1/admin/ubo/{id}` | UBO bağlantısı sil |

---

## Versiyon Güncelleme

```bash
make update VERSION=v2.0.0
```

`.env.pep` içindeki `PEP_IMAGE_TAG` güncellenir, yeni image çekilir, servisler yeniden başlatılır. Tüm veriler ve yapılandırma korunur.

---

## Veri Kaynakları

### Türkiye — Yaptırım Listeleri

| Kaynak | Güncelleme | Kapsam |
|--------|-----------|--------|
| MASAK | Günlük | Malvarlığı dondurma ve yaptırım kararları |
| SPK | Haftalık | Sermaye piyasaları idari yaptırımları |
| Rekabet Kurumu | Haftalık | Rekabet ihlali soruşturmaları, cezalandırılan kurumlar |

### Türkiye — PEP (Siyasi Açıdan Tanınmış Kişiler)

| Kaynak | Güncelleme | Kapsam |
|--------|-----------|--------|
| TBMM | Günlük | Milletvekilleri |
| İçişleri Bakanlığı | Günlük | Vali ve kaymakam atamaları |
| Belediye Başkanları | Haftalık | 2024 yerel seçim kazananları (81 il) |
| Resmi Gazete | Günlük | Üst düzey atama ve kararlar |
| Düzenleyici Kurum Yöneticileri | Haftalık | BDDK, SPK, EPDK vb. kurum yöneticileri |

### Uluslararası — Temel Yaptırım Listeleri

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

### Uluslararası — Diğer Riskli Kişi Listeleri

| Kaynak | Güncelleme | Kapsam |
|--------|-----------|--------|
| Interpol Kırmızı Bültenler | Günlük | Uluslararası tutuklama talepleri |
| Dünya Bankası Yaptırımları | Haftalık | Dünya Bankası projelerinden men edilen kişi/kurumlar |
| ICIJ Offshore Leaks | Aylık | Panama Papers, Pandora Papers ve diğer sızıntılar |

> **Not:** Wikidata PEP DB (~800K+ kayıt) ve Every Politician (~6M+ kayıt) kaynakları varsayılan olarak kapalıdır; Admin UI üzerinden etkinleştirilebilir. EPDK kaynağı teknik geliştirme tamamlandıktan sonra aktive edilecektir.

---

## Yapılandırma Referansı (`.env.pep`)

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

---

## Sorun Giderme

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

**Redis Stack bağlantı hatası:**
Standart Redis yeterli değildir. Bloom Filter (`BF.*`) komutları için **Redis Stack** gereklidir. `docker-compose.pep-standalone.yml` içindeki `redis/redis-stack-server` image'ını değiştirmeyin.

**İlk senkron çok uzun sürüyor:**
İlk senkron tüm kaynak veritabanlarını indirdiğinden 5–15 dakika sürebilir. Sonraki senkronlar yalnızca delta değişiklikleri çeker.
```bash
make logs-api   # ilerlemeyi izle
```
