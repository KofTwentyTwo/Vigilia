# Vigilia Cross-Platform 3D Rendering Contract

Canonical GPU data layout, shader material ID, ocean physics, and telemetry-mapping specification shared 1:1 between the **Windows Direct3D 11** (`windows/`) and **macOS Metal 3** (`macos/`) renderers.

Any change to part IDs, uniform channel packing, footprint primitive encoding, or telemetry normalization **must** be mirrored identically on both platforms and covered by unit tests in `windows/tests/Vigilia.Core.Tests/Metropolis3DTests.cs` and `macos/Tests/VigiliaCoreTests/VigiliaCoreTests.swift`.

---

## 1. Architectural Part Type IDs (`partType`)

Encoded in `MetropolisVertex.Meta.W` (Windows HLSL) and `CityVertex.uvAndTowerMeta.w` (macOS MSL):

| ID | Name | Architectural Element & Visual Mapping |
| --: | --- | --- |
| `0` | Glass Facade | Smoked curtain-wall glass with 3D parallax interior rooms. Lower/mid floors map `cpuLoad` (% lit + internal room activity); upper compute crown maps `gpuLoad` when `hasGpu` (`telA.y >= 0`). |
| `1` | Structural Trim / Roof | Anodized titanium spandrels, pilasters, parapets, and flat roof decks. |
| `2` | Spire Antenna | Rooftop aviation masts and lightning needles. |
| `3` | Accent Cove | Subtle recessed facade lighting coves and docking-port optical apertures. |
| `4` | Steel Lattice | Unlit structural truss skeleton reserved strictly for genuinely `offline` peers (`role >= 4.5`). |
| `5` | Mechanical Core | Anodized horizontal HVAC/mechanical louver bands. |
| `6` | Network Telecom Radomes | Rooftop dark mechanical telecom penthouse, slender steel broadcast mast, and matte fiberglass microwave radomes & cellular panels (emitted **only** when `netLinkGbps > 0` or live RX/TX traffic is non-zero). Matte weathered composite shading with pinpoint aviation-red tip beacon and tiny recessed TX/RX link micro-LEDs. |
| `7` | Memory Bank Annex | `+X` stepped smoked-glass architectural annex with vertical steel brise-soleil piers, mid-height mechanical floor, and rooftop chiller penthouse (emitted **only** when `ramTotalGb > 0`). Full PBR curtain-wall glass with floor-by-floor realistic interior room illumination driven by `ramLoad` and subtle internal rack flicker driven by `ramActivity`. |
| `8` | SSD / NVMe Vault Annexes | `-X` twin staggered smoked-glass data-vault podium towers with corner pilasters and rooftop chillers (emitted **only** when `ssdTotalGb > 0`). Full PBR curtain-wall glazing with realistic interior vault illumination up to `ssdUsedLoad` and subtle internal rack micro-activity driven by `ssdActivity`. |
| `9` | HDD Archive Rotunda | Rear `-Z` octagonal architectural concrete & smoked-glass ribbon-window drum tower(s) with non-coplanar floor-slab rings and recessed rooftop crown (emitted **only** when `hddTotalGb > 0`; twin rotundas at `hddTotalGb >= 8192` GiB). Full 3D parallax interior room mapping modulated by `hddUsedLoad` and `hddActivity`. |
| `10` | Seawall Marine Foundation | Two-tier battered weathered coastal granite / board-formed concrete marine seawall plinth (`Y = -3.4..+6.2` for towers, `Y = -3.4..+5.2` for annexes & satellites) with ashlar block joints, dark wet tidal belt, and terrace paving decks (zero glass windows). |

---

## 2. Hero Telemetry Uniform Channel Packing (`16` Fleet Slots)

Each renderer binds three `16 × float4` telemetry blocks indexed by `heroIdx = bldId - 1` (`0..15`):

