# Yasomi · Flutter desktop

Native Flutter desktop alternative to the lightweight Rust + Slint flagship. The same Rust engine runs in-process through generated Flutter Rust Bridge bindings. No local server or Yasomi account is needed.

## Features

- AMOLED black/purple provider home, categories, pins, hiding and ordering, dedicated provider pages and clearly labeled external-browser modes.
- Progressive Hybrid Search with three provider workers, independent page retries, named provider presets, cancellation and stale-result protection. Presets show how many providers are available in the current view.
- Lazy responsive masonry, grouped sections, provider tabs and side-by-side sections. Native exact-duplicate grouping preserves creator/license/source information; balanced and local-relevance orders are explicit choices.
- Zoom/pan viewer, previous/next navigation, fullscreen content, keyboard arrows/F/Escape, source/image URL copying and all duplicate-source attributions.
- Byte-limited native media fetching and bounded decoding. Grid animations stay static; the visible viewer has explicit GIF/WebP play/pause and respects reduced-motion/performance preferences.
- Local favorites, collection covers/rename/search, validated metadata backup/merge and optional private search history. Downloads have progress/cancel/retry/history, 1–4 bounded workers, safe filename templates and an absolute custom destination.
- Persisted theme/accent/provider settings, adjustable grid size, preference export/reset and native public thumbnail-cache budget, expiry and clear controls.
- Native metadata filters for dimensions, orientation/aspect, format/type, creator, reusable licenses and reported publication day. Unknown metadata cannot pass a constrained filter; original source credits remain attached even when an alternate source does not qualify as a card.
- Optional read-only Pinterest Account Manager with multiple accounts, external-browser authorization, boards/Pins pagination/filtering and token refresh through the separately deployed confidential service. Windows Credential Manager and Linux Secret Service hold secrets; private account content never enters public backups/cache.
- Accountless Pinterest search. On Windows it shows Pinterest's own page inside the app through WebView2 (`webview_windows`); Linux opens the default browser. Cookies are cleared when the page closes. Safe Search and blocked tags do not apply there.

