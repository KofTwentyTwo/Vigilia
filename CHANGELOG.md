# Changelog

All notable changes to **Vigilia** are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.7.0] - 2026-12-13

### Added
- **Cloud-Veiled Internet Moon & Skyward Optical Uplinks (Windows & macOS 1:1 Parity, Configurable in Settings):**
  - Added a luminous cloud-veiled **Internet Moon** (`(-52, 212, -560)`) with subtle lunar maria, Mie silver-lined cloud forward scattering, mirrored ocean moonlight reflection path, and sweeping skyward gossamer optical wisps & bidirectional data packets curving from active fleet tower crowns up into the moon (including standalone 1-node hosts).
  - Added an **Internet moon & uplinks** toggle (`ShowInternetMoon` / `showInternetMoon`, default `true`) in Windows 11 Fluent Settings (`SettingsForm`), macOS Options (`ConfigureSheetController`), interactive desktop monitor hotkey (`M`), and `--no-moon` capture CLI flag so users can enable or disable the moon and skyward wisps cleanly at any time.
- **Weathered Granite/Concrete Marine Seawall Foundations (`PartType 10`):**
  - Seated every fleet skyscraper, hardware annex, HDD rotunda, satellite pavilion, and offline steel lattice mast on two-tier battered weathered coastal granite / board-formed concrete marine foundations (`Y = -3.4..+6.2` for towers, `Y = -3.4..+5.2` for annexes and pavilions) so glass curtain walls never enter the ocean directly.
- **100% Generic 16-Node Multi-Cluster Layout & Hardware-Driven Architectural Styles:**
  - Expanded concentric harbor placement from 5/8 slots to **16 fleet tower slots** (`>= 46.9m` guaranteed spacing, zero overlaps), **16-slot GPU telemetry**, and **64-primitive ocean collision footprints**.
  - Added 6 hardware-attribute-driven architectural silhouettes (**Flagship Citadel**, **Compute Monolith**, **Crystalline Spire**, **Gateway Fortress**, **Storage Bastion**, and **Setback Curtain Tower**) selected dynamically from each machine's RAM, CPU cores, GPU VRAM, and storage capacity with FNV-1a tie-breaking.
  - Replaced hardcoded peer accent light and mist plume coordinates with dynamic per-frame spire/water accent lights (`AccentLightPrimary/Alert/Secondary`) and dynamic mist plumes anchored strictly to live fleet nodes (zero phantom lights on 1-node clusters), plus adaptive camera pullback framing (`1.0×..1.55×`) for large clusters.

### Changed
- **Photorealistic 3D Interior-Mapped Hardware Side Wings (Windows & macOS 1:1 Parity):**
  - Upgraded Memory (`PartType 7`), SSD (`PartType 8`), and HDD (`PartType 9`) annexes from 2D facade shading to full **3D parallax raycasted interior rooms** (`EvaluateInteriorRoom` / `evalInteriorRoom`) with face-aligned unstretched mullions, glass oil-canning normal curvature, recessed ceilings, desks/server racks, and warm/cool interior depth matching the main skyscrapers seamlessly.
- **Anchored Satellite Windows & Slow Cinematic Emergence/Decay:**
  - Passed building-local `LocalY` from vertex to fragment shaders so rising and sinking satellite pavilion windows stay rigidly locked to their floors instead of scrolling through the glass during motion, and slowed emergence (~16s) and decay (~45 min live / ~90s demo) for serene cinematic pacing.
- **Breaking Coastal Waves, Organic Spray & Seamless Infinite Ocean Horizon:**
  - Raised dramatic trochoidal Gerstner swells, directional windward surf run-up, frothy Gaussian spray collars, and lush moonlit coastal mist, while expanding the concentric ocean grid (`FloorHalfExtent = 1150m`, `DefaultFarPlane = 1400m`) and exact sky-horizon fog matching (`FloorFogHorizonBoost = 1.38`) to eliminate distant ocean-quad seams from high altitudes.

## [0.6.0] - 2026-12-12

