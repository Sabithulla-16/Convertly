# Universal File Converter & Merger — Backend

FastAPI backend designed for low-memory execution (Render free tier, 512 MB RAM) with Supabase Storage and Postgres.

## Architecture

```
+-------------+   1. POST /uploads/sign    +-------------------+
|   Browser   | -------------------------> |   FastAPI API     |
|  / Client   | <------------------------- |  (Render Docker)  |
+-------------+   Signed Upload URL        +-------------------+
       |                                        |         ^
       | 2. PUT file directly                   |         | 5. Stream in/out
       v                                        v         |    (64 KB chunks)
+---------------------------------------------------------------+
|                Supabase (Free Tier)                           |
|  - Private Storage: `uploads` & `results` buckets             |
|  - Postgres: `public.jobs` (RLS enabled, service_role only)   |
+---------------------------------------------------------------+
       ^                                        |
       | 3. POST /jobs & GET /jobs/{id}         | 4. asyncio.Queue + Semaphore(1)
       +----------------------------------------+    JobRunner -> Converters
                                                       |- Pillow / img2pdf
                                                       |- pikepdf / pypdf / PyMuPDF
                                                       |- LibreOffice (soffice)
                                                       |- Pandoc (pypandoc)
                                                       `- pandas / PyYAML / xmltodict
```

## Local Setup with venv

All Python dependencies **must** be installed inside a virtual environment (`venv`). Never install packages globally.

### Windows (PowerShell)

```powershell
cd backend
python -m venv venv
.\venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements-dev.txt
```

### Linux / macOS

```bash
cd backend
python3 -m venv venv
source venv/bin/activate
python -m pip install --upgrade pip
pip install -r requirements-dev.txt
```

To record exact installed versions: `pip freeze > requirements-lock.txt`.

Copy `.env.example` to `.env`, configure your Supabase keys, and run:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Run lint and tests:

```bash
ruff check app tests scripts
pytest -v
```

## API Reference

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/health` | Lightweight liveness check (no external calls; Render `healthCheckPath`) |
| `GET` | `/ready` | Readiness check (memory, disk, and Supabase DB connectivity) |
| `GET` | `/health/db` | Lightweight Supabase Postgres connectivity check (keep-alive) |
| `GET` | `/metrics` | In-process job status counts and duration metrics |
| `GET` | `/metrics-lite` | Process RSS, system memory/disk, queue depth, and job status counts |
| `GET` | `/formats` | All supported `(source, target)` conversion pairs and `by_source` map |
| `POST` | `/uploads/sign` | Validates filename/size/extension and returns a signed upload URL |
| `POST` | `/jobs` | Verifies uploaded magic bytes (8 KB range read) and enqueues conversion |
| `GET` | `/jobs/{id}` | Returns job status and a signed download URL when `status == "done"` |

## Supported Conversion Matrix

- **Images (`ImageConverter`)**: `JPG/JPEG`, `PNG`, `WEBP`, `GIF`, `BMP`, `TIFF`, `ICO`, `AVIF`, `HEIC/HEIF`, `SVG` (input) <-> raster formats & single/multi-image `PDF` merge (`img2pdf`).
- **PDF Toolkit (`PdfToolkitConverter`)**:
  - Permissive (`ENABLE_AGPL_PDF_TOOLS=false`): `PDF` merge, split (`ZIP`), extract pages, rotate, compress (`pikepdf`), protect/unlock (AES-256), `PDF -> TXT` (`pypdf`).
  - AGPL (`ENABLE_AGPL_PDF_TOOLS=true`): Ghostscript compression, `PDF -> PNG/JPG/WEBP` (`PyMuPDF`), `PDF -> DOCX` (`pdf2docx`, best-effort).
- **Office (`OfficeConverter`)**: `DOC/DOCX/ODT/RTF/TXT/HTML`, `XLS/XLSX/ODS/CSV`, `PPT/PPTX/ODP -> PDF` and cross-conversions via LibreOffice headless (`ENABLE_LIBREOFFICE=true`); `PPTX -> DOCX` via `python-pptx` -> `python-docx` (best-effort).
- **Text & Markup (`PandocConverter`)**: `MD`, `HTML`, `DOCX`, `EPUB`, `RTF`, `TXT`, `TEX` (`ENABLE_PANDOC=true`).
- **Data (`DataFormatsConverter`)**: `CSV`, `JSON`, `XML`, `YAML/YML`, `XLSX` (`MAX_DATA_ROWS=50000`).

## Supabase Setup & Row Level Security

