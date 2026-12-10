#include <metal_stdlib>
#include "ShaderTypes.h"

using namespace metal;

// ---------------------------------------------------------------------------
// SHARED MATHEMATICAL, NOISE, PBR & ARCHITECTURAL CONSTANTS
// ---------------------------------------------------------------------------
constant float kPi = 3.14159265359f;
constant float kTwoPi = 6.28318530718f;
constant float kInvSqrt2 = 0.70710678f;
constant float kEpsilon = 1e-5f;
constant float kSmallEpsilon = 1e-4f;
constant float kSafeNdotVMin = 0.002f;
constant float kHermiteCubicCoeff = 3.0f;
constant float kUvClampMin = 0.002f;
constant float kUvClampMax = 0.998f;
constant float kBottleneckMax = 1.35f;
constant float kHdrSceneMax = 2.2f;
constant float kSrgbGamma = 2.2f;
constant float3 kRec709Luminance = float3(0.2126f, 0.7152f, 0.0722f);
constant float3 kDielectricF0 = float3(0.04f);

// Shared world-space landmark coordinates for local light spill, fog glow, and wet plaza pools
constant float3 kPrimaryHostLightPos = float3(0.0f, 26.0f, 0.0f);
constant float2 kBottleneckPeerPosXZ = float2(-72.0f, -18.0f);
constant float3 kBottleneckPeerLightPos = float3(-72.0f, 30.0f, -18.0f);
constant float2 kSecondaryPeerPosXZ = float2(70.0f, -14.0f);
constant float3 kSecondaryPeerLightPos = float3(70.0f, 22.0f, -14.0f);

// Architectural role thresholds matching CityVertexData.normalAndRole.w
constant float kRoleHeroMin = 0.5f;
constant float kRolePrimaryMax = 1.5f;
constant float kRoleBottleneckMin = 1.5f;
constant float kRoleBottleneckMax = 2.5f;
constant float kRoleSecondaryMin = 2.5f;
constant float kRoleSecondaryMax = 3.5f;
constant float kRoleTertiaryMin = 3.5f;
constant float kRoleTertiaryMax = 4.5f;

// Building part-type thresholds matching CityVertexData.uvAndTowerMeta.w
constant float kPartCurtainMax = 0.5f;
constant float kPartPilasterMin = 0.5f;
constant float kPartPilasterMax = 1.5f;
constant float kPartAntennaMin = 1.5f;
constant float kPartAntennaMax = 2.5f;
constant float kPartCoveMin = 2.5f;
constant float kPartCoveMax = 3.5f;
constant float kPartLatticeMin = 3.5f;

// Shared thermal bottleneck activation curve parameters
constant float kHeatSmoothMin = 0.12f;
constant float kHeatSmoothMax = 0.75f;
constant float kHeatSpikeWeight = 0.85f;

// Hash and fractal Brownian motion (FBM) procedural noise constants
constant float2 kHash21Scale = float2(123.34f, 456.21f);
constant float kHash21Offset = 45.32f;
constant float kHash12Scale = 0.1031f;
constant float kHash12Offset = 33.33f;
constant float kHash13Scale = 0.1031f;
constant float kHash13Offset = 31.32f;
constant float kFbmRotCos = 0.80f;
constant float kFbmRotSin = 0.60f;
constant int kFbmSkyOctaves = 5;
constant float kFbmSkyLacunarity = 2.04f;
constant int kFbm4Octaves = 4;
constant float kFbm4Lacunarity = 2.05f;
constant int kFbm3Octaves = 3;
constant float kFbm3Lacunarity = 2.03f;

// Cook-Torrance GGX PBR constants
constant float kSchlickDirectKScale = 0.125f;
constant float kDirectMinRoughness = 0.16f;
constant float kDirectSpecDenomFactor = 4.0f;
constant float kDirectSpecClamp = 1.6f;

// Analytical night-city IBL environment map constants
constant float kEnvSharpRoughScale = 1.15f;
constant float kEnvHorizExpRough = 2.2f;
constant float kEnvHorizExpSharp = 4.4f;
constant float kEnvHorizGain = 1.45f;
constant float kEnvCenterAzScale = 2.1f;
constant float kEnvWestAzOffset = 0.56f;
constant float kEnvWestAzScale = 3.1f;
constant float kEnvEastAzOffset = 0.52f;
constant float kEnvEastAzScale = 3.2f;
constant float kEnvCloudMinY = -0.04f;
constant float kEnvCloudProjBias = 0.24f;
constant float kEnvCloudUvScale = 1.35f;
constant float2 kEnvCloudDriftRate = float2(0.008f, -0.004f);
constant float kEnvCloudFbmFreq = 1.25f;
constant float kEnvCloudMaskLo = 0.30f;
constant float kEnvCloudMaskHi = 0.80f;
constant float kEnvCloudElevLo = -0.02f;
constant float kEnvCloudElevHi = 0.20f;
constant float kEnvCloudElevFade = 0.60f;
constant float kEnvCloudHorizGain = 1.55f;
constant float kEnvCloudPrimaryGain = 0.075f;
constant float kEnvCloudCrimsonGain = 0.11f;
constant float kEnvCloudSecondaryGain = 0.048f;
constant float kEnvCloudMixRough = 0.32f;
constant float kEnvCloudMixSharp = 0.88f;
constant float kEnvSkylineYOffset = 0.02f;
constant float kEnvSkylineWidthRough = 5.5f;
constant float kEnvSkylineWidthSharp = 16.0f;
constant float kEnvSkylineRippleBase = 0.55f;
constant float kEnvSkylineRippleAmp = 0.45f;
constant float2 kEnvSkylineNoiseFreq = float2(14.0f, 12.0f);
constant float kEnvCityHorizGain = 1.10f;
constant float3 kEnvCityWarmBokeh = float3(0.45f, 0.36f, 0.24f);
constant float kEnvCityWarmBokehGain = 0.14f;
constant float kEnvCityPrimaryGlowGain = 0.14f;
constant float kEnvCityPrimaryBaseGain = 0.045f;
constant float kEnvCityCrimsonGain = 0.24f;
constant float kEnvCitySecondaryGain = 0.085f;
constant float kEnvSkylineMixRough = 0.45f;
constant float kEnvSkylineMixSharp = 1.15f;
constant float kEnvLowerHemiMaxY = 0.05f;
constant float kEnvHwyBandAOffset = 0.13f;
constant float kEnvHwyBandAWidthRough = 7.0f;
constant float kEnvHwyBandAWidthSharp = 22.0f;
constant float kEnvHwyBandBOffset = 0.24f;
constant float kEnvHwyBandBWidthRough = 6.0f;
constant float kEnvHwyBandBWidthSharp = 18.0f;
constant float kEnvHwyStreakAzFreq = 16.0f;
constant float kEnvHwyStreakTimeSpeed = 0.4f;
constant float kEnvHwyBrightMix = 0.35f;
constant float kEnvHwyBandABase = 0.22f;
constant float kEnvHwyBandAStreak = 0.18f;
constant float kEnvHwyBandBGain = 0.14f;
constant float kEnvHwyCrimsonGain = 0.26f;
constant float kEnvDarkGroundFloorGain = 2.2f;
constant float kEnvDarkGroundZenithMix = 0.35f;
constant float kEnvGroundBlendLo = 0.02f;
constant float kEnvGroundBlendHi = 0.32f;
constant float3 kEnvMoonDirRaw = float3(0.32f, 0.68f, 0.66f);
constant float kEnvMoonExpRough = 6.0f;
constant float kEnvMoonExpSharp = 64.0f;
constant float kEnvMoonHorizGain = 2.4f;
constant float3 kEnvMoonCoolTint = float3(0.14f, 0.19f, 0.26f);
constant float kEnvMoonMixRough = 0.20f;
constant float kEnvMoonMixSharp = 0.65f;
constant float kEnvNightDimFactor = 0.26f;

// PCB micro-trace etched pattern constants
constant float kPcbOrthoProb = 0.38f;
constant float kPcbDiagPosProb = 0.69f;
constant float kPcbEdgeMin = 0.012f;
constant float kPcbEdgeAaScale = 0.75f;
constant float kPcbLineOuter = 0.028f;
constant float kPcbLineInner = 0.008f;
constant float kPcbPadOuter = 0.068f;
constant float kPcbPadInner = 0.036f;
constant float kPcbPadThreshold = 0.80f;

// 3D raycasted interior room mapping constants
constant float kRoomMinRayZ = 0.06f;
constant float kRoomFloorHashScale = 1.37f;
constant float kRoomSuiteCellScale = 0.30f;
constant float kRoomSuiteHashScale = 3.17f;
constant float kRoomRndHashScale = 0.73f;
constant float2 kRoomRnd2Offset = float2(17.3f, 9.1f);
constant float kRoomRnd2HashScale = 1.19f;
constant float kRoomDepthMin = 0.72f;
constant float kRoomDepthRange = 0.58f;
constant float kRoomDepthDecay = 0.78f;
constant float kRoomDetailFadeLo = 0.10f;
constant float kRoomDetailFadeHi = 0.38f;
constant float kRoomBlindDetailLo = 0.015f;
constant float kRoomBlindDetailHi = 0.085f;
constant float kRoomEdgeAaScale = 1.15f;
constant float kRoomEdgeAaMin = 0.015f;
constant float kRoomEdgeAaMax = 0.30f;
constant float kRoomHeroLitThreshold = 0.54f;
constant float kRoomCityLitThreshold = 0.62f;
constant float kRoomFloorLitProb = 0.40f;
constant float kRoomSuiteLitProb = 0.42f;
constant float kRoomSuiteThresholdBias = 0.14f;
constant float kRoomStrayLitProb = 0.84f;
constant float kRoomStrayFloorProb = 0.25f;
constant float3 kRoomWarmTungsten = float3(1.00f, 0.76f, 0.46f);
constant float3 kRoomNeutralLed = float3(0.95f, 0.89f, 0.79f);
constant float3 kRoomCoolArchLed = float3(0.76f, 0.87f, 0.99f);
constant float kRoomServerCoolMix = 0.34f;
constant float kRoomPaletteTungstenMax = 0.34f;
constant float kRoomPaletteNeutralMax = 0.68f;
constant float kRoomPaletteCoolMax = 0.88f;
constant float kRoomIntensityMin = 0.45f;
constant float kRoomIntensityMax = 1.05f;
constant float kPrimaryLobbyHeightDecay = 0.085f;
constant float kPrimaryLobbyLitLo = 0.18f;
constant float kPrimaryLobbyLitHi = 0.62f;
constant float kPrimaryTintBrightMix = 0.28f;
constant float kPrimaryTintBaseMix = 0.44f;
constant float kPrimaryTintLobbyMix = 0.32f;
constant float kPrimaryIntensityBase = 0.92f;
constant float kPrimaryIntensityLobby = 0.48f;
constant float kBottleneckCoreWidth = 2.6f;
constant float kBottleneckThrobAmp = 0.14f;
constant float kBottleneckThrobFreq = 3.4f;
constant float kBottleneckThrobHeightFreq = 0.16f;
constant float kBottleneckThrobSpike = 0.35f;
constant float3 kBottleneckEmberOrange = float3(1.0f, 0.30f, 0.06f);
constant float kBottleneckCoreMixScale = 0.55f;
constant float kBottleneckRndMixScale = 0.25f;
constant float kBottleneckTintBaseMix = 0.42f;
constant float kBottleneckTintCoreMix = 0.52f;
constant float kBottleneckStandbyLitScale = 0.82f;
constant float kBottleneckCoreLitLo = 0.28f;
constant float kBottleneckCoreLitHi = 0.42f;
constant float kBottleneckCoreFloorBase = 0.55f;
constant float kBottleneckCoreFloorAmp = 0.45f;
constant float kBottleneckStandbyIntensity = 0.76f;
constant float kBottleneckHotIntensityBase = 0.95f;
constant float kBottleneckHotIntensityCore = 0.85f;
constant float kLobbyHeightDecay = 0.10f;
constant float kSecondaryTintMix = 0.28f;
constant float kSecondaryLobbyBaseMix = 0.32f;
constant float kSecondaryLobbyZoneMix = 0.25f;
constant float kSecondaryIntensityBase = 0.86f;
constant float kSecondaryIntensityLobby = 0.32f;
constant float kTertiaryTintMix = 0.30f;
constant float kTertiaryLobbyBaseMix = 0.38f;
constant float kTertiaryLobbyZoneMix = 0.22f;
constant float kTertiaryIntensityBase = 0.88f;
constant float kTertiaryIntensityLobby = 0.30f;
constant float kCityLobbyHeightDecay = 0.26f;
constant float kCityLobbySeed = 4.7f;
constant float kCityLobbyProb = 0.35f;
constant float kCityLobbyLitScale = 0.72f;
constant float kCityLobbyTintMix = 0.65f;
constant float3 kRoomWallAlbedoCool = float3(0.14f, 0.15f, 0.17f);
constant float3 kRoomWallAlbedoWarm = float3(0.22f, 0.20f, 0.18f);
constant float3 kRoomUnlitAmbientBase = float3(0.014f, 0.018f, 0.024f);
constant float kRoomUnlitDepthBase = 0.45f;
constant float kRoomUnlitDepthAmp = 0.55f;
constant float kRoomCeilingTroughZFreq = 2.2f;
constant float kRoomTroughXLoOuter = 0.16f;
constant float kRoomTroughXLoInner = 0.28f;
constant float kRoomTroughXHiOuter = 0.84f;
constant float kRoomTroughXHiInner = 0.72f;
constant float kRoomTroughZLoOuter = 0.12f;
constant float kRoomTroughZLoInner = 0.24f;
constant float kRoomTroughZHiOuter = 0.88f;
constant float kRoomTroughZHiInner = 0.76f;
constant float kRoomCeilingFixtureFar = 0.32f;
constant float kRoomCeilingBaseGain = 0.24f;
constant float kRoomCeilingFixtureGain = 1.45f;
constant float kRoomCeilingUnlitScale = 0.8f;
constant float kRoomDeskXLoOuter = 0.24f;
constant float kRoomDeskXLoInner = 0.32f;
constant float kRoomDeskXHiOuter = 0.78f;
constant float kRoomDeskXHiInner = 0.70f;
constant float kRoomDeskZLoOuter = 0.20f;
constant float kRoomDeskZLoInner = 0.28f;
constant float kRoomDeskZHiOuter = 0.70f;
constant float kRoomDeskZHiInner = 0.62f;
constant float kRoomFloorBounceBase = 0.34f;
constant float kRoomFloorDeskShadow = 0.14f;
constant float kRoomFloorUnlitScale = 0.55f;
constant float kRoomFloorBounceGain = 1.75f;
constant float kRoomSideGradMin = 0.24f;
constant float kRoomSideGradMax = 0.88f;
constant float kRoomSideGradPow = 0.75f;
constant float kRoomSideSeamStrength = 0.16f;
constant float kRoomSideSeamLo = 0.90f;
constant float kRoomSideSeamHi = 0.99f;
constant float kRoomSideSeamFreq = 2.4f;
constant float kRoomSideUnlitScale = 0.75f;
constant float kRoomSideBounceGain = 1.95f;
constant float kRoomBackGradMin = 0.28f;
constant float kRoomBackGradMax = 0.92f;
constant float kRoomBackGradPow = 0.80f;
constant float kRoomBackRackCols = 3.0f;
constant float kRoomBackRackHashScale = 0.31f;
constant float kRoomBackRackColLoOuter = 0.06f;
constant float kRoomBackRackColLoInner = 0.16f;
constant float kRoomBackRackColHiOuter = 0.94f;
constant float kRoomBackRackColHiInner = 0.84f;
constant float kRoomBackRackHeightOuter = 0.82f;
constant float kRoomBackRackHeightInner = 0.70f;
constant float kRoomBackRackProb = 0.42f;
constant float kRoomBackRackDarken = 0.42f;
constant float kRoomBackBounceGain = 2.05f;
constant float kRoomAvgUnlitScale = 0.75f;
constant float kRoomAvgLitGain = 1.18f;
constant float kRoomBlindDropMin = 0.64f;
constant float kRoomBlindDropMax = 1.06f;
constant float2 kRoomBlindHashOffset = float2(3.7f, 11.2f);
constant float kRoomBlindEdgeScale = 1.25f;
constant float kRoomBlindEdgeMin = 0.012f;
constant float kRoomBlindEdgeMax = 0.18f;
constant float kRoomBlindAlphaEpsilon = 0.001f;
constant float kRoomBlindSlatBase = 0.84f;
constant float kRoomBlindSlatAmp = 0.16f;
constant float kRoomBlindSlatFreq = 34.0f;
constant float3 kRoomBlindUnlitCol = float3(0.020f, 0.024f, 0.030f);
constant float kRoomBlindLitScale = 0.22f;
constant float kRoomBlindThroughScale = 0.18f;
constant float kRoomBlindBlendWeight = 0.86f;
constant float kRoomTopShadowStart = 0.86f;
constant float kRoomTopShadowDarken = 0.64f;

// ACES Filmic tonemapping polynomial coefficients (Narkowicz fit)
constant float kAcesCoeffA = 2.51f;
constant float kAcesCoeffB = 0.03f;
constant float kAcesCoeffC = 2.43f;
constant float kAcesCoeffD = 0.59f;
constant float kAcesCoeffE = 0.14f;

// ---------------------------------------------------------------------------
// SHARED NOISE, PBR MICROFACET BRDF & ANALYTICAL NIGHT ENVIRONMENT HELPERS
// ---------------------------------------------------------------------------

/**
 * Computes a deterministic pseudo-random scalar in [0, 1) from a 2D coordinate.
 * - p: 2D lattice coordinate.
 * - Returns: pseudo-random float in [0, 1).
 */
inline float hash21(float2 p) {
   p = fract(p * kHash21Scale);
   p += dot(p, p + kHash21Offset);
   return fract(p.x * p.y);
}

/**
 * Computes a low-correlation pseudo-random scalar in [0, 1) from a 2D input using Dave Hoskins' hash.
 * - p: 2D seed coordinate.
 * - Returns: pseudo-random float in [0, 1).
 */
inline float hash12(float2 p) {
   float3 p3 = fract(float3(p.x, p.y, p.x) * kHash12Scale);
   p3 += dot(p3, p3.yzx + kHash12Offset);
   return fract((p3.x + p3.y) * p3.z);
}

/**
 * Computes a low-correlation pseudo-random scalar in [0, 1) from a 3D input.
 * - p3: 3D seed coordinate.
 * - Returns: pseudo-random float in [0, 1).
 */
inline float hash13(float3 p3) {
   p3 = fract(p3 * kHash13Scale);
   p3 += dot(p3, p3.zyx + kHash13Offset);
   return fract((p3.x + p3.y) * p3.z);
}

/**
 * Evaluates smooth C1-continuous 2D value noise using cubic Hermite interpolation.
 * - p: continuous 2D sampling coordinate.
 * - Returns: interpolated noise sample in [0, 1].
 */