### Added
- **Organic Satellite Building Lifecycle (Windows & macOS 1:1 Parity):**
  - Eliminated abrupt popping and slot-shuffling on smaller agent/workstream pavilions: each active `thread_id` (and `LOCAL LLM` service) now owns one of 7 fixed water parcels for life.
  - **Ocean Surge Emergence (~5s):** New pavilions rise smoothly out of the ocean and coastal mist with boosted whitewater wake, bottom-to-top interior floor power-up, condensing optical mist link, and fading callout.
  - **Smooth Subagent Scale Glide:** Active pavilions smoothly interpolate vertical GPU height scale when `activeSubagents` changes without rebuilding meshes.
  - **3-Stage Decay (~30 min live / ~45s Demo Mode) + Cold-Start T3 SQLite Hydration:** Completed workstreams power down in clusters (`DONE · 1M` callout dims and vanishes while the misty link evaporates), weather over time (salt-frosted matte glass, oxidized bronze-rust steel mullions, rare solitary flickering room, subtle upper-bay erosion), and finally settle into a subtle deterministic tilt (`1.6°–2.8°`) as they slowly sink back beneath the ocean waves. Resumed threads re-awaken in place; full-parcel evictions smoothly accelerate the oldest ruin's sink before rising the replacement.
  - Extended `vigilia-daemon` (`protocol/snapshot.v1.schema.json`, `CompletedTask.threadId`, `maxItems: 7`) so cold restarts hydrate recently completed T3 threads directly into the exact elapsed decay stage.
- **Camera Fly-Around Styles & Speed Controls (Including Apple TV Aerial Flyover):**
  - Added 6 persisted camera styles (**Cinematic Flythrough**, **Grand Aerial Orbit**, **Low Canyon Dive**, **Apple TV Aerial Drift** slow telephoto glide, **Apple TV Coastal Approach** sweeping ocean approach, and **Auto Showcase** seamlessly cross-blending all 5 styles every 45 seconds) plus continuous **Camera Speed** presets (`0.35×` Serene Apple TV to `2.0×` Dynamic) driven by a monotonic phase clock so changing speed never jumps.
  - Exposed both selectors in Windows 11 Fluent Settings (`SettingsForm`), macOS Options (`ConfigureSheetController`), and live desktop monitor shortcuts (`1–6` camera styles, `-`/`+` speed).
- **True 3D Depth-Occluded Building Labels:**
  - Added analytic ray-AABB 3D building occlusion (`CalloutOcclusionSolver`) so building labels remain attached to each tower (tracking emerging/sinking satellite heights) and smoothly fade out behind foreground skyscrapers instead of showing through buildings as the camera rotates.

### Changed
- **10× More Realistic Photorealistic Skyscrapers & Pitch-Black No-Telemetry Standby:**
  - Added deterministic per-pane curtain-wall glass **oil-canning normal variance** so night sky, clouds, and city horizon reflections warp authentically across individual glass panels.
  - Added unlit mechanical/HVAC louver bands every ~12 floors, crisp architectural spandrels, suite-clustered office lighting with natural contrast, subtle architectural rooftop crown up-lighting, and eliminated flat red/crimson facade paint wash on high-load/bottlenecked towers (expressing thermal load strictly through warm amber-tungsten interiors and crisp aviation beacons).
  - Enforced **pitch-black unlit facades** on any machine without telemetry (`t3_linked_no_telemetry` / standby) — zero lit windows, zero lit lobbies, zero hardware wing interior lights, and zero glowing bezels.
- **10× More Realistic Midnight Ocean & Beer-Lambert Coastal Fog:**
  - Upgraded the 6-wave Gerstner ocean to deep obsidian-navy midnight seawater with physically restrained backlit crest subsurface scattering, 4-octave wind-chop normals with distance roughness anti-aliasing, Cook-Torrance GGX moonlight specular glitter ribbons, vertically stretched broken skyline reflections, and fine dark-night lacy broken surf foam filaments (replacing over-bright solid cyan collars).
  - Replaced the milky bright sea-fog blanket with dark nocturnal Beer-Lambert coastal fog (`#060B12` slate-indigo) so foreground waves and skyline reflections stay deeply legible while drifting mist veils midground and horizon tower bases.

