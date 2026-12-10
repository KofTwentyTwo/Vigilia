# ADR-0002: 3D Grand Mainframe Metropolis GPU Rendering Pipeline

- **Date:** 2026-12-09
- **Status:** Accepted

## Context

Early 2D HUD mockups felt too static and dashboard-like for a screen saver. Visual iteration converged on a full-bleed, continuously moving 3D cyberspace metropolis inspired by 1995 *Hackers* ("The Gibson") and monumental IBM Z / System 360 architecture (`docs/design/live/world-hd-v2-grand-metropolis.html` and `docs/design/art/north-star-*.jpg`).

## Decision

Both native screen savers (`/windows` via Direct3D 11 + Direct2D/DirectWrite through `Vortice.Windows`, and `/macos` via Metal 3 + CoreText) implement the same 5-pass real-time 3D GPU architecture:

1. **Planar Ground Reflection Pass:** Half-resolution mirrored render across `y = 0` for glossy wet-obsidian PCB canyon floor reflections.
2. **HDR 3D Metropolis Scene Pass:** Pitch-obsidian night sky dome + diagonal volumetric god-rays, wet PCB floor shader, single batched 3D city mesh (300+ micro-detailed background skyscrapers + 5 widely spaced hero citadels mapped dynamically to the local host and linked T3 peers, including an unlit 3D lattice tower for offline/no-telemetry peers), sweeping multi-lane elevated fiber-optic viaduct highways + parabolic inter-node data conduits, hardware-instanced moving data packets with visible deceleration/crimson congestion at bottlenecked nodes (>85% load), swirling crimson bottleneck shockwave rings, and Workstation holographic orbital rings. Zero lightning bolts.
3. **Dual-Stage Separable Gaussian HDR Bloom + ACES Filmic Tone Mapping:** Smooth cinematic glow without washed-out ambient light.
4. **Aligned 3D World-Space Telemetry Overlay:** Sub-pixel locked unboxed spire callouts, ethereal sky-mist T3 Code ops blocks, and a single bottom-left mission headline (supporting Night Watch dimming, Public/Redacted Mode, OLED pixel drift, and Daemon Reconnecting fallback).
5. **Shared Pure Scene Math:** Camera Catmull-Rom splines (`Flythrough`, `Grand Aerial`, `Canyon Dive`), city layout, Bezier conduits, and packet congestion physics live in pure unit-tested core modules (`Vigilia.Core` and `VigiliaCore`).

## Consequences

- Genuine 60 FPS cinematic 3D screen saver feel with zero dashboard chrome.
- Machine load, inter-node communications, bottlenecks, and live T3 Code work are expressed physically through architecture, traffic velocity, thermal shockwaves, and atmospheric world-space code.
