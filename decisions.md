# Billora — Engineering Decisions

> Living document. Each ADR was written when the decision was made during the
> 2026 refactor and updated when the implementation changed. If code and this
> file disagree, the code is the bug report against this file.

## 0. Audit — the pre-refactor baseline

Recorded *before* changing code so the "before" side of every decision is factual.

| Area | What the hackathon code actually did |
|---|---|
| Structure | Every screen lived under `features/authentication/screens/` regardless of feature. `Customer` was defined twice, `Item`/`Variant` twice. Dead files: `fake_inventory.dart` (unused, offensive AppBar title), `checkoutdata.dart`, template `packages/auth_repository` (a `Calculator`). |
| Auth | **None.** Sign-in and sign-up buttons only navigated to the customer list. "Continue with Google" had an empty handler. |
| Data access | `Supabase.instance.client.from(...)` called inside 4 `State` classes. JSON parsing of the `details` JSONB column copy-pasted 3×. Errors were `print()`ed and swallowed — the UI never knew a request failed. |
| State | Everything in `setState`. Checkout kept **six parallel lists** (`counters`, `totalCounters`, `currentKeys`, `itemNames`, `itemSubtexts`, `filteredItems`) that had to stay index-aligned; "remove item" was commented out because it desynchronised them. |
| Navigation | The nav bar `Navigator.push`ed a new page on every tap → unbounded back stack. A 2.5 s artificial splash delay. |
| Billing bugs | Detection labels were lower-cased but inventory keys were not → items silently failed to match. Fixed-price items rendered a unit label of `"g"`. New inventory items kept a fake `DateTime.now()` id until refetch, so edit/delete right after creation hit the wrong row. |
| Object detection | Photos zipped to `/storage/emulated/0/Download` (Android-only path, needs storage permission), Flask IP hard-coded in both client and server, Flask ran with `debug=True` bound to a LAN IP. |
| Theme | 30+ hard-coded `Color(0xff56B253)` literals, sizes as `MediaQuery * 0.2125`, two font families, light theme forced. |
| Async UX | No loading, empty or error states except a bare spinner while the camera initialised. |
| Repo hygiene | No `.gitignore`; `local.properties` (machine paths) committed; a 6.6 MB test zip bundled into the app as an asset; `http` imported but not declared in `pubspec.yaml`; `gal`, `cupertino_icons` unused. |
| Docs vs code | README claimed reports, SMS reminders, and authentication. Only SMS reminders existed. |

### State inventory (what state exists and who should own it)

| State | Kind | Owner after refactor |
|---|---|---|
| Signed-in user | app-wide, async stream | `authStateProvider` (`StreamProvider`) |
| Customer list + dues | feature, async, shared by 3 screens | `customersControllerProvider` (`AsyncNotifier`) |
| Khata totals, top debtors | **derived** | `khataSummaryProvider` (computed, never stored) |
| Inventory list | feature, async, shared by inventory + billing | `inventoryControllerProvider` (`AsyncNotifier`) |
| Product-name catalogue | feature, async, read-only | `productCatalogProvider` (`FutureProvider`) |
| Cart (lines, quantities, chosen variant) | feature, sync | `cartControllerProvider` (`Notifier<Cart>`) |
| Last completed bill | feature, async mutation result | `checkoutControllerProvider` |
| Captured photos, upload status | screen-scoped, async | `scanControllerProvider` (auto-dispose) |
| `CameraController` | **resource tied to widget lifecycle** | widget `State` (deliberately not Riverpod) |
| Search text, filter chip, password visibility, form fields | local ephemeral | `setState` / controllers |
| Six index-aligned checkout lists | duplicated state | **deleted** — replaced by one immutable `Cart` |

---

## 1. Project Philosophy

1. **Preserve behaviour and contracts, replace structure.** The Supabase tables
   (`customerpage`, `newitems`, `newproducts`, each with a JSONB `details`
   column) and the `POST /predict` multipart-zip contract are unchanged.
2. **Every layer must pay rent.** A layer exists only if it isolates something
   that actually varies or needs testing (a backend, a parser, business rules).
3. **Honest UI.** No invented metrics. The backend stores no sales history, so
   the dashboard shows no "today's sales" — see ADR-012.
4. **State has exactly one owner.** Derived values are computed, not stored.

## 2. Architecture Overview

```text
┌──────────────────────────── Flutter app ────────────────────────────┐
│ presentation  Screens & widgets (ConsumerWidget). Read state with     │
│               ref.watch, call controller methods. Local UI state only.│
├───────────────────────────────────────────────────────────────────────┤
│ application   Riverpod Notifiers / AsyncNotifiers. Business rules     │
│               (payment ≤ due, unique names), optimistic updates,      │
│               cross-feature orchestration (scan → cart → khata).      │
├───────────────────────────────────────────────────────────────────────┤
│ domain        Immutable models + pure logic (Cart, Customer,          │
│               InventoryItem, KhataSummary). No Flutter widgets/SDKs.  │
├───────────────────────────────────────────────────────────────────────┤
│ data          Repository interfaces + one implementation each.        │
│               Translate SDK errors → AppException.                    │
└───────────────┬───────────────────────────────────┬───────────────────┘
                │ hive                               │ http (zip, /classes)
         ┌──────▼──────┐                     ┌───────▼────────┐
         │ Hive boxes  │                     │ API  /predict  │
         │ (on device) │                     │    YOLOv8      │
         └─────────────┘                     └────────────────┘
```

**Data flow example — recording a payment:**
`_AmountForm` (validates the text) → `CustomersController.recordPayment`
(rule: amount ≤ due; optimistic state update) → `CustomerRepository.saveDue`
→ `RecordBox.replace` → `box.put(id, json)` (ADR-017). On failure
the controller restores that one customer and rethrows an `AppException`;
the form shows its `message`. Because `khataSummaryProvider` is *derived*
from the same list, the dashboard total updates in the same frame.

**Feature dependency graph** (kept acyclic by review, not tooling):

```text
dashboard ──► customers, inventory
billing   ──► customers, inventory, object_detection
inventory ──► object_detection (product catalogue)
```

## 3. Architecture Decision Records

### ADR-001 — Feature-Based Project Structure

#### Context
All screens sat in `features/authentication/screens/*` — the folder name had
no relationship to the code inside. Models were redefined per screen.

#### Decision
`lib/app` (composition root: router, theme, config), `lib/core` (cross-feature
widgets, errors, formatting), `lib/features/<feature>/{domain,data,application,presentation}`.
Sub-folders are only created when a feature has something to put in them.

#### Why?
Changes in Billora are feature-shaped ("billing should support manual items")
not layer-shaped. Co-locating a feature's model, repository, controller and
widgets keeps a change in one directory, and makes cross-feature imports
visible in review (billing → customers, billing → inventory are the only ones).

#### Alternatives Considered
- **Layer-first (`models/`, `services/`, `screens/`)** — fine at 5 files, but
  every feature change touches 4 directories.
- **Full Clean Architecture (use-case class per operation, entity ↔ DTO
  mappers, domain/data packages)** — rejected; see ADR-003.
- **Melos multi-package** — the repo already had an empty `auth_repository`
  package; no code was ever shared, so the package was deleted.

#### Tradeoffs
**Benefits:** locality of change; feature boundaries are visible in imports.
**Costs:** some judgement about what is "core" vs feature (e.g. currency
formatting is core because dashboard, khata and billing all use it).

#### Consequences
A feature may depend on another feature's `domain` and `application` layers
(billing reads customers and inventory) but never on its `presentation`.

#### Interview Question
Why feature-based instead of MVC?

#### Interview Answer
MVC tells you the *kind* of a file, not *what it's for*. In Billora a billing
change touches the cart model, the cart controller and the checkout screen —
in a feature layout that's one folder. I still separate concerns inside each
feature (domain/data/application/presentation), so I keep MVC's benefit of
not mixing UI with I/O without scattering a feature across the tree.

---

### ADR-002 — State Management Choice: Riverpod 2 (no code generation)

#### Context
All state was `setState`. The customer list was fetched independently by two
screens and could disagree after a bill was charged. Checkout needed cart state
to survive navigation to "select customer" and "bill" screens, which the old
code solved by passing maps through constructors.

#### Decision
`flutter_riverpod` 2.6 with hand-written `Notifier`/`AsyncNotifier` classes.
No `riverpod_generator`/`build_runner`. `setState` stays for genuinely local UI
state.