1. Run [001_create_jobs_and_buckets.sql](supabase/migrations/001_create_jobs_and_buckets.sql) in the Supabase SQL Editor.
2. **Row Level Security (RLS)**: Enabled on `public.jobs` with **no** `anon` or `authenticated` policies. Only the backend using `SUPABASE_SERVICE_ROLE_KEY` can access `public.jobs`.
3. **Key Security**: Never expose `SUPABASE_SERVICE_ROLE_KEY` to clients.

## Security Checklist

- [x] `slowapi` rate limiting on `/uploads/sign` and `/jobs` keyed by HMAC-SHA256 hashed IPs only.
- [x] Filename sanitisation, traversal rejection, extension allow-list, and 8 KB magic-byte MIME validation.
- [x] Image decompression-bomb (`Image.MAX_IMAGE_PIXELS`), ZIP-bomb (`validate_zip_safety`), PDF page-count, and data row-count guards.
- [x] `yaml.safe_load`, XML `DOCTYPE`/`ENTITY` rejection, Pandoc `--sandbox`, and POSIX `resource` `rlimit`s.
- [x] Optional ClamAV `INSTREAM` scan (`ENABLE_CLAMAV`) and optional API-key / Supabase JWT auth (`verify_optional_auth`).

## Step-by-Step Render Deployment

1. Push the repository to GitHub (CI runs automatically via `.github/workflows/ci.yml`).
2. In Render, choose **New + -> Blueprint** and select `backend/render.yaml`.
3. Set the `sync: false` secrets in Render Dashboard:
   - `SUPABASE_URL`
   - `SUPABASE_SERVICE_ROLE_KEY`
   - `CORS_ORIGINS` (e.g. `["https://your-frontend.vercel.app"]`)
   - `SENTRY_DSN` (optional)
4. Verify deployment via `GET https://<your-service>.onrender.com/health` and `/health/db`.

### Environment Variable Checklist

- **Required in Production**: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `CORS_ORIGINS`, `IP_HASH_SALT`.
- **Feature Flags**: `ENABLE_LIBREOFFICE`, `ENABLE_PANDOC`, `ENABLE_AGPL_PDF_TOOLS`, `ENABLE_CLAMAV`, `REQUIRE_AUTH`, `ENABLE_IN_APP_CLEANUP_SCHEDULER`.
- **Limits**: `MAX_FILE_SIZE_MB` (50), `FILE_TTL_HOURS` (24), `JOB_TIMEOUT_SECONDS` (120), `MAX_PDF_PAGES` (200), `MAX_DATA_ROWS` (50000).

## Known Free-Tier Limitations & Scaling Path

- **Free-Tier Limits**: Render free tier has 512 MB RAM, shared CPU, ephemeral disk, and spins down after ~15 minutes of idle time. Supabase free tier limits files to 50 MB and ~1 GB total storage.
- **Scaling Path**:
  1. Upgrade Render web service to Starter/Standard for always-on execution and higher RAM.
  2. Replace Postgres polling with a persistent **Redis + ARQ/Celery** queue if throughput grows.
  3. Run a dedicated background worker service (`valtry-worker`) separate from the FastAPI web service so heavy LibreOffice/PDF jobs never impact API latency.

## Frontend Contract (503 / `Retry-After` & Cold-Start Retries)

1. **Admission Control (`503`) & Rate Limiting (`429`)**:
   - `POST /uploads/sign` and `POST /jobs` may return **HTTP 503** (`{"error": {"code": "http_503", "message": "...", "request_id": "..."}}`) with a `Retry-After` header (in seconds, e.g. `15`) when RAM, ephemeral disk, or queue depth (`MAX_QUEUE_DEPTH`) is at capacity.
   - Rate-limited requests return **HTTP 429** with `Retry-After`.
   - **Client rule**: Parse `Number(response.headers.get("Retry-After")) || 15`, wait that many seconds (plus 0–2s jitter), and retry up to 3 times before showing a "Server busy, please try again shortly" message.
2. **Render Free-Tier Cold-Start Strategy**:
   - On page load (when the user opens the converter), fire a non-blocking `fetch("<API_URL>/health")` warm-up call so Render begins waking the container before the user finishes picking a file.
   - Treat network errors, `502`, `503`, and `504` on the initial request as potential cold-start wakeups: retry with exponential backoff (e.g. `2s -> 4s -> 8s -> 15s`, total ~30–45s budget) while showing a `"Waking up conversion server..."` state in the UI.
   - For `GET /jobs/{id}`, poll every `1.5s` initially, backing off to `3s`–`5s` for longer LibreOffice/PDF jobs until `status` is `"done"` or `"failed"`.