inline float valueNoise(float2 p) {
   float2 i = floor(p);
   float2 f = fract(p);
   f = f * f * (kHermiteCubicCoeff - 2.0f * f);
   return mix(
      mix(hash21(i), hash21(i + float2(1.0f, 0.0f)), f.x),
      mix(hash21(i + float2(0.0f, 1.0f)), hash21(i + float2(1.0f, 1.0f)), f.x),
      f.y
   );
}

/**
 * Evaluates 5-octave rotated fractal Brownian motion tailored for high-altitude sky clouds.
 * - p: 2D cloud-plane UV coordinate.
 * - Returns: accumulated FBM cloud density in approximately [0, 1].
 */
inline float fbmSky(float2 p) {
   float v = 0.0f;
   float a = 0.5f;
   float2x2 rot = float2x2(kFbmRotCos, -kFbmRotSin, kFbmRotSin, kFbmRotCos);
   for (int i = 0; i < kFbmSkyOctaves; i++) {
      v += a * valueNoise(p);
      p = rot * p * kFbmSkyLacunarity;
      a *= 0.5f;
   }
   return v;
}

/**
 * Evaluates 4-octave axis-aligned fractal Brownian motion for swirling vortex and mist turbulence.
 * - p: 2D sampling coordinate.
 * - Returns: accumulated FBM sample in approximately [0, 1].
 */
inline float fbm4(float2 p) {
   float v = 0.0f;
   float a = 0.5f;
   for (int i = 0; i < kFbm4Octaves; i++) {
      v += a * valueNoise(p);
      p *= kFbm4Lacunarity;
      a *= 0.5f;
   }
   return v;
}

/**
 * Evaluates 3-octave rotated fractal Brownian motion for environment reflections and puddle masks.
 * - p: 2D sampling coordinate.
 * - Returns: accumulated FBM sample in approximately [0, 1].
 */
inline float fbm3(float2 p) {
   float v = 0.0f;
   float a = 0.5f;
   float2x2 rot = float2x2(kFbmRotCos, -kFbmRotSin, kFbmRotSin, kFbmRotCos);
   for (int i = 0; i < kFbm3Octaves; i++) {
      v += a * valueNoise(p);
      p = rot * p * kFbm3Lacunarity;
      a *= 0.5f;
   }
   return v;
}

/**
 * Safely normalizes a 3D vector, returning a caller-provided fallback if its length is near zero.
 * - v:        input 3D vector to normalize.
 * - fallback: unit fallback vector used when length(v) <= kEpsilon.
 * - Returns:  normalized vector or fallback.
 */
inline float3 safeNormalize(float3 v, float3 fallback) {
   float len = length(v);
   return len > kEpsilon ? (v / len) : fallback;
}

/**
 * Evaluates the Trowbridge-Reitz GGX microfacet normal distribution function (NDF).
 * - NdotH:     clamped cosine between surface normal and half-vector.
 * - roughness: perceptual surface roughness in (0, 1].
 * - Returns:   microfacet normal distribution value D.
 */
inline float distributionGGX(float NdotH, float roughness) {
   float a = roughness * roughness;
   float a2 = a * a;
   float denom = (NdotH * NdotH) * (a2 - 1.0f) + 1.0f;
   return a2 / max(kPi * denom * denom, kEpsilon);
}

/**
 * Evaluates the single-direction Schlick-GGX geometric shadowing/masking term for direct lighting.
 * - NdotX:     clamped cosine between surface normal and view or light vector.
 * - roughness: perceptual surface roughness in (0, 1].
 * - Returns:   geometry attenuation factor G1 in [0, 1].
 */
inline float geometrySchlickGGX(float NdotX, float roughness) {
   float r = roughness + 1.0f;
   float k = (r * r) * kSchlickDirectKScale;
   return NdotX / max(NdotX * (1.0f - k) + k, kEpsilon);
}

/**
 * Evaluates the separable Smith geometry term combining view masking and light shadowing.
 * - NdotV:     clamped cosine between surface normal and view vector.
 * - NdotL:     clamped cosine between surface normal and light vector.
 * - roughness: perceptual surface roughness in (0, 1].
 * - Returns:   combined geometry visibility term G in [0, 1].
 */
inline float geometrySmith(float NdotV, float NdotL, float roughness) {
   return geometrySchlickGGX(NdotV, roughness) * geometrySchlickGGX(NdotL, roughness);
}

/**
 * Evaluates Schlick's Fresnel reflectance approximation for direct microfacet lighting.
 * - cosTheta: cosine of the angle between half-vector and view vector.
 * - F0:       surface reflectance at normal incidence.
 * - Returns:  Fresnel reflectance RGB factor.
 */
inline float3 fresnelSchlick(float cosTheta, float3 F0) {
   float t = clamp(1.0f - cosTheta, 0.0f, 1.0f);
   float t2 = t * t;
   return F0 + (1.0f - F0) * (t2 * t2 * t);
}

/**
 * Evaluates roughness-attenuated Schlick Fresnel reflectance for split-sum IBL reflections.
 * - cosTheta:  cosine of the angle between surface normal and view vector.
 * - F0:        surface reflectance at normal incidence.
 * - roughness: perceptual surface roughness in [0, 1].
 * - Returns:   roughness-damped Fresnel reflectance RGB factor.
 */
inline float3 fresnelSchlickRoughness(float cosTheta, float3 F0, float roughness) {
   float t = clamp(1.0f - cosTheta, 0.0f, 1.0f);
   float t2 = t * t;
   float3 maxSpec = max(float3(1.0f - roughness), F0);
   return F0 + (maxSpec - F0) * (t2 * t2 * t);
}

/**
 * Guards HDR radiance values against NaN/Inf propagation and clamps to a safe upper bound.
 * - c:      input linear HDR RGB color.
 * - maxVal: maximum allowed channel radiance.
 * - Returns: finite clamped HDR RGB color in [0, maxVal].
 */
inline float3 sanitizeHdr(float3 c, float maxVal) {
   if (any(isnan(c)) || any(isinf(c))) {
      return float3(0.0f);
   }
   return clamp(c, float3(0.0f), float3(maxVal));
}

/**
 * Computes direct Cook-Torrance GGX specular plus energy-conserving Lambertian diffuse lighting.
 * - N:         unit surface shading normal.
 * - V:         unit view direction toward camera.
 * - L:         unit direction toward light source.
 * - radiance:  incoming light radiance RGB.
 * - albedo:    surface base color RGB.
 * - metallic:  metallicity factor in [0, 1].
 * - roughness: perceptual roughness in [0, 1].
 * - F0:        normal-incidence Fresnel reflectance.
 * - Returns:   reflected direct outgoing radiance RGB.
 */
inline float3 cookTorranceDirect(
   float3 N,
   float3 V,
   float3 L,
   float3 radiance,
   float3 albedo,
   float metallic,
   float roughness,
   float3 F0
) {
   float NdotL = max(dot(N, L), 0.0f);
   if (NdotL <= kSmallEpsilon) {
      return float3(0.0f);
   }
   float NdotV = max(dot(N, V), kSafeNdotVMin);
   float3 H = safeNormalize(V + L, N);
   float NdotH = max(dot(N, H), 0.0f);
   float HdotV = max(dot(H, V), 0.0f);

   float effRough = max(roughness, kDirectMinRoughness);
   float D = distributionGGX(NdotH, effRough);
   float G = geometrySmith(NdotV, NdotL, effRough);
   float3 F = fresnelSchlick(HdotV, F0);

   float3 specular = min((D * G * F) / max(kDirectSpecDenomFactor * NdotV * NdotL, kSmallEpsilon), float3(kDirectSpecClamp));
   float3 kD = (1.0f - F) * (1.0f - metallic);
   float3 diffuse = kD * albedo / kPi;
   return (diffuse + specular) * radiance * NdotL;
}

/**
 * Evaluates the analytical night-city IBL environment map for glass facades, titanium trim, and wet plaza.
 * Synthesizes storm clouds, skyline bokeh, reflected optical expressways, and moonlight rim highlights.
 * - R:         unit reflection direction vector.
 * - roughness: perceptual surface roughness controlling reflection sharpness.
 * - u:         per-frame scene uniforms.
 * - Returns:   incoming IBL environment radiance RGB.
 */
inline float3 sampleNightEnv(float3 R, float roughness, constant MetropolisFrameUniforms &u) {
   float time = u.cameraPosAndTime.w;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, kBottleneckMax);
   float sharp = clamp(1.0f - roughness * kEnvSharpRoughScale, 0.0f, 1.0f);

   float elev = clamp(R.y, 0.0f, 1.0f);
   float horiz = pow(max(1.0f - abs(R.y), 0.0f), mix(kEnvHorizExpRough, kEnvHorizExpSharp, sharp));
   float3 skyCol = mix(u.skyZenithAndPadding.xyz, u.skyHorizonAndPadding.xyz * kEnvHorizGain, horiz);

   float az = atan2(R.x, -R.z);
   float centerGlow = exp(-pow(az * kEnvCenterAzScale, 2.0f));
   float westGlow = exp(-pow((az + kEnvWestAzOffset) * kEnvWestAzScale, 2.0f)) * bottleneck;
   float eastGlow = exp(-pow((az - kEnvEastAzOffset) * kEnvEastAzScale, 2.0f));

   // Storm cloud deck reflection in upper hemisphere
   if (R.y > kEnvCloudMinY) {
      float2 cloudUv = R.xz / (max(R.y, 0.0f) + kEnvCloudProjBias) * kEnvCloudUvScale + time * kEnvCloudDriftRate;
      float c = fbm3(cloudUv * kEnvCloudFbmFreq);
      float cloudMask = smoothstep(kEnvCloudMaskLo, kEnvCloudMaskHi, c)
         * smoothstep(kEnvCloudElevLo, kEnvCloudElevHi, R.y)
         * (1.0f - elev * kEnvCloudElevFade);
      float3 cloudLight = u.skyHorizonAndPadding.xyz * kEnvCloudHorizGain
         + u.primaryAndPadding.xyz * (kEnvCloudPrimaryGain * centerGlow)
         + u.crimsonAndPadding.xyz * (kEnvCloudCrimsonGain * westGlow)
         + u.secondaryAndPadding.xyz * (kEnvCloudSecondaryGain * eastGlow);
      skyCol += cloudLight * cloudMask * mix(kEnvCloudMixRough, kEnvCloudMixSharp, sharp);
   }

   // Horizon city skyline bokeh band
   float skylineBand = exp(-pow((R.y + kEnvSkylineYOffset) * mix(kEnvSkylineWidthRough, kEnvSkylineWidthSharp, sharp), 2.0f));
   float skylineRipple = kEnvSkylineRippleBase + kEnvSkylineRippleAmp * valueNoise(float2(az, R.y) * kEnvSkylineNoiseFreq);
   float3 cityGlow = u.skyHorizonAndPadding.xyz * kEnvCityHorizGain
      + kEnvCityWarmBokeh * kEnvCityWarmBokehGain * skylineRipple
      + u.primaryAndPadding.xyz * (kEnvCityPrimaryGlowGain * centerGlow + kEnvCityPrimaryBaseGain)
      + u.crimsonAndPadding.xyz * (kEnvCityCrimsonGain * westGlow)
      + u.secondaryAndPadding.xyz * (kEnvCitySecondaryGain * eastGlow);
   skyCol += cityGlow * skylineBand * mix(kEnvSkylineMixRough, kEnvSkylineMixSharp, sharp);

   // Lower hemisphere reflected elevated fiber expressways and distant street glow
   if (R.y < kEnvLowerHemiMaxY) {
      float below = clamp(-R.y, 0.0f, 1.0f);
      float hwyBandA = exp(-pow((R.y + kEnvHwyBandAOffset) * mix(kEnvHwyBandAWidthRough, kEnvHwyBandAWidthSharp, sharp), 2.0f));
      float hwyBandB = exp(-pow((R.y + kEnvHwyBandBOffset) * mix(kEnvHwyBandBWidthRough, kEnvHwyBandBWidthSharp, sharp), 2.0f));
      float streak = 0.5f + 0.5f * sin(az * kEnvHwyStreakAzFreq + time * kEnvHwyStreakTimeSpeed);
      float3 hwyRefl = mix(u.primaryAndPadding.xyz, u.brightAndPadding.xyz, kEnvHwyBrightMix) * hwyBandA
            * (kEnvHwyBandABase + kEnvHwyBandAStreak * streak)
         + mix(u.amberAndPadding.xyz, u.secondaryAndPadding.xyz, 0.5f) * hwyBandB * kEnvHwyBandBGain
         + u.crimsonAndPadding.xyz * westGlow * hwyBandA * kEnvHwyCrimsonGain;
      float3 darkGround = mix(u.floorBaseAndPadding.xyz * kEnvDarkGroundFloorGain, u.skyZenithAndPadding.xyz, kEnvDarkGroundZenithMix);
      skyCol = mix(skyCol, darkGround, smoothstep(kEnvGroundBlendLo, kEnvGroundBlendHi, below)) + hwyRefl * sharp;
   }

   // Subtle cool moonlight upper-sky rim highlight
   float3 moonDir = normalize(kEnvMoonDirRaw);
   float moonGlint = pow(max(dot(R, moonDir), 0.0f), mix(kEnvMoonExpRough, kEnvMoonExpSharp, sharp));
   skyCol += (u.skyHorizonAndPadding.xyz * kEnvMoonHorizGain + kEnvMoonCoolTint)
      * moonGlint * mix(kEnvMoonMixRough, kEnvMoonMixSharp, sharp);

   return skyCol * (1.0f - night * kEnvNightDimFactor);
}

/**
 * Generates an antialiased procedural architectural PCB micro-trace mask etched into the wet obsidian plaza.
 * - p:       scaled 2D world-space floor coordinate.
 * - aaWidth: screen-space filter width derived from fwidth(p) to prevent distant aliasing.
 * - Returns: etched trace/via-pad mask intensity in [0, 1].
 */
inline float pcbMicroTrace(float2 p, float aaWidth) {
   float2 cell = floor(p);
   float2 f = fract(p) - 0.5f;
   float r = hash21(cell);
   float d = 1.0f;
   if (r < kPcbOrthoProb) {
      d = min(abs(f.x), abs(f.y));
   } else if (r < kPcbDiagPosProb) {
      d = abs(f.x + f.y) * kInvSqrt2;
   } else {
      d = abs(f.x - f.y) * kInvSqrt2;
   }
   float edge = max(kPcbEdgeMin, aaWidth * kPcbEdgeAaScale);
   float line = smoothstep(kPcbLineOuter + edge, kPcbLineInner, d);
   float pad = smoothstep(kPcbPadOuter + edge, kPcbPadInner, length(f)) * step(kPcbPadThreshold, r);
   return max(line, pad);
}

/**
 * Evaluates 3D parallax raycasted interior rooms behind every smoked curtain-wall glass pane.
 * Strictly fwidth-antialiased with zero per-pixel hash noise so distant facades never flicker.
 * - f:          normalized pane-local UV in [0, 1].
 * - cell:       integer window bay and floor indices.
 * - paneFw:     screen-space window grid derivative (fwidth) for band-limiting.
 * - bldId:      unique building identifier.
 * - role:       architectural role index (city tower, primary host, bottleneck/secondary/tertiary peer).
 * - hNorm:      normalized vertical height along the tower in [0, 1].
 * - wy:         absolute world-space elevation above the plaza.
 * - V:          unit view vector toward camera.
 * - N, T, B:    orthonormal facade surface normal, tangent, and bitangent.
 * - time:       elapsed animation time in seconds.
 * - spike:      telemetry spike amplitude.
 * - bottleneck: clamped bottleneck peer load factor.
 * - u:          per-frame scene uniforms.
 * - Returns:    interior emitted/bounced radiance RGB visible through the glass pane.
 */
