# Noverra Translate API

Backend service untuk realtime translation di NoverraGamemode SA-MP server.

## Fitur

- ✅ Auto-detect source language
- ✅ Memory caching (5 menit)
- ✅ Rate limiting (10 req/menit per player)
- ✅ Timeout protection (3 detik)
- ✅ Fallback ke teks asli jika gagal
- ✅ Internal Docker network only

## Arsitektur

```
SA-MP Pawn → Go API (8080) → LibreTranslate (5000)
```

## API Endpoint

### GET /translate

**Query Parameters:**
- `text` (required): Text to translate
- `to` (optional): Target language code (default: "en")

**Response:**
- Plain text (bukan JSON)
- Status 200: Translated text
- Error: Original text (fallback)

**Example:**
```bash
curl "http://localhost:8080/translate?text=hola+amigos&to=en"
# Response: hello friends
```

### GET /health

Health check endpoint.

**Response:**
```
OK
```

## Development

### Local Run

```bash
cd backend
go mod download
go run cmd/server/main.go
```

### Docker Build

```bash
docker build -t noverra-translate .
```

### Docker Run (standalone)

```bash
docker run -p 8080:8080 \
  -e LIBRE_URL=http://libre:5000 \
  noverra-translate
```

## Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| LIBRE_URL | http://libre:5000 | LibreTranslate endpoint |

## Performance

- **Cached**: < 50ms
- **Uncached**: < 500ms
- **Timeout**: 3 seconds
- **Cache TTL**: 5 minutes

## Supported Languages

Semua bahasa yang didukung LibreTranslate:
- en (English)
- id (Indonesian)
- es (Spanish)
- fr (French)
- de (German)
- dan lainnya...

## Monitoring

Logs akan menampilkan:
- 📝 Request translation
- ✅ Success result
- ❌ Error details

## Production Notes

- Service berjalan di internal Docker network
- Tidak expose ke public
- Auto-restart on failure
- No API key required (internal only)