## [0.5.0] - 2026-12-12

### Added
- **Standalone Live Desktop Fleet Monitor App (Windows Start Menu & macOS Applications):**
  - **Windows:** Installed directly into **Start Menu → Vigilia** (plus optional Desktop shortcut) launching straight into **LIVE** fleet telemetry monitoring with a dark Windows 11 title bar, **`F11`** borderless fullscreen monitoring (without mouse-wake exit), and **`C` / `Ctrl+,`** live Settings dialog hotkeys.
  - **macOS:** Installed directly into **`~/Applications/Vigilia.app`** (and included inside the `.dmg`, cleaning up legacy `Vigilia Preview.app` / `VigiliaPreview.app` bundles), opening straight into **LIVE** fleet telemetry with a full macOS menu bar (**About Vigilia**, **Settings… `⌘,`**, **View** camera/theme/HUD/Demo shortcuts, and native Full Screen **`⌃⌘F`**).
- **Native Windows 11 Fluent Settings & About Dialog (`SettingsForm`, `AboutDialog`, `UpdateChecker`):**
  - Rebuilt the Windows screen saver configuration dialog with native Windows 11 DWM Mica backdrop, rounded window corners, automatic Light/Dark mode matching Windows system preferences, grouped rounded Settings cards, live theme palette color swatches, and custom Windows 11 pill toggle switches.
  - Added a dedicated Windows 11 **About Vigilia** dialog accessible from Settings featuring James Maes / KofTwentyTwo attribution, the running version, a live **Check for updates** check against Gitea Releases, and a scrollable Open-Source Libraries & Tools credits card.
- **KofTwentyTwo Standards Alignment (`v1.0`):**
  - Aligned repository configs and governance with `KofTwentyTwo/standards`: polyglot `.editorconfig`, `daemon/rustfmt.toml` (3-space Kingsrook formatting), `daemon/deny.toml`, `macos/.swift-format`, `macos/.swiftlint.yml`, `macos/Package.resolved`, `.gitleaks.toml`, `SECURITY.md`, `docs/security/assurance.json`, and `docs/security/best-practices.md`.

### Changed
- **Photorealistic Architectural Hardware Annexes & Rooftop Telecom Penthouses (Windows & macOS 1:1 Parity):**
  - Replaced neon CGI-style hardware add-ons with completely realistic skyscraper architecture matching the main smoked-glass curtain walls, anodized steel pilasters, recessed mechanical louver floors, and rooftop chiller penthouses.
  - Rebuilt the rooftop Network Comms Array (`PartType 6`) into a dark mechanical telecom penthouse, slender steel broadcast mast, and compact matte fiberglass microwave radome drums & cellular panels with tiny authentic aviation-red and link micro-LED strobes (zero glowing exterior slabs).
  - Rebuilt the `+X` Memory Bank Annex (`PartType 7`), `-X` SSD/NVMe Vault Annexes (`PartType 8`), and rear `-Z` HDD Archive Rotunda (`PartType 9`) with true PBR smoked-glass curtain walls, `fwidth`-antialiased mullions/spandrels, sky/cloud Fresnel reflections, and subtle realistic interior floor-by-floor server/office room illumination reflecting live utilization and activity.
- **Soft Volumetric Mist Halos & Ethereal Inter-Building Currents (Windows & macOS 1:1 Parity):**
  - Replaced sharp wireframe-like orbital rings and concentric shockwaves with wide, heavily feathered swirling cloud/mist halos driven by multi-octave FBM noise and low translucent opacity.
  - Widened inter-building connections (`2.4×`) and removed hard core laser lines so network conduits and data pulses flow across the skyline like drifting luminous mist currents and soft vaporous puffs.

## [0.4.0] - 2026-12-11