inline float3 evalInteriorRoom(
   float2 f,
   float2 cell,
   float2 paneFw,
   float bldId,
   float role,
   float hNorm,
   float wy,
   float3 V,
   float3 N,
   float3 T,
   float3 B,
   float time,
   float spike,
   float bottleneck,
   constant MetropolisFrameUniforms &u
) {
   // Transform view ray going INTO the room into tangent-space room coordinates
   float3 rdWorld = -V;
   float3 rd = float3(
      dot(rdWorld, T),
      dot(rdWorld, B),
      max(dot(rdWorld, -N), kRoomMinRayZ)
   );

   // Coherent floor + suite + per-room occupancy (~25-35% lit overall with realistic clustering)
   float floorRnd = hash12(float2(cell.y, bldId * kRoomFloorHashScale));
   float suiteRnd = hash12(float2(floor(cell.x * kRoomSuiteCellScale), cell.y + bldId * kRoomSuiteHashScale));
   float roomRnd = hash13(float3(cell, bldId * kRoomRndHashScale));
   float roomRnd2 = hash13(float3(cell + kRoomRnd2Offset, bldId * kRoomRnd2HashScale));

   float roomDepth = kRoomDepthMin + kRoomDepthRange * roomRnd2;

   // Analytical 5-plane ray-box intersection inside unit cell x,y in [0,1], z in [0, roomDepth]
   float safeRx = abs(rd.x) < kSmallEpsilon ? (rd.x >= 0.0f ? kSmallEpsilon : -kSmallEpsilon) : rd.x;
   float safeRy = abs(rd.y) < kSmallEpsilon ? (rd.y >= 0.0f ? kSmallEpsilon : -kSmallEpsilon) : rd.y;

   float tX = (rd.x > 0.0f ? (1.0f - f.x) : -f.x) / safeRx;
   float tY = (rd.y > 0.0f ? (1.0f - f.y) : -f.y) / safeRy;
   float tZ = roomDepth / rd.z;

   float tHit = max(0.0f, min(min(tX, tY), tZ));
   float3 hitPos = clamp(float3(f.x, f.y, 0.0f) + rd * tHit, float3(0.0f, 0.0f, 0.0f), float3(1.0f, 1.0f, roomDepth));
   float depthAtten = exp(-hitPos.z * kRoomDepthDecay);

   // Band-limiting factors derived from screen-space window derivatives
   float maxPaneFw = max(paneFw.x, paneFw.y);
   float roomDetail = 1.0f - smoothstep(kRoomDetailFadeLo, kRoomDetailFadeHi, maxPaneFw);
   float blindDetail = 1.0f - smoothstep(kRoomBlindDetailLo, kRoomBlindDetailHi, paneFw.y);
   float edgeAA = clamp(maxPaneFw * kRoomEdgeAaScale, kRoomEdgeAaMin, kRoomEdgeAaMax);

   // Realistic ~26-34% lit occupancy with floor & suite clustering
   float baseLitThreshold = (role > kRoleHeroMin && role < kRoleTertiaryMax) ? kRoomHeroLitThreshold : kRoomCityLitThreshold;
   float suiteLit = step(kRoomFloorLitProb, floorRnd)
      * step(kRoomSuiteLitProb, suiteRnd)
      * step(baseLitThreshold - kRoomSuiteThresholdBias * suiteRnd, roomRnd);
   float strayOffice = step(kRoomStrayLitProb, roomRnd) * step(kRoomStrayFloorProb, floorRnd);
   float isLit = clamp(max(suiteLit, strayOffice), 0.0f, 1.0f);

   // Natural architectural night-office palette (warm tungsten + neutral white + cool architectural LED)
   float3 serverCool = mix(kRoomCoolArchLed, u.primaryAndPadding.xyz, kRoomServerCoolMix);

   float3 lightCol = kRoomWarmTungsten;
   if (roomRnd2 < kRoomPaletteTungstenMax) {
      lightCol = kRoomWarmTungsten;
   } else if (roomRnd2 < kRoomPaletteNeutralMax) {
      lightCol = kRoomNeutralLed;
   } else if (roomRnd2 < kRoomPaletteCoolMax) {
      lightCol = kRoomCoolArchLed;
   } else {
      lightCol = serverCool;
   }

   float roomIntensity = mix(kRoomIntensityMin, kRoomIntensityMax, roomRnd);

   // Hero architectural lighting accents by peer role (photorealistic interior mood, never flat neon blocks)
   if (role > kRoleHeroMin && role < kRolePrimaryMax) {
      // Primary Host flagship: grand illuminated lower glass atrium + modern cool/warm executive floors
      float lobbyZone = exp(-wy * kPrimaryLobbyHeightDecay);
      isLit = max(isLit, smoothstep(kPrimaryLobbyLitLo, kPrimaryLobbyLitHi, lobbyZone));
      lightCol = mix(
         lightCol,
         mix(kRoomCoolArchLed, u.brightAndPadding.xyz, kPrimaryTintBrightMix),
         kPrimaryTintBaseMix + kPrimaryTintLobbyMix * lobbyZone
      );
      roomIntensity *= (kPrimaryIntensityBase + kPrimaryIntensityLobby * lobbyZone);
   } else if (role > kRoleBottleneckMin && role < kRoleBottleneckMax) {
      // Bottleneck Peer: radiates molten thermal core ONLY when actively loaded/bottlenecked;
      // in calm standby (bottleneck ~ 0), stays a dark-glass architectural skyscraper.
      float activeHeat = smoothstep(kHeatSmoothMin, kHeatSmoothMax, bottleneck + spike * kHeatSpikeWeight);
      float coreBand = exp(-pow((hNorm - 0.5f) * kBottleneckCoreWidth, 2.0f));
      float throb = 1.0f + kBottleneckThrobAmp * sin(time * kBottleneckThrobFreq - wy * kBottleneckThrobHeightFreq)
         + spike * kBottleneckThrobSpike;
      float3 thermalCol = mix(
         u.crimsonAndPadding.xyz,
         kBottleneckEmberOrange,
         clamp(coreBand * kBottleneckCoreMixScale + roomRnd2 * kBottleneckRndMixScale, 0.0f, 1.0f)
      );
      lightCol = mix(lightCol, thermalCol, activeHeat * (kBottleneckTintBaseMix + kBottleneckTintCoreMix * coreBand));
      isLit = mix(
         isLit * kBottleneckStandbyLitScale,
         max(isLit, smoothstep(kBottleneckCoreLitLo, kBottleneckCoreLitHi, coreBand * (kBottleneckCoreFloorBase + kBottleneckCoreFloorAmp * floorRnd))),
         activeHeat
      );
      roomIntensity *= mix(kBottleneckStandbyIntensity, (kBottleneckHotIntensityBase + kBottleneckHotIntensityCore * coreBand) * throb, activeHeat);
   } else if (role > kRoleSecondaryMin && role < kRoleSecondaryMax) {
      // Secondary Peer: calm architectural emerald-slate technical suites
      float lobbyZone = exp(-wy * kLobbyHeightDecay);
      lightCol = mix(
         lightCol,
         mix(kRoomCoolArchLed, u.secondaryAndPadding.xyz, kSecondaryTintMix),
         kSecondaryLobbyBaseMix + kSecondaryLobbyZoneMix * lobbyZone
      );
      roomIntensity *= (kSecondaryIntensityBase + kSecondaryIntensityLobby * lobbyZone);
   } else if (role > kRoleTertiaryMin && role < kRoleTertiaryMax) {
      // Tertiary Peer: warm executive tungsten + architectural amber gateway atrium
      float lobbyZone = exp(-wy * kLobbyHeightDecay);
      lightCol = mix(
         lightCol,
         mix(kRoomWarmTungsten, u.amberAndPadding.xyz, kTertiaryTintMix),
         kTertiaryLobbyBaseMix + kTertiaryLobbyZoneMix * lobbyZone
      );
      roomIntensity *= (kTertiaryIntensityBase + kTertiaryIntensityLobby * lobbyZone);
   } else {
      // City towers: subtle ground-floor lobby warmth on taller towers
      float lobbyWarmth = exp(-wy * kCityLobbyHeightDecay) * step(kCityLobbyProb, hash12(float2(bldId, kCityLobbySeed)));
      isLit = max(isLit, lobbyWarmth * kCityLobbyLitScale);
      lightCol = mix(lightCol, kRoomWarmTungsten, lobbyWarmth * kCityLobbyTintMix);
   }

   // Shade the 5 hit interior room planes smoothly with zero high-frequency hash flicker
   float3 roomCol = float3(0.0f);
   float3 wallAlbedo = mix(kRoomWallAlbedoCool, kRoomWallAlbedoWarm, roomRnd);
   float3 unlitAmbient = kRoomUnlitAmbientBase * (kRoomUnlitDepthBase + kRoomUnlitDepthAmp * depthAtten);

   if (tY <= tX && tY <= tZ) {
      if (rd.y > 0.0f) {
         // CEILING: smooth recessed architectural linear LED light troughs
         float fx = fract(hitPos.x * 2.0f);
         float fz = fract(hitPos.z * kRoomCeilingTroughZFreq);
         float troughX = smoothstep(kRoomTroughXLoOuter - edgeAA, kRoomTroughXLoInner + edgeAA, fx)
            * smoothstep(kRoomTroughXHiOuter + edgeAA, kRoomTroughXHiInner - edgeAA, fx);
         float troughZ = smoothstep(kRoomTroughZLoOuter - edgeAA, kRoomTroughZLoInner + edgeAA, fz)
            * smoothstep(kRoomTroughZHiOuter + edgeAA, kRoomTroughZHiInner - edgeAA, fz);
         float fixture = mix(kRoomCeilingFixtureFar, troughX * troughZ, roomDetail);
         float ceilingBase = kRoomCeilingBaseGain * depthAtten;
         roomCol = mix(
            unlitAmbient * kRoomCeilingUnlitScale,
            lightCol * (ceilingBase + fixture * kRoomCeilingFixtureGain * depthAtten) * roomIntensity,
            isLit
         );
      } else {
         // FLOOR: dark slate/carpet catching soft overhead bounce + smooth desk silhouette
         float deskX = smoothstep(kRoomDeskXLoOuter, kRoomDeskXLoInner, hitPos.x)
            * smoothstep(kRoomDeskXHiOuter, kRoomDeskXHiInner, hitPos.x);
         float deskZ = smoothstep(kRoomDeskZLoOuter, kRoomDeskZLoInner, hitPos.z)
            * smoothstep(kRoomDeskZHiOuter, kRoomDeskZHiInner, hitPos.z);
         float deskMask = deskX * deskZ * roomDetail;
         float floorBounce = (kRoomFloorBounceBase - kRoomFloorDeskShadow * deskMask) * depthAtten;
         roomCol = mix(
            unlitAmbient * kRoomFloorUnlitScale,
            wallAlbedo * lightCol * floorBounce * kRoomFloorBounceGain * roomIntensity,
            isLit
         );
      }
   } else if (tX < tY && tX <= tZ) {
      // SIDE WALLS: smooth top-down light falloff from ceiling troffers + filtered wall panel seam
      float vGrad = mix(kRoomSideGradMin, kRoomSideGradMax, pow(clamp(hitPos.y, 0.0f, 1.0f), kRoomSideGradPow));
      float seam = 1.0f - kRoomSideSeamStrength * roomDetail
         * smoothstep(kRoomSideSeamLo, kRoomSideSeamHi, fract(hitPos.z * kRoomSideSeamFreq));
      roomCol = mix(
         unlitAmbient * kRoomSideUnlitScale,
         wallAlbedo * lightCol * vGrad * seam * kRoomSideBounceGain * depthAtten * roomIntensity,
         isLit
      );
   } else {
      // BACK WALL: smooth architectural partition / shelf silhouettes (zero per-pixel static dots)
      float vGrad = mix(kRoomBackGradMin, kRoomBackGradMax, pow(clamp(hitPos.y, 0.0f, 1.0f), kRoomBackGradPow));
      float colIdx = floor(hitPos.x * kRoomBackRackCols);
      float rackRnd = hash13(float3(cell, colIdx + bldId * kRoomBackRackHashScale));
      float colF = fract(hitPos.x * kRoomBackRackCols);
      float colMask = smoothstep(kRoomBackRackColLoOuter, kRoomBackRackColLoInner + edgeAA, colF)
         * smoothstep(kRoomBackRackColHiOuter, kRoomBackRackColHiInner - edgeAA, colF);
      float heightMask = smoothstep(kRoomBackRackHeightOuter + edgeAA, kRoomBackRackHeightInner - edgeAA, hitPos.y);
      float rackSilhouette = step(kRoomBackRackProb, rackRnd) * colMask * heightMask * roomDetail;
      float rackShade = mix(1.0f, kRoomBackRackDarken, rackSilhouette);

      float3 litWall = wallAlbedo * lightCol * vGrad * rackShade * kRoomBackBounceGain * depthAtten * roomIntensity;
      roomCol = mix(unlitAmbient * rackShade, litWall, isLit);
   }

   // Smoothly filter interior details into coherent average room radiance at long distance
   float3 avgRoomRadiance = mix(unlitAmbient * kRoomAvgUnlitScale, wallAlbedo * lightCol * kRoomAvgLitGain * roomIntensity, isLit);
   roomCol = mix(avgRoomRadiance, roomCol, roomDetail);

   // Smooth fwidth-antialiased top roller blinds / horizontal architectural louvers
   float blindDrop = mix(kRoomBlindDropMin, kRoomBlindDropMax, hash13(float3(cell + kRoomBlindHashOffset, bldId)));
   float blindEdge = clamp(paneFw.y * kRoomBlindEdgeScale, kRoomBlindEdgeMin, kRoomBlindEdgeMax);
   float blindMask = smoothstep(blindDrop - blindEdge, blindDrop + blindEdge, f.y);
   if (blindMask > kRoomBlindAlphaEpsilon) {
      float slat = kRoomBlindSlatBase + kRoomBlindSlatAmp * sin(f.y * kRoomBlindSlatFreq) * blindDetail;
      float3 blindCol = mix(kRoomBlindUnlitCol, lightCol * kRoomBlindLitScale * roomIntensity, isLit);
      roomCol = mix(roomCol, mix(roomCol * kRoomBlindThroughScale, blindCol * slat, kRoomBlindBlendWeight), blindMask);
   }

   // Subtle top-of-window slab shadow (spandrel overhang darkening top edge of pane)
   float topShadow = smoothstep(1.0f, kRoomTopShadowStart, f.y);
   roomCol *= mix(kRoomTopShadowDarken, 1.0f, topShadow);

   return roomCol;
}

/**
 * Applies the Narkowicz ACES Filmic tone-mapping curve mapping linear HDR radiance into [0, 1].
 * - x:       input linear HDR RGB radiance.
 * - Returns: tonemapped display-referred linear RGB in [0, 1].
 */
inline float3 acesFilmic(float3 x) {
   return clamp((x * (kAcesCoeffA * x + kAcesCoeffB)) / (x * (kAcesCoeffC * x + kAcesCoeffD) + kAcesCoeffE), 0.0f, 1.0f);
}

// ---------------------------------------------------------------------------
// 1. FULLSCREEN TRIANGLE & PITCH-OBSIDIAN NIGHT SKY DOME (ZERO LIGHTNING)
// ---------------------------------------------------------------------------
constant float kSkyFarPlaneZ = 0.9999f;
constant float kSkyHorizonPower = 3.2f;
constant float kSkyCloudProjBias = 0.22f;
constant float kSkyCloudUvScale = 1.45f;
constant float2 kSkyCloudDriftRate = float2(0.008f, -0.004f);
constant float kSkyCloudLayer1Freq = 1.15f;
constant float kSkyCloudLayer2Freq = 2.4f;
constant float2 kSkyCloudLayer2Drift = float2(0.012f, 0.0f);
constant float kSkyCloudMaskLo = 0.32f;
constant float kSkyCloudMaskHi = 0.82f;
constant float kSkyCloudWeight1 = 0.72f;
constant float kSkyCloudWeight2 = 0.35f;
constant float kSkyCloudElevHi = 0.22f;
constant float kSkyCloudElevFade = 0.65f;
constant float kSkyCenterAzScale = 2.4f;
constant float kSkyCenterElevDecay = 5.0f;
constant float kSkyWestAzOffset = 0.52f;
constant float kSkyWestAzScale = 3.8f;
constant float kSkyWestElevDecay = 6.5f;
constant float kSkyEastAzOffset = 0.50f;
constant float kSkyEastAzScale = 3.8f;
constant float kSkyEastElevDecay = 6.8f;
constant float kSkyCloudHorizGain = 1.35f;
constant float kSkyCloudPrimaryGain = 0.048f;
constant float kSkyCloudCrimsonGain = 0.055f;
constant float kSkyCloudSecondaryGain = 0.032f;
constant float kSkyCloudCompositeGain = 0.72f;
constant float kSkyMistElevDecay = 11.0f;
constant float kSkyMistHorizGain = 0.38f;
constant float kSkyMistPrimaryGain = 0.022f;
constant float kSkyMistCrimsonGain = 0.030f;
constant float kSkyNightDimFactor = 0.28f;

/**
 * Rasterizer output shared by fullscreen triangle passes (sky dome, HDR bloom, composite, HUD overlay).
 * - position: clip-space vertex position.
 * - uv:       normalized screen-space UV in [0, 1] across the viewport.
 */
struct FullscreenOut {
   float4 position [[position]];
   float2 uv;
};

/**
 * Generates an oversized single-triangle fullscreen quad placed at the far depth plane for sky rendering.
 * - vid:     vertex index in {0, 1, 2}.
 * - Returns: FullscreenOut with screen-space UVs and far-plane clip coordinates.
 */
vertex FullscreenOut skyVertex(uint vid [[vertex_id]]) {
   FullscreenOut out;
   float2 uv = float2(float((vid & 1u) * 2u), float((vid >> 1u) * 2u));
   out.uv = uv;
   out.position = float4(uv.x * 2.0f - 1.0f, 1.0f - uv.y * 2.0f, kSkyFarPlaneZ, 1.0f);
   return out;
}

/**
 * Renders the pitch-obsidian night sky dome with multi-layer storm clouds, directional city light pollution,
 * and low horizon mist band.
 * - in:      interpolated fullscreen triangle UV.
 * - u:       per-frame world uniforms containing inverse view-projection and palette colors.
 * - Returns: linear HDR sky radiance RGBA.
 */
fragment float4 skyFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]]
) {
   float2 ndc = float2(in.uv.x * 2.0f - 1.0f, 1.0f - in.uv.y * 2.0f);
   float4 nearH = u.invViewProjection * float4(ndc, 0.0f, 1.0f);
   float4 farH = u.invViewProjection * float4(ndc, 1.0f, 1.0f);
   float3 wNear = nearH.xyz / max(abs(nearH.w), kEpsilon);
   float3 wFar = farH.xyz / max(abs(farH.w), kEpsilon);
   float3 rd = safeNormalize(wFar - wNear, float3(0.0f, 0.0f, -1.0f));
   if (u.flags.x < 0.0f) {
      rd.y = abs(rd.y);
   }

   float time = u.cameraPosAndTime.w;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, kBottleneckMax);
   float elev = clamp(rd.y, 0.0f, 1.0f);
   float horiz = pow(1.0f - elev, kSkyHorizonPower);
   float3 col = mix(u.skyZenithAndPadding.xyz, u.skyHorizonAndPadding.xyz, horiz);

   float2 cloudUv = rd.xz / (rd.y + kSkyCloudProjBias) * kSkyCloudUvScale + time * kSkyCloudDriftRate;
   float c1 = fbmSky(cloudUv * kSkyCloudLayer1Freq);
   float c2 = fbmSky(cloudUv * kSkyCloudLayer2Freq - time * kSkyCloudLayer2Drift);
   float cloudMask = smoothstep(kSkyCloudMaskLo, kSkyCloudMaskHi, c1 * kSkyCloudWeight1 + c2 * kSkyCloudWeight2)
      * smoothstep(0.0f, kSkyCloudElevHi, elev)
      * (1.0f - elev * kSkyCloudElevFade);

   float az = atan2(rd.x, -rd.z);
   float centerGlow = exp(-pow(az * kSkyCenterAzScale, 2.0f)) * exp(-elev * kSkyCenterElevDecay);
   float westGlow = exp(-pow((az + kSkyWestAzOffset) * kSkyWestAzScale, 2.0f))
      * exp(-elev * kSkyWestElevDecay) * bottleneck;
   float eastGlow = exp(-pow((az - kSkyEastAzOffset) * kSkyEastAzScale, 2.0f))
      * exp(-elev * kSkyEastElevDecay);

   float3 cloudTint = u.skyHorizonAndPadding.xyz * kSkyCloudHorizGain
      + u.primaryAndPadding.xyz * (kSkyCloudPrimaryGain * centerGlow)
      + u.crimsonAndPadding.xyz * (kSkyCloudCrimsonGain * westGlow)
      + u.secondaryAndPadding.xyz * (kSkyCloudSecondaryGain * eastGlow);

   col += cloudTint * cloudMask * kSkyCloudCompositeGain;
   float mistBand = exp(-elev * kSkyMistElevDecay);
   col += (u.skyHorizonAndPadding.xyz * kSkyMistHorizGain
      + u.primaryAndPadding.xyz * kSkyMistPrimaryGain * centerGlow
      + u.crimsonAndPadding.xyz * kSkyMistCrimsonGain * westGlow) * mistBand;
   col *= (1.0f - night * kSkyNightDimFactor);

   return float4(col, 1.0f);
}

// ---------------------------------------------------------------------------
// 2. AAA PBR ARCHITECTURAL SKYSCRAPERS, 3D INTERIOR MAPPING & VIADUCT STEEL
// ---------------------------------------------------------------------------
constant float kViaductBldIdMin = 499.0f;
constant float kWallNormalYMax = 0.65f;
constant float kBldTintHashSeed = 7.13f;
constant float kTitaniumCoolMetalScale = 1.85f;
constant float3 kTitaniumCoolOffset = float3(0.028f, 0.032f, 0.038f);
constant float kTitaniumWarmMetalScale = 1.55f;
constant float3 kTitaniumWarmOffset = float3(0.044f, 0.038f, 0.034f);
constant float kDefaultMetalMetallic = 0.85f;
constant float kDefaultMetalRoughness = 0.30f;