| Block | Windows (`BuildingConstants`) | macOS (`buildingFragment`) | `x` | `y` | `z` | `w` |
| --- | --- | --- | --- | --- | --- | --- |
| **A** | `TelemetryA` (`float4[16]`) | `heroTelemetryA [[buffer(1)]]` | `cpuLoad` `[0, 1]` | `hasGpu ? gpuLoad : -1.0` | `ramLoad` `[0, 1]` | `ramActivity` `[0, 1]` |
| **B** | `TelemetryB` (`float4[16]`) | `heroTelemetryB [[buffer(2)]]` | `netRxActivity` `[0, 1]` | `netTxActivity` `[0, 1]` | `isStandby ? 1.0 : 0.0` | `smoothedHot` `[0, 1]` |
| **C** | `TelemetryC` (`float4[16]`) | `heroTelemetryC [[buffer(3)]]` | `ssdUsedLoad` `[0, 1]` | `ssdActivity` `[0, 1]` | `hddUsedLoad` `[0, 1]` | `hddActivity` `[0, 1]` |

- **No-GPU sentinel:** `TelemetryA[i].y < -0.5` indicates the machine has no GPU telemetry; the entire tower curtain wall renders CPU load instead of splitting into an upper GPU compute crown.
- **Explicit Standby flag:** `TelemetryB[i].z > 0.5` distinguishes `t3_linked_no_telemetry` standby towers from an online machine genuinely running at `0% CPU / 0% GPU`. Standby towers must render **100% pitch-black** — zero lit windows, zero lit lobbies, zero lit hardware annex interiors or status LEDs, and zero glowing accent coves or beacons.

---

## 3. Telemetry Normalization & Full-Fleet Ocean Load

- **Activity normalization (logarithmic, clamped to `[0, 1]`):**
  - `ramActivity = clamp(log2(1 + max(0, ramActivityMbps)) / 9.5, 0, 1)`
  - `netRxActivity = clamp(log2(1 + max(0, netRxMbps)) / 9.0, 0, 1)`
  - `netTxActivity = clamp(log2(1 + max(0, netTxMbps)) / 9.0, 0, 1)`
  - `ssdActivity = clamp(log2(1 + max(0, ssdIoMbps)) / 10.5, 0, 1)`
  - `hddActivity = clamp(log2(1 + max(0, hddIoMbps)) / 8.0, 0, 1)`
- **Aggregate fleet ocean sea-state load (`ComputeAggregateFleetLoad` / `computeAggregateFleetLoad`):**
  - Aggregates **all unique `online` machines** across `snapshot.localNode` and the entire `snapshot.peers` list (deduplicated case-insensitively by `id`, falling back to `label`), independent of visible tower slot limits.
  - Excludes `offline` and `t3_linked_no_telemetry` hosts.
  - Per-host load is `max(clamp(cpuPercent, 0, 100), clamp(gpuPercent ?? cpuPercent, 0, 100)) / 100`.
  - Combined sea target: `clamp(0.72 * meanLoad + 0.28 * peakLoad, 0, 1)` (fallback `0.08` when zero online machines exist; lifted to at least `0.94` when manual bottleneck spike `spikeAmp > 0.5`).

---

## 4. Monotonic Integrated Ocean & Fog Clocks (`OceanClocks`)

To guarantee phase-continuous wave and fog animation without velocity jumps or backwards phase-rewinding when smoothed fleet load changes, the CPU integrates three monotonic clocks every frame:

```text
oceanWaveClock += dt * lerp(0.55, 1.85, smoothedFleetLoad)
oceanSurfClock += dt * lerp(0.70, 2.25, smoothedFleetLoad)
oceanFogClock  += dt * lerp(0.65, 1.55, smoothedFleetLoad)
```

Packed into `float4 OceanClocks` / `simd_float4 oceanClocks`:

| Component | Meaning |
| --- | --- |
| `x` | `oceanWaveClock` — primary 6-wave trochoidal Gerstner wave & swell advection phase |
| `y` | `oceanSurfClock` — micro-capillary ripples, reflected wall rings, whitewater surf, and facade splash phase |
| `z` | `oceanFogClock` — low-altitude volumetric ground fog and sea-mist drift phase |
| `w` | Raw monotonic wall time in seconds (fixed-frequency beacons & ambient pulses) |

---