#### Why?
- **Shared async cache:** one `customersControllerProvider` feeds the
  dashboard, the khata screen and the customer picker in checkout; one fetch,
  one source of truth, and a bill charged in checkout is immediately visible on
  the dashboard.
- **`AsyncValue`** gives loading/error/data as a type, which is exactly the
  missing piece in the old code (ADR-008).
- **DI built in:** repositories are providers, so tests swap them with
  `ProviderContainer(overrides: [...])` — no service locator, no mocking
  framework.
- **Riverpod 2, not 3:** the installed toolchain is Flutter 3.24 / Dart 3.5;
  Riverpod 3 requires a newer SDK. The 2.x `Notifier` API is the same shape, so
  migrating later is mechanical.
- **No codegen:** ~10 providers don't justify a `build_runner` step that every
  contributor must remember to run.

#### Alternatives Considered
- **BLoC** — excellent for event-sourced flows and large teams, but needs an
  event class + state class + bloc per feature. Billora's flows are CRUD +
  one cart; BLoC would roughly double the state code for no new guarantee.
- **Provider + ChangeNotifier** — mutable notifiers, no built-in async state,
  `context`-dependent lookup makes non-widget tests awkward.
- **setState + InheritedWidget** — what we had; no cache sharing, no async model.

#### Tradeoffs
**Benefits:** cached shared state, typed async, testable without widgets.
**Costs:** one more concept for contributors; provider lifetimes
(`autoDispose` vs keep-alive) have to be chosen deliberately (ADR-012).

#### Consequences
Widgets become `ConsumerWidget`s that `watch` state and call controller
methods; they never hold domain data in fields.

#### Interview Question
Why Riverpod instead of BLoC?

#### Interview Answer
The deciding requirement was *shared async state*: the same customer list is
read by three screens and mutated by billing. Riverpod gives me a cached
`AsyncNotifier` per collection, and dependents just `watch` it. BLoC would
work, but I'd be writing event classes for operations that are really just
method calls (`recordPayment`, `addItem`). I'd reconsider BLoC if the app grew
an event-driven domain — e.g. offline sync with a replayable event log.

---

### ADR-003 — Repository Pattern (interface + one implementation, no separate data-source layer)

#### Context
Widgets called `Supabase.instance.client.from('customerpage')` directly. That
made screens untestable without a live backend, duplicated parsing three
times, and meant the UI could never learn that a request failed.

#### Decision
Each backend-facing feature has an `abstract interface class XRepository`
with typed methods (`fetchAll`, `saveDue`, `add`…) and one implementation
(`SupabaseCustomerRepository`, `HttpDetectionRepository`). The
implementation *is* the data source — there is no extra `RemoteDataSource`
class underneath.

#### Why?
- The interface is the seam tests need: controller tests inject an
  in-memory fake via `ProviderContainer(overrides: [...])`.
- Every repository today has exactly one source. A `DataSource` layer would
  be a pass-through class per feature with nothing to decide. When a second
  source appears (an offline cache), *that* is when the repository grows a
  local and a remote source and the merge logic lives in the repository.

#### Alternatives Considered
- **Clean Architecture with use-cases + data sources + DTO mappers** — 3–4
  extra classes per operation (`RecordPaymentUseCase` that just calls the
  repo). Rejected: the business rules are small and live comfortably in the
  controllers; use-cases would be pure ceremony.
- **Call Supabase from controllers** — removes a file, but controllers would
  import the SDK and tests would need to mock `SupabaseClient`'s fluent
  builder chain, which is painful and brittle.

#### Tradeoffs
**Benefits:** SDK isolated in a handful of files; fakes are ~20 lines; error mapping in one place.

**Costs:** an interface with one implementation looks like over-engineering to
some reviewers; it's justified by the test seam, not by "swappable backends".

#### Consequences
`supabase_flutter` is imported only by `main.dart`, `core/data/supabase_guard.dart`
and the auth, customer and inventory repositories.

#### Interview Question
Isn't an interface with a single implementation pointless?

#### Interview Answer
Its job here isn't swapping Supabase for Firebase — it's the test seam. My
controller tests override `customerRepositoryProvider` with an in-memory
fake and assert on optimistic updates and rollbacks without a network. I
deliberately did *not* add a data-source layer under it, because with one
source per repository that class would only forward calls.

---

### ADR-004 — API / Data Layer Separation: error translation + strict JSON parsing

#### Context
Parsing used casts like `json['due'] as double`, which crashes when Postgres
returns an `int` (e.g. a due of `500`). Errors were caught and `print`ed.

#### Decision
1. `analysis_options.yaml` enables `strict-casts` and `strict-raw-types`.
2. All untyped JSON goes through `core/utils/json_reader.dart`
   (`readDouble` accepts int/double/numeric-string and names the field on failure).
3. Models expose `fromRow` / `toDetails`; the **JSONB shape is unchanged**.
4. `guardSupabase()` is the only code that knows `PostgrestException` /
   GoTrue `AuthException`; it maps them to the `AppException` hierarchy (ADR-007).
5. A malformed row is **skipped and logged** (`parseCustomerRows`) rather than
   failing the whole list.

#### Why?
`strict-casts` turns "dynamic leaks into the UI" into a compile error, so the
only place untyped data exists is the reader. Skipping bad rows was chosen
because the hackathon data was written by several versions of the app; one
bad row shouldn't make a shopkeeper's entire khata unreadable.

#### Alternatives Considered
- **`json_serializable` / `freezed`** — see ADR-006.
- **Fail the whole fetch on a bad row** — "correct" but user-hostile for legacy data.

#### Tradeoffs
**Benefits:** type errors surface at the boundary with a field name.

**Costs:** skipped rows are invisible to the user (only logged) — listed under Technical Debt.

#### Consequences
Adding a field means touching `fromRow` and `toDetails` by hand and adding a parsing test.

#### Interview Question
How do you stop bad backend data from crashing the UI?

#### Interview Answer
There's exactly one boundary where untyped data exists — the JSON readers
used by `fromRow`. The analyzer runs with `strict-casts`, so I can't
accidentally pass `dynamic` further. Numbers are parsed leniently because
the existing data mixes ints, doubles and strings; a row that's genuinely
unusable — say, no name — is skipped and logged, and there's a unit test
for exactly that case.

---

### ADR-005 — Navigation: go_router with an auth redirect and a stateful tab shell

#### Context
The nav bar `Navigator.push`ed a new route on every tap (unbounded stack);
there was no auth gating; a 2.5 s splash delay was hard-coded.

#### Decision
`go_router` 14 with:
- a single `redirect` that sends signed-out users to `/auth` and signed-in
  users away from it, re-run via `refreshListenable` when the session changes;
- `StatefulShellRoute.indexedStack` for Home / Khata / Inventory tabs
  (each tab keeps its scroll position and state);
- **Scan as an action, not a tab** — `/scan` is a full-screen route on the
  root navigator;
- checkout → customer → bill as root routes; after charging,
  `context.go('/dashboard/bill')` *replaces* the stack so Back can't return
  to an already-charged cart;
- no artificial splash: `Supabase.initialize` restores the session before `runApp`.

#### Why?
- Auth gating in one function means no screen can be reached signed-out via
  deep link or back gesture, and screens never navigate after sign-in themselves.
- With `indexedStack`, a tab that hosted the camera would keep it running
  while hidden. Making scan a pushed route ties the camera's lifetime to the route.

#### Alternatives Considered
- **Navigator 1.0 + IndexedStack** — workable, but auth gating would be
  duplicated at every entry point and deep links would be manual.
- **auto_route** — needs code generation; no feature we need over go_router.

#### Tradeoffs
**Benefits:** declarative redirect; tab state preserved; route paths centralised in `Routes`.

**Costs:** go_router's `push` vs `go` semantics must be understood (commented
in `customer_picker_screen.dart` where it matters).

#### Consequences
`routerProvider` is a Riverpod provider created once; it bridges
`currentUserProvider` to a `ValueNotifier` for `refreshListenable`.

Overlays must target the **root** navigator (`showGlassSheet` passes
`useRootNavigator: true`): opened from a tab, a sheet would otherwise be
pushed inside the branch navigator and sit *under* the shell's floating nav
bar — found in the render review. Similarly, "Next customer" on the receipt
does `go('/dashboard')` and then `push('/scan')` on the *next frame*, because
`push` resolves against the router's current stack.