// Suspended optical viaduct PBR constants
constant float kViaductDeckUnderNormalMax = -0.55f;
constant float kViaductDeckTopNormalMin = 0.55f;
constant float kViaductJointFreq = 0.14f;
constant float kViaductJointDetailLo = 0.12f;
constant float kViaductJointDetailHi = 0.42f;
constant float kViaductJointLineOuter = 0.035f;
constant float kViaductJointLineInner = 0.008f;
constant float kViaductBrushDetailLo = 0.06f;
constant float kViaductBrushDetailHi = 0.25f;
constant float kViaductBrushFreqY = 4.2f;
constant float kViaductBrushFreqX = 18.0f;
constant float3 kViaductTopAlbedo = float3(0.007f, 0.011f, 0.018f);
constant float kViaductTopMetallic = 0.14f;
constant float kViaductTopRoughness = 0.09f;
constant float kViaductTopJointAo = 0.22f;
constant float3 kViaductTopF0 = float3(0.055f);
constant float kViaductUnderAlbedoScale = 0.62f;
constant float kViaductUnderMetallic = 0.90f;
constant float kViaductUnderRoughness = 0.24f;
constant float kViaductUnderBaseAo = 0.72f;
constant float kViaductSideAlbedoScale = 1.12f;
constant float kViaductSideMetallic = 0.92f;
constant float kViaductSideRoughness = 0.22f;
constant float kViaductFrameJointAo = 0.24f;
constant float kViaductBrushNormalAmp = 0.035f;
constant float kViaductJointNormalAmp = 0.04f;

// Offline structural lattice PBR constants
constant float kLatticeGrainFadeLo = 0.08f;
constant float kLatticeGrainFadeHi = 0.32f;
constant float2 kLatticeGrainFreq = float2(14.0f, 2.5f);
constant float3 kLatticeBaseAlbedo = float3(0.042f, 0.048f, 0.056f);
constant float kLatticeMetalScale = 0.9f;
constant float kLatticeMetallic = 0.88f;
constant float kLatticeRoughness = 0.36f;
constant float kLatticeNormalPerturb = 0.05f;

// Curtain wall smoked glass, mullions, and spandrels PBR constants
constant float kCurtainHeroFloorFreq = 0.88f;
constant float kCurtainCityFloorFreqMin = 0.82f;
constant float kCurtainCityFloorFreqRange = 0.16f;
constant float kCurtainFloorHashSeed = 2.3f;
constant float kCurtainHeroBayFreq = 0.92f;
constant float kCurtainCityBayFreqMin = 0.76f;
constant float kCurtainCityBayFreqRange = 0.22f;
constant float kCurtainBayHashSeed = 5.1f;
constant float kCurtainGridDetailLo = 0.18f;
constant float kCurtainGridDetailHi = 0.52f;
constant float kCurtainFineDetailLo = 0.05f;
constant float kCurtainFineDetailHi = 0.22f;
constant float kCurtainFwScale = 0.85f;
constant float kCurtainFwMin = 0.004f;
constant float kCurtainFwMax = 0.45f;
constant float kCurtainMullionWidth = 0.11f;
constant float kCurtainSpandrelBottom = 0.14f;
constant float kCurtainSpandrelTop = 0.86f;
constant float kCurtainAvgGlassRatio = 0.56f;
constant float kCurtainWyFwMin = 0.02f;
constant float kCurtainMechOffset = 3.0f;
constant float kCurtainMechPeriod = 18.0f;
constant float kCurtainMechMinHeight = 14.0f;
constant float kCurtainMechPhaseLo = 0.92f;
constant float kCurtainMechPhaseHi = 0.94f;
constant float kCurtainMechFwScale = 0.06f;
constant float kCurtainMechFadeLo = 0.25f;
constant float kCurtainMechFadeHi = 0.75f;
constant float kCurtainMechFwDiv = 1.2f;
constant float kCurtainTopCapMargin = 0.75f;
constant float kCurtainBasePlinthHeight = 0.35f;
constant float kCurtainMechMaskWeight = 0.85f;
constant float kCurtainBrushFreqX = 24.0f;
constant float kCurtainBrushFreqY = 3.2f;
constant float kCurtainBrushAmp = 0.055f;
constant float kCurtainLipOuter = 0.16f;
constant float kCurtainLipInner = 0.04f;
constant float kCurtainLipNormalAmp = 0.12f;
constant float kCurtainWarpSeedX = 1.11f;
constant float kCurtainWarpSeedY = 2.37f;
constant float kCurtainWarpAmp = 0.026f;
constant float3 kSmokedGlassBaseAlbedo = float3(0.014f, 0.020f, 0.028f);
constant float kSmokedGlassMetalScale = 0.35f;
constant float kCurtainFrameMetallic = 0.85f;
constant float kCurtainGlassMetallic = 0.04f;
constant float kCurtainFrameRoughness = 0.30f;
constant float kCurtainGlassRoughness = 0.08f;
constant float kCurtainFarRoughLift = 0.16f;
constant float kCurtainRoughnessMax = 0.82f;
constant float3 kCurtainGlassF0 = float3(0.05f);
constant float kCurtainMullionAoMin = 0.78f;
constant float kCurtainMullionAoWidth = 0.16f;
constant float kCurtainGlassAoLift = 0.65f;
constant float kCurtainGlassEvalThreshold = 0.01f;
constant float kCurtainPaneSpanMin = 0.1f;

// Pilasters, roofs, and rooftop antennas PBR constants
constant float kRoofNormalYMin = 0.65f;
constant float kRoofTileFreq = 0.85f;
constant float kRoofAlbedoScale = 0.58f;
constant float3 kRoofTileTint = float3(0.012f, 0.014f, 0.018f);
constant float kRoofMetallic = 0.28f;
constant float kRoofRoughness = 0.68f;
constant float kPilasterSeamFreq = 0.35f;
constant float kPilasterDetailFadeLo = 0.08f;
constant float kPilasterDetailFadeHi = 0.32f;
constant float kPilasterDetailFwXFreq = 12.0f;
constant float kPilasterBrushFreqX = 20.0f;
constant float kPilasterBrushFreqY = 3.5f;
constant float kPilasterBrushAmp = 0.055f;
constant float kPilasterSeamLo = 0.94f;
constant float kPilasterSeamHi = 0.99f;
constant float kPilasterSeamFadeLo = 0.15f;
constant float kPilasterSeamFadeHi = 0.45f;
constant float kPilasterAlbedoBase = 1.10f;
constant float kPilasterSeamDarken = 0.20f;
constant float kPilasterMetallic = 0.86f;
constant float kPilasterRoughnessMin = 0.28f;
constant float kPilasterFarRoughLift = 0.10f;
constant float kPilasterRoughnessMax = 0.65f;
constant float kPilasterSeamNormalAmp = 0.08f;
constant float3 kAntennaSteelAlbedo = float3(0.16f, 0.18f, 0.21f);
constant float kAntennaMetallic = 0.92f;
constant float kAntennaRoughness = 0.22f;

// Building direct lighting, IBL, local spill, emissive coves, and aerial fog constants
constant float kStreetAoMin = 0.28f;
constant float kStreetAoHeight = 20.0f;
constant float kHemiZenithWeight = 0.45f;
constant float kHemiHorizonGain = 1.15f;
constant float3 kHemiSkyBias = float3(0.016f, 0.022f, 0.032f);
constant float kIblSpecMetalGain = 0.95f;
constant float kIblSpecGlassGain = 1.38f;
constant float3 kKeyLightDirRaw = float3(0.34f, 0.66f, 0.67f);
constant float kKeyLightHorizGain = 2.1f;
constant float3 kKeyLightTintBias = float3(0.08f, 0.12f, 0.18f);
constant float kKeyLightNightDim = 0.24f;
constant float3 kRimLightDirRaw = float3(-0.55f, 0.42f, -0.72f);
constant float kRimLightHorizGain = 0.95f;
constant float3 kRimLightTintBias = float3(0.03f, 0.05f, 0.09f);
constant float kRimLightNightDim = 0.25f;
constant float kViaductSpillScale = 0.42f;
constant float kPrimarySpillFalloff = 0.00055f;
constant float kPrimarySpillGain = 2.6f;
constant float kBottleneckSpillTrigger = 0.04f;
constant float kBottleneckSpillFalloff = 0.00038f;
constant float kBottleneckPulseAmp = 0.14f;
constant float kBottleneckPulseFreq = 3.2f;
constant float kBottleneckPulseSpike = 0.40f;
constant float kBottleneckLoadSpikeWeight = 0.8f;
constant float kBottleneckSpillGain = 4.8f;
constant float kSecondarySpillFalloff = 0.00068f;
constant float kSecondarySpillGain = 2.2f;
constant float kHwyBounceCenterY = 19.5f;
constant float kHwyBounceWidthY = 0.11f;
constant float kHwyProxZOffset = 34.0f;
constant float kHwyProxZScale = 0.025f;
constant float kHwyProxZWeight = 0.65f;
constant float kHwyProxDiagOffset = 22.0f;
constant float kHwyProxDiagScale = 0.02f;
constant float kHwyProxDiagWeight = 0.35f;
constant float kHwyBounceTintMix = 0.35f;
constant float kHwyBounceAlbedoGain = 1.45f;
constant float kHwyBounceSpecGain = 0.18f;
constant float kHwyBounceTotalGain = 0.65f;
constant float3 kGlassTransmittanceTint = float3(0.84f, 0.88f, 0.92f);
constant float kBuildingNightEmissiveDim = 0.16f;
constant float kCoveVignetteBase = 0.58f;
constant float kCoveVignetteAmp = 0.42f;
constant float kPrimaryDockLoOuter = 41.8f;
constant float kPrimaryDockLoInner = 42.3f;
constant float kPrimaryDockHiOuter = 45.8f;
constant float kPrimaryDockHiInner = 45.3f;
constant float kPrimaryCovePulseBase = 0.92f;
constant float kPrimaryCovePulseAmp = 0.08f;
constant float kPrimaryCovePulseHeightFreq = 0.08f;
constant float kPrimaryCoveBrightMix = 0.42f;
constant float kPrimaryCoveBaseStrength = 0.56f;
constant float kPrimaryCoveAtriumBase = 0.85f;
constant float kPrimaryCoveAtriumDecay = 0.07f;
constant float kPrimaryCoveAtriumAmp = 0.35f;
constant float kPrimaryDockStrength = 1.38f;
constant float kBottleneckDockLoOuter = 33.8f;
constant float kBottleneckDockLoInner = 34.3f;
constant float kBottleneckDockHiOuter = 37.8f;
constant float kBottleneckDockHiInner = 37.3f;
constant float kBottleneckCovePulseAmp = 0.16f;
constant float kBottleneckCovePulseFreq = 3.8f;
constant float kBottleneckCovePulseHeightFreq = 0.14f;
constant float kBottleneckCovePulseSpike = 0.38f;
constant float kBottleneckStandbyHorizGain = 2.4f;
constant float kBottleneckStandbyBrightMix = 0.32f;
constant float kBottleneckStandbyCoveStrength = 0.30f;
constant float kBottleneckStandbyDockStrength = 0.95f;
constant float3 kBottleneckHotFinEmber = float3(1.0f, 0.26f, 0.04f);
constant float kBottleneckHotFinMix = 0.26f;
constant float kBottleneckHotCoveStrength = 1.35f;
constant float kBottleneckHotDockStrength = 1.75f;
constant float kSecondaryDockLoOuter = 33.4f;
constant float kSecondaryDockLoInner = 33.9f;
constant float kSecondaryDockHiOuter = 37.2f;
constant float kSecondaryDockHiInner = 36.7f;
constant float kSecondaryCoveBrightMix = 0.30f;
constant float kPeerCoveBaseStrength = 0.72f;
constant float kPeerDockStrength = 1.32f;
constant float kTertiaryDockLoOuter = 36.9f;
constant float kTertiaryDockLoInner = 37.4f;
constant float kTertiaryDockHiOuter = 40.6f;
constant float kTertiaryDockHiInner = 40.1f;
constant float kTertiaryCoveBrightMix = 0.25f;
constant float kAntennaTipStart = 0.88f;
constant float kAntennaBottleneckTrigger = 0.15f;
constant float kAntennaSpikeTrigger = 0.05f;
constant float kAntennaTipIntensity = 0.58f;
constant float kBldFogDistScale = 0.0031f;
constant float kBldFogDistPow = 1.72f;
constant float kBldFogHeightDecay = 0.062f;
constant float kBldFogHeightDistScale = 0.0062f;
constant float kBldFogHeightGain = 0.34f;
constant float kBldFogMaxAmt = 0.95f;
constant float kBldFogCrimsonGain = 0.075f;
constant float kBldFogCrimsonDecay = 0.028f;
constant float kBldFogCrimsonSpike = 0.35f;
constant float kBldFogPrimaryGain = 0.040f;
constant float kBldFogPrimaryDecay = 0.028f;
constant float kBldFogSecondaryGain = 0.032f;
constant float kBldFogSecondaryDecay = 0.032f;
constant float kBldFogNightDim = 0.25f;

/**
 * Rasterizer output for architectural skyscrapers, hero peer towers, and suspended viaducts.
 * - position: clip-space vertex position.
 * - worldPos: world-space position (Y-mirrored during planar reflection pass).
 * - normal:   normalized world-space surface normal.
 * - uv:       facade metric UV coordinates.
 * - meta:     flat per-primitive metadata (x = bldId, y = role, z = towerH, w = partType) with zero ULP drift.
 */
struct BuildingOut {
   float4 position [[position]];
   float3 worldPos;
   float3 normal;
   float2 uv;
   float4 meta [[flat]];
};

/**
 * Transforms architectural city mesh vertices into clip space, mirroring vertically for planar reflection passes.
 * - vertices: device buffer of packed CityVertexData attributes.
 * - u:        per-frame world uniforms containing viewProjection and reflection sign flag.
 * - vid:      vertex index.
 * - Returns:  BuildingOut stage payload for buildingFragment.
 */