## 5. Ocean Building Footprint Primitives (`MaxBuildingFootprints = 64`)

Every active tower core, satellite pavilion, `+X` Memory wing, `-X` SSD vault, and `-Z` HDD archive silo emits an exact world-space waterline primitive into the `64 × float4` ocean footprint buffer:

| Primitive Kind | `x` | `y` | `z` | `w` | Signed Distance (`sdFootprint2D`) |
| --- | --- | --- | --- | --- | --- |
| **Axis-Aligned Box** (core, RAM wing, SSD pod, pavilion) | `centerX` | `centerZ` | `halfWidth` | `halfDepth >= 0` | Exact 2D box SDF around `(x, y)` with half-extents `(z, w)` |
| **Circular Silo** (single or twin HDD silos) | `centerX` | `centerZ` | `radius` | `-1.0` (sentinel) | `length(p - (x, y)) - z` |

- `FootprintNormal2D` computes the exact outward unit normal of the nearest footprint wall.
- The Gerstner wave solver outputs horizontal wave-crest propagation velocity `waveVelXZ`; `windward = saturate(dot(-normalize(waveVelXZ), wallNormal) * 0.5 + 0.5)` and `wallImpact = saturate(dot(-waveVelXZ, wallNormal) * 0.65 + 0.35)` drive directional windward wave run-up, crashing shoreline surf foam, and lower-wall splash height on both platforms.

---

## 6. Packed 48-Byte GPU Buffer Strides

| Structure | Windows (`Vigilia.Core`) | macOS (`VigiliaCore` / `ShaderTypes.h`) | Stride |
| --- | --- | --- | --: |
| Architecture vertex | `MetropolisVertex` | `CityVertex` / `CityVertexData` | `48` bytes |
| Conduit ribbon vertex | `HighwayRibbonVertex` | `HighwayRibbonVertex` / `HighwayRibbonVertexData` | `48` bytes |
| Packet instance | `PacketInstanceData` | `PacketInstance` / `PacketInstanceData` | `48` bytes |

---

## 7. Organic Satellite Parcel Lifecycle Uniforms (`7` Parcels)

Satellite workload pavilions occupy `7` fixed outer-ring water parcels (`parcelIdx = 0..6`), encoded in `bldId = 50 + parcelIdx` (`50..56`) so the vertex, fragment, and optical-conduit shaders animate emergence, subagent height gliding, salt weathering, upper-bay erosion, settling tilt, and ocean submersion on the GPU with zero mesh rebuilds:

| Block | Windows (`BuildingConstants` / `HighwayConstants`) | macOS (`SatelliteLifecycleUniforms`) | `x` | `y` | `z` | `w` |
| --- | --- | --- | --- | --- | --- | --- |
| **SatA** | `SatLifecycleA[8]` | `lifecycleA[8]` | `sinkOffsetY` (`<= 0`) | `heightScale` `[0.65, 1.85]` | `tiltX` (rad) | `tiltZ` (rad) |
| **SatB** | `SatLifecycleB[8]` | `lifecycleB[8]` | `powerLevel` `[0, 1]` | `decayFactor` `[0, 1]` | `surgeWake` `[0, 1]` | `baseHeight` |
| **SatAnchor** | `SatAnchor[8]` | `anchorAndLink[8]` | `anchorX` | `anchorZ` | `linkOpacity` `[0, 1]` | `0.0` (reserved) |
| **SatLink** | `SatLinkOpacity0`, `SatLinkOpacity1` | `anchorAndLink[i].z` | parcel `0` / `4` link opacity | parcel `1` / `5` link opacity | parcel `2` / `6` link opacity | parcel `3` / reserved |

- **Zero-stride conduit encoding:** Satellite optical conduit ribbons encode `laneType = baseLane + 10.0 * (parcelIdx + 1)` (`>= 9.5`) inside the existing 48-byte `HighwayRibbonVertex` without altering vertex stride. Both HLSL (`HighwayPixelSource`) and MSL (`highwayFragment`) extract `parcelIdx` and modulate ribbon alpha by `SatLinkOpacity[parcelIdx]` for smooth condensing mist arrival and evaporation.