### Added
- **Load-Reactive 3D Gerstner Ocean & Crashing Building Surf (Windows & macOS 1:1 Parity):**
  - Replaced the flat plaza floor with a 160×160 non-uniform concentric ocean mesh (`51,200` triangles) driven by 6 directional trochoidal Gerstner waves, 3 scrolling micro-capillary ripple octaves, Schlick Fresnel broken skyscraper reflections, backlit turquoise subsurface wave-crest glow, and moonlight/hero-spire specular glints.
  - Added temporally smoothed **aggregate fleet load** (`ComputeAggregateFleetLoad` / `computeAggregateFleetLoad`) across **all unique online machines** in the full snapshot (independent of visible tower slot caps) to continuously drive the sea state via phase-continuous monotonic wave/surf/fog clocks from glassy calm nocturnal swells at idle to steep turbulent stormy seas with wind-whipped whitecaps when the fleet is heavily loaded (or during surge/spike).
  - Packed exact per-building and hardware-wing base footprints (up to 32 box and circular HDD silo SDF primitives) with analytic outward normals and directional Gerstner wave-velocity impact into the ocean and building shaders so waves physically surge higher on windward walls, radiate concentric reflected ripples, and break into frothy whitewater surf and wet facade splash/spray along submerged lower walls.
- **Dense Billowing Volumetric Ground Fog Blanket:**
  - Added multi-layered low-altitude ground fog blanketing the building bases (`Y = 2.2..30`) with turbulent scrolling height-fog dissolve, 28 premultiplied-alpha billowing sea-mist banks floating above the water, and a patchy swirling sea-fog veil so building bases dissolve mysteriously into mist while the churning ocean waves and crashing surf flow visibly underneath.
- **CPU/GPU Load-Driven Building Lights & Hardware Subsystem Architecture (Daemon, Windows & macOS 1:1 Parity):**
  - Extended `vigilia-daemon` (`protocol/snapshot.v1.schema.json`, `NodeTelemetry`) with unprivileged live non-loopback physical network RX/TX MB/s (excluding virtual/VPN/bridge adapters), inferred aggregate network link capability (Gbps), live RAM working-set churn (`ramActivityMbps`), and deduplicated split SSD/NVMe vs. spinning HDD capacity (GiB), fill percentage, and live I/O throughput (MB/s) without fabricating missing storage or network hardware.
  - Upgraded skyscraper curtain-wall window lighting so the exact percentage of lit rooms and live internal room/rack activity directly reflect each machine's CPU load (lower/mid floors) and GPU load (upper compute crown with tensor-core sweep animations when a GPU is present), with explicit idle vs. `t3_linked_no_telemetry` standby differentiation.
  - Attached four distinctive hardware-scaled architectural subsystems to every active fleet tower (built strictly when the host reports that hardware):
    - **Network Comms Array (rooftop crown):** phased-array transceiver dishes & waveguide fins scaled by link Gbps with separate upward cyan TX uplink and downward ice-white RX downlink signal waves.
    - **Memory Bank Wing (`+X` monolith):** stacked DIMM-blade fins scaled by total RAM with a bottom-to-top utilization bar-graph gauge shifting from sapphire-cyan to amber/crimson under memory pressure and live working-set activity pulses.
    - **SSD/NVMe Vault Pods (`-X` angular annex):** flash storage vaults scaled by SSD capacity with an emerald-teal fill gauge and rapid high-speed vertical I/O read/write strobe bursts.
    - **HDD Archive Silos (`-Z` octagonal towers):** heavy banded cylindrical platter silos built only on hosts with spinning HDDs (upgrading cleanly to twin silos at `>= 8192` GiB), featuring warm archival amber fill and rotating horizontal magnetic platter-spin & seek-head light bands.
- **Cross-Platform Rendering Contract & Hardening:**
  - Added [`protocol/rendering-contract.md`](protocol/rendering-contract.md) codifying part IDs `0..9`, telemetry uniform buffers, monotonic ocean clocks, 32-primitive footprint SDFs, and 48-byte GPU strides.
  - Decoupled peer polling into an independent bounded background task (`64 KiB` streaming response cap, sanitized remote metrics) so slow/unreachable peers never stall local SSE telemetry delivery.

## [0.3.0] - 2026-12-11