vertex BuildingOut buildingVertex(
   const device CityVertexData *vertices [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   uint vid [[vertex_id]]
) {
   CityVertexData v = vertices[vid];
   float3 p = v.positionAndBldId.xyz;
   float3 n = v.normalAndRole.xyz;
   if (u.flags.x < 0.0f) {
      p.y = -p.y;
      n.y = -n.y;
   }

   BuildingOut out;
   out.worldPos = p;
   out.normal = safeNormalize(n, float3(0.0f, 1.0f, 0.0f));
   out.uv = v.uvAndTowerMeta.xy;
   out.meta = float4(v.positionAndBldId.w, v.normalAndRole.w, v.uvAndTowerMeta.z, v.uvAndTowerMeta.w);
   out.position = u.viewProjection * float4(p, 1.0f);
   return out;
}

/**
 * Shades PBR skyscrapers, smoked glass curtain walls with 3D raycasted interiors, anodized titanium pilasters,
 * offline structural lattices, suspended optical viaducts, recessed light coves, and atmospheric valley fog.
 * - in:      interpolated BuildingOut fragment payload.
 * - u:       per-frame world uniforms.
 * - Returns: sanitized linear HDR radiance RGBA.
 */
fragment float4 buildingFragment(
   BuildingOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]]
) {
   float3 wp = in.worldPos;
   float wy = abs(wp.y);
   float3 N = safeNormalize(in.normal, float3(0.0f, 1.0f, 0.0f));
   bool isMirrorPass = u.flags.x < 0.0f;
   if (isMirrorPass) {
      if (wp.y > 0.0f) {
         discard_fragment();
      }
      N.y = -N.y;
   }

   float3 camPos = u.cameraPosAndTime.xyz;
   float time = u.cameraPosAndTime.w;
   float spike = u.flags.y;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, kBottleneckMax);

   // Un-mirrored world position and physically accurate view vector for both main and reflection passes
   float3 evalPos = float3(wp.x, wy, wp.z);
   float3 rawToCam = camPos - wp;
   float3 V = isMirrorPass
      ? safeNormalize(float3(rawToCam.x, -rawToCam.y, rawToCam.z), float3(0.0f, 0.0f, 1.0f))
      : safeNormalize(rawToCam, float3(0.0f, 0.0f, 1.0f));

   float bldId = in.meta.x;
   float role = in.meta.y;
   float towerH = max(in.meta.z, 1.0f);
   float partType = in.meta.w;
   float hNorm = clamp(wy / towerH, 0.0f, 1.0f);

   bool isViaduct = bldId >= kViaductBldIdMin;
   bool isWall = abs(N.y) < kWallNormalYMax;
   bool isCurtainFacade = (!isViaduct && partType < kPartCurtainMax && isWall && role < kRoleTertiaryMax);

   // Orthonormal facade tangent frame matching CityMeshBuilder UV axes
   float3 T = isWall
      ? safeNormalize(cross(float3(0.0f, 1.0f, 0.0f), N), float3(1.0f, 0.0f, 0.0f))
      : float3(1.0f, 0.0f, 0.0f);
   float3 B = safeNormalize(cross(N, T), float3(0.0f, 1.0f, 0.0f));

   // Per-building subtle architectural facade variation (smoked obsidian, charcoal titanium, bronze-slate)
   float bldTintSeed = hash12(float2(bldId, kBldTintHashSeed));
   float3 titaniumTint = mix(
      u.metalBaseAndPadding.xyz * kTitaniumCoolMetalScale + kTitaniumCoolOffset,
      u.metalBaseAndPadding.xyz * kTitaniumWarmMetalScale + kTitaniumWarmOffset,
      bldTintSeed
   );

   // Default PBR material properties (anodized titanium trim / penthouse / roof / lattice)
   float3 albedo = titaniumTint;
   float metallic = kDefaultMetalMetallic;
   float roughness = kDefaultMetalRoughness;
   float3 F0 = mix(kDielectricF0, albedo, metallic);
   float glassMask = 0.0f;
   float3 shadedN = N;
   float3 interiorRadiance = float3(0.0f);
   float microAO = 1.0f;

   if (isViaduct) {
      // Sleek suspended brushed-titanium and dark smoked-glass optical bus channels
      bool isDeckUnder = N.y < kViaductDeckUnderNormalMax;
      bool isDeckTop = N.y > kViaductDeckTopNormalMin;

      // Band-limited anodized titanium panel joints along channel length (zero distant moire)
      float jointFw = fwidth(in.uv.y * kViaductJointFreq);
      float jointDetail = 1.0f - smoothstep(kViaductJointDetailLo, kViaductJointDetailHi, jointFw);
      float jointPhase = fract(in.uv.y * kViaductJointFreq);
      float jointLine = smoothstep(kViaductJointLineOuter + jointFw, kViaductJointLineInner, min(jointPhase, 1.0f - jointPhase))
         * jointDetail;
      float brushDetail = 1.0f - smoothstep(
         kViaductBrushDetailLo,
         kViaductBrushDetailHi,
         max(fwidth(in.uv.y * kViaductBrushFreqY), fwidth(in.uv.x * kViaductBrushFreqX))
      );
      float brushed = (valueNoise(float2(in.uv.y * kViaductBrushFreqY, in.uv.x * kViaductBrushFreqX)) - 0.5f) * brushDetail;

      if (isDeckTop) {
         // Deep smoked obsidian optical glass channel bed between laser fibers
         albedo = kViaductTopAlbedo;
         metallic = kViaductTopMetallic;
         roughness = kViaductTopRoughness;
         microAO = 1.0f - kViaductTopJointAo * jointLine;
         F0 = kViaductTopF0;
      } else if (isDeckUnder) {
         // Sleek dark gunmetal brushed-titanium optical spine underside
         albedo = titaniumTint * kViaductUnderAlbedoScale;
         metallic = kViaductUnderMetallic;
         roughness = kViaductUnderRoughness;
         microAO = kViaductUnderBaseAo * (1.0f - kViaductFrameJointAo * jointLine);
         F0 = mix(kDielectricF0, albedo, metallic);
      } else {
         // Slim dark anodized brushed-titanium side fascia and optical guardrail trim
         albedo = titaniumTint * kViaductSideAlbedoScale;
         metallic = kViaductSideMetallic;
         roughness = kViaductSideRoughness;
         microAO = (1.0f - kViaductFrameJointAo * jointLine);
         F0 = mix(kDielectricF0, albedo, metallic);
      }

      shadedN = safeNormalize(N + T * (brushed * kViaductBrushNormalAmp) + B * (jointLine * kViaductJointNormalAmp), N);
   } else if (partType > kPartLatticeMin) {
      // Offline Lattice weathered structural steel frame
      float grainFade = 1.0f - smoothstep(
         kLatticeGrainFadeLo,
         kLatticeGrainFadeHi,
         max(fwidth(in.uv.x * kLatticeGrainFreq.x), fwidth(in.uv.y * kLatticeGrainFreq.y))
      );
      float grain = (valueNoise(in.uv * kLatticeGrainFreq) - 0.5f) * grainFade;
      albedo = kLatticeBaseAlbedo + u.metalBaseAndPadding.xyz * kLatticeMetalScale;
      metallic = kLatticeMetallic;
      roughness = kLatticeRoughness;
      shadedN = safeNormalize(N + B * (grain * kLatticeNormalPerturb), N);
      F0 = mix(kDielectricF0, albedo, metallic);
   } else if (isCurtainFacade) {
      // Photorealistic smoked glass curtain wall + band-limited anodized titanium mullions & spandrels
      float floorFreq = (role > kRoleHeroMin)
         ? kCurtainHeroFloorFreq
         : (kCurtainCityFloorFreqMin + kCurtainCityFloorFreqRange * hash12(float2(bldId, kCurtainFloorHashSeed)));
      float bayFreq = (role > kRoleHeroMin)
         ? kCurtainHeroBayFreq
         : (kCurtainCityBayFreqMin + kCurtainCityBayFreqRange * hash12(float2(bldId, kCurtainBayHashSeed)));
      float2 grid = float2(in.uv.x * bayFreq, wy * floorFreq);
      float2 cell = floor(grid);
      float2 f = fract(grid);

      // True unfiltered fwidth anti-aliasing prevents distant moire shimmering and specular flicker
      float2 rawFw = fwidth(grid);
      float maxFw = max(rawFw.x, rawFw.y);
      float gridDetail = 1.0f - smoothstep(kCurtainGridDetailLo, kCurtainGridDetailHi, maxFw);
      float fineDetail = 1.0f - smoothstep(kCurtainFineDetailLo, kCurtainFineDetailHi, maxFw);
      float2 fw = clamp(rawFw * kCurtainFwScale, float2(kCurtainFwMin), float2(kCurtainFwMax));

      float gxMask = smoothstep(kCurtainMullionWidth - fw.x, kCurtainMullionWidth + fw.x, f.x)
         * smoothstep(1.0f - kCurtainMullionWidth + fw.x, 1.0f - kCurtainMullionWidth - fw.x, f.x);
      float gyMask = smoothstep(kCurtainSpandrelBottom - fw.y, kCurtainSpandrelBottom + fw.y, f.y)
         * smoothstep(kCurtainSpandrelTop + fw.y, kCurtainSpandrelTop - fw.y, f.y);
      float exactGlass = gxMask * gyMask;
      // Blend toward exact analytical pane area ratio (0.78 * 0.72 = 0.5616) when sub-pixel
      float filteredGlass = mix(kCurtainAvgGlassRatio, exactGlass, gridDetail);

      // Smooth fwidth-filtered architectural horizontal cuts (zero jagged stair-step flicker)
      float wyFw = max(kCurtainWyFwMin, fwidth(wy));
      float mechPhase = fract((wy + kCurtainMechOffset) / kCurtainMechPeriod);
      float mechBand = step(kCurtainMechMinHeight, towerH)
         * smoothstep(kCurtainMechPhaseLo - wyFw * kCurtainMechFwScale, kCurtainMechPhaseHi + wyFw * kCurtainMechFwScale, mechPhase)
         * (1.0f - smoothstep(kCurtainMechFadeLo, kCurtainMechFadeHi, wyFw / kCurtainMechFwDiv));
      float topCapCut = smoothstep(towerH - kCurtainTopCapMargin + wyFw, towerH - kCurtainTopCapMargin - wyFw, wy);
      float basePlinthCut = smoothstep(kCurtainBasePlinthHeight - wyFw, kCurtainBasePlinthHeight + wyFw, wy);

      glassMask = filteredGlass * topCapCut * basePlinthCut * (1.0f - mechBand * kCurtainMechMaskWeight);

      // Band-limited structural titanium mullions and subtle per-pane glass warpage
      float brushed = (valueNoise(float2(in.uv.x * kCurtainBrushFreqX, wy * kCurtainBrushFreqY)) - 0.5f)
         * kCurtainBrushAmp * fineDetail;
      float spandrelLip = (
         smoothstep(kCurtainLipOuter, kCurtainLipInner, abs(f.y - kCurtainSpandrelBottom))
         - smoothstep(kCurtainLipOuter, kCurtainLipInner, abs(f.y - kCurtainSpandrelTop))
      ) * fineDetail;
      float3 metalN = safeNormalize(N + T * brushed + B * (spandrelLip * kCurtainLipNormalAmp), N);

      float2 paneWarp = float2(
         hash13(float3(cell, bldId * kCurtainWarpSeedX)) - 0.5f,
         hash13(float3(cell, bldId * kCurtainWarpSeedY)) - 0.5f
      ) * (kCurtainWarpAmp * fineDetail);
      float3 glassN = safeNormalize(N + T * paneWarp.x + B * paneWarp.y, N);

      shadedN = safeNormalize(mix(metalN, glassN, glassMask), N);

      // Smoked architectural low-iron glass vs anodized titanium frame + geometric specular AA roughness lift
      float3 smokedGlassAlbedo = kSmokedGlassBaseAlbedo + u.metalBaseAndPadding.xyz * kSmokedGlassMetalScale;
      albedo = mix(titaniumTint, smokedGlassAlbedo, glassMask);
      metallic = mix(kCurtainFrameMetallic, kCurtainGlassMetallic, glassMask);
      roughness = clamp(
         mix(kCurtainFrameRoughness, kCurtainGlassRoughness, glassMask) + (1.0f - gridDetail) * kCurtainFarRoughLift,
         kCurtainGlassRoughness,
         kCurtainRoughnessMax
      );
      F0 = mix(mix(kDielectricF0, titaniumTint, kCurtainFrameMetallic), kCurtainGlassF0, glassMask);

      // Spandrel recess and mullion seam AO
      float mullionAO = mix(kCurtainMullionAoMin, 1.0f, smoothstep(0.0f, kCurtainMullionAoWidth, min(f.x, 1.0f - f.x)));
      microAO = mix(1.0f, mix(mullionAO, 1.0f, glassMask * kCurtainGlassAoLift), gridDetail);

      if (glassMask > kCurtainGlassEvalThreshold) {
         float2 roomUv = clamp(
            float2(
               (f.x - kCurtainMullionWidth) / max(1.0f - 2.0f * kCurtainMullionWidth, kCurtainPaneSpanMin),
               (f.y - kCurtainSpandrelBottom) / max(kCurtainSpandrelTop - kCurtainSpandrelBottom, kCurtainPaneSpanMin)
            ),
            kUvClampMin,
            kUvClampMax
         );
         interiorRadiance = evalInteriorRoom(
            roomUv, cell, rawFw, bldId, role, hNorm, wy,
            V, N, T, B, time, spike, bottleneck, u
         );
      }
   } else if (partType > kPartPilasterMin && partType < kPartPilasterMax) {
      // Architectural structural pilasters, setbacks, mechanical decks, docking housings, and roof slabs
      if (N.y > kRoofNormalYMin) {
         // Gravel/membrane roof surface with subtle architectural panel seams
         float roofTile = valueNoise(evalPos.xz * kRoofTileFreq);
         albedo = titaniumTint * kRoofAlbedoScale + kRoofTileTint * roofTile;
         metallic = kRoofMetallic;
         roughness = kRoofRoughness;
         F0 = kDielectricF0;
      } else {
         // Protruding corner pilasters, structural ribs, and docking housings (band-limited brushed titanium)
         float seamFw = fwidth(wy * kPilasterSeamFreq);
         float detailFade = 1.0f - smoothstep(
            kPilasterDetailFadeLo,
            kPilasterDetailFadeHi,
            max(seamFw, fwidth(in.uv.x * kPilasterDetailFwXFreq))
         );
         float brushed = (valueNoise(float2(in.uv.x * kPilasterBrushFreqX, wy * kPilasterBrushFreqY)) - 0.5f)
            * kPilasterBrushAmp * detailFade;
         float panelSeam = smoothstep(kPilasterSeamLo - seamFw, kPilasterSeamHi, fract(wy * kPilasterSeamFreq))
            * (1.0f - smoothstep(kPilasterSeamFadeLo, kPilasterSeamFadeHi, seamFw));
         albedo = titaniumTint * (kPilasterAlbedoBase - kPilasterSeamDarken * panelSeam);
         metallic = kPilasterMetallic;
         roughness = clamp(
            kPilasterRoughnessMin + (1.0f - detailFade) * kPilasterFarRoughLift,
            kPilasterRoughnessMin,
            kPilasterRoughnessMax
         );
         shadedN = safeNormalize(N + T * brushed + B * (panelSeam * kPilasterSeamNormalAmp), N);
         F0 = mix(kDielectricF0, albedo, metallic);
      }
   } else if (partType > kPartAntennaMin && partType < kPartAntennaMax) {
      // Tapered rooftop antennas and spires (brushed stainless steel)
      albedo = kAntennaSteelAlbedo;
      metallic = kAntennaMetallic;
      roughness = kAntennaRoughness;
      F0 = mix(kDielectricF0, albedo, metallic);
   }

   // Street-level canyon AO + vertical corner grounding
   float streetAO = mix(kStreetAoMin, 1.0f, smoothstep(0.0f, kStreetAoHeight, wy));
   float ao = streetAO * microAO;

   // -------------------------------------------------------------------------
   // COOK-TORRANCE GGX DIRECT LIGHTING + ANALYTICAL NIGHT-CITY IBL REFLECTIONS
   // -------------------------------------------------------------------------
   float NdotV = max(dot(shadedN, V), kSmallEpsilon);
   float3 R = reflect(-V, shadedN);

   // Analytical sky/city IBL specular + hemisphere diffuse ambient
   float3 envSpec = sampleNightEnv(R, roughness, u);
   float3 F_ibl = fresnelSchlickRoughness(NdotV, F0, roughness);
   float3 kD_ibl = (1.0f - F_ibl) * (1.0f - metallic);
   float3 hemiIrradiance = mix(
      u.floorBaseAndPadding.xyz * 2.0f + u.skyZenithAndPadding.xyz * kHemiZenithWeight,
      u.skyHorizonAndPadding.xyz * kHemiHorizonGain + kHemiSkyBias,
      shadedN.y * 0.5f + 0.5f
   );

   float3 col = (kD_ibl * albedo * hemiIrradiance + F_ibl * envSpec * mix(kIblSpecMetalGain, kIblSpecGlassGain, glassMask)) * ao;

   // Primary directional moonlight / storm-cloud rim key light
   float3 keyDir = normalize(kKeyLightDirRaw);
   float3 keyRad = (u.skyHorizonAndPadding.xyz * kKeyLightHorizGain + kKeyLightTintBias) * (1.0f - night * kKeyLightNightDim);
   col += cookTorranceDirect(shadedN, V, keyDir, keyRad, albedo, metallic, roughness, F0) * ao;

   // Subtle cool opposite architectural rim fill
   float3 rimDir = normalize(kRimLightDirRaw);
   float3 rimRad = (u.skyHorizonAndPadding.xyz * kRimLightHorizGain + kRimLightTintBias) * (1.0f - night * kRimLightNightDim);
   col += cookTorranceDirect(shadedN, V, rimDir, rimRad, albedo, metallic, roughness, F0) * ao;

   // Dynamic hero citadel and elevated highway local PBR light spill
   float spillScale = isViaduct ? kViaductSpillScale : 1.0f;

   float3 dPrimary = kPrimaryHostLightPos - evalPos;
   float attPrimary = 1.0f / (1.0f + dot(dPrimary, dPrimary) * kPrimarySpillFalloff);
   col += cookTorranceDirect(
      shadedN, V, safeNormalize(dPrimary, float3(0.0f, 1.0f, 0.0f)),
      u.primaryAndPadding.xyz * (kPrimarySpillGain * attPrimary * spillScale),
      albedo, metallic, roughness, F0
   );

   if (bottleneck > kBottleneckSpillTrigger || spike > kBottleneckSpillTrigger) {
      float3 dBottleneck = kBottleneckPeerLightPos - evalPos;
      float attBottleneck = 1.0f / (1.0f + dot(dBottleneck, dBottleneck) * kBottleneckSpillFalloff);
      float bottleneckPulse = (1.0f + kBottleneckPulseAmp * sin(time * kBottleneckPulseFreq) + spike * kBottleneckPulseSpike)
         * clamp(bottleneck + spike * kBottleneckLoadSpikeWeight, 0.0f, kBottleneckMax);
      col += cookTorranceDirect(
         shadedN, V, safeNormalize(dBottleneck, float3(0.0f, 1.0f, 0.0f)),
         u.crimsonAndPadding.xyz * (kBottleneckSpillGain * attBottleneck * bottleneckPulse),
         albedo, metallic, roughness, F0
      );
   }

   float3 dSecondary = kSecondaryPeerLightPos - evalPos;
   float attSecondary = 1.0f / (1.0f + dot(dSecondary, dSecondary) * kSecondarySpillFalloff);
   col += cookTorranceDirect(
      shadedN, V, safeNormalize(dSecondary, float3(0.0f, 1.0f, 0.0f)),
      u.secondaryAndPadding.xyz * (kSecondarySpillGain * attSecondary * spillScale),
      albedo, metallic, roughness, F0
   );

   // Subtle elevated highway bounce illumination onto nearby towers and viaduct undersides
   float hwyBand = exp(-pow((wy - kHwyBounceCenterY) * kHwyBounceWidthY, 2.0f));
   float hwyProx = exp(-pow((wp.z - kHwyProxZOffset) * kHwyProxZScale, 2.0f)) * kHwyProxZWeight
      + exp(-pow((wp.x * 0.5f + wp.z - kHwyProxDiagOffset) * kHwyProxDiagScale, 2.0f)) * kHwyProxDiagWeight;
   float3 hwyBounce = mix(u.primaryAndPadding.xyz, u.secondaryAndPadding.xyz, kHwyBounceTintMix) * hwyBand * hwyProx;
   col += hwyBounce * (albedo * kHwyBounceAlbedoGain + F_ibl * kHwyBounceSpecGain) * kHwyBounceTotalGain;

   // Physically grounded Fresnel-transmitted 3D interior room illumination through smoked glass
   if (glassMask > kCurtainGlassEvalThreshold) {
      float3 glassTransmittance = (1.0f - F_ibl) * kGlassTransmittanceTint;
      col += interiorRadiance * glassTransmittance * glassMask * (1.0f - night * kBuildingNightEmissiveDim);
   }

   // Subtle recessed architectural light coves, optical docking port apertures, and spire aviation tips
   float3 emissive = float3(0.0f);
   if (partType > kPartCoveMin && partType < kPartCoveMax) {
      float coveVignette = kCoveVignetteBase + kCoveVignetteAmp * clamp(dot(N, V), 0.0f, 1.0f);
      if (role < kRolePrimaryMax) {
         // Distinguish Primary Host optical docking port aperture collar from recessed vertical atrium coves
         float isDockAperture = smoothstep(kPrimaryDockLoOuter, kPrimaryDockLoInner, wy)
            * smoothstep(kPrimaryDockHiOuter, kPrimaryDockHiInner, wy);
         float pulse = kPrimaryCovePulseBase + kPrimaryCovePulseAmp * sin(time * 2.0f - wy * kPrimaryCovePulseHeightFreq);
         float3 coveTint = mix(u.primaryAndPadding.xyz, u.brightAndPadding.xyz, kPrimaryCoveBrightMix);
         float coveStrength = mix(
            kPrimaryCoveBaseStrength * coveVignette * (kPrimaryCoveAtriumBase + exp(-wy * kPrimaryCoveAtriumDecay) * kPrimaryCoveAtriumAmp),
            kPrimaryDockStrength,
            isDockAperture
         );
         emissive += coveTint * coveStrength * pulse;
      } else if (role < kRoleBottleneckMax) {
         // Bottleneck Peer docking aperture and thermal status fin
         float isDockAperture = smoothstep(kBottleneckDockLoOuter, kBottleneckDockLoInner, wy)
            * smoothstep(kBottleneckDockHiOuter, kBottleneckDockHiInner, wy);
         float activeHeat = smoothstep(kHeatSmoothMin, kHeatSmoothMax, bottleneck + spike * kHeatSpikeWeight);
         float pulse = 1.0f + kBottleneckCovePulseAmp * sin(time * kBottleneckCovePulseFreq - wy * kBottleneckCovePulseHeightFreq)
            + spike * kBottleneckCovePulseSpike;
         float3 standbyFin = mix(u.skyHorizonAndPadding.xyz * kBottleneckStandbyHorizGain, u.brightAndPadding.xyz, kBottleneckStandbyBrightMix)
            * mix(kBottleneckStandbyCoveStrength, kBottleneckStandbyDockStrength, isDockAperture);
         float3 hotFin = mix(u.crimsonAndPadding.xyz, kBottleneckHotFinEmber, kBottleneckHotFinMix)
            * mix(kBottleneckHotCoveStrength * coveVignette, kBottleneckHotDockStrength, isDockAperture) * pulse;
         emissive += mix(standbyFin, hotFin, activeHeat);
      } else if (role < kRoleSecondaryMax) {
         // Secondary Peer docking aperture and cove
         float isDockAperture = smoothstep(kSecondaryDockLoOuter, kSecondaryDockLoInner, wy)
            * smoothstep(kSecondaryDockHiOuter, kSecondaryDockHiInner, wy);
         emissive += mix(u.secondaryAndPadding.xyz, u.brightAndPadding.xyz, kSecondaryCoveBrightMix)
            * mix(kPeerCoveBaseStrength * coveVignette, kPeerDockStrength, isDockAperture);
      } else {
         // Tertiary Peer docking aperture and cove
         float isDockAperture = smoothstep(kTertiaryDockLoOuter, kTertiaryDockLoInner, wy)
            * smoothstep(kTertiaryDockHiOuter, kTertiaryDockHiInner, wy);
         emissive += mix(u.amberAndPadding.xyz, u.brightAndPadding.xyz, kTertiaryCoveBrightMix)
            * mix(kPeerCoveBaseStrength * coveVignette, kPeerDockStrength, isDockAperture);
      }
   } else if (partType > kPartAntennaMin && partType < kPartAntennaMax) {
      // Subtle rooftop antenna aircraft warning tip
      float tip = smoothstep(kAntennaTipStart, 1.0f, hNorm);
      float3 tipCol = (role > kRoleBottleneckMin && role < kRoleBottleneckMax
         && (bottleneck > kAntennaBottleneckTrigger || spike > kAntennaSpikeTrigger))
         ? u.crimsonAndPadding.xyz
         : ((role > kRoleSecondaryMin && role < kRoleSecondaryMax) ? u.secondaryAndPadding.xyz : u.brightAndPadding.xyz);
      emissive += tipCol * tip * kAntennaTipIntensity;
   }

   col += emissive * (1.0f - night * kBuildingNightEmissiveDim);

   // Smooth atmospheric night aerial perspective + low valley mist scattering
   float dist = length(camPos - wp);
   float distFog = 1.0f - exp(-pow(dist * kBldFogDistScale, kBldFogDistPow));
   float heightFog = exp(-wy * kBldFogHeightDecay) * (1.0f - exp(-dist * kBldFogHeightDistScale)) * kBldFogHeightGain;
   float fogAmt = clamp(distFog + heightFog, 0.0f, kBldFogMaxAmt);

   float3 fogCol = u.fogColorAndPadding.xyz;
   fogCol += u.crimsonAndPadding.xyz * kBldFogCrimsonGain
      * exp(-length(wp.xz - kBottleneckPeerPosXZ) * kBldFogCrimsonDecay) * (1.0f + spike * kBldFogCrimsonSpike) * bottleneck;
   fogCol += u.primaryAndPadding.xyz * kBldFogPrimaryGain * exp(-length(wp.xz) * kBldFogPrimaryDecay);
   fogCol += u.secondaryAndPadding.xyz * kBldFogSecondaryGain
      * exp(-length(wp.xz - kSecondaryPeerPosXZ) * kBldFogSecondaryDecay);
   fogCol *= (1.0f - night * kBldFogNightDim);

   col = mix(col, fogCol, fogAmt);
   return float4(sanitizeHdr(col, kHdrSceneMax), 1.0f);
}