#### Interview Question
How does navigation react to sign-out?

#### Interview Answer
Sign-out only calls `auth.signOut()`. Supabase emits on `onAuthStateChange`,
`authStateProvider` (a `StreamProvider`) updates, the router's
`ValueNotifier` flips, and go_router re-runs `redirect`, which returns
`/auth`. The data controllers also `watch` the user id, so their caches are
rebuilt for the next user. No screen contains navigation logic for auth.

---

### ADR-006 — Model / Serialization Strategy: hand-written immutable models

#### Context
Mutable models (`double due` mutated in place inside `setState`), duplicated
per screen, and an implicit pricing rule ("`price == null` ⇒ use `variants`").

#### Decision
Immutable classes with `const` constructors, `copyWith`, `==`/`hashCode`,
`fromRow`/`toDetails` written by hand. Pricing is a **sealed class**
(`FixedPrice | WeightPricing`) so every `switch` is exhaustiveness-checked.
Money is rounded to paise (`roundMoney`) on every change.

#### Why?
Four models. `freezed` + `json_serializable` would add `build_runner`, two
dev dependencies and generated files for a few hundred lines of code — and
the JSONB shape has legacy quirks (`subText` vs `subtext`, numeric strings)
that custom readers handle more clearly than converter annotations.

#### Alternatives Considered
- **freezed** — the right choice once models multiply or need many union cases.
- **Dart records** — no named type, no methods.

#### Tradeoffs
**Benefits:** zero codegen, legacy-tolerant parsing, sealed pricing.

**Costs:** `==`/`copyWith` must be updated by hand when fields change.

#### Consequences
Equality matters: Riverpod's `select` and `AsyncValue` comparisons rely on
it to skip rebuilds.

#### Interview Question
Why not freezed?

#### Interview Answer
It's the right tool at scale; at four models it's a build step for little
gain, and our parsing needs custom tolerance for legacy data anyway. The
one feature I wanted from freezed — exhaustive unions — Dart 3 sealed
classes give me natively, which is what `Pricing` uses.

---

### ADR-007 — Error Handling Strategy: a sealed `AppException` hierarchy

#### Context
Every `catch` printed and swallowed the error. The UI showed stale or empty
data with no explanation.

#### Decision
`sealed class AppException` with `NetworkException`, `ServerException`,
`AuthFailure`, `ValidationException`, `DataFormatException`,
`UnexpectedException`. Each carries a **user-safe `message`**, the original
`cause`, and `isRetryable`. Repositories throw only these. Business-rule
violations (payment > due, duplicate name) are `ValidationException`s thrown
by controllers before any request is made.

#### Why?
- One place decides wording (`_friendlyAuthMessage` turns "Invalid login
  credentials" into "Email or password is incorrect.").
- `isRetryable` lets `ErrorState` hide the retry button when retrying can't help.
- `sealed` means a `switch` over failures is exhaustive.

#### Alternatives Considered
- **`Either<Failure, T>` (fpdart/dartz)** — explicit, but every call site
  unwraps, and Riverpod's `AsyncValue.guard` already converts exceptions into values.
- **Raw exceptions + `toString()` in the UI** — leaks SDK messages.

#### Tradeoffs
**Benefits:** consistent messages; failures become values once inside `AsyncValue`.

**Costs:** exceptions aren't visible in method signatures (Dart has no checked
exceptions) — documented on the repository interfaces instead.

#### Consequences
Query errors live in `AsyncValue.error` and are rendered by `AsyncValueSliver`;
mutation errors are thrown to the call site, which shows a snackbar or inline message (ADR-008).

#### Interview Question
How do you handle API failures?

#### Interview Answer
Repositories translate SDK errors into a small sealed hierarchy with a
user-safe message and a retryable flag. Reads end up in `AsyncValue.error`,
rendered by one shared widget with a retry button when it makes sense. A
failed pull-to-refresh keeps the stale list on screen and shows a snackbar,
because stale data is more useful to a shopkeeper than an error page.
Writes are optimistic and roll back the affected record on failure.

---

### ADR-008 — Async State Representation: `AsyncValue` for queries, exceptions for mutations

#### Context
No loading or error states existed; data was `List<X> = []` until it arrived,
so "empty" and "still loading" looked identical.

#### Decision
- **Queries** (lists) are `AsyncNotifier<List<T>>`; their `AsyncValue` is
  rendered by `AsyncValueSliver` → skeleton / error+retry / empty / data.
  `skipLoadingOnRefresh` + `skipError` keep data visible during a refresh and after a failed refresh.
- **Mutations** are controller methods returning `Future`. They update state
  optimistically and **throw** on failure (after rolling back). The calling
  widget owns the transient "saving…" flag and the error message.
- **Checkout** is the exception: `CheckoutController` holds `AsyncValue<Bill?>`
  because two screens need the result (the picker shows loading, the bill
  screen shows the bill) and the loading flag doubles as a double-charge guard.

#### Why?
Putting mutation status into the list's `AsyncValue` would flip the whole
list to "loading" while saving one payment. Keeping it local to the form
keeps the list stable and the spinner where the user's attention is.

#### Alternatives Considered
- **A custom `sealed class ViewState<T>`** — reinvents `AsyncValue`.
- **Global "isLoading" flags** — the original problem.

#### Tradeoffs
**Benefits:** impossible to forget a state on list screens; mutations feel instant.

**Costs:** two patterns to learn (query vs mutation); optimistic updates need rollback code.

#### Consequences
Every list screen handles loading/empty/error/data through the same widget.

#### Interview Question
How do you represent loading, error and success?

#### Interview Answer
For reads, `AsyncValue` from an `AsyncNotifier` — a sum type of loading,
error and data, rendered by one shared sliver that also handles the empty
case. For writes I don't put status in the list's `AsyncValue`, because
saving one payment shouldn't put the whole khata into a loading state;
the controller updates optimistically, and the form shows its own spinner
and catches the thrown error.

---

### ADR-009 — UI Design System: semantic glass over ambient colour

#### Context
30+ hard-coded colours, two decorative fonts, sizes as screen-height
fractions, light mode forced, no visual hierarchy.

#### Decision
- **Tokens** (`tokens.dart`): spacing (4-pt), radii, motion durations, breakpoints, 48 dp minimum touch target.
- **`BilloraPalette` ThemeExtension** for light & dark, read via `context.palette`.
  Colours carry meaning: **coral = money owed**, **emerald = settled/received**
  (evolved from the original Billora green), **violet = camera/detection**, cyan = info.
- **`GlassSurface`** is the one glass primitive: translucent fill + top sheen +
  hairline border + soft shadow. **Blur is opt-in** (ADR-014). In OS
  high-contrast mode it renders opaque.
- **Hierarchy:** ambient glow → glass chrome (nav, sheets) → glass content cards →
  **solid** primary actions (the gradient "New sale", filled buttons).
- **Typography:** platform font (Roboto / SF Pro); hierarchy from size, weight
  and tracking; tabular figures for all money (`TextStyle.money`) so
  animating amounts don't jitter.
- **Light-mode semantic colours are the AA-compliant deep shades**; vibrancy
  comes from ambient glows and gradients. Enforced by `test/app/palette_contrast_test.dart`.

#### Why?
Glass gives depth and a premium feel *only* if it creates hierarchy; making
everything glass flattens it again. Text contrast is the main risk of
translucent UI, so the content fill is ~72 % opaque white in light mode and
the contrast is tested, not eyeballed.

The bundled Lexend/Carattere fonts each had a single weight (bold was
synthesised) and Carattere is a script face unsuited to numbers. The
platform font has every weight, good figures, and costs 0 KB.

#### Alternatives Considered
- **Material 3 defaults** — clean, but generic for a portfolio piece.
- **Cupertino widgets** — would copy Apple rather than be inspired by it, and look foreign on Android, the target platform.
- **google_fonts (Inter)** — fetched at runtime; a shop with patchy data would see a font swap on first launch.

#### Tradeoffs
**Benefits:** consistent, themeable, dark-mode ready, accessibility checked by tests.

**Costs:** translucency needs care over busy content (the scan screen's
controls sit over a live camera feed, hence blur + strong fill there);
tokens add indirection for small tweaks.

