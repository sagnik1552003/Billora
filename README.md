# Billora

**A digital khata (credit ledger), inventory and camera-assisted billing app for small Indian shopkeepers.**
Flutter + Riverpod on the client, Supabase for accounts and cloud storage (or Hive on the phone without it), and a FastAPI service running a YOLOv8 model for product recognition.

Billora (originally **ShopEZ**) started as a 2024 hackathon project. In 2026 it was refactored into a maintainable application: feature-based architecture, typed data layer, explicit async state, a custom glass design system and a test suite. In October 2026 the original Supabase tables were replaced by on-device storage (ADR-017); in December 2026 Supabase came back with real accounts and per-account data (ADR-019). Every engineering decision — and what was deliberately *not* done — is recorded in **[`decisions.md`](decisions.md)**.

---

## Problem

Neighbourhood shops in India run on *udhaar*: regular customers take goods on credit and settle later. The ledger (*khata*) is usually a paper notebook — easy to lose, hard to total, and awkward to follow up on. Billing a counter full of packaged goods by hand is slow and error-prone.

## Solution

- A **digital khata**: every customer's outstanding due, updated as bills are charged and payments come in.
- **Camera-assisted billing**: photograph the counter, a YOLOv8 model recognises the products, and Billora builds the bill from the shop's own inventory and prices. The cashier reviews and corrects it before anything is charged.
- **One-tap SMS reminders** for customers with dues.

## Features