// ---------------------------------------------------------------------------
// 3. WET RAIN-SLICKED OBSIDIAN PLAZA WITH SUBTLE PCB MICRO-TRACES
// ---------------------------------------------------------------------------
constant float kFloorMacroNoiseFreq = 0.095f;
constant float kFloorMidNoiseFreq = 0.65f;
constant float2 kFloorMidNoiseOffset = float2(14.3f, -9.1f);
constant float kFloorFineNoiseFreq = 3.1f;
constant float2 kFloorFineXDrift = float2(0.14f, -0.08f);
constant float2 kFloorFineZOffset = float2(5.7f, 11.4f);
constant float2 kFloorFineZDrift = float2(-0.10f, 0.09f);
constant float kFloorPuddleLo = 0.30f;
constant float kFloorPuddleHi = 0.76f;
constant float kFloorPuddleMacroWeight = 0.74f;
constant float kFloorPuddleMidWeight = 0.26f;
constant float kFloorTileFreq = 0.16f;
constant float kFloorTileFwMin = 0.002f;
constant float kFloorTileFwMax = 0.15f;
constant float kFloorTileSeamOuter = 0.025f;
constant float kFloorTileSeamInner = 0.006f;
constant float kFloorRippleDistDecay = 0.014f;
constant float kFloorRippleAmpDry = 0.040f;
constant float kFloorRippleAmpWet = 0.008f;
constant float kFloorRoughDry = 0.28f;
constant float kFloorRoughWet = 0.045f;
constant float kFloorTileSeamRoughLift = 0.14f;
constant float kFloorUvRippleDry = 0.0040f;
constant float kFloorUvRippleWet = 0.0012f;
constant float kFloorBlurOffDry = 0.0085f;
constant float kFloorBlurOffWet = 0.0034f;
constant float kFloorReflCenterWeight = 0.24f;
constant float kFloorReflOrthoWeight = 0.11f;
constant float kFloorReflDiagWeight = 0.08f;
constant float kFloorReflHdrMax = 1.25f;
constant float3 kFloorF0 = float3(0.036f);
constant float kFloorReflWeightDry = 0.16f;
constant float kFloorReflWeightWet = 0.38f;
constant float kFloorReflSeamDamp = 0.35f;
constant float kFloorReflDistDecay = 0.0032f;
constant float kFloorEnvFallbackGain = 0.42f;
constant float kFloorPlanarReflMix = 0.82f;
constant float kFloorBasaltSeamDarken = 0.32f;
constant float kFloorBasaltWetDarken = 0.70f;
constant float kFloorFresnelReflScale = 0.85f;
constant float kFloorPuddleSheenBias = 0.06f;
constant float kFloorTraceDistDecay = 0.0115f;
constant float kFloorTraceFreqA = 0.38f;
constant float kFloorTraceFreqB = 0.78f;
constant float2 kFloorTraceOffsetB = float2(19.2f, 7.4f);
constant float kFloorBusPulseBase = 0.52f;
constant float kFloorBusPulseAmp = 0.48f;
constant float kFloorBusPulseFreqZ = 0.22f;
constant float kFloorBusPulseSpeed = 2.6f;
constant float kFloorBusPulseFreqX = 0.10f;
constant float kFloorBottleneckNearDecay = 0.022f;
constant float kFloorSecondaryNearDecay = 0.025f;
constant float3 kFloorGoldTraceTint = float3(0.88f, 0.68f, 0.30f);
constant float3 kFloorCobaltTraceTint = float3(0.22f, 0.56f, 0.92f);
constant float kFloorCobaltTraceMix = 0.45f;
constant float kFloorCobaltTraceGain = 0.55f;
constant float kFloorGoldTraceGain = 0.58f;
constant float kFloorTraceSplitProb = 0.54f;
constant float kFloorTraceSplitFreq = 0.19f;
constant float kFloorTraceCrimsonGain = 0.88f;
constant float kFloorTraceCrimsonMix = 0.85f;
constant float kFloorTraceSecondaryGain = 0.65f;
constant float kFloorTraceSecondaryMix = 0.65f;
constant float kFloorTraceWeightA = 0.20f;
constant float kFloorTraceWeightB = 0.11f;
constant float kFloorTraceWetBase = 0.45f;
constant float kFloorTraceWetAmp = 0.40f;
constant float kFloorPoolBottleneckDecay = 0.032f;
constant float kFloorPoolBottleneckBase = 0.24f;
constant float kFloorPoolBottleneckSpike = 0.12f;
constant float kFloorPoolPrimaryDecay = 0.042f;
constant float kFloorPoolPrimaryGain = 0.18f;
constant float kFloorPoolSecondaryDecay = 0.045f;
constant float kFloorPoolSecondaryGain = 0.12f;
constant float kFloorPoolPuddleBase = 0.35f;
constant float kFloorPoolPuddleAmp = 0.65f;
constant float kFloorFogDistScale = 0.0042f;
constant float kFloorFogDistPow = 1.55f;
constant float kFloorFogColorGain = 1.25f;
constant float kFloorFogNightDim = 0.28f;

/**
 * Rasterizer output for the wet obsidian plaza floor plane.
 * - position: clip-space vertex position.
 * - worldPos: world-space floor coordinate on Y = 0.
 * - clipPos:  interpolated clip-space coordinate used for screen-space planar reflection lookup.
 */
struct FloorOut {
   float4 position [[position]];
   float3 worldPos;
   float4 clipPos;
};

/**
 * Projects plaza floor vertices into clip space and forwards both world and clip positions to floorFragment.
 * - positions: device buffer of floor vertex world positions.
 * - u:         per-frame world uniforms.
 * - vid:       vertex index.
 * - Returns:   FloorOut stage payload.
 */
vertex FloorOut floorVertex(
   const device float4 *positions [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   uint vid [[vertex_id]]
) {
   float3 p = positions[vid].xyz;
   float4 clip = u.viewProjection * float4(p, 1.0f);
   FloorOut out;
   out.worldPos = p;
   out.clipPos = clip;
   out.position = clip;
   return out;
}

/**
 * Renders the rain-slicked obsidian plaza with multi-scale puddles, 9-tap softened planar reflections,
 * etched architectural PCB micro-traces, hero tower ground reflection pools, and distance fog.
 * - in:            interpolated FloorOut stage data.
 * - u:             per-frame world uniforms.
 * - reflTex:       half-resolution planar reflection texture rendered with mirrorY = -1.
 * - linearSampler: bilinear clamp sampler for reflection lookups.
 * - Returns:       linear HDR plaza radiance RGBA.
 */
fragment float4 floorFragment(
   FloorOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]],
   texture2d<float> reflTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float2 xz = in.worldPos.xz;
   float3 camPos = u.cameraPosAndTime.xyz;
   float time = u.cameraPosAndTime.w;
   float spike = u.flags.y;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, kBottleneckMax);

   float3 V = safeNormalize(camPos - in.worldPos, float3(0.0f, 1.0f, 0.0f));
   float dist = length(camPos - in.worldPos);

   // Multi-scale rain-slicked obsidian puddle and procedural micro-roughness ripples
   float nMacro = fbm3(xz * kFloorMacroNoiseFreq);
   float nMid = valueNoise(xz * kFloorMidNoiseFreq + kFloorMidNoiseOffset);
   float nFineX = valueNoise(xz * kFloorFineNoiseFreq + time * kFloorFineXDrift);
   float nFineZ = valueNoise(xz * kFloorFineNoiseFreq + kFloorFineZOffset + time * kFloorFineZDrift);
   float puddle = smoothstep(kFloorPuddleLo, kFloorPuddleHi, nMacro * kFloorPuddleMacroWeight + nMid * kFloorPuddleMidWeight);

   // Subtle basalt/obsidian architectural plaza paving joints
   float2 tileUv = fract(xz * kFloorTileFreq);
   float tileFw = clamp(length(fwidth(xz * kFloorTileFreq)), kFloorTileFwMin, kFloorTileFwMax);
   float tileSeam = smoothstep(
      kFloorTileSeamOuter + tileFw,
      kFloorTileSeamInner,
      min(min(tileUv.x, 1.0f - tileUv.x), min(tileUv.y, 1.0f - tileUv.y))
   );

   // Perturbed wet-surface normal (distance-attenuated so distant reflections never sparkle)
   float fineRippleFade = exp(-dist * kFloorRippleDistDecay);
   float rippleAmp = mix(kFloorRippleAmpDry, kFloorRippleAmpWet, puddle) * fineRippleFade;
   float3 floorN = safeNormalize(
      float3((nFineX - 0.5f) * rippleAmp, 1.0f, (nFineZ - 0.5f) * rippleAmp),
      float3(0.0f, 1.0f, 0.0f)
   );
   float NdotV = max(dot(floorN, V), kSafeNdotVMin);
   float floorRoughness = mix(kFloorRoughDry, kFloorRoughWet, puddle) + tileSeam * kFloorTileSeamRoughLift;

   // Metal NDC -> top-left texture UV for softly blurred half-res planar reflection sampling
   float2 ndc = in.clipPos.xy / max(abs(in.clipPos.w), kEpsilon);
   float2 screenUv = float2(ndc.x * 0.5f + 0.5f, 0.5f - ndc.y * 0.5f);
   float2 uvRipple = (float2(nFineX, nFineZ) - 0.5f) * mix(kFloorUvRippleDry, kFloorUvRippleWet, puddle) * fineRippleFade;
   float blurOff = mix(kFloorBlurOffDry, kFloorBlurOffWet, puddle);
   float diagOff = blurOff * kInvSqrt2;
   float3 planarRefl = reflTex.sample(linearSampler, clamp(screenUv + uvRipple, kUvClampMin, kUvClampMax)).rgb * kFloorReflCenterWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(blurOff, 0.0f), kUvClampMin, kUvClampMax)).rgb * kFloorReflOrthoWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple - float2(blurOff, 0.0f), kUvClampMin, kUvClampMax)).rgb * kFloorReflOrthoWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(0.0f, blurOff), kUvClampMin, kUvClampMax)).rgb * kFloorReflOrthoWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple - float2(0.0f, blurOff), kUvClampMin, kUvClampMax)).rgb * kFloorReflOrthoWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(diagOff, diagOff), kUvClampMin, kUvClampMax)).rgb * kFloorReflDiagWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(-diagOff, diagOff), kUvClampMin, kUvClampMax)).rgb * kFloorReflDiagWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(diagOff, -diagOff), kUvClampMin, kUvClampMax)).rgb * kFloorReflDiagWeight
      + reflTex.sample(linearSampler, clamp(screenUv + uvRipple + float2(-diagOff, -diagOff), kUvClampMin, kUvClampMax)).rgb * kFloorReflDiagWeight;
   planarRefl = sanitizeHdr(planarRefl, kFloorReflHdrMax);

   // Restrained wet-obsidian Fresnel reflection (soft dark stone sheen, never sharp upside-down mirror)
   float3 F_floor = fresnelSchlickRoughness(NdotV, kFloorF0, floorRoughness);
   float reflWeight = mix(kFloorReflWeightDry, kFloorReflWeightWet, puddle)
      * (1.0f - tileSeam * kFloorReflSeamDamp) * exp(-dist * kFloorReflDistDecay);
   float3 envFallback = sampleNightEnv(reflect(-V, floorN), floorRoughness, u);
   float3 combinedRefl = mix(envFallback * kFloorEnvFallbackGain, planarRefl, kFloorPlanarReflMix);

   float3 basaltBase = u.floorBaseAndPadding.xyz * (1.0f - kFloorBasaltSeamDarken * tileSeam) * mix(1.0f, kFloorBasaltWetDarken, puddle);
   float3 col = basaltBase + combinedRefl * (F_floor * kFloorFresnelReflScale + kFloorPuddleSheenBias * puddle) * reflWeight;

   // Subtle fine gold/cobalt etched PCB micro-traces embedded under wet obsidian glaze
   float detailFade = exp(-dist * kFloorTraceDistDecay);
   float aaA = length(fwidth(xz * kFloorTraceFreqA));
   float aaB = length(fwidth(xz * kFloorTraceFreqB));
   float traceA = pcbMicroTrace(xz * kFloorTraceFreqA, aaA);
   float traceB = pcbMicroTrace(xz * kFloorTraceFreqB + kFloorTraceOffsetB, aaB);
   float busPulse = kFloorBusPulseBase + kFloorBusPulseAmp
      * sin(xz.y * kFloorBusPulseFreqZ - time * kFloorBusPulseSpeed + xz.x * kFloorBusPulseFreqX);
   float bottleneckNear = exp(-length(xz - kBottleneckPeerPosXZ) * kFloorBottleneckNearDecay) * bottleneck;
   float secondaryNear = exp(-length(xz - kSecondaryPeerPosXZ) * kFloorSecondaryNearDecay);

   float3 goldMicro = mix(u.amberAndPadding.xyz, kFloorGoldTraceTint, 0.5f);
   float3 cobaltMicro = mix(u.primaryAndPadding.xyz, kFloorCobaltTraceTint, kFloorCobaltTraceMix);
   float3 traceCol = mix(
      cobaltMicro * kFloorCobaltTraceGain,
      goldMicro * kFloorGoldTraceGain,
      step(kFloorTraceSplitProb, hash21(floor(xz * kFloorTraceSplitFreq)))
   );
   traceCol = mix(traceCol, u.crimsonAndPadding.xyz * kFloorTraceCrimsonGain, clamp(bottleneckNear * kFloorTraceCrimsonMix, 0.0f, 1.0f));
   traceCol = mix(traceCol, u.secondaryAndPadding.xyz * kFloorTraceSecondaryGain, secondaryNear * kFloorTraceSecondaryMix);
   col += traceCol * (traceA * kFloorTraceWeightA + traceB * kFloorTraceWeightB)
      * busPulse * detailFade * (kFloorTraceWetBase + puddle * kFloorTraceWetAmp);

   // Hero ground reflection pools on wet obsidian
   float puddleBoost = kFloorPoolPuddleBase + kFloorPoolPuddleAmp * puddle;
   col += u.crimsonAndPadding.xyz * exp(-length(xz - kBottleneckPeerPosXZ) * kFloorPoolBottleneckDecay)
      * (kFloorPoolBottleneckBase + spike * kFloorPoolBottleneckSpike) * bottleneck * puddleBoost;
   col += u.brightAndPadding.xyz * exp(-length(xz) * kFloorPoolPrimaryDecay) * kFloorPoolPrimaryGain * puddleBoost;
   col += u.secondaryAndPadding.xyz * exp(-length(xz - kSecondaryPeerPosXZ) * kFloorPoolSecondaryDecay)
      * kFloorPoolSecondaryGain * puddleBoost;

   float fogAmt = clamp(1.0f - exp(-pow(dist * kFloorFogDistScale, kFloorFogDistPow)), 0.0f, 1.0f);
   float3 fogCol = u.fogColorAndPadding.xyz * kFloorFogColorGain * (1.0f - night * kFloorFogNightDim);
   col = mix(col, fogCol, fogAmt);

   return float4(col, 1.0f);
}

// ---------------------------------------------------------------------------
// 4. SWEEPING MULTI-LANE FIBER-OPTIC HIGHWAYS & SMOOTH 3D TUBULAR CONDUITS
// ---------------------------------------------------------------------------
constant float kHwyCongRouteLo = 0.38f;
constant float kHwyCongRouteHi = 0.94f;
constant float kHwyDistFadeDecay = 0.0034f;
constant float kHwyTermFadeIn = 0.14f;
constant float kHwyTermFadeOut = 0.86f;
constant float kHwySoftEdgeInner = 0.12f;
constant float kHwyVeilSharpness = 3.8f;
constant float kHwyCoreSharpness = 14.0f;
constant float kHwyCoreWeight = 0.36f;
constant float kConduitFlagThreshold = 0.5f;
constant float kHwyConduitFlowSpeed = 2.4f;
constant float kHwyRibbonFlowSpeed = 1.8f;
constant float kHwyCongSlowdown = 0.45f;
constant float kHwyWispADFreq = 1.45f;
constant float kHwyWispASWaveFreq = 0.035f;
constant float kHwyWispATimeWave = 0.55f;
constant float kHwyWispAWaveAmp = 0.35f;
constant float kHwyWispASScale = 0.055f;
constant float kHwyWispBDFreq = 2.40f;
constant float kHwyWispBSWaveFreq = 0.048f;
constant float kHwyWispBTimeWave = 0.42f;
constant float kHwyWispBWaveAmp = 0.30f;
constant float kHwyWispBSScale = 0.110f;
constant float kHwyWispBFlowScale = 1.45f;
constant float kHwyWispBPhaseOffset = 7.3f;
constant float kHwyOrganicLo = 0.18f;
constant float kHwyOrganicHi = 0.88f;
constant float kHwyWispAWeight = 0.62f;
constant float kHwyWispBWeight = 0.38f;
constant float3 kHwyPrimaryIceTint = float3(0.76f, 0.90f, 1.0f);
constant float kHwyPrimaryTintMix = 0.30f;
constant float kLaneSecondaryMin = 0.5f;
constant float kLaneSecondaryMax = 1.5f;
constant float kLaneCongestedMin = 1.5f;
constant float kHwySecondaryMix = 0.42f;
constant float kHwyAmberGain = 0.88f;
constant float kHwyCrimsonGain = 1.10f;
constant float kHwyMirrorScale = 0.36f;
constant float kHwyVeilBase = 0.30f;
constant float kHwyVeilOrganicAmp = 0.60f;
constant float kHwyCoreBase = 0.38f;
constant float kHwyCoreOrganicAmp = 0.62f;
constant float kHwyConduitAlphaGain = 0.28f;
constant float kHwyRibbonAlphaGain = 0.20f;
constant float kHwyAlphaDiscardMin = 0.003f;
constant float kHwyConduitColorGain = 0.38f;
constant float kHwyRibbonColorGain = 0.26f;
constant float kHwySpikeBoost = 0.14f;
constant float kHwyNightDim = 0.22f;
constant float kHwyHdrMax = 0.65f;

