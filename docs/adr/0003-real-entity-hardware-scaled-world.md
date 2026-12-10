# ADR-0003: Real-Entity Hardware-Scaled Skyline, Gossamer Links, and Zero-Flicker PBR

- **Date:** 2026-12-09
- **Status:** Accepted (supersedes decorative filler and solid viaduct portions of ADR-0002)

## Context

Visual testing of the initial 3D metropolis (ADR-0002) surfaced four UX and rendering issues on live fleet displays:

1. **Visual noise vs. truth:** 250+ decorative background skyscrapers and solid elevated viaduct highways obscured which buildings represented real machines or active agent workloads.
2. **Flat machine scale:** Every peer building shared a fixed slot height regardless of whether it represented a 16 GB laptop or a 256 GB / 48-core / 30 GB VRAM workstation.
3. **Sub-pixel shader flicker:** Perspective interpolation drift on discrete building IDs (`bldId`) combined with float `frac()` hashing and unbounded GGX specular spikes caused window panels to shimmer and bloom into bright orbs.
4. **Abrupt thermal pop-in:** Binary `>= 85%` bottleneck gating caused crimson shockwave rings to snap on and off around oscillating nodes.

## Decision

1. **Strictly real-entity architecture (zero visual filler):** Every 3D building in the scene is dynamically generated from live `VigiliaSnapshot` entities — the local host, discovered fleet peers (`online` / `t3_linked_no_telemetry` smoked-glass towers, `offline` open steel lattice), active T3 Code threads/workstreams (sleek lower pavilions), and the local LLM digest service when active.
2. **Hardware-resource building scaling:** `vigilia-daemon` collects `cpuCores`, `ramTotalGb`, and `gpuVramGb` (via `sysinfo`, `nvidia-smi`, and `ioreg` unified memory estimation) and transmits them in `NodeTelemetry` and `PeerTelemetry`. Both `Vigilia.Core` and `VigiliaCore` compute logarithmic `(heightScale, footprintScale)` factors so every fleet building's height, footprint, spires, rings, and connection anchor points reflect real machine capacity (with a compact neutral scale when telemetry is unavailable).
3. **Transparent gossamer inter-entity links:** All solid viaduct decks, pylons, and multi-lane highway tracks are removed. Active entities connect exclusively via whisper-delicate, semi-transparent, crossed parabolic energy arcs with restrained drifting translucent data motes.
4. **Zero-flicker PBR and smooth thermal envelopes:**
   - Building metadata is passed flat (`nointerpolation` in HLSL, `[[flat]]` in MSL) and interior rooms use bit-exact 32-bit integer hashing (`HashUint`/`HashInt`), roughness floors (`>= 0.16`), clamped HDR outputs, and NaN/Inf-guarded bloom extraction.
   - Bottleneck shockwave rings ramp continuously over `78%..90%` load with asymmetric exponential smoothing (`rise = 0.85/s`, `decay = 0.42/s`) and cubic smoothstep alpha + radius easing.
5. **Resolution-independent 60% telemetry overlay:** The floating lower-left HUD (`Fleet Telemetry`, `Mission Digest`, `Active Agents`, and `Live Ops / Code Stream`) scales proportionally to viewport height, occupying ~60% of the lower-left canvas without heavy modal cards.

## Consequences

- Every visual element in the 3D scene carries real operational meaning.
- Both Windows Direct3D 11 and macOS Metal 3 render completely flicker-free, photorealistic smoked-glass towers with identical mathematical scaling and smoothing laws.
