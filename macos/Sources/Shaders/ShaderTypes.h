#ifndef VIGILIA_SHADER_TYPES_H
#define VIGILIA_SHADER_TYPES_H

#include <simd/simd.h>

/**
 * Shared architectural city mesh vertex layout matching `CityVertex` in MetropolisSceneMath.swift (48 bytes).
 * - positionAndBldId: xyz = world-space position, w = building identifier (>= 499.0 for suspended viaducts).
 * - normalAndRole:    xyz = surface normal, w = architectural role index (0 = city tower, 1 = primary host,
 *                     2 = bottleneck peer, 3 = secondary peer, 4 = tertiary peer, 5 = offline lattice).
 * - uvAndTowerMeta:   xy = facade UV coordinates, z = total tower height, w = structural part type
 *                     (0 = curtain wall, 1 = pilaster/roof, 2 = antenna/spire, 3 = light cove/dock,
 *                      4 = lattice, 5 = anodized steel mechanical louvers, 6 = network comms array,
 *                      7 = memory bank wing, 8 = SSD vault pods, 9 = HDD archive silos, 10 = granite seawall foundation).
 */
typedef struct {
   simd_float4 positionAndBldId;
   simd_float4 normalAndRole;
   simd_float4 uvAndTowerMeta;
} CityVertexData;

/**
 * Shared optical highway ribbon vertex layout matching `HighwayRibbonVertex` (48 bytes).
 * - positionAndRouteU: xyz = world-space ribbon position, w = normalized route progress u in [0, 1].
 * - uvAndLaneMeta:     xy = ribbon UV (x = across width, y = arc length), z = lane type, w = congestion flag.
 * - conduitFlags:      x = conduit indicator (> 0.5 for tubular conduit), yzw = tube surface normal.
 */
typedef struct {
   simd_float4 positionAndRouteU;
   simd_float4 uvAndLaneMeta;
   simd_float4 conduitFlags;
} HighwayRibbonVertexData;

/**
 * Shared per-instance optical data packet layout matching `PacketInstance` (48 bytes).
 * - positionAndLength: xyz = world-space packet center, w = longitudinal packet length.
 * - tangentAndWidth:   xyz = unit travel tangent vector, w = billboard half-width.
 * - colorAndBoost:     rgb = linear emission tint, a = intensity multiplier boost.
 */
typedef struct {
   simd_float4 positionAndLength;
   simd_float4 tangentAndWidth;
   simd_float4 colorAndBoost;
} PacketInstanceData;

/**
 * Shared unit quad vertex for holographic FX billboards and planar effects (16 bytes).
 * - posAndUv: xy = local quad vertex position in [-1, 1], zw = normalized UV coordinates in [0, 1].
 */
typedef struct {
   simd_float4 posAndUv;
} FXQuadVertexData;

/**
 * Per-frame world uniforms shared across sky dome, buildings, plaza floor, optical highways, and packets.
 * - viewProjection:       combined camera view-projection matrix.
 * - invViewProjection:    inverse view-projection matrix used for sky ray reconstruction.
 * - cameraPosAndTime:     xyz = world-space camera position, w = elapsed animation time in seconds.
 * - flags:                x = mirror pass sign (+1 main, -1 reflection), y = telemetry spike amplitude,
 *                         z = night dimming factor, w = bottleneck peer load factor.
 * - skyZenithAndPadding:  xyz = sky zenith color, w = global luminance scale.
 * - skyHorizonAndPadding: xyz = sky horizon color, w = temporally smoothed aggregate fleet load [0..1] driving ocean sea state.
 * - fogColorAndPadding:   xyz = base aerial perspective fog color, w = unused padding.
 * - metalBaseAndPadding:  xyz = base anodized titanium metal tint, w = unused padding.
 * - floorBaseAndPadding:  xyz = base wet obsidian plaza albedo, w = unused padding.
 * - primaryAndPadding:    xyz = primary host accent color, w = unused padding.
 * - brightAndPadding:     xyz = bright cyan-white highlight color, w = unused padding.
 * - secondaryAndPadding:  xyz = secondary peer accent color, w = unused padding.
 * - amberAndPadding:      xyz = tertiary peer warm amber accent color, w = unused padding.
 * - crimsonAndPadding:    xyz = bottleneck peer thermal crimson accent color, w = unused padding.
 * - viewportAndDrift:     xy = viewport dimensions in pixels, zw = OLED anti-burn-in pixel drift offset.
 * - heroLoads0:           x = primary host load, y = bottleneck peer load, z = secondary peer load, w = tertiary peer load.
 * - heroLoads1:           x = offline lattice load, y = hot primary, z = hot bottleneck, w = hot secondary.
 * - heroBottleneckB:      x = hot tertiary, y = hot offline lattice, z = active building footprint count, w = reserved padding.
 * - oceanClocks:          x = monotonic waveClock, y = monotonic surfClock, z = monotonic fogClock, w = elapsed time.
 * - accentLightPrimary:   xyz = dynamic primary host accent light world pos, w = intensity [0..1].
 * - accentLightAlert:     xyz = dynamic hottest/bottlenecked tower accent light world pos, w = intensity [0..1].
 * - accentLightSecondary: xyz = dynamic secondary active peer accent light world pos, w = intensity [0..1].
 */