| Area | What it does |
|---|---|
| **Accounts & storage** | Sign up and sign in with email and password. Customers and inventory are saved to the account in Supabase, and Row Level Security keeps each account's data private. Without Supabase configured, there's no sign-in and data stays on the phone (Hive). |
| **Dashboard** | Outstanding khata total (animated), customers / settled ratio, average due, inventory count, "who owes the most" with proportional bars, and a dues-concentration insight. Only metrics the stored data supports — there is no sales history, so there are no time-based numbers. |
| **Khata** | Search and filter customers, sorted by highest due. Record a payment (validated: can't exceed the due), add credit manually, send a pre-filled SMS reminder. Optimistic updates with rollback on failure. |
| **Inventory** | Items priced per unit or by weight (multiple pack sizes). Name autocomplete from the detection model's catalogue, with a live indicator of whether the scanner will recognise the item. Swipe-to-delete with confirmation. |
| **Billing** | Capture one or more photos → YOLOv8 detection → cart matched against inventory → adjust quantities and pack sizes, add missed items, see unrecognised products → choose customer → confirm → receipt. |
| **UX** | Light & dark themes, skeleton loading, empty and error states with retry on every async screen, reduce-motion and high-contrast support, phone and tablet layouts. |

## Architecture

```mermaid
flowchart TB
  subgraph Flutter["Flutter app"]
    direction TB
    UI["Presentation<br/>screens & widgets"]
    APP["Application<br/>Riverpod Notifiers / AsyncNotifiers"]
    DOM["Domain<br/>immutable models, Cart, KhataSummary"]
    DATA["Data<br/>repository interfaces + implementations"]
    UI -- "ref.watch / method calls" --> APP
    APP --> DOM
    APP --> DATA
  end
  DATA -- "auth, tables" --> SB[("Supabase<br/>accounts + Postgres with RLS")]
  DATA -- "without Supabase" --> HV[("Hive boxes<br/>on the device")]
  DATA -- "HTTP multipart (zip), GET /classes" --> FL["FastAPI /predict, /classes"]
  FL --> YOLO["YOLOv8 model"]
```

- **Feature-based** (`lib/features/<feature>/{domain,data,application,presentation}`), with layers only where they earn their keep — no use-case classes, no pass-through data sources (ADR-001, ADR-003).
- **Repositories** are the only code that touches Hive or HTTP. They return typed models and throw a sealed `AppException` hierarchy with user-safe messages (ADR-004, ADR-007).
- **go_router** with a `StatefulShellRoute` for tabs; the camera is a full-screen route so it never runs behind another tab (ADR-005).

## Tech Stack

| Layer | Technology |
|---|---|
| App | Flutter 3.24, Dart 3.5 |
| State / DI | flutter_riverpod 2.6 (hand-written `Notifier`/`AsyncNotifier`, no codegen) |
| Navigation | go_router 14 |
| Accounts + storage | Supabase (Auth, Postgres, Row Level Security) |
| Storage without an account | Hive 2 (on-device boxes of JSON records, no adapters or codegen) |
| Detection service | Python, FastAPI (uvicorn), Ultralytics YOLOv8 |
| Model training | YOLOv8x fine-tuned on an Indian grocery dataset (notebooks in `Object Detection/`) |
| Testing | flutter_test, `package:http/testing`, hand-written fakes; pytest for the detection API contract |

## Project Structure

```text
Flutter App/
├── lib/
│   ├── main.dart                     # composition root: Hive init, open boxes, ProviderScope
│   ├── app/
│   │   ├── app.dart                  # MaterialApp.router, light/dark themes
│   │   ├── config/app_config.dart    # optional --dart-define configuration (detection URL)
│   │   ├── router/                   # routes, go_router, glass tab shell
│   │   └── theme/                    # tokens, BilloraPalette (ThemeExtension), ThemeData
│   ├── core/
│   │   ├── data/local_store.dart     # Hive boxes, RecordBox, storage error translation
│   │   ├── errors/                   # sealed AppException hierarchy
│   │   ├── utils/                    # strict JSON readers, ₹ formatting, validators
│   │   └── widgets/                  # GlassSurface/GlassCard, sheets, state views, motion
│   └── features/
│       ├── auth/                     # sign in, create account, sign out (Supabase)
│       ├── customers/                # khata: model, repository, controller, screens, SMS reminder
│       ├── inventory/                # items with sealed Pricing, repository, controller, editor
│       ├── object_detection/         # detection API client (detect + catalogue), DetectionResult
│       ├── billing/                  # Cart, scan/cart/checkout controllers, camera & checkout UI
│       └── dashboard/                # derived metrics and insights
├── test/                             # 99 unit + widget tests (+ opt-in screenshot renderer)
└── env/env.example.json              # configuration template
supabase/schema.sql                   # cloud tables + Row Level Security
backend/
├── server.py                         # FastAPI + YOLOv8 /predict and /classes
├── requirements.txt
├── tests/test_predict_contract.py    # API contract tests (stubbed model)
└── samples/sample_images.zip         # real counter photos for manual testing
Object Detection/                     # dataset cleaning, training and prediction notebooks
decisions.md                          # architecture decision records + interview prep
```

## State Management

Riverpod, chosen for shared, cached async state with dependency injection built in (ADR-002).

| State | Owner |
|---|---|
| Customers, inventory | keep-alive `AsyncNotifier`s — read once from Hive, shared by dashboard, tabs and checkout |
| Khata totals, top debtors | `khataSummaryProvider` — **derived**, never stored |
| Bill under construction | `CartController` → immutable `Cart` value |
| Captured photos, each with its detection status and result | `ScanController` (auto-disposed with the scan screen) |
| `CameraController` | the scan screen's `State` (a native resource tied to widget + app lifecycle) |
| Search text, filters, form fields | `setState` |

Reads are `AsyncValue`s rendered by one shared widget (skeleton → error with retry → empty → data). Writes are optimistic, roll back the affected record on failure, and surface errors at the call site (ADR-008).

## Data Flow

Recording a payment:

```mermaid
sequenceDiagram
  participant Form as Amount form (local state)
  participant C as CustomersController
  participant R as CustomerRepository
  participant S as Hive box
  participant D as Dashboard (khataSummaryProvider)
  Form->>C: recordPayment(customer, 200)
  C->>C: validate amount ≤ due
  C->>C: optimistic state update
  C-->>D: derived total recomputes
  C->>R: saveDue(customer, newDue)
  R->>S: put(id, details as JSON)
  alt success
    S-->>R: ok
    R-->>C: saved Customer
  else failure
    S-->>R: error
    R-->>C: AppException
    C->>C: roll back this customer
    C-->>Form: rethrow → snackbar
  end
```

## Object Detection Pipeline

```mermaid
sequenceDiagram
  participant Cam as ScanScreen (camera)
  participant SC as ScanController
  participant Iso as Isolate
  participant API as FastAPI /predict
  participant Cart as Cart.fromDetections
  loop each photo, as soon as it is taken
    Cam->>SC: photo (XFile)
    SC->>Iso: build zip (entry stored, not deflated)
    Iso-->>SC: bytes
    SC->>API: POST multipart "images"=captured_images.zip
    API->>API: YOLOv8 (imgsz 480, conf 0.20), count classes
    API-->>SC: {"detections": {...}, "boxes": [...]}
    SC-->>Cam: thumbnail shows the number of items found
  end
  Cam->>SC: Continue (waits for unfinished photos, re-sends failed ones)
  SC->>Cart: counts added up + inventory
  Cart-->>SC: matched lines + unmatched labels
  SC-->>Cam: navigate to checkout for review
```

- **Inference runs on the server.** The trained model is YOLOv8**x**, far too large for a budget phone; server-side inference also lets the model be retrained without an app release.
- **Matching** is by normalised name (lower-case alphanumerics), so the model's `Butter_AmulLite` matches an inventory item called "Butter AmulLite".
- **Human in the loop:** detections are a suggestion. Unrecognised products are listed, quantities and pack sizes are editable, items can be added manually, and charging requires confirmation.
- **Training:** `Object Detection/Grocery_Items_Data_Cleaning.ipynb` drops classes with fewer than 100 labelled instances from a 324-class grocery dataset and remaps class ids; `Model_train.ipynb` fine-tunes `yolov8x.pt` for 30 epochs at 640 px.

## Screenshots

> Rendered headlessly from the real widget tree — real router, theme and widgets, fake repositories with sample data — by `test/screenshots/render_screenshots_test.dart`. They are not device captures (no camera screen). Regenerate with
> `SCREENSHOT_OUT=../docs/screenshots flutter test test/screenshots`.

| Dashboard (light) | Dashboard (dark) | Khata |
|---|---|---|
| ![Dashboard light](docs/screenshots/01_dashboard_light.png) | ![Dashboard dark](docs/screenshots/01_dashboard_dark.png) | ![Khata](docs/screenshots/02_khata_light.png) |

| Customer actions | Checkout review | Confirm charge |
|---|---|---|
| ![Customer sheet](docs/screenshots/08_customer_sheet_light.png) | ![Checkout](docs/screenshots/05_checkout_light.png) | ![Confirm](docs/screenshots/06_confirm_charge_dark.png) |

| Receipt | Inventory (dark) | Item editor |
|---|---|---|
| ![Bill](docs/screenshots/07_bill_light.png) | ![Inventory dark](docs/screenshots/03_inventory_dark.png) | ![Item editor](docs/screenshots/04_item_editor_light.png) |

## Setup

### Prerequisites
- Flutter 3.24+ (Dart 3.5+)
- Python 3.10+ for the detection service, plus the trained weights file (`best_2.pt`, not committed)

### Supabase (accounts and cloud storage)

1. Create a project at [supabase.com](https://supabase.com).
2. In **SQL Editor**, run [`supabase/schema.sql`](supabase/schema.sql). It creates the `customers` and `inventory` tables and their security rules.
3. Copy the project URL and the **publishable** key (`sb_publishable_...`) into `Flutter App/env/env.json`. Never put the secret key in the app: it ignores the security rules.
4. For development, you can turn off **Confirm email** in the email sign-in settings, so new accounts can sign in immediately.

Leave both values empty to run without accounts.

### On-device storage (without Supabase)

Two Hive boxes, each mapping a generated string id to a JSON-encoded `details` object (the same shape as the Supabase tables):

| Box | `details` |
|---|---|
| `customers` | `{name, surname, number, due}` |
| `inventory` | `{name, subText, price?, variants?: [{weight, price}]}` |

The product catalogue (the old `newproducts` table) now comes from the detection server's `GET /classes`. Data in these boxes lives only on the phone: uninstalling the app or clearing its data deletes it. It isn't copied to an account if Supabase is configured later.

### Detection service

```bash
cd backend
python -m venv .venv && source .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install -r requirements.txt
BILLORA_MODEL_PATH=/path/to/best_2.pt python server.py
```

The phone and the server must be on the same network; use the machine's LAN IP in `DETECTION_API_URL`. `backend/samples/sample_images.zip` contains real counter photos for trying the endpoint:

```bash
curl -F "images=@samples/sample_images.zip" http://localhost:5000/predict
```

Interactive API docs, with a form for trying uploads, are at `http://localhost:5000/docs`.

### Flutter app

```bash
cd "Flutter App"
cp env/env.example.json env/env.json   # then fill in the values
flutter pub get
flutter run --dart-define-from-file=env/env.json
```

## Environment Variables

**Flutter** (`Flutter App/env/env.json`, git-ignored, passed with `--dart-define-from-file`):

| Key | Example | Purpose |
|---|---|---|
| `DETECTION_API_URL` | `http://192.168.1.20:5000` | Detection service (`http://10.0.2.2:5000` from the Android emulator) |
| `SUPABASE_URL` | `https://abcdefgh.supabase.co` | Supabase project. Empty = no accounts, data on the phone |
| `SUPABASE_PUBLISHABLE_KEY` | `sb_publishable_...` | The project's publishable key |

The detection URL is optional. Without it the app runs normally; scanning explains that the server isn't configured and item-name suggestions are hidden.

**Detection service:**

| Variable | Default | Purpose |
|---|---|---|
| `BILLORA_MODEL_PATH` | `best_2.pt` | YOLOv8 weights |
| `BILLORA_HOST` / `BILLORA_PORT` | `0.0.0.0` / `5000` | Bind address |
| `BILLORA_SAVE_PREDICTIONS` | `0` | Save annotated images to `runs/` |

## Testing

```bash
cd "Flutter App"
flutter analyze        # strict-casts, strict-raw-types, extra lints
flutter test           # 99 tests

cd ../backend
pip install pytest httpx && python -m pytest tests   # 11 contract tests, no model weights needed
```

What's covered (details in ADR-015):
- **Domain:** ₹ formatting with Indian grouping, validators, model parsing of legacy rows (ints vs doubles vs strings, missing fields, malformed rows skipped), JSON round-trips, cart arithmetic and detection matching, khata aggregation.
- **Controllers:** loading → data, shared cache, optimistic update + rollback, business-rule validation, refresh failure keeping stale data, the full scan → detect → cart → charge → bill flow.
- **Storage:** the real Hive repositories against a temp directory — round-trips, persistence across reopen, corrupt records skipped.
- **HTTP contract:** multipart field name, zip format, error mapping — via `MockClient`.
- **Widgets:** glass blur rules and high-contrast fallback, error/retry, cart line interactions, the khata screen's loading/empty/error/search states.
- **Accessibility:** WCAG AA contrast of every text colour against the glass surfaces, in both themes.

## Future Improvements

1. **Sales history** — a `sales` box so bills persist and the dashboard can show daily revenue.
2. **Backup and restore** — export the boxes to a file (or a user's cloud drive) so a lost phone doesn't lose the khata.
3. **Multi-device sync** — only if shops need it; would reintroduce a backend and accounts.
4. **On-device detection** for common items (YOLOv8n/TFLite) with server fallback.
5. **Bounding-box overlay** on photos so the cashier sees *what* was detected.
6. Optional app lock (PIN/biometric), localisation (Hindi and regional languages), PDF/WhatsApp receipts.

See [`decisions.md` §10](decisions.md#10-future-architectural-improvements) for the reasoning behind each.

## Credits

Built by the Billora team. Dataset: Grocery Items DB (IIT Patna) via LobeFlow.