Read the [shared provider matrix](https://github.com/Yasomi-Image-Search/Yasomi-Image-Search-Engine/blob/main/PROVIDERS.md) for real API availability and restrictions. Unknown content ratings are hidden by default. A provider card does not imply a native adapter. Public metadata bookmarks are independent of image download rights.

## Build

Use Flutter 3.50.0 / Dart 3.14 and rustup-managed Rust 1.99.1. Windows requires Visual Studio Desktop C++ tools; Linux requires Clang, CMake, Ninja, GTK3, pkg-config and D-Bus development libraries. The engine is pinned in rust/Cargo.toml and rust/Cargo.lock; sibling checkouts are optional for normal builds.

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
cargo test --locked --manifest-path rust/Cargo.toml
flutter run -d windows
flutter build windows --release
# On a Linux host:
flutter build linux --release
```

The complete Windows bundle is build/windows/x64/runner/Release/; Linux produces build/linux/x64/release/bundle/. Both include native libraries and data assets: distribute the whole bundle, never only the executable. Final packaging/publication belongs exclusively to the [Installer repository](https://github.com/Yasomi-Image-Search/Yasomi-Image-Search-Installer).

Native integration tests load the real Rust library:

```sh
flutter test integration_test/simple_test.dart -d windows
flutter test integration_test/live_performance_test.dart -d windows --dart-define=YASOMI_LIVE_TESTS=true
```

The second command is opt-in and performs live Openverse requests. Deterministic widget tests inject fixtures. See [verification evidence](docs/VERIFICATION.md) for actual results; test source alone is not proof of execution.

Regenerate bindings with flutter_rust_bridge_codegen generate using pinned generator 2.11.1 after modifying public Rust wrappers. A temporary Cargo patch to a sibling engine supports local development; remove it and regenerate the lockfile before publishing. Do not commit machine-specific paths. Vendored Cargokit retains its MIT notice and includes fixes for numeric rustup toolchains.

## Limits and privacy

This remains a development build. Pinterest requires an approved application and trusted HTTPS service deployment; live login is not claimed. Write scopes/actions, perceptual matching controls, image-byte clipboard export and provider-specific remote filters remain pending. Local metadata filters operate on fetched records. Fullscreen means the app content area; native window title-bar controls remain available. Search uses a fair moving window of 600 records and 4 MiB of encoded metadata across selected providers. Older records are released visibly; provider paging continues. Encoded media is capped at 12 MiB, intrinsic images at 32 megapixels, and viewer decode edges at 2048 pixels; animations above 120 frames, 4 megapixels per canvas, or 16 megapixels across all source frames remain static. No GPU/startup claims are made without measurements.

No telemetry, ads or plaintext credential fallback. Queries go directly to selected providers; source pages open the system browser. Public cache contents are memory-only. Backups contain public metadata and non-sensitive preferences, never credentials. Project code is GPL-3.0-or-later; artwork remains its creators' property. Flutter, Dart, FRB, Riverpod, Material UI and Cargokit retain their notices. Package licenses are available from Settings → Licenses.

Manual update discovery uses the Installer repository's pinned Ed25519 verifier on a worker. Settings offers stable/prerelease checks, release notes and the central Releases link. Without `--dart-define=YASOMI_UPDATE_PUBLIC_KEY=AUTHENTICATED_64_HEX_PUBLIC_KEY`, checking is explicitly unconfigured. No production trust anchor is provisioned. The client never executes or silently installs an update asset.

Search, download and media requests register bounded native jobs synchronously before dispatch. Cancel-before-start is covered by native regression tests; a cancellation arriving after atomic file publication retains the completed receipt. Offscreen disposal cancels queued or active fetches; four fetch slots and two decoder slots bound concurrent work. Codec-internal caching remains controlled by Flutter/Skia, so these limits are not a hard process-memory guarantee. Flutter desktop credentials use a separate `pinterest-flutter` OS-vault provider namespace from the Rust edition; Android uses its application Keystore namespace. Per-account refreshes are serialized, and disconnect invalidates in-flight results before credential writes/private data delivery.
Local search history is opt-in: Private search is enabled by default. Normal mode retains at most 100 bounded queries on this device; history can be filtered, copied for reuse, or cleared, and is excluded from backups. Settings exports only validated nonsensitive preferences; library/preference restoration applies the actual cache configuration. Reset preserves saved media, history and downloads. Image grid size changes column layout. Collections can choose a cover from their permitted saved media; cover identity follows rename and backup restoration.

Verification runs in GitHub Actions. Local builds, emulators and benchmarks were stopped at the user's request; historical local results in docs/VERIFICATION.md remain labeled evidence for their recorded revisions. Current changes must pass the remote workflow before release packaging.
Installed-bundle QA supports `--yasomi-smoke-test` (first Flutter frame, short bounded delay, clean exit) and `--benchmark-output=ABSOLUTE_JSON_PATH` (explicit live Openverse 20-result workflow). The benchmark writes its actual success/failure, provider/download errors and home/search/viewer captures; captures wait for decoded media. Process measurements and CPU/working-set sampling caveats are recorded by tools/benchmark.ps1. This opt-in workflow performs network requests and creates isolated temporary test data.

Filename templates support `{provider}`, `{id}`, `{title}`, `{date}` and `{ext}`. A unique job suffix and a supported raster extension are retained. The final UTF-8 filename stays within the native 180-byte limit; traversal, control characters and unknown placeholders are rejected. Changing worker count affects the next batch; adding jobs fills available slots in the active batch without exceeding its captured limit. An empty custom directory restores the OS Downloads/Yasomi default, with Documents fallback.

Public library snapshots share an 8 MiB complete-backup budget, including every retained source credit. Oversized or invalid additions and merges leave the existing library intact; collection covers must reference saved members. See [library safety](docs/LIBRARY_SAFETY.md).

Permitted still images can be copied with attribution through the native Windows/Linux clipboard. Provider/license gates, decode budgets, late-result cancellation and independent OS-reader checks are documented in [IMAGE_CLIPBOARD.md](docs/IMAGE_CLIPBOARD.md). Multi-image posts retain their selected source provenance through navigation, favorites, collections and downloads.
Local history supplies up to five bounded matching query suggestions when Private search is off. Typing does not send a request; choosing a suggestion submits that query. Collection names can be filtered without changing membership.

Media cards provide right-click and long-press menus using the existing source-aware viewer, favorite, collection, download and HTTPS URL actions. Restricted actions remain disabled. The viewer reads committed favorite membership after an action and displays library rejection feedback without an optimistic saved icon.

Viewer and menu downloads acknowledge actual queue insertion; rejected metadata, templates, destinations and full queues do not claim acceptance or evict prior history. Each admitted job retains its prepared directory. Full attribution is available in a bounded selectable-text dialog while the normal viewer remains compact. [Benchmark schema 2](docs/BENCHMARK_CONTRACT.md) separates encoded thumbnail bytes from decode/paint timings.
