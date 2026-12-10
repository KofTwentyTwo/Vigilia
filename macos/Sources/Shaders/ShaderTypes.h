#ifndef VIGILIA_SHADER_TYPES_H
#define VIGILIA_SHADER_TYPES_H

#include <simd/simd.h>

// Shared vertex layout matching `CityVertex` in MetropolisSceneMath.swift (48 bytes).
typedef struct {
   simd_float4 positionAndBldId;
   simd_float4 normalAndRole;
   simd_float4 uvAndTowerMeta;
} CityVertexData;

// Shared ribbon vertex layout matching `HighwayRibbonVertex` (48 bytes).
typedef struct {
   simd_float4 positionAndRouteU;
   simd_float4 uvAndLaneMeta;
   simd_float4 conduitFlags;
} HighwayRibbonVertexData;

// Shared per-instance packet layout matching `PacketInstance` (48 bytes).
typedef struct {
   simd_float4 positionAndLength;
   simd_float4 tangentAndWidth;
   simd_float4 colorAndBoost;
} PacketInstanceData;

// Shared FX unit quad vertex (16 bytes).
typedef struct {
   simd_float4 posAndUv;
} FXQuadVertexData;

// Per-frame world uniforms shared across sky, buildings, floor, highways, and packets.
typedef struct {
   simd_float4x4 viewProjection;
   simd_float4x4 invViewProjection;
   simd_float4 cameraPosAndTime;        // xyz = camPos, w = time
   simd_float4 flags;                   // x = mirrorY (+1/-1), y = spikeAmp, z = nightFactor, w = bottleneckLoad
   simd_float4 skyZenithAndPadding;     // xyz = skyZenith, w = luminanceScale
   simd_float4 skyHorizonAndPadding;    // xyz = skyHorizon
   simd_float4 fogColorAndPadding;      // xyz = fogColor
   simd_float4 metalBaseAndPadding;     // xyz = metalBase
   simd_float4 floorBaseAndPadding;     // xyz = floorBase
   simd_float4 primaryAndPadding;       // xyz = primary
   simd_float4 brightAndPadding;        // xyz = bright
   simd_float4 secondaryAndPadding;     // xyz = secondary
   simd_float4 amberAndPadding;         // xyz = amber
   simd_float4 crimsonAndPadding;       // xyz = crimson
   simd_float4 viewportAndDrift;        // xy = viewportPx, zw = oledDriftPx
} MetropolisFrameUniforms;

// Per-draw holographic FX uniform payload (shockwaves, orbital rings, god-rays, mist, beacon).
typedef struct {
   simd_float4x4 modelMatrix;
   simd_float4 colorAAndParam;          // xyz = colorA, w = fxParam
   simd_float4 colorBAndType;           // xyz = colorB, w = fxType (0..4)
} MetropolisFXUniforms;

// Separable Gaussian blur pass uniform payload.
typedef struct {
   simd_float2 texelDirection;
   simd_float2 padding;
} MetropolisBlurUniforms;

// Final ACES Filmic / EDR HDR composite uniform payload.
typedef struct {
   simd_float2 resolution;
   float time;
   float nightFactor;
   float luminanceScale;
   float edrHeadroom;       // <= 1.05 = SDR, > 1.05 = Extended Dynamic Range peak multiplier
   float isExtendedLinear;  // 1.0 when outputting linear extended-range Display P3 / sRGB FP16
   float padding2;
   simd_float4 virtualUvRect; // xy = virtual UV offset, zw = virtual UV scale (seamless multi-monitor vignette/CA)
} MetropolisCompositeUniforms;

// Overlay HUD compositing uniform payload (applies OLED pixel drift & linear EDR conversion cleanly).
typedef struct {
   simd_float2 uvShift;
   float opacity;
   float edrUiScale;        // <= 0.0 = sRGB passthrough; > 0.0 = linear HDR UI luminance scale
} MetropolisOverlayUniforms;

#endif /* VIGILIA_SHADER_TYPES_H */
