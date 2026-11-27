# Convertly Frontend

Production Next.js (App Router) frontend for **Convertly** — Universal File Converter & PDF Merger.

## Architecture

```
+-------------------------------------------------------------------+
|                        Next.js App Router                         |
|  app/page.tsx | /convert/[pair] | /merge-pdf | /split-pdf | ...   |
+---------------------------------+---------------------------------+
                                  |
          +-----------------------+-----------------------+
          v                                               v
+-----------------------+                     +-----------------------+
|   Converter Machine   |                     |    Tools Catalog      |
|  useConverter + XHR   |                     |  lib/tools.ts + Grid  |
+-----------+-----------+                     +-----------+-----------+
            |                                             |
            v                                             v
+-------------------------------------------------------------------+
|         Typed API Client (lib/api/client.ts) + Zod Schemas        |
+-----------+-----------------------------------------+-------------+
            |                                         |
            v                                         v
+-----------------------+                 +-------------------------+
|  FastAPI Backend API  |                 |  Supabase Object Store  |
|  /health /formats     |                 |  Direct PUT via signed  |
|  /uploads/sign /jobs  |                 |  upload_url + download  |
+-----------------------+                 +-------------------------+
```

## State Machine

```
idle -> selected -> validating -> waking_server -> uploading -> creating_job -> queued -> processing -> done
  |        |            |               |              |             |            |           |
  +--------+------------+---------------+--------------+-------------+------------+-----------+--> failed | expired | cancelled
```

## Folder Map

- `app/`: App Router pages, layouts, metadata, `sitemap.ts`, `robots.ts`, `error.tsx`, `not-found.tsx`
- `components/`: Shared chrome (`SiteHeader`, `SiteFooter`, `ThemeToggle`, `ConnectivityBanner`, `Breadcrumbs`, `DevApiStatus`) and UI primitives (`Button`, `Skeleton`, `ToastProvider`)
- `features/converter/`: Converter state machine, dropzone, `FormatSelect` combobox, options panel, progress stepper, result card
- `features/tools/`: Searchable/filterable tools grid, category icon tiles, related tools
- `hooks/`: `useConverter`, `useServerStatus`, `useOnlineStatus`, `useJobPolling`, `useFormats`, `useMediaQuery`, `useMounted`
- `lib/api/`: `apiClient`, `uploadFileToSignedUrl`, `AppError` normalizer, `mapErrorToUI`
- `lib/formats/`: Pure format detection (`detect.ts`), target/limit helpers (`targets.ts`), localStorage preferences (`preferences.ts`)
- `lib/validation/`: Zod schemas for all API payloads
- `styles/`: Design tokens (`tokens.css`)

## Environment Variables

Copy `.env.example` to `.env.local`:

```env
NEXT_PUBLIC_API_URL=http://localhost:8000
NEXT_PUBLIC_SITE_URL=http://localhost:3000
NEXT_PUBLIC_API_TIMEOUT_MS=15000
```

## CORS Configuration & Verification

Add your frontend origins to the backend `CORS_ORIGINS` env var:

- Local: `http://localhost:3000`
- Production: `https://your-production-domain.com`

Verify preflight with `curl`:

```bash
curl -i -X OPTIONS http://localhost:8000/formats \
  -H "Origin: http://localhost:3000" \
  -H "Access-Control-Request-Method: GET"
```

## Adding a New Converter Page

1. Add the tool entry to `TOOLS_CATALOG` in `lib/tools.ts` (category, `lucide-react` icon name, `href`, `source`, `target`, `maxSizeMb`, `bestEffort`).
2. `/convert/[source]-to-[target]` and `/sitemap.xml` are generated automatically from `TOOLS_CATALOG` + `/formats`.

## Commands

```bash
pnpm dev        # Start local dev server (http://localhost:3000)
pnpm lint       # ESLint
pnpm typecheck  # TypeScript strict check
pnpm test       # Vitest unit & component tests + axe
pnpm build      # Production build
pnpm smoke      # Smoke test against running backend
pnpm test:e2e   # Playwright E2E suite
```

## Manual QA Checklist

- [ ] **Wrong extension:** Drop `.exe` or `.bin` → inline unsupported message + closest formats + tools link.
- [ ] **Renamed file:** Rename `.png` to `.jpg` and drop → inline warning `"This file is named .jpg but looks like a PNG. Convert as PNG?"` + one-click fix.
- [ ] **Empty / 0-byte file:** Drop 0-byte file → inline `"is empty (0 bytes)"` error.
- [ ] **Huge file:** Drop >15 MB `.pptx` → immediate `"PPTX files must be under 15 MB. Yours is X.X MB."` error without uploading.
- [ ] **Mixed multi-file drop:** Drop `.png` + `.docx` together → group selector asks which group to convert.
- [ ] **Swap:** Verify Swap is enabled for `PNG -> JPG` and disabled with tooltip for `PPTX -> PDF`.
- [ ] **Deep link:** Open `/convert/pptx-to-pdf` → `From = PPTX` and `To = PDF` pre-selected and editable.
- [ ] **Refresh mid-job:** Reload page while `queued`/`processing` → job polling resumes via `?job=` / `localStorage`.
- [ ] **Cold-start backend:** Stop backend or simulate slow `/health` → calm `"Waking up the server, this can take up to a minute"` banner with elapsed timer.
- [ ] **Backend down / Offline:** Toggle offline in DevTools → offline banner appears and auto-resumes on reconnect.
- [ ] **503 with Retry-After:** Return 503 with `Retry-After: 9` → live countdown `"Server is busy, retrying in 9s"` with `Retry now` and `Cancel`.