typedef struct {
   simd_float4x4 viewProjection;
   simd_float4x4 invViewProjection;
   simd_float4 cameraPosAndTime;
   simd_float4 flags;
   simd_float4 skyZenithAndPadding;
   simd_float4 skyHorizonAndPadding;
   simd_float4 fogColorAndPadding;
   simd_float4 metalBaseAndPadding;
   simd_float4 floorBaseAndPadding;
   simd_float4 primaryAndPadding;
   simd_float4 brightAndPadding;
   simd_float4 secondaryAndPadding;
   simd_float4 amberAndPadding;
   simd_float4 crimsonAndPadding;
   simd_float4 viewportAndDrift;
   simd_float4 heroLoads0;
   simd_float4 heroLoads1;
   simd_float4 heroBottleneckB;
   simd_float4 oceanClocks;
   simd_float4 accentLightPrimary;
   simd_float4 accentLightAlert;
   simd_float4 accentLightSecondary;
} MetropolisFrameUniforms;

/**
 * Per-draw holographic FX uniform payload (shockwaves, orbital halos, god-rays, mist plumes, aviation beacon).
 * - modelMatrix:    object-to-world transform matrix for the FX quad.
 * - colorAAndParam: xyz = primary effect tint, w = per-effect phase/intensity parameter.
 * - colorBAndType:  xyz = secondary highlight tint, w = integer effect type discriminator (0..4).
 */
typedef struct {
   simd_float4x4 modelMatrix;
   simd_float4 colorAAndParam;
   simd_float4 colorBAndType;
} MetropolisFXUniforms;

/**
 * Separable Gaussian blur pass uniform payload for dual-stage HDR bloom.
 * - texelDirection: UV-space step vector per blur tap (horizontal or vertical texel stride).
 * - padding:        16-byte alignment padding.
 */
typedef struct {
   simd_float2 texelDirection;
   simd_float2 padding;
} MetropolisBlurUniforms;

/**
 * Final ACES Filmic / EDR HDR composite uniform payload.
 * - resolution:       output render target resolution in pixels.
 * - time:             elapsed animation time in seconds.
 * - nightFactor:      ambient night dimming factor in [0, 1].
 * - luminanceScale:   global scene exposure multiplier.
 * - edrHeadroom:      display EDR headroom (<= 1.05 = SDR, > 1.05 = Extended Dynamic Range peak multiplier).
 * - isExtendedLinear: 1.0 when outputting linear extended-range Display P3 / sRGB FP16, 0.0 for SDR gamma.
 * - padding2:         alignment padding.
 * - virtualUvRect:    xy = virtual UV offset, zw = virtual UV scale for seamless multi-monitor vignette/CA.
 */
typedef struct {
   simd_float2 resolution;
   float time;
   float nightFactor;
   float luminanceScale;
   float edrHeadroom;
   float isExtendedLinear;
   float padding2;
   simd_float4 virtualUvRect;
} MetropolisCompositeUniforms;

/**
 * CoreText HUD overlay compositing uniform payload (applies OLED pixel drift and linear EDR conversion).
 * - uvShift:    normalized UV shift implementing subtle OLED pixel-drift protection.
 * - opacity:    master HUD alpha multiplier in [0, 1].
 * - edrUiScale: <= 0.0 for sRGB passthrough; > 0.0 for linear HDR UI luminance scale.
 */
typedef struct {
   simd_float2 uvShift;
   float opacity;
   float edrUiScale;
} MetropolisOverlayUniforms;

/**
 * Screen-space HUD sprite vertex for smooth 120 Hz ProMotion per-frame GPU rendering (32 bytes).
 * - posPx: continuous floating-point logical screen position in points (top-left origin).
 * - uv:    atlas texture UV in [0, 1] when uv.x >= 0.0, or negative sentinel for solid/AA vector geometry.
 * - color: straight sRGB RGBA tint or solid vector color.
 */
typedef struct {
   simd_float2 posPx;
   simd_float2 uv;
   simd_float4 color;
} MetropolisHudSpriteVertex;

/**
 * Uniforms for screen-space smooth GPU HUD sprite rendering in SDR or Apple EDR extended linear mode (16 bytes).
 * - viewportPoints: logical viewport width and height in points.
 * - edrUiScale:     <= 0.0 for sRGB SDR passthrough; > 0.0 for sRGB-to-linear Apple EDR luminance scale.
 * - opacity:        master HUD opacity multiplier in [0, 1].
 */
typedef struct {
   simd_float2 viewportPoints;
   float edrUiScale;
   float opacity;
} MetropolisHudSpriteUniforms;

/**
 * Per-frame organic satellite pavilion lifecycle uniforms (7 fixed water parcels + 1 spare slot = 8 slots, 384 bytes).
 * - lifecycleA[i]:    x = sinkOffsetY, y = heightScale, z = tiltX (radians), w = tiltZ (radians).
 * - lifecycleB[i]:    x = powerLevel [0..1], y = decayFactor [0..1], z = surgeWake [0..1], w = baseHeight.
 * - anchorAndLink[i]: x = anchorX, y = anchorZ, z = linkOpacity [0..1], w = reserved.
 */
typedef struct {
   simd_float4 lifecycleA[8];
   simd_float4 lifecycleB[8];
   simd_float4 anchorAndLink[8];
} SatelliteLifecycleUniforms;

#endif /* VIGILIA_SHADER_TYPES_H */