#### Consequences
No widget contains a hex colour; changing the brand is a one-file edit.

#### Revisions after a render review (same refactor)
Rendering every screen in both themes (see ADR-015) exposed three problems
that code review hadn't, and the design system changed accordingly:
1. **No drop shadows under translucent glass** (`GlassSurface.shadow` now
   defaults to `false`). A shadow drawn beneath a 72 %-opaque card shows
   through it as a ghost inner rectangle — a classic glassmorphism mistake.
   Depth now comes from the border, the top sheen and the ambient light.
2. **Gradients that carry white text use fixed deep stops in both themes**
   (`BilloraPalette.deepViolet/deepCyan/deepEmerald`). The dark-mode accents
   are light tints; white "New sale" text on them was unreadable. Now tested.
3. **The type scale is merged with the platform typography before component
   themes use it**, so button/app-bar/chip text gets the platform font family
   rather than a style with no family.

#### Interview Question
What are the accessibility problems with glassmorphism and how did you handle them?

#### Interview Answer
Contrast varies with whatever is behind the glass. I kept the background
static (ambient gradients, not photos), made content cards mostly opaque,
used blur only for chrome over moving content where I raise the fill
opacity, and fall back to opaque surfaces when the OS asks for high
contrast. Text colours in light mode are the deep shades, and a unit test
asserts ≥ 4.5:1 for them against the glass fill. Motion respects the
reduce-motion setting.

---

### ADR-010 — Responsive Layout Strategy

#### Context
Layouts used `MediaQuery.height * 0.2125` and absolute `Positioned` offsets,
so text overflowed on small phones and with large font settings.

#### Decision
- Material window size classes (`compact < 600 ≤ medium < 840 ≤ expanded`).
- Reading content is capped at 720 dp and centred via `context.contentPadding`
  (works for slivers, where `ConstrainedBox` can't be used).
- At expanded width the floating bottom bar becomes a vertical glass rail.
- Dashboard metrics: 2 columns on phones, 4 on tablets (`LayoutBuilder` + `Wrap`).
- No fixed heights around text; large numbers use `FittedBox(scaleDown)`.

#### Why?
Lists of customers are scanned top-to-bottom; making them two columns on a
tablet hurts scanning more than it helps. Wider margins keep line lengths readable.

#### Alternatives Considered
- **`flutter_screenutil`-style scaling** — scales fonts with screen size, which fights the user's own text-size setting.

#### Tradeoffs
**Benefits:** works from small phones to tablets and respects text scaling.

**Costs:** the tablet layout is adequate, not bespoke (no master-detail).

#### Consequences
Screens never read screen height for sizing.

#### Interview Question
How do you handle responsive layouts?

#### Interview Answer
Breakpoints from Material's window size classes, a max content width, and
flexible widgets rather than proportional sizes. The navigation itself
adapts — a floating bar on phones, a rail on tablets — and I avoided fixed
heights around text so the user's font-size setting never clips content.

---

### ADR-011 — Object Detection Architecture: server-side YOLOv8, client-side review

#### Context
Photos → zip on `/storage/emulated/0/Download` → Flask `/predict` → class counts →
lower-cased → matched against inventory keys that *weren't* lower-cased → items
silently dropped. No way to correct a wrong detection.

#### Decision
- **Keep inference on the server** (YOLOv8x fine-tuned on a cleaned Indian
  grocery dataset — classes with < 100 labels dropped from the original 324 —
  served at `imgsz=480`, `conf=0.20`). The wire contract is unchanged.
- The zip is built **in memory** in `Isolate.run`, entries stored without deflate.
- **Each photo is sent as soon as it's taken** (revised December 2026; it used to
  be one upload of every photo at the end). Detection overlaps with the time the
  cashier spends framing the next photo. `ScanController` keeps a result or error
  per photo; Continue waits for unfinished photos, re-sends only failed ones, and
  adds the counts up with `DetectionResult.merge`. The `/predict` contract is the
  same: a zip that now holds one photo.
- Camera at `ResolutionPreset.medium` (~720×480) because the model resizes to 480 anyway.
- Detection labels are matched by **normalised name** (lower-case alphanumerics),
  so `Butter_AmulLite` matches `Butter AmulLite`.
- Unmatched labels are **shown**, not dropped; the cashier can add items manually,
  change pack size and quantity, or remove lines before charging.
- The item editor autocompletes names from the model's catalogue (`newproducts`)
  and shows whether the scanner will recognise the name.

#### Why?
YOLOv8x is the largest YOLOv8 variant (~68 M parameters) and slow even on
desktop CPUs; on a budget phone it isn't viable. Server inference keeps the
app small and lets the model be retrained without an app release. Detection
is treated as a *suggestion*: charging money based on an ML model with no
human review would be the real design flaw.

#### Alternatives Considered
- **On-device TFLite (YOLOv8n)** — offline and lower latency, but a much smaller
  model on hundreds of fine-grained grocery classes would lose accuracy; future work.
- **One upload with every photo** (the original design) — fewer round trips, but
  nothing starts until the last photo, so the cashier waits for all of them.

#### Tradeoffs
**Benefits:** small app, retrainable model, human-in-the-loop billing.

**Costs:** the detection server must be reachable (same network in the current
setup); latency = upload + inference on the server's hardware.

#### Consequences
The coupling between model class names and inventory names is now explicit
and visible to the user, instead of a silent failure.

#### Interview Question
What happens between image capture and billing?

#### Interview Answer
The cashier takes one or more photos. As each one is taken, `ScanController`
reads the bytes, an isolate packs them into a stored zip, and we POST it to the
FastAPI server, which runs YOLOv8 and returns per-class counts, so early photos
are usually done while later ones are being framed. Continue waits for any
unfinished photos and adds the counts up. `Cart.fromDetections` matches normalised
class names to inventory items, producing cart lines with quantities, and
lists anything it couldn't match. The cashier reviews — fixes quantities,
picks pack sizes, adds missed items — then picks a customer, confirms, and
the total is added to that customer's due.

---

### ADR-012 — Local vs Remote State (and what *isn't* state)

#### Context
See the state inventory in §0.

#### Decision
| Rule | Example |
|---|---|
| Server data shared by several screens → keep-alive `AsyncNotifier` | customers, inventory |
| Values computable from other state → derived `Provider`, never stored | `khataSummaryProvider` |
| Screen-scoped workflow → `autoDispose` | `ScanController` (photos) |
| Native resources → widget `State` | `CameraController` |
| Ephemeral UI → `setState` | search text, filter chip, password visibility, form fields |
| Caches tied to the session → `watch(currentUser.id)` in `build()` | refetch on account switch |

**Not state at all:** the old `checkoutdata`, `lowercheckoutdata`,
`filteredItems`, `itemNames`, `itemSubtexts` and `currentKeys` lists — all
derivable from one `Cart`.

**No sales history.** The schema has no sales table; a bill only increments a
customer's due. The dashboard therefore shows no time-based metrics, and
`Bill` lives in memory for the receipt screen only. Adding a `sales` table is
the top item in §10.

#### Why?
The most common state bug is two copies of the same truth drifting apart —
exactly what happened with the six checkout lists.

#### Alternatives Considered
- **Put everything in Riverpod** — search text in a global provider would
  survive leaving the screen, which is wrong, and adds indirection.

#### Tradeoffs
**Benefits:** each value has one owner; lifetimes match intent.

**Costs:** contributors must decide which bucket a new value belongs to — this table is the guide.

#### Consequences
`CameraController` lifecycle code (pause/resume, being covered by another route) is in `ScanScreen`, deliberately.

#### Interview Question
What belongs in local widget state vs app state?

#### Interview Answer
If another screen needs it, or it must survive navigation, it's app state
in a provider; if it's only meaningful while this widget is on screen —
search text, a toggle, a form field — it's `setState`. Derived values like
the khata total are neither: they're computed providers. And a few things
are resources rather than state: the camera controller lives in the widget
`State` because its lifetime is the widget's plus the app lifecycle.

---

### ADR-013 — Dependency Decisions