### Added
- **HUD Density Presets & Granular Visibility Controls (Windows & macOS 1:1 Parity):**
  - Added a 4-mode **HUD Density** selector to Windows Settings (`SettingsForm`) and macOS Options (`ConfigureSheetController`):
    - **Mission Control (Full Telemetry)** (`mission_control`, default): full roaming 4-band telemetry veil + floating hero spire callouts.
    - **Compact (Slim Telemetry)** (`compact`): streamlined ~44% × 38% overlay (Mission Digest, Fleet Telemetry, up to 2 Active Agents, up to 6 Live Ops rows) + hero spire callouts.
    - **Cinematic (Spire Callouts Only)** (`cinematic`): hides the roaming telemetry veil while keeping 3D floating hero spire callouts.
    - **Pure 3D (No HUD)** (`pure_3d`): pure uncluttered 3D Mainframe Metropolis with zero telemetry HUD.
  - Added independent **Show Building Callouts** (default `true`) and **Show FPS / HDR (EDR) Counter** (default `false`, per-display top-right) toggles across both platforms.
  - Added interactive **`H`** hotkey in Windowed / `Vigilia Preview.app` mode to cycle HUD density presets live with updated hotkey legend indicator.
- **macOS 120 Hz ProMotion Unlock:** `VigiliaScreenSaverView` and `Vigilia Preview.app` now run at the display's native refresh rate (`screen.maximumFramesPerSecond`, up to 120 Hz ProMotion) when **Native Refresh (VSync)** is selected.

### Changed
- **1:1 Cross-Platform HUD Layout & Typography Polish:**
  - Standardized canonical roaming overlay band order across Windows and macOS (`Mission Digest → Fleet Telemetry Strip → Active Agents → Live Ops Stream`) and removed the macOS-only upper-sky code columns.
  - Standardized the daemon disconnected status banner on both platforms to a centered top amber `"DAEMON LINK LOST — RECONNECTING"` indicator (suppressed in `Pure 3D` and Demo Mode).
  - Lifted contrast on secondary typography (fleet memory readout, ops stream timestamps, active agent model tails, and preview hotkey legend) while keeping the glassless feathered dark veil.
  - Added soft feathered drop-scrims behind floating Hero Spire Callouts for crisp legibility over bright HDR skyline highlights without hard card borders.
  - Replaced abrupt callout hiding (Windows) and vertical hoisting (macOS) with smooth ~0.25s per-slot ease-in/out opacity fades whenever a callout crosses the roaming overlay exclusion zone or collides with a sibling spire.
  - Renamed the `"60 FPS"` frame-rate option to **`"Native Refresh (VSync)"`** alongside **`"30 FPS Eco"`** while preserving full backwards compatibility with stored settings.

## [0.2.2] - 2026-12-11

### Fixed
- **Silky 165+ FPS / 120 Hz Sub-Pixel Text & Building Label Motion (Windows & macOS):**
  - Replaced fullscreen 2 Hz baked HUD compositing with a 2-layer GPU HUD Sprite architecture (`HudSpriteVS`/`HudSpritePS` in Direct3D 11 and `hudSpriteVertex`/`hudSpriteFragment` in Metal 3).
  - Pre-rasterizes text content (roaming telemetry overlay + feathered scrim, hero spire callout strips, white anti-aliased diamond glyph, sky code columns on macOS, FPS badge, hotkey legend, and status banners) into cached premultiplied atlases at ~2.2 Hz, then projects and renders every moving sprite, analytically anti-aliased leader line, and diamond anchor **every single frame** at continuous floating-point sub-pixel coordinates with hardware bilinear filtering (removing all `MathF.Round` / `.rounded()` pixel-snapping jumps).
  - Eliminated fullscreen HUD texture reads in `CompositePS`, preserving **>1,800 FPS (`0.54 ms/frame`)** at `2560×1440` on Windows and **>2,000 FPS** pipelined on Apple Silicon.
- **Exact DirectWrite Typography Alignment (Windows):** Switched cached Direct2D width measurement to exact `IDWriteTextLayout` metrics with `WordWrapping.NoWrap`, fixing callout shadow alignment and preventing active-agent model tags from wrapping vertically across rows.

### Documentation
- Updated `docs/RELEASING.md` macOS signing configuration for James Maes's paid Individual Apple Developer team (`UC9R3P8ZUU`, `james@kof22.com`).