/**
 * Rasterizer output for elevated gossamer optical fiber highways and tubular inter-tower conduits.
 * - position:   clip-space vertex position.
 * - worldPos:   world-space ribbon position (Y-mirrored during reflection pass).
 * - tubeNormal: interpolated conduit surface normal.
 * - uv:         ribbon cross-section and arc-length coordinates.
 * - routeMeta:  x = normalized route progress, y = lane type, z = congestion flag, w = conduit flag.
 */
struct HighwayOut {
   float4 position [[position]];
   float3 worldPos;
   float3 tubeNormal;
   float2 uv;
   float4 routeMeta;
};

/**
 * Transforms optical highway ribbon and conduit vertices into clip space with optional vertical mirroring.
 * - vertices: device buffer of HighwayRibbonVertexData attributes.
 * - u:        per-frame world uniforms.
 * - vid:      vertex index.
 * - Returns:  HighwayOut stage payload for highwayFragment.
 */
vertex HighwayOut highwayVertex(
   const device HighwayRibbonVertexData *vertices [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   uint vid [[vertex_id]]
) {
   HighwayRibbonVertexData v = vertices[vid];
   float3 p = v.positionAndRouteU.xyz;
   float3 tn = v.conduitFlags.yzw;
   if (u.flags.x < 0.0f) {
      p.y = -p.y;
      tn.y = -tn.y;
   }
   HighwayOut out;
   out.worldPos = p;
   out.tubeNormal = tn;
   out.uv = v.uvAndLaneMeta.xy;
   out.routeMeta = float4(v.positionAndRouteU.w, v.uvAndLaneMeta.z, v.uvAndLaneMeta.w, v.conduitFlags.x);
   out.position = u.viewProjection * float4(p, 1.0f);
   return out;
}

/**
 * Renders semi-transparent gossamer optical energy streams with organic drifting light wisps,
 * congestion-reactive amber/crimson modulation, and soft terminal fades.
 * - in:      interpolated HighwayOut stage payload.
 * - u:       per-frame world uniforms.
 * - Returns: premultiplied-ready linear HDR radiance and alpha.
 */
fragment float4 highwayFragment(
   HighwayOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]]
) {
   float x = in.uv.x;
   float s = in.uv.y;
   float uRoute = in.routeMeta.x;
   float laneType = in.routeMeta.y;
   float congested = in.routeMeta.z;
   float isConduit = in.routeMeta.w;

   float time = u.cameraPosAndTime.w;
   float mirrorY = u.flags.x;
   float spike = u.flags.y;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, kBottleneckMax);
   float congFactor = congested * smoothstep(kHwyCongRouteLo, kHwyCongRouteHi, uRoute) * clamp(bottleneck, 0.0f, 1.0f);
   float dist = length(u.cameraPosAndTime.xyz - in.worldPos);
   float distFade = exp(-dist * kHwyDistFadeDecay);
   float termFade = smoothstep(0.0f, kHwyTermFadeIn, uRoute) * smoothstep(1.0f, kHwyTermFadeOut, uRoute);

   // Whisper-delicate, semi-transparent, unstructured gossamer energy stream
   float d = (x - 0.5f) * 2.0f;
   float softEdge = smoothstep(1.0f, kHwySoftEdgeInner, abs(d));
   float veil = exp(-d * d * kHwyVeilSharpness) * softEdge;
   float coreWhisper = exp(-d * d * kHwyCoreSharpness) * kHwyCoreWeight * softEdge;

   bool conduitFlag = isConduit > kConduitFlagThreshold;
   float flowSpeed = (conduitFlag ? kHwyConduitFlowSpeed : kHwyRibbonFlowSpeed) * (1.0f - congFactor * kHwyCongSlowdown);
   float wispA = valueNoise(float2(
      d * kHwyWispADFreq + sin(s * kHwyWispASWaveFreq - time * kHwyWispATimeWave) * kHwyWispAWaveAmp,
      s * kHwyWispASScale - time * flowSpeed
   ));
   float wispB = valueNoise(float2(
      d * kHwyWispBDFreq - cos(s * kHwyWispBSWaveFreq + time * kHwyWispBTimeWave) * kHwyWispBWaveAmp,
      s * kHwyWispBSScale - time * (flowSpeed * kHwyWispBFlowScale) + kHwyWispBPhaseOffset
   ));
   float organicMod = smoothstep(kHwyOrganicLo, kHwyOrganicHi, wispA * kHwyWispAWeight + wispB * kHwyWispBWeight);

   float3 streamCol = mix(u.primaryAndPadding.xyz, kHwyPrimaryIceTint, kHwyPrimaryTintMix);
   if (laneType > kLaneSecondaryMin && laneType < kLaneSecondaryMax) {
      streamCol = mix(u.secondaryAndPadding.xyz, u.primaryAndPadding.xyz, kHwySecondaryMix);
   } else if (laneType > kLaneCongestedMin) {
      streamCol = mix(u.amberAndPadding.xyz * kHwyAmberGain, u.crimsonAndPadding.xyz * kHwyCrimsonGain, congFactor);
   }

   float mirrorScale = mirrorY < 0.0f ? kHwyMirrorScale : 1.0f;
   float profile = veil * (kHwyVeilBase + kHwyVeilOrganicAmp * organicMod)
      + coreWhisper * (kHwyCoreBase + kHwyCoreOrganicAmp * organicMod);
   float alpha = clamp(
      profile * termFade * distFade * (conduitFlag ? kHwyConduitAlphaGain : kHwyRibbonAlphaGain) * mirrorScale,
      0.0f,
      1.0f
   );
   if (alpha < kHwyAlphaDiscardMin) {
      discard_fragment();
   }

   float3 col = streamCol * profile * (conduitFlag ? kHwyConduitColorGain : kHwyRibbonColorGain)
      * termFade * distFade * mirrorScale;
   col *= (1.0f + spike * kHwySpikeBoost) * (1.0f - night * kHwyNightDim);
   return float4(sanitizeHdr(col, kHwyHdrMax), alpha);
}

// ---------------------------------------------------------------------------
// 5. INSTANCED LUMINOUS DATA PACKETS
// ---------------------------------------------------------------------------
constant float kPacketTailEnd = 0.88f;
constant float kPacketTailPow = 2.1f;
constant float kPacketTailHeadCut = 0.86f;
constant float kPacketHeadCenter = 0.86f;
constant float kPacketHeadSharpness = 8.5f;
constant float kPacketAcrossCoreSharpness = 3.4f;
constant float kPacketAcrossHaloSharpness = 1.8f;
constant float kPacketEdgeXInner = 0.45f;
constant float kPacketEdgeYInner = 0.72f;
constant float kPacketTailWeight = 0.48f;
constant float kPacketHeadWeight = 0.76f;
constant float kPacketDistFadeDecay = 0.0028f;
constant float3 kPacketHotCoreWhite = float3(0.92f, 0.96f, 1.0f);
constant float kPacketHotCoreMix = 0.42f;
constant float kPacketColorGain = 0.56f;
constant float kPacketHdrMax = 1.05f;
constant float kPacketAlphaGain = 0.46f;
constant float kPacketAlphaDiscardMin = 0.004f;

/**
 * Rasterizer output for velocity-aligned billboarded optical data packet motes.
 * - position:      clip-space vertex position.
 * - localQuad:     local quad coordinates in [-1, 1] (x = across width, y = along travel tangent).
 * - colorAndBoost: linear emission tint RGB and intensity multiplier in alpha.
 * - dist:          world-space distance from camera for atmospheric fade.
 */
struct PacketOut {
   float4 position [[position]];
   float2 localQuad;
   float4 colorAndBoost;
   float dist;
};

/**
 * Expands each instanced optical packet into a camera-facing ribbon aligned to its travel tangent.
 * - quadVerts: device buffer of unit quad corners in [-1, 1].
 * - instances: device buffer of per-packet PacketInstanceData records.
 * - u:         per-frame world uniforms.
 * - vid:       quad corner vertex index.
 * - iid:       packet instance index.
 * - Returns:   PacketOut stage payload for packetFragment.
 */
vertex PacketOut packetVertex(
   const device float2 *quadVerts [[buffer(0)]],
   const device PacketInstanceData *instances [[buffer(1)]],
   constant MetropolisFrameUniforms &u [[buffer(2)]],
   uint vid [[vertex_id]],
   uint iid [[instance_id]]
) {
   float2 q = quadVerts[vid];
   PacketInstanceData inst = instances[iid];

   float3 p = inst.positionAndLength.xyz;
   float len = inst.positionAndLength.w;
   float3 t = safeNormalize(inst.tangentAndWidth.xyz, float3(0.0f, 0.0f, 1.0f));
   float wid = inst.tangentAndWidth.w;

   if (u.flags.x < 0.0f) {
      p.y = -p.y;
      t.y = -t.y;
   }

   float3 camPos = u.cameraPosAndTime.xyz;
   float3 toCam = safeNormalize(camPos - p, float3(0.0f, 0.0f, 1.0f));
   float3 side = cross(t, toCam);
   float sl = length(side);
   side = sl > kSmallEpsilon ? (side / sl) : float3(1.0f, 0.0f, 0.0f);

   float3 wp = p + t * (q.y * len * 0.5f) + side * (q.x * wid);
   PacketOut out;
   out.localQuad = q;
   out.colorAndBoost = inst.colorAndBoost;
   out.dist = length(camPos - wp);
   out.position = u.viewProjection * float4(wp, 1.0f);
   return out;
}

/**
 * Shades an elongated drifting optical data mote with a hot luminous head and softly feathered tail.
 * - in:      interpolated PacketOut stage payload.
 * - Returns: sanitized linear HDR packet color and alpha.
 */
fragment float4 packetFragment(PacketOut in [[stage_in]]) {
   // Delicate translucent drifting optical data mote (soft feathered tail, never blinding)
   float u = in.localQuad.y * 0.5f + 0.5f;
   float tail = pow(max(smoothstep(0.0f, kPacketTailEnd, u), kEpsilon), kPacketTailPow)
      * smoothstep(1.0f, kPacketTailHeadCut, u);
   float head = exp(-pow((u - kPacketHeadCenter) * kPacketHeadSharpness, 2.0f));
   float acrossCore = exp(-pow(in.localQuad.x * kPacketAcrossCoreSharpness, 2.0f));
   float acrossHalo = exp(-pow(in.localQuad.x * kPacketAcrossHaloSharpness, 2.0f));
   float edgeMask = smoothstep(1.0f, kPacketEdgeXInner, abs(in.localQuad.x))
      * smoothstep(1.0f, kPacketEdgeYInner, abs(in.localQuad.y));
   float core = (tail * kPacketTailWeight * acrossCore + head * kPacketHeadWeight * acrossHalo) * edgeMask;

   float distFade = exp(-in.dist * kPacketDistFadeDecay);
   float3 col = mix(in.colorAndBoost.rgb, kPacketHotCoreWhite, clamp(head * acrossCore * kPacketHotCoreMix, 0.0f, 1.0f))
      * in.colorAndBoost.a * core * distFade * kPacketColorGain;
   col = sanitizeHdr(col, kPacketHdrMax);
   float alpha = clamp(core * distFade * kPacketAlphaGain, 0.0f, 1.0f);
   if (alpha < kPacketAlphaDiscardMin) {
      discard_fragment();
   }
   return float4(col, alpha);
}

// ---------------------------------------------------------------------------
// 6. HOLOGRAPHIC FX (Shockwave Vortex, Orbital Halos, God-Rays, Mist, Beacon)
// ---------------------------------------------------------------------------
constant int kFxTypeShockwave = 0;
constant int kFxTypeOrbitalHalo = 1;
constant int kFxTypeGodRay = 2;
constant int kFxTypeMistPlume = 3;

// Bottleneck Peer shockwave vortex ring constants (fxType == 0)
constant float kShockInnerRadius = 0.16f;
constant float kShockSpinBase = 0.95f;
constant float kShockSpinSpike = 0.55f;
constant float kShockSpinParam = 2.1f;
constant float kShockSwirl1AngFreq = 2.5f;
constant float kShockSwirl1RadTwist = 4.5f;
constant float kShockSwirl1RadFreq = 6.0f;
constant float kShockSwirl1TimeSpeed = 1.1f;
constant float kShockSwirl2AngFreq = 5.0f;
constant float kShockSwirl2SpinScale = 1.4f;
constant float kShockSwirl2RadTwist = 3.0f;
constant float kShockSwirl2RadFreq = 9.0f;
constant float kShockSwirl2TimeSpeed = 0.8f;
constant float kShockRing1Center = 0.34f;
constant float kShockRing1Sharpness = 18.0f;
constant float kShockRing2Center = 0.62f;
constant float kShockRing2Sharpness = 14.0f;
constant float kShockRing3Center = 0.86f;
constant float kShockRing3Sharpness = 13.0f;
constant float kShockWaveBaseSpeed = 0.28f;
constant float kShockWaveSpikeSpeed = 0.14f;
constant float kShockWaveParamOffset = 0.33f;
constant float kShockPulseStartR = 0.24f;
constant float kShockPulseSpanR = 0.72f;
constant float kShockPulseSharpness = 22.0f;
constant float kShockArcLo = 0.28f;
constant float kShockArcHi = 0.82f;
constant float kShockArcSwirl1Weight = 0.68f;
constant float kShockArcSwirl2Weight = 0.42f;
constant float kShockRing1Weight = 1.35f;
constant float kShockRing2Weight = 1.15f;
constant float kShockRing3Weight = 0.85f;
constant float kShockPulseWeight = 1.45f;
constant float kShockBodyBase = 0.52f;
constant float kShockBodyArcGain = 0.85f;
constant float kShockHaloOuterFade = 0.28f;
constant float kShockHaloInnerFade = 0.35f;
constant float kShockHaloWeight = 0.42f;
constant float kShockIntensityBase = 0.72f;
constant float kShockIntensitySpike = 0.30f;
constant float kShockColorRing1Mix = 0.40f;
constant float kShockColorPulseMix = 0.55f;
constant float kShockColorSwirl2Mix = 0.22f;
constant float kShockColorGain = 0.95f;
constant float kShockHdrMax = 1.55f;
constant float kShockAlphaScale = 0.62f;
constant float kShockAlphaDiscardMin = 0.004f;

// Primary Host orbital holographic halo constants (fxType == 1)
constant float kHaloInnerRadius = 0.42f;
constant float kHaloSpinBase = 0.45f;
constant float kHaloSpinParam = 0.25f;
constant float kHaloMainCenter = 0.82f;
constant float kHaloMainSharpness = 42.0f;
constant float kHaloSubCenter = 0.68f;
constant float kHaloSubSharpness = 55.0f;
constant float kHaloSubWeight = 0.65f;
constant float kHaloTickDuty = 0.45f;
constant float kHaloTickCount = 12.0f;
constant float kHaloTickCenter = 0.75f;
constant float kHaloTickSharpness = 28.0f;
constant float kHaloTickWeight = 0.55f;
constant float kHaloSegLo = -0.3f;
constant float kHaloSegHi = 0.6f;
constant float kHaloSegFreq = 3.0f;
constant float kHaloSegAmp = 0.65f;
constant float kHaloSegBase = 0.35f;
constant float kHaloDiscardMin = 0.015f;
constant float kHaloColorGain = 1.95f;

// Primary Host diagonal volumetric god-ray constants (fxType == 2)
constant float kGodRayHorizPow = 2.2f;
constant float kGodRayVertFadeIn = 0.28f;
constant float kGodRayVertPow = 1.35f;
constant float kGodRayNoiseBase = 0.68f;
constant float kGodRayNoiseAmp = 0.32f;
constant float kGodRayNoiseFreqX = 5.0f;
constant float kGodRayNoiseParamX = 3.1f;
constant float kGodRayNoiseFreqY = 2.5f;
constant float kGodRayNoiseDriftY = 0.06f;
constant float kGodRayDiscardMin = 0.003f;
constant float kGodRayGain = 0.42f;

// Low-altitude ground mist plume constants (fxType == 3)
constant float kMistCamFadeNear = 38.0f;
constant float kMistCamFadeFar = 90.0f;
constant float kMistCamDiscardMin = 0.004f;
constant float kMistRadFadePow = 2.3f;
constant float kMistWispFreq = 3.2f;
constant float kMistWispSpeedX = 0.025f;
constant float kMistWispParamX = 4.7f;
constant float kMistWispSpeedY = -0.015f;
constant float kMistMaxOpacity = 0.14f;
constant float kMistWispLo = 0.20f;
constant float kMistWispHi = 0.86f;
constant float kMistDensityDiscardMin = 0.003f;

// Offline Lattice pulsing aviation warning beacon constants (fxType == 4)
constant float kBeaconPulseBase = 0.65f;
constant float kBeaconPulseAmp = 0.35f;
constant float kBeaconPulseFreq = 2.6f;
constant float kBeaconCoreSharpness = 72.0f;
constant float kBeaconCoreWeight = 1.15f;
constant float kBeaconHaloDecay = 6.5f;
constant float kBeaconHaloWeight = 0.42f;
constant float kBeaconStreakYDecay = 32.0f;
constant float kBeaconStreakXDecay = 4.2f;
constant float kBeaconStreakWeight = 0.28f;
constant float3 kBeaconHotTint = float3(1.0f, 0.62f, 0.54f);
constant float kBeaconHotMixScale = 0.35f;
constant float kBeaconHdrMax = 1.45f;
constant float kBeaconAlphaScale = 0.85f;

/**
 * Rasterizer output for holographic FX quads (shockwave vortex, orbital halos, god-rays, mist, aviation beacon).
 * - position: clip-space vertex position.
 * - uv:       normalized quad UV in [0, 1].
 * - worldPos: world-space position used for camera proximity attenuation.
 */