| Package | Status | Reason |
|---|---|---|
| `flutter_riverpod` | **added** | State + DI (ADR-002) |
| `go_router` | **added** | Stateful tab shell, full-screen flows (ADR-005). Maintained by the Flutter team. |
| `http` | **declared** | Was imported but only available transitively — a latent build break |
| `supabase_flutter` | removed (ADR-017), **added back** (ADR-019) | Accounts and per-account cloud storage |
| `hive`, `hive_flutter` | **added** (ADR-017) | On-device storage when Supabase isn't configured |
| `camera` | kept | Capture |
| `archive` | kept | Zip format required by the unchanged `/predict` contract |
| `url_launcher` | kept | SMS reminders |
| `google_fonts` | **removed** | Runtime font fetching; platform font used instead (ADR-009) |
| `gal` | **removed** | Unused |
| `cupertino_icons` | **removed** | Unused |
| `freezed`, `json_serializable`, `build_runner` | **not added** | ADR-006 |
| `mocktail` / `mockito` | **not added** | Hand-written fakes + `package:http/testing.dart`'s `MockClient` |
| `intl` | **not added** | Two formats needed; hand-written and tested (`formatters.dart`) |
| `shimmer`, `flutter_animate`, chart libraries | **not added** | Skeleton pulse, entrance motion and bars are ~100 lines of plain Flutter |

Assets: removed two single-weight fonts, three unused logos, a stock
illustration, and a 6.6 MB test zip that was being bundled into every APK
(moved to `backend/samples/`).

Riverpod is pinned to 2.x because the project's toolchain is Flutter 3.24 / Dart 3.5.

---

### ADR-014 — Performance Decisions

None of these were profiled on a device during the refactor (no device was
available in the refactoring environment); they are reasoned from known
costs and listed so they can be verified with DevTools.

| Decision | Reasoning |
|---|---|
| `BackdropFilter` only on floating chrome (nav bar, sheets, dialogs, scan controls) | Blur re-samples the backdrop each frame; per-card blur in a scrolling list multiplies that cost. Cards over the static background look the same without it. |
| Ambient background in a `RepaintBoundary`, `isComplex: true`, never animates | Scrolling doesn't repaint the gradients. |
| Lists are `SliverList.builder` | Old screens used `SingleChildScrollView` + `shrinkWrap` grids, building every row up front. |
| `ref.watch(provider.select(...))` for totals and counts | The header and total bar rebuild only when the number changes, not on every list mutation. |
| Zip encoding in `Isolate.run`; entries stored, not deflated | Synchronous CPU work over several MB of already-compressed JPEG data. |
| `ResolutionPreset.medium` | The server resizes to 480 px; extra pixels only add upload time. |
| Thumbnails decoded with `cacheWidth: 192` | A full-resolution decode per thumbnail wastes image cache. |
| One `AnimationController` per `SkeletonGroup` | Not one per placeholder box. |
| Entrance stagger capped at 8 items | Long lists don't wait seconds to appear. |

---

### ADR-015 — Testing Strategy: test behaviour at the seams, fake the backends

#### Context
The hackathon repo had zero tests (only the template `Calculator` test in an unused package).

#### Decision
99 Flutter tests + 11 backend contract tests, chosen by *risk*, not coverage:

| Layer | Tests | Why this layer |
|---|---|---|
| Pure domain (`formatters`, `validators`, `Customer`/`InventoryItem` parsing, `Cart`, `KhataSummary`) | unit | Money arithmetic and legacy-data parsing are where silent bugs cost a shopkeeper real money. |
| Controllers via `ProviderContainer` + fake repositories | unit | Optimistic update/rollback, validation, cache sharing, refresh-failure behaviour — the async logic that was missing entirely. |
| `scan → detect → cart → charge → bill` | unit (application-level integration) | The core business flow, end to end, with only the repositories faked. |
| `HttpDetectionRepository` with `package:http/testing` `MockClient` | unit | Pins the detection API contract (field name, zip format, error mapping) on the client side. |
| `backend/tests` with a stubbed YOLO | pytest | Pins the same contract server-side, including that STORED zip entries are accepted. |
| `GlassSurface`, `ErrorState`, `CartLineTile`, `CustomersScreen` | widget | Blur policy, high-contrast fallback, retry visibility, callbacks, loading → data, search/filter, empty and error states. |
| Palette contrast | unit | Turns "glass is readable" from an opinion into a check. It **failed** on first run (dark-mode muted text over the emerald glow was 3.1:1) and drove a palette fix; it also checks white text on the action gradients. |
| Screen renders (`test/screenshots/`, opt-in via `SCREENSHOT_OUT`) | visual review | Renders the real router + widgets with fake data to PNG in both themes, with real Roboto/Material Icons fonts. Not assertions — a review tool. It found five UI bugs (ADR-009 revisions, ADR-005 consequences, a squeezed checkout total bar, truncated quick-action labels) and produced the README screenshots. |