## [0.2.1] - 2026-12-11

### Added
- **Authenticode-Signed Windows Releases (Azure Artifact Signing):** Every tagged Windows release now signs `vigilia-daemon.exe`, `Vigilia.exe`, `Vigilia.scr`, `Vigilia.dll`, `Vigilia.Core.dll`, and `Vigilia-0.2.1-Windows-Setup.exe` via KofTwentyTwo's `kof22signing/releases` PublicTrust certificate (`CN=James Maes, O=James Maes, L=Chester, S=il, C=US`) with RFC3161 SHA-256 timestamping and strict `signtool verify /pa /all` verification before publication.

## [0.2.0] - 2026-12-11

### Added
- **Live FPS Counter:** Both Windows (`Direct3D 11 + Direct2D`) and macOS (`Metal 3 + CoreText`) screen savers now display a live smoothed FPS readout in the roaming status overlay, plus `--benchmark` CLI modes for repeatable GPU/HUD frame-time profiling.
- **Automated Gitea CI/CD & SemVer Release Pipeline:** Added strict Semantic Versioning validation (`scripts/Verify-Version.ps1`), native Gitea Actions self-hosted Windows/macOS CI + release publishing (`.gitea/workflows/build.yaml`), and built-in code-signing support for Windows Azure Artifact Signing and macOS Developer ID + Notarization (`docs/RELEASING.md`).

### Changed
- **25×+ GPU, CPU & HUD Performance Overhaul (Windows & macOS):**
  - Replaced per-pixel procedural FBM/noise loops across sky, building, floor, highway, and FX shaders with hardware bilinear sampling from a pre-baked `256×256` RGBA8 tileable noise texture.
  - Reordered world rendering for hardware Early-Z sky dome rejection, moved planar reflections to quarter-resolution alternating frames, switched bloom to 5-pass hardware-bilinear Gaussian blur, and enabled Apple Silicon native FP16 (`half3`/`half4`) shading on macOS.
  - Moved the Windows Direct2D HUD to a cached offscreen texture composited in the single final shader pass with pre-baked feathered scrim bitmaps and `O(1)` monospace width measurement, driven by dedicated per-monitor background render threads.
  - Achieved **25.4× faster** `2560×1440` (`0.42 ms/frame`) and **28.4× faster** `3840×2160` (`0.47 ms/frame`) rendering on Windows, and **`0.44 ms/frame`** pipelined rendering on Apple Silicon macOS.
- **100% macOS Visual Parity with Windows:** Upgraded macOS Metal 3 shaders to match Windows photorealistic smoked-glass curtain walls, 3D parallax interior rooms, anodized mechanical louvers, and dramatic camera framing.

### Fixed
- **Headless Windows Telemetry Service:** Configured `vigilia-daemon.exe` as a native Windows GUI-subsystem background service (`windows_subsystem = "windows"`) so zero console window ever appears on desktop sign-in or installation.
- **macOS `.pkg` Bundle Relocation Bug:** Added explicit non-relocatable component plist (`BundleIsRelocatable = false`) and legacy `VigiliaPreview.app` cleanup in `scripts/package-macos.sh` so upgrades always land cleanly in `~/Library/Screen Savers/Vigilia.saver` and `~/Applications/Vigilia Preview.app`.
- **Cross-Platform CI Build Determinism:** Declared `win-x64` RuntimeIdentifiers for locked NuGet restores, restored before `dotnet format`, simplified Swift 6 cubic Bezier sub-expressions for Xcode 16/Swift 6.0 compatibility, and set executable permissions on macOS shell scripts.

## [0.1.0] - 2026-12-10

### Added
- Initial public release of **Vigilia** for Windows (`Vigilia-0.1.0-Windows-Setup.exe`) and macOS (`Vigilia-0.1.0-macOS.pkg`, `Vigilia-0.1.0-macOS.dmg`).
- Unprivileged local Rust telemetry daemon (`127.0.0.1:19773` + optional authenticated Tailscale fleet pairing, zero AI tokens).
- Unified multi-monitor HDR 3D Mainframe Metropolis screen saver with OLED-safe roaming status overlay and Redacted Mode.