struct RingOut {
   float4 position [[position]];
   float2 uv;
   float3 worldPos;
};

/**
 * Transforms unit FX quad vertices by the per-effect model matrix and optional planar reflection mirroring.
 * - quadVerts: device buffer of FXQuadVertexData unit quad vertices.
 * - frame:     per-frame world uniforms.
 * - fx:        per-draw holographic FX uniform payload.
 * - vid:       vertex index.
 * - Returns:   RingOut stage payload for ringFragment.
 */
vertex RingOut ringVertex(
   const device FXQuadVertexData *quadVerts [[buffer(0)]],
   constant MetropolisFrameUniforms &frame [[buffer(1)]],
   constant MetropolisFXUniforms &fx [[buffer(2)]],
   uint vid [[vertex_id]]
) {
   FXQuadVertexData v = quadVerts[vid];
   float4 wp = fx.modelMatrix * float4(v.posAndUv.xy, 0.0f, 1.0f);
   if (frame.flags.x < 0.0f) {
      wp.y = -wp.y;
   }
   RingOut out;
   out.uv = v.posAndUv.zw;
   out.worldPos = wp.xyz;
   out.position = frame.viewProjection * wp;
   return out;
}

/**
 * Evaluates procedural holographic FX selected by fx.colorBAndType.w:
 * - 0: Bottleneck Peer molten shockwave vortex rings.
 * - 1: Primary Host spinning holographic orbital halos.
 * - 2: Primary Host diagonal volumetric god-ray shafts.
 * - 3: Camera-attenuated drifting low-altitude ground mist plumes.
 * - 4: Offline Lattice pulsing aviation warning beacon.
 * - in:      interpolated RingOut stage payload.
 * - frame:   per-frame world uniforms.
 * - fx:      per-draw holographic FX uniform payload.
 * - Returns: linear HDR effect color and alpha.
 */
fragment float4 ringFragment(
   RingOut in [[stage_in]],
   constant MetropolisFrameUniforms &frame [[buffer(0)]],
   constant MetropolisFXUniforms &fx [[buffer(1)]]
) {
   float2 p = in.uv * 2.0f - 1.0f;
   float r = length(p);
   float ang = atan2(p.y, p.x);

   float time = frame.cameraPosAndTime.w;
   float spike = frame.flags.y;
   float fxParam = fx.colorAAndParam.w;
   int fxType = int(fx.colorBAndType.w + 0.5f);
   float3 colorA = fx.colorAAndParam.xyz;
   float3 colorB = fx.colorBAndType.xyz;

   if (fxType == kFxTypeShockwave) {
      // Swirling molten crimson Bottleneck Peer shockwave vortex rings
      if (r > 1.0f || r < kShockInnerRadius) {
         discard_fragment();
      }
      float spin = time * (kShockSpinBase + spike * kShockSpinSpike) + fxParam * kShockSpinParam;
      float sw = fbm4(float2(
         ang * kShockSwirl1AngFreq - spin + r * kShockSwirl1RadTwist,
         r * kShockSwirl1RadFreq - time * kShockSwirl1TimeSpeed
      ));
      float sw2 = fbm4(float2(
         ang * kShockSwirl2AngFreq + spin * kShockSwirl2SpinScale - r * kShockSwirl2RadTwist,
         r * kShockSwirl2RadFreq + time * kShockSwirl2TimeSpeed
      ));

      float ring1 = exp(-pow((r - kShockRing1Center) * kShockRing1Sharpness, 2.0f));
      float ring2 = exp(-pow((r - kShockRing2Center) * kShockRing2Sharpness, 2.0f));
      float ring3 = exp(-pow((r - kShockRing3Center) * kShockRing3Sharpness, 2.0f));
      float waveR = fract(time * (kShockWaveBaseSpeed + spike * kShockWaveSpikeSpeed) + fxParam * kShockWaveParamOffset);
      float pulseRing = exp(-pow((r - (kShockPulseStartR + waveR * kShockPulseSpanR)) * kShockPulseSharpness, 2.0f)) * (1.0f - waveR);

      float arcs = smoothstep(kShockArcLo, kShockArcHi, sw * kShockArcSwirl1Weight + sw2 * kShockArcSwirl2Weight);
      float body = (ring1 * kShockRing1Weight + ring2 * kShockRing2Weight + ring3 * kShockRing3Weight + pulseRing * kShockPulseWeight)
         * (kShockBodyBase + kShockBodyArcGain * arcs);
      float halo = smoothstep(1.0f, kShockHaloOuterFade, r) * smoothstep(kShockInnerRadius, kShockHaloInnerFade, r)
         * sw * kShockHaloWeight;

      float rawLoad = clamp(frame.flags.w, 0.0f, 1.0f);
      float smoothFade = rawLoad * rawLoad * (kHermiteCubicCoeff - 2.0f * rawLoad);
      float intensity = (body + halo) * (kShockIntensityBase + spike * kShockIntensitySpike) * smoothFade;
      float colorBlend = clamp(
         ring1 * kShockColorRing1Mix + pulseRing * kShockColorPulseMix + sw2 * kShockColorSwirl2Mix,
         0.0f,
         1.0f
      );
      float3 col = sanitizeHdr(mix(colorA, colorB, colorBlend) * intensity * kShockColorGain, kShockHdrMax);
      float alpha = clamp(intensity * kShockAlphaScale, 0.0f, 1.0f);
      if (alpha < kShockAlphaDiscardMin) {
         discard_fragment();
      }
      return float4(col, alpha);
   } else if (fxType == kFxTypeOrbitalHalo) {
      // Primary Host spinning cyan holographic orbital halos
      if (r > 1.0f || r < kHaloInnerRadius) {
         discard_fragment();
      }
      float a = ang + time * (kHaloSpinBase + fxParam * kHaloSpinParam);
      float rMain = exp(-pow((r - kHaloMainCenter) * kHaloMainSharpness, 2.0f));
      float rSub = exp(-pow((r - kHaloSubCenter) * kHaloSubSharpness, 2.0f)) * kHaloSubWeight;
      float ticks = step(kHaloTickDuty, fract(a * kHaloTickCount / kTwoPi))
         * exp(-pow((r - kHaloTickCenter) * kHaloTickSharpness, 2.0f)) * kHaloTickWeight;
      float segMask = smoothstep(kHaloSegLo, kHaloSegHi, sin(a * kHaloSegFreq + fxParam * 2.0f)) * kHaloSegAmp + kHaloSegBase;
      float val = (rMain + rSub + ticks) * segMask;
      if (val < kHaloDiscardMin) {
         discard_fragment();
      }
      float3 col = mix(colorA, colorB, rMain) * val * kHaloColorGain;
      return float4(col, clamp(val, 0.0f, 1.0f));
   } else if (fxType == kFxTypeGodRay) {
      // Soft diagonal volumetric god-ray light shafts behind Primary Host
      float horizFade = pow(max(0.0f, 1.0f - abs(p.x)), kGodRayHorizPow);
      float vertFade = smoothstep(0.0f, kGodRayVertFadeIn, in.uv.y) * pow(max(0.0f, 1.0f - in.uv.y), kGodRayVertPow);
      float rayTex = kGodRayNoiseBase + kGodRayNoiseAmp * valueNoise(float2(
         in.uv.x * kGodRayNoiseFreqX + fxParam * kGodRayNoiseParamX,
         in.uv.y * kGodRayNoiseFreqY - time * kGodRayNoiseDriftY
      ));
      float val = horizFade * vertFade * rayTex * fxParam;
      if (val < kGodRayDiscardMin) {
         discard_fragment();
      }
      return float4(colorA * val * kGodRayGain, val * kGodRayGain);
   } else if (fxType == kFxTypeMistPlume) {
      // Camera-safe drifting low-altitude ground mist plumes (smooth camera attenuation + capped max opacity)
      if (r > 1.0f) {
         discard_fragment();
      }
      float camDist = length(in.worldPos - frame.cameraPosAndTime.xyz);
      float camFade = smoothstep(kMistCamFadeNear, kMistCamFadeFar, camDist);
      if (camFade < kMistCamDiscardMin) {
         discard_fragment();
      }
      float radFade = pow(max(0.0f, 1.0f - r), kMistRadFadePow);
      float wisp = fbm4(in.uv * kMistWispFreq + float2(time * kMistWispSpeedX + fxParam * kMistWispParamX, time * kMistWispSpeedY));
      float density = min(kMistMaxOpacity, radFade * smoothstep(kMistWispLo, kMistWispHi, wisp) * kMistMaxOpacity * camFade);
      if (density < kMistDensityDiscardMin) {
         discard_fragment();
      }
      return float4(colorA * density, density);
   } else {
      // Offline Lattice outer-rim pulsing red aviation beacon (strictly clamped to avoid white bloom orb)
      if (r > 1.0f) {
         discard_fragment();
      }
      float pulse = kBeaconPulseBase + kBeaconPulseAmp * sin(time * kBeaconPulseFreq);
      float core = exp(-r * r * kBeaconCoreSharpness) * kBeaconCoreWeight;
      float halo = exp(-r * kBeaconHaloDecay) * kBeaconHaloWeight;
      float streak = exp(-abs(p.y) * kBeaconStreakYDecay) * exp(-abs(p.x) * kBeaconStreakXDecay) * kBeaconStreakWeight;
      float val = (core + halo + streak) * pulse;
      float3 col = sanitizeHdr(mix(colorA, kBeaconHotTint, clamp(core * kBeaconHotMixScale, 0.0f, 1.0f)) * val, kBeaconHdrMax);
      return float4(col, clamp(val * kBeaconAlphaScale, 0.0f, 1.0f));
   }
}

// ---------------------------------------------------------------------------
// 7. DUAL-STAGE SEPARABLE GAUSSIAN HDR BLOOM & ACES FILMIC COMPOSITE
// ---------------------------------------------------------------------------
constant float kBloomSoftKnee = 0.22f;
constant float kBloomThreshold = 0.88f;
constant float kBloomKneeDenomFactor = 4.0f;
constant float kBloomExtractMax = 1.4f;
constexpr constant int kBloomBlurTapCount = 5;
constant float kBloomGaussianWeights[kBloomBlurTapCount] = {
   0.227027f,
   0.1945946f,
   0.1216216f,
   0.054054f,
   0.016216f
};
constant float kCompChromaticAberration = 0.0018f;
constant float kCompBloomTightWeight = 0.16f;
constant float kCompBloomWideWeight = 0.18f;
constant float kCompEdrActiveThreshold = 1.05f;
constant float kCompHdrSceneClamp = 6.0f;
constant float kCompSdrSceneClamp = 3.0f;
constant float kCompHdrBloomClamp = 2.4f;
constant float kCompSdrBloomClamp = 1.2f;
constant float kCompExposureBase = 1.10f;
constant float kCompNightExposureDim = 0.14f;
constant float kCompVignetteInner = 0.28f;
constant float kCompVignetteOuter = 1.05f;
constant float2 kCompVignetteScale = float2(1.18f, 1.05f);
constant float kCompVignetteFloor = 0.62f;
constant float kCompEdrPeakMax = 4.5f;
constant float kCompEdrHighlightKnee = 0.85f;
constant float kCompEdrHighlightRolloff = 0.45f;
constant float kCompExtendedLinearFlag = 0.5f;

/**
 * Extracts soft-knee bright HDR highlights above kBloomThreshold for the dual-stage Gaussian bloom pyramid.
 * - in:            interpolated fullscreen UV.
 * - sceneTex:      main linear HDR scene color target.
 * - linearSampler: bilinear clamp sampler.
 * - Returns:       clamped bloom prefilter RGB radiance.
 */
fragment float4 bloomExtractFragment(
   FullscreenOut in [[stage_in]],
   texture2d<float> sceneTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float3 c = sanitizeHdr(sceneTex.sample(linearSampler, in.uv).rgb, kHdrSceneMax);
   float lum = dot(c, kRec709Luminance);
   float rq = clamp(lum - kBloomThreshold + kBloomSoftKnee, 0.0f, 2.0f * kBloomSoftKnee);
   rq = (rq * rq) / (kBloomKneeDenomFactor * kBloomSoftKnee + kSmallEpsilon);
   float w = max(rq, lum - kBloomThreshold) / max(lum, kSmallEpsilon);
   return float4(min(c * max(w, 0.0f), float3(kBloomExtractMax)), 1.0f);
}

/**
 * Performs a 9-tap separable Gaussian blur along u.texelDirection for tight and wide HDR bloom passes.
 * - in:            interpolated fullscreen UV.
 * - u:             blur pass uniforms carrying UV step vector.
 * - sourceTex:     input bloom mip texture.
 * - linearSampler: bilinear clamp sampler.
 * - Returns:       horizontally or vertically blurred bloom RGB.
 */
fragment float4 bloomBlurFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisBlurUniforms &u [[buffer(0)]],
   texture2d<float> sourceTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float3 sum = sourceTex.sample(linearSampler, in.uv).rgb * kBloomGaussianWeights[0];
   for (int i = 1; i < kBloomBlurTapCount; i++) {
      float2 offset = u.texelDirection * float(i);
      sum += sourceTex.sample(linearSampler, in.uv + offset).rgb * kBloomGaussianWeights[i];
      sum += sourceTex.sample(linearSampler, in.uv - offset).rgb * kBloomGaussianWeights[i];
   }
   return float4(sum, 1.0f);
}

/**
 * Combines the HDR scene buffer with tight and wide bloom passes, applies subtle radial chromatic aberration,
 * ACES Filmic tonemapping (with optional Apple EDR extended-range highlight shoulder), vignette, and SDR gamma.
 * - in:            interpolated fullscreen UV.
 * - u:             composite uniforms (exposure, EDR headroom, virtual multi-monitor UV rect).
 * - sceneTex:      linear HDR scene color target.
 * - bloomTightTex: tight-radius Gaussian bloom buffer.
 * - bloomWideTex:  wide-radius Gaussian bloom buffer.
 * - linearSampler: bilinear clamp sampler.
 * - Returns:       final display-ready linear EDR or gamma-encoded SDR RGBA.
 */
fragment float4 compositeFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisCompositeUniforms &u [[buffer(0)]],
   texture2d<float> sceneTex [[texture(0)]],
   texture2d<float> bloomTightTex [[texture(1)]],
   texture2d<float> bloomWideTex [[texture(2)]],
   sampler linearSampler [[sampler(0)]]
) {
   float2 virtualUv = u.virtualUvRect.xy + in.uv * u.virtualUvRect.zw;
   float2 centered = virtualUv - 0.5f;
   float r2 = dot(centered, centered);
   float2 caOff = centered * (kCompChromaticAberration * r2);

   float3 hdr;
   hdr.r = sceneTex.sample(linearSampler, in.uv + caOff).r;
   hdr.g = sceneTex.sample(linearSampler, in.uv).g;
   hdr.b = sceneTex.sample(linearSampler, in.uv - caOff).b;

   float3 bloom = bloomTightTex.sample(linearSampler, in.uv).rgb * kCompBloomTightWeight
      + bloomWideTex.sample(linearSampler, in.uv).rgb * kCompBloomWideWeight;

   bool hdrActive = u.edrHeadroom > kCompEdrActiveThreshold;
   float hdrClamp = hdrActive ? kCompHdrSceneClamp : kCompSdrSceneClamp;
   float bloomClamp = hdrActive ? kCompHdrBloomClamp : kCompSdrBloomClamp;
   float3 col = (sanitizeHdr(hdr, hdrClamp) + sanitizeHdr(bloom, bloomClamp)) * u.luminanceScale;
   col *= (kCompExposureBase - u.nightFactor * kCompNightExposureDim);

   float vig = 1.0f - smoothstep(kCompVignetteInner, kCompVignetteOuter, length(centered * kCompVignetteScale));

   if (u.isExtendedLinear > kCompExtendedLinearFlag) {
      float peak = hdrActive ? min(u.edrHeadroom, kCompEdrPeakMax) : 1.0f;
      float3 baseLinear = acesFilmic(col);
      if (hdrActive) {
         float lum = dot(col, kRec709Luminance);
         float excess = max(0.0f, lum - kCompEdrHighlightKnee);
         float boost = (excess / (1.0f + excess * kCompEdrHighlightRolloff)) * max(0.0f, peak - 1.0f);
         float3 chroma = col / max(lum, kSmallEpsilon);
         baseLinear = min(baseLinear + chroma * boost, float3(peak));
      }
      baseLinear *= mix(kCompVignetteFloor, 1.0f, vig);
      return float4(max(baseLinear, float3(0.0f)), 1.0f);
   }

   col = acesFilmic(col);
   col = pow(max(col, float3(kEpsilon)), float3(1.0f / kSrgbGamma));
   col *= mix(kCompVignetteFloor, 1.0f, vig);
   return float4(clamp(col, 0.0f, 1.0f), 1.0f);
}

// ---------------------------------------------------------------------------
// 8. CORETEXT HUD OVERLAY COMPOSITE (WITH OLED DRIFT & LINEAR EDR CALIBRATION)
// ---------------------------------------------------------------------------

/**
 * Generates a fullscreen triangle at near depth Z = 0.0 for compositing the CoreText HUD overlay.
 * - vid:     vertex index in {0, 1, 2}.
 * - Returns: FullscreenOut with screen-space UVs and near-plane clip coordinates.
 */
vertex FullscreenOut overlayVertex(uint vid [[vertex_id]]) {
   FullscreenOut out;
   float2 uv = float2(float((vid & 1u) * 2u), float((vid >> 1u) * 2u));
   out.uv = uv;
   out.position = float4(uv.x * 2.0f - 1.0f, 1.0f - uv.y * 2.0f, 0.0f, 1.0f);
   return out;
}

/**
 * Composites the premultiplied CoreText HUD texture with OLED pixel-drift shifting, master opacity,
 * and optional sRGB-to-linear EDR UI luminance scaling.
 * - in:            interpolated fullscreen UV.
 * - u:             overlay uniforms (uvShift, opacity, edrUiScale).
 * - hudTex:        premultiplied CoreText HUD texture.
 * - linearSampler: bilinear clamp sampler.
 * - Returns:       premultiplied HUD RGBA for alpha-blending onto the final swapchain drawable.
 */
fragment float4 overlayFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisOverlayUniforms &u [[buffer(0)]],
   texture2d<float> hudTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float2 shiftedUv = in.uv - u.uvShift;
   if (shiftedUv.x < 0.0f || shiftedUv.x > 1.0f || shiftedUv.y < 0.0f || shiftedUv.y > 1.0f) {
      return float4(0.0f);
   }
   float4 sample = hudTex.sample(linearSampler, shiftedUv);
   if (u.edrUiScale > 0.0f && sample.a > kSmallEpsilon) {
      float3 unpremul = clamp(sample.rgb / sample.a, 0.0f, 1.0f);
      float3 linearRgb = pow(max(unpremul, float3(kEpsilon)), float3(kSrgbGamma)) * u.edrUiScale;
      float alpha = sample.a * u.opacity;
      return float4(linearRgb * alpha, alpha);
   }
   return sample * u.opacity;
}