Fakes are hand-written (`test/helpers/fakes.dart`) and behave like a tiny
in-memory backend, so tests assert on outcomes ("the due is 1000 in state
and in the repo") instead of on call sequences. Widget tests disable
animations through `MediaQuery.disableAnimations` — the same switch the OS
reduce-motion setting uses — so they also exercise that code path.

#### Why?
The Supabase repository implementations are thin (a query and `fromRow`).
`fromRow`/`toDetails` are tested directly; testing the fluent Postgrest
builder chain with mocks would test the mock, not the query.

#### Alternatives Considered
- **mocktail/mockito** — useful when verifying interactions; here fakes were shorter and less brittle.
- **Golden tests** — the glass UI would make goldens platform-font-sensitive and noisy; deferred.
- **integration_test on device** — the right next step for camera + Supabase; not possible without a device and a test project in this environment.

#### Tradeoffs
**Benefits:** fast (≈ 4 s), deterministic, no network.
**Costs:** the Supabase query strings themselves (`.eq('details->>name', …)`) are not exercised; the camera code is untested.

#### Consequences
New repository methods need a fake implementation; new parsing needs a legacy-shape test.

#### Interview Question
How would you test the repositories and mock the backend?

#### Interview Answer
I split the repository into the part with logic and the part that's just
SDK calls. The logic — parsing legacy rows, serialising the JSONB shape —
is in `fromRow`/`toDetails` and unit-tested directly. The controllers depend
on the repository *interface*, so I override the provider with an in-memory
fake and test real behaviour: optimistic updates, rollbacks, validation.
For HTTP I use `MockClient` from `package:http/testing` and assert on the
actual multipart request. The remaining gap — the Postgrest queries
themselves — needs an integration test against a local Supabase, which is
next on the list.

---

### ADR-016 — Real Authentication (Supabase email/password)

*Superseded by ADR-017: auth and Supabase were removed in October 2026. Kept for history.*

#### Context
The hackathon login and sign-up screens collected credentials and discarded them.

#### Decision
`AuthRepository` over Supabase Auth: `signInWithPassword`, `signUp` (with the
previously discarded "username" stored as user metadata for the greeting),
`signOut`, and the `onAuthStateChange` stream. Sign-up handles the
email-confirmation case explicitly. "Continue with Google" was removed
because it was never implemented.

#### Why?
A login screen that doesn't log in is the first thing an interviewer would
poke at. Supabase Auth is already part of the backend in use, so this adds
no infrastructure.

#### Alternatives Considered
- **Keep the fake login** — "preserves behaviour", but the behaviour was a bug.
- **Phone OTP** — a better fit for the target users; needs an SMS provider configured in Supabase (future work).

#### Tradeoffs
**Benefits:** real sessions, persisted and refreshed by the SDK.

**Costs:** requires Email auth to be enabled in the Supabase project. **Data is
not yet per-shop** — see §7; authentication alone doesn't isolate one
shop's khata from another's.

#### Consequences
`routerProvider` gates every route on the session (ADR-005).

#### Interview Question
How does authentication work?

#### Interview Answer
Supabase Auth with email and password. The SDK persists and refreshes the
session; on launch `Supabase.initialize` restores it before the first
frame. The repository exposes the auth stream as `Shopkeeper?`, the router
redirects on it, and data providers rebuild on user change. The honest
caveat is authorisation: the existing tables have no owner column, so the
next step is an `owner_id` column plus Row Level Security policies.

### ADR-017 — On-device storage with Hive; no backend for data, no sign-in

*Supersedes ADR-016, the Supabase parts of ADR-003/004/013, and the auth redirect in ADR-005 (October 2026).*

#### Context
Supabase handled sign-in and stored customers and inventory. Every account
still saw the same rows: the tables had no owner column and RLS was never
verified (§7), and the anon key had been in git history since the first
commit. A Billora install is one shop on one phone, so the backend added
config, a network dependency for the khata, and a data-leak risk without
adding sync anyone used.

#### Decision
- Customers and inventory live in two **Hive** boxes (`customers`,
  `inventory`) on the phone. Each value is the JSON-encoded `details` map the
  Supabase tables used, keyed by a generated string id. `RecordBox` turns a
  box into `{id, details}` rows, so the existing `Customer.fromRow` /
  `InventoryItem.fromRow` parsers are reused unchanged.
- `HiveCustomerRepository` and `HiveInventoryRepository` replace the Supabase
  implementations behind the **same interfaces** (ADR-003). Controllers and
  screens didn't change except for removing the user-id watch.
- **Auth is removed completely**: no `features/auth`, no `/auth` route, no
  router redirect, no sign-out button. `AuthFailure` became
  `StorageException` (Hive errors are mapped by `guardStorage`).
- The product catalogue (the `newproducts` table) now comes from the model
  itself: `GET /classes` on the detection server, read via
  `DetectionRepository.fetchCatalog`.
- `env/env.json` is now optional and only holds `DETECTION_API_URL`. The
  missing-config screen is gone; scanning explains the missing URL instead.

#### Why?
- **Hive over Drift/sqflite:** the data is two small lists of JSON documents
  that are always loaded whole. A key-value store fits that shape exactly;
  SQL would bring a schema and migrations for no query we run.
- **JSON strings, not TypeAdapters:** no `build_runner` (consistent with
  ADR-006), and the stored shape stays the documented `details` contract.
- **Catalogue from the detection server:** the model's class names are the ground truth for
  "will the scanner recognise this?". A separate table could drift.

#### Alternatives Considered
- **Keep Supabase and add `owner_id` + RLS** — correct, but keeps a backend
  and accounts that a single-phone shop doesn't need.
- **Drift / sqflite** — better for relational queries we don't have.
- **PocketBase / a Flask data API** — keeps sync, at the cost of hosting.
- **A local PIN instead of no auth** — possible later as an app lock; not
  needed to protect data that never leaves the device.

#### Tradeoffs
**Benefits:** works offline, no accounts, no config needed to start, and
the per-shop isolation problem goes away because each phone holds one shop.

**Costs:** **no backup or sync.** Uninstalling, clearing app data or losing
the phone loses the khata. Existing Supabase rows are not migrated
automatically. Anyone holding the unlocked phone can see the khata.

#### Consequences
Repository tests run the real Hive implementation in a temp directory
(`test/core/local_store_test.dart`). Backup/export is now the most
important missing feature (§10).

#### Interview Question
Why did you remove the backend?

#### Interview Answer
The product is one shop on one phone. Supabase gave us accounts and a
server copy we didn't use for sync, plus an unsolved data-isolation problem.
Moving to Hive behind the existing repository interfaces was a data-layer
change only. The cost is backup, which is the next feature.

---

### ADR-018 — Detection service on FastAPI instead of Flask

*Replaces the Flask server mentioned in ADR-011 and earlier (December 2026).*

#### Context
The detection server was three Flask routes run by Flask's development
server. Request checks and response shapes were hand-written, and the only
description of the API was a docstring.

#### Decision
- `backend/server.py` is a **FastAPI** app served by **uvicorn**, still started
  with `python server.py` on port 5000.
- **The wire contract is unchanged** (same routes, `images` field, response
  bodies and status codes), so the Flutter app needed no changes. Exception
  handlers keep the `{"error": ...}` shape, because FastAPI's default is
  `{"detail": ...}`.
- `/predict` is a plain `def` route, not `async def`. Inference is blocking
  work; FastAPI runs `def` routes in a thread pool, so `/health` and
  `/classes` still answer during a scan.
- A lock lets one scan use the model at a time: a YOLO model isn't safe to
  share between threads.
- The 50 MB limit is a small middleware that checks `Content-Length` before
  the body is read.
- `BILLORA_DEBUG` is gone with the Werkzeug debugger it controlled.

#### Why?
Response models document and validate the contract in code, `/docs` gives a
page for trying uploads without the app, and uvicorn replaces a development
server. Speed was **not** a reason: nearly all the time is YOLO inference.

#### Alternatives Considered
- **Keep Flask** — worked, and is a fair choice for three routes; it would
  have needed gunicorn/waitress and hand-written API docs.
- **`async def` + `run_in_threadpool`** — the same behaviour with more code.

#### Tradeoffs
**Benefits:** typed responses, generated docs, a production-grade server.

**Costs:** more dependencies (pydantic, uvicorn, python-multipart), and custom
error handlers to keep the old error shape.

#### Consequences
The contract tests were ported to FastAPI's `TestClient`, with new cases for
oversized uploads, too many images, a text field sent instead of a file, and
unknown routes.

#### Interview Question
Why did you move from Flask to FastAPI, and did it make detection faster?

#### Interview Answer
Not faster: YOLO inference is the bottleneck and it's the same model. I moved
for the contract: response models check what the server returns, and the docs
page is generated from the same code. The detail that matters is that
`/predict` is a normal function, not `async`. Inference blocks, so in an async
route it would freeze every other request; as a `def` route it runs in a
thread pool, with a lock around the model.

---

### ADR-019 — Supabase again: accounts and per-account cloud data

*Supersedes ADR-017 when Supabase is configured (December 2026). ADR-017's Hive storage is still used without it.*

#### Context
With data only on the phone there was no backup, no way to use another
device, and no accounts. The first Supabase version (ADR-016) had sign-in, but
every account saw the same rows because the tables had no owner.

#### Decision
- **Supabase Auth**, email and password, behind `AuthRepository`.
- Two tables, `customers` and `inventory`, defined in `supabase/schema.sql`.
  Rows keep the `{id, details}` shape, so the domain parsers are unchanged.
- **Row Level Security isolates accounts.** `owner_id` defaults to `auth.uid()`
  and one policy per table allows only `owner_id = auth.uid()`, for reads and
  writes. The app never sends or filters by `owner_id`.
- `SupabaseCustomerRepository` and `SupabaseInventoryRepository` implement the
  existing interfaces (ADR-003), so controllers and screens didn't change.
- **`SessionScope` swaps the whole `ProviderScope` when the account changes**,
  so no cached khata, inventory or cart survives a sign-out.
- Signed out, `BilloraApp` shows only `AuthScreen` and doesn't create the router.
- Without the two Supabase settings the app runs as in ADR-017: no accounts,
  data in Hive.

#### Why?
Security belongs in the database: a filter in the app protects nothing,
because anyone can call the API with the publishable key from the APK.
Swapping the scope is safer than clearing providers one by one, since Riverpod
keeps the previous value during a reload, and a new provider is covered
automatically.

#### Alternatives Considered
- **Hive as an offline cache with sync** — works offline, but needs a queue of
  pending changes and conflict rules. Worth it once shops really need it.
- **A router redirect to `/auth`** (ADR-005, ADR-016) — fine for access, but
  leaves the previous account's providers alive.
- **A column per field instead of JSONB** — better for queries and reports; the
  app only ever loads whole lists, and JSONB keeps one parser for both stores.

#### Tradeoffs
**Benefits:** backup, several devices, private data per account.

**Costs:** with Supabase, the khata needs a connection. Dues are still stored as
absolute values, so two devices charging the same customer at once can lose an
update (§6). Data already in Hive isn't uploaded.

#### Consequences
`supabase_flutter` is locked to 2.6.0, which builds with this project's Android
Gradle setup.

#### Interview Question
How do you make sure one shop can't read another shop's khata?

#### Interview Answer
Postgres enforces it. Every row has an `owner_id` that the database fills in
from the signed-in user's token, and a Row Level Security policy only allows
rows where that id matches. The key in the app is public, so I assume someone
will call the API directly; they still only get their own rows. On the phone,
changing account replaces the whole provider scope, so nothing cached leaks.

---

## 4. Rejected Alternatives

| Alternative | Why not (short form) | ADR |
|---|---|---|
| BLoC | Event + state + bloc per feature for what are method calls; no shared-cache advantage | 002 |
| Provider / ChangeNotifier | Mutable notifiers, no `AsyncValue`, context-bound lookup | 002 |
| Riverpod 3 / riverpod_generator | Needs newer SDK than the project's toolchain; codegen not worth it for ~10 providers | 002 |
| Clean Architecture use-cases + data sources | Pass-through classes with no decisions in them | 003 |
| `Either` return types | Riverpod already turns exceptions into values (`AsyncValue.guard`) | 007 |
| freezed / json_serializable | Codegen for 4 models; legacy JSON quirks need custom readers anyway | 006 |
| Navigator 1.0 / auto_route | Duplicated auth gating / codegen | 005 |
| Scan as a tab | `indexedStack` would keep the camera running while hidden | 005 |
| On-device YOLOv8x | ~68 M parameters; not viable on budget phones | 011 |
| Cupertino widgets | Copying Apple, foreign on Android | 009 |
| google_fonts | Runtime font download in low-connectivity shops | 009 |
| Two-column customer grid on tablets | Hurts top-to-bottom scanning of dues | 010 |
| Blur on every card | Raster cost while scrolling; no visual gain over static background | 014 |
| Global loading flag for mutations | Puts the whole list into "loading" while saving one payment | 008 |
| A splash screen | Session restore is fast; an artificial delay only slows the shopkeeper | 005 |

## 5. Known Tradeoffs

1. **Server-side inference** — small app and retrainable model, at the cost of needing the detection server reachable and paying upload latency.
2. **Optimistic updates** — instant UI, at the cost of rollback code and a brief moment where the screen shows an unconfirmed value.
3. **Skipping malformed rows** — the khata stays usable with legacy data, at the cost of silently hiding a bad row (logged only).
4. **Interfaces with one implementation** — a test seam, at the cost of an extra file per repository.
5. **Hand-written models** — no codegen, at the cost of hand-maintained `==`/`copyWith`.
6. **Glass aesthetic** — premium feel, at the cost of careful contrast management and an opaque fallback path.
7. **Absolute due values** (inherited schema) — simple, at the cost of lost-update races between devices (see §6).
8. **On-device storage** (ADR-017) — no accounts, offline, private to the phone, at the cost of no backup or sync.

## 6. Technical Debt

Listed honestly, most important first.

1. **No backup without Supabase, no offline use with it** (ADR-017, ADR-019). Without Supabase the khata exists only on the phone. Fix: export/import of the Hive boxes (file share or the user's cloud drive). Existing Supabase data also has to be exported and imported by hand.
2. **Absolute due values.** `saveDue` stores an absolute amount. Harmless with one device; a ledger of signed entries would be needed before any sync is added.
3. **Bills aren't persisted.** No `sales` box exists; the receipt lives in memory. This is why the dashboard has no revenue metrics.
4. **Whole-box reads.** Customers and inventory are read in full. Fine for one shop's few hundred records.
5. **No data migration from Supabase.** ADR-017 starts with empty boxes.
6. **Platform configuration not reviewed.** Android/iOS manifests were not edited in this refactor. Things to verify on a device: cleartext HTTP to the LAN detection server (Android 9+ blocks it unless a network-security config allows it), camera permission strings, and the leftover `google-services.json` / application id `login.com.my_login_app`.
7. **No device-level verification.** The refactor was validated with `flutter analyze`, 84 tests, backend contract tests, headless renders of every main screen in both themes, and a debug APK build — not by running against the real Supabase project or on a phone. The camera screen has no automated test and wasn't rendered. The ADR-017 storage change was likewise verified with `flutter analyze` and 85 tests (including the real Hive repositories in a temp directory), not on a phone.
8. **Unmatched detections need a manual round-trip.** The checkout lists them, but there's no one-tap "add to inventory with this name and a price".
9. **Detection boxes are discarded.** The server returns them; drawing them would let the cashier see what was detected.
10. **One server process, model loaded at import.** Scans run one at a time (ADR-018); fine for one counter.

## 7. Security Considerations

| Finding | Severity | Action taken | Still required |
|---|---|---|---|
| Supabase URL + **anon key hard-coded** in `lib/main.dart` since the first commit | Medium | Supabase removed from the app entirely (ADR-017) | The key is still in git history and still works against the project. **Export any data you need, then delete the Supabase project or rotate its keys.** |
| Customer data (names, phone numbers, dues) stored on the phone | Low | Lives in the app's private storage; never leaves the device | Unencrypted Hive boxes: readable on a rooted phone or by anyone with the unlocked phone. An optional app lock / `HiveAesCipher` with a key in the platform keystore if that matters. |
| Firebase `google-services.json` with an API key committed; Firebase not used by Dart code | Low | None (removing it could break the Gradle build if the plugin is applied — not verified) | Restrict the key to the Android app in Google Cloud, or remove Firebase config and plugin entirely. |
| Flask `debug=True` bound to a LAN IP — **Werkzeug debugger = remote code execution** | High | Debugger removed with Flask (ADR-018) | — |
| `/predict` is unauthenticated | Medium | Upload cap (50 MB), max 20 images, per-image size cap (zip-bomb guard), non-image entries ignored | Add an API key or token check before exposing it beyond a trusted LAN. |
| Photos sent over plain HTTP | Low on a shop LAN | — | HTTPS (reverse proxy) for any non-LAN deployment. |
| `android/local.properties` committed (developer's local paths) | Info | Untracked + git-ignored | — |
| Credentials handling in the app | — | Supabase Auth handles passwords; the app never stores or logs them (ADR-019). No secrets logged (all `print`s removed, `avoid_print` lint on) | — |
| SMS reminders | — | Opens the SMS app pre-filled; the shopkeeper sends it — no background sending, no SMS permission | — |

## 8. Performance Considerations

**Where the time goes, in order:**
1. **Detection round-trip** — upload of N photos + YOLOv8x inference on the server's hardware. Mitigated by `ResolutionPreset.medium` (the model resizes to 480 px anyway) and stored-not-deflated zip entries. Not measured end-to-end in this environment.
2. **Raster cost of blur** — every `BackdropFilter` re-samples its backdrop. Limited to floating chrome (nav bar, sheets, dialogs, scan controls).
3. **Camera preview** — a platform texture; released whenever the scan route is covered or the app is backgrounded.
4. **Image decoding** — thumbnails decoded at `cacheWidth: 192`.
5. **Hive reads** — each box is decoded whole on first read; a few hundred small JSON records cost milliseconds.

**What I would profile first:** a release/profile build on a low-end Android phone, DevTools performance overlay while scrolling the khata list under the blurred nav bar (raster thread), then the timeline while photos are being sent (UI isolate should stay idle while the zip is built in the background isolate), then the network panel for the upload size per photo.

**Rebuild control:** `ref.watch(provider.select(...))` for totals and counts; derived `khataSummaryProvider` recomputes only when the customer list changes; stateless leaf widgets (`CartLineTile`, `CustomerTile`) with `const` constructors throughout; lists are lazily built slivers.

## 9. Interview Questions & Answers

All answers refer to code in this repository.

### Architecture

**Why did you choose this architecture?**
The app has five features that each talk to a backend and share two data sets (customers, inventory). I wanted one place per feature, one owner per piece of state, and a seam to test without Supabase. So: feature folders; inside each, domain models, a repository interface, Riverpod controllers and widgets. I stopped there — no use-case classes, no data-source layer — because those would have been pass-throughs.

**Why feature-based instead of MVC or layer-first?**
A billing change touches `Cart`, `CartController` and `CheckoutScreen`; in a feature layout that's one folder. Layer-first would spread it across `models/`, `controllers/`, `screens/`. I still separate concerns *inside* each feature.

**Why not full Clean Architecture?**
I kept its useful part — UI doesn't know about Supabase, domain models don't know about Flutter widgets — and skipped the ceremony. A `RecordPaymentUseCase` would contain one line calling the controller's logic. The rules (payment ≤ due, unique names) live in controllers, which are tested.

**Where does business logic live?**
Pure rules in domain classes (`Cart` arithmetic, `KhataSummary`, `InventoryItem.priceOptions`), stateful rules in controllers (`recordPayment` validation, duplicate checks, optimistic updates), and nothing in widgets beyond form validation.

**Why isn't API logic inside widgets?**
Because the old code did that and it meant: parsing duplicated three times, errors swallowed, and no way to test a screen without a live backend. Now widgets call `ref.read(customersControllerProvider.notifier).recordPayment(...)` and render `AsyncValue`s.

**How does data flow through the app?**
Widget → controller method → repository → Hive/detection API; the result updates the controller's state; every widget `watch`ing that provider (or a derived one) rebuilds. See the payment sequence diagram in the README.

**How would you scale this architecture?**
Add an offline layer inside repositories (local DB as source of truth + outbox), move to Riverpod codegen once providers multiply, split features into packages if teams own them, and add an integration-test target per feature.

### State Management

**Why Riverpod?**
Shared, cached async state with DI. Three screens read the customer list; with one keep-alive `AsyncNotifier` they share one fetch, and a bill charged in checkout updates the dashboard instantly because `khataSummaryProvider` is derived from the same list.

**Local UI state vs application state?**
If another screen needs it or it must survive navigation → provider. If it only matters while this widget is visible → `setState` (search text, filter chips, password visibility, form fields). Derived values → computed providers. Native resources (`CameraController`) → widget `State`.

**How does `AsyncNotifier` work here?**
`build()` returns a `Future<List<Customer>>`; Riverpod exposes it as `AsyncValue` (loading → data/error). Methods like `recordPayment` assign `state = AsyncData(...)` for optimistic updates. Setting `state = AsyncLoading()` in `refresh()` keeps the previous data inside the loading state — I checked Riverpod's `asyncTransition` source to confirm — which is how pull-to-refresh avoids flashing a skeleton.

**How do you represent loading / error / success?**
`AsyncValue` for reads, rendered by `AsyncValueSliver` (skeleton, error with retry, empty, data). Mutations throw `AppException`s to the caller, which shows a snackbar or inline message.

**How do you prevent unnecessary rebuilds?**
`select`: the khata header watches only `totalOutstanding`; the checkout total bar watches only `subtotal` and `unitCount`; the dashboard metric grid watches a record of inventory counts, so editing an item's description doesn't rebuild it. Plus immutable models with `==`, `const` widgets and lazily built lists.

**How do providers depend on each other?**
`customersControllerProvider` watches `currentUserProvider` (refetch on account switch) and `customerRepositoryProvider`; `khataSummaryProvider` watches the controller; `CheckoutController` reads the cart and calls `CustomersController.addToKhata`; `ScanController` reads `detectionRepositoryProvider` and `inventoryControllerProvider.future`.

**What happens if two screens request the same data?**
They `watch` the same keep-alive provider; the first triggers `build()`, the second gets the cached value. A unit test asserts one fetch.

**How would you handle caching?**
Today: in-memory, session-long (keep-alive providers), invalidated on user change and pull-to-refresh. Next: persist to a local DB and serve stale-while-revalidate.

### Backend

**Why the repository pattern?**
It's the test seam and the error-translation boundary. Interfaces have one implementation each, which is fine — their job is testability, not swapping vendors.

**How does Flutter communicate with the detection server?**
`HttpDetectionRepository` POSTs `multipart/form-data` with a single `images` field containing a zip of photos to `/predict`; FastAPI returns `{"detections": {class: count}, "boxes": [...]}`. The contract is pinned by tests on both sides.

**Why on-device storage? Which responsibilities belong where?**
Supabase holds accounts and each account's khata and inventory (ADR-019). Without it, Hive keeps one shop's data on its own phone (ADR-017). The FastAPI server exists only because inference needs Python and a GPU/CPU-heavy model. Flutter owns UI, validation, cart arithmetic and matching detections to the shop's own inventory.

**Why isn't everything handled by Flutter?**
YOLOv8x doesn't fit on a budget phone, and keeping the model server-side means retraining doesn't need an app release.

**How would you handle API failures?**
Already handled: SDK errors → `AppException` with a user-safe message and `isRetryable`; first-load failures show an error state with retry; refresh failures keep stale data and show a snackbar; writes roll back. Detection failures keep the captured photos so the cashier can retry.

**How would authentication work end-to-end?**
Supabase Auth with email and password (ADR-019). The SDK stores and refreshes the session, and every table request carries its token, which Row Level Security checks. The detection server doesn't check it yet; that would be the next step before exposing it publicly.

**How would you scale the backend?**
Postgres: owner-scoped queries with indexes, pagination, a ledger table instead of absolute dues. Detection: put uvicorn behind HTTPS, batch images into one `model.predict` call, put inference on a GPU instance or a queue, and consider a smaller model (YOLOv8s/m) if accuracy holds.

### Computer Vision

**How does YOLOv8 fit into billing? Where does inference happen?**
On the FastAPI server. Photos → zip → `/predict` → per-class counts → `Cart.fromDetections` matches normalised class names to inventory → the cashier reviews → charge.

**What happens between capture and billing?** See ADR-011's interview answer.

**What are the latency bottlenecks? How would you reduce them?**
Upload (mitigated: 720×480 capture, no deflate), inference on YOLOv8x (biggest cost — options: smaller model, GPU, batch the images in one `predict` call, half precision), and sequential per-image processing on the server. On the client, zip encoding is already off the UI isolate.

**How do you handle incorrect detections?**
By design, detection is a suggestion: unmatched labels are listed, quantities and pack sizes are editable, lines can be removed, items can be added manually, and charging needs confirmation. Server-side, `conf=0.20` favours recall — a missed item is worse than a false one the cashier can delete.

**How would you retrain the model?**
The notebooks show the pipeline: clean labels (drop classes with < 100 instances, remap ids), then `yolo train` from `yolov8x.pt`. To improve: log the cashier's corrections (removed lines = false positives, manually added items = misses) together with the photos, label them, add to the dataset, retrain, and A/B the new weights behind `BILLORA_MODEL_PATH`.

### UI

**Why a glassmorphism-inspired design?**
To give a hackathon app a premium, modern identity — but with rules: glass for chrome and content cards, solid for primary actions, colour for meaning (coral owed, emerald settled, violet scanning).

**What are the accessibility problems with translucent UI? How did you maintain readability?**
Contrast depends on what's behind. The background is static gradients, content fills are mostly opaque, blurred chrome uses a stronger fill, high-contrast mode makes everything opaque, and a test asserts AA contrast for every text colour in both themes — which caught a real dark-mode failure.

### Performance

**What operations are expensive? How would you profile?** See §8.

**What would you change if users increased 100×?**
Backup first, since a lost phone loses the khata. If users want multiple devices: a sync backend with per-shop isolation and a ledger of due changes. Then a production WSGI server + GPU inference behind a queue for detection, and offline support so the app tolerates backend slowness.

### Testing

**What did you test and why?** See ADR-015: money arithmetic, legacy parsing, controller async behaviour, the end-to-end billing flow, the detection API contract on both sides, key widgets and contrast.

**How would you test async state?**
`ProviderContainer` with overridden repositories; read `.future` to await the first load; hold a fake's `Completer` to observe `AsyncLoading`; start a mutation without awaiting to assert the optimistic value, then await it to assert rollback.

### Scaling

**What breaks first at 100,000 users?**
Not the data layer (small per-account lists, indexed by owner) — the single-process detection server doing YOLOv8x on CPU, shared by every phone that scans.

**How would you redesign the backend?**
Tables with `owner_id` + RLS; a `khata_entries` ledger (customer, signed amount, bill id, created_at) with dues as a view; a `sales` table; a Postgres function for charging a bill atomically; detection as a separately scaled service with authenticated requests.

**How would you handle offline functionality?**
A local database as the UI's source of truth, an outbox of *deltas* (not absolute dues) replayed on reconnect, and the ledger model above so concurrent offline edits merge by addition instead of conflicting. Detection would need on-device inference for common items or a queued "scan later".

## 10. Future Architectural Improvements

1. **Ledger + sales tables** — removes absolute dues (a prerequisite for sync), enables revenue metrics and receipts history (Technical Debt #2, #3).
2. **Backup and restore** — export/import of the Hive boxes (Technical Debt #1).
3. **Optional sync** — only if shops need several devices: a backend behind the existing repository interfaces, with an outbox of deltas; no UI changes needed thanks to ADR-003.
4. **Detection UX** — draw returned boxes; one-tap "add unmatched label to inventory"; log corrections for retraining.
5. **On-device detection** for a small set of fast-moving items, with server fallback.
6. **Integration tests** on device — covers the camera flow and real Hive storage on Android.
7. **Riverpod 3 + codegen** when the toolchain is upgraded and providers multiply.
8. **Localisation** (Hindi and regional languages) — the target users need it more than any visual polish.
