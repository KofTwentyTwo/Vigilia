#include <metal_stdlib>
#include "ShaderTypes.h"

using namespace metal;

// ---------------------------------------------------------------------------
// SHARED MATHEMATICAL, HASH, PBR & ARCHITECTURAL CONSTANTS
// ---------------------------------------------------------------------------
constant float kPi = 3.14159265359f;
constant float kTwoPi = 6.28318530718f;
constant float kHalfScale = 0.5f;
constant float kDoubleScale = 2.0f;
constant float kInvSqrt2 = 0.70710678f;
constant float kSafeLenSqEpsilon = 1e-10f;
constant float kEpsilon = 1e-5f;
constant float kSmallEpsilon = 1e-4f;
constant float kMinNdotV = 0.001f;
constant float kDirectMinNdotV = 0.002f;
constant float kSmoothstepCubicA = 3.0f;
constant float kSmoothstepCubicB = 2.0f;
constant float kUvClampMin = 0.002f;
constant float kUvClampMax = 0.998f;
constant float kHdrSceneMax = 2.2f;
constant float kSrgbGamma = 2.2f;
constant float3 kRec709Luminance = float3(0.2126f, 0.7152f, 0.0722f);
constant float3 kDielectricF0 = float3(0.04f, 0.04f, 0.04f);
constant float3 kGlassDielectricF0 = float3(0.068f, 0.074f, 0.084f);

// Integer avalanche hash & continuous float hash constants (zero moire/banding)
constant uint kHashXorSeed = 61u;
constant uint kHashShift16 = 16u;
constant uint kHashMul9 = 9u;
constant uint kHashShift4 = 4u;
constant uint kHashMulPrime = 0x27d4eb2du;
constant uint kHashShift15 = 15u;
constant int kHashCoordBias = 65536;
constant uint kHashPrimeA = 374761393u;
constant uint kHashPrimeB = 668265263u;
constant uint kHashPrimeC = 2246822519u;
constant uint kHashPrimeSalt = 3266489917u;
constant uint kHashMantissaMask = 0x00FFFFFFu;
constant float kHashInvScale = 1.0f / 16777216.0f;

constant float2 kSkyHashScale = float2(123.34f, 456.21f);
constant float kSkyHashOffset = 45.32f;
constant float2 kFloorHashScale = float2(234.34f, 435.345f);
constant float kFloorHashOffset = 34.23f;
constant float2 kFxHashScale = float2(127.1f, 311.7f);
constant float kFxHashOffset = 34.5f;
constant float kFloatHashScale = 0.1031f;
constant float kFloatHashBias2D = 33.33f;

constant float kFbmRotCos = 0.80f;
constant float kFbmRotSin = 0.60f;
constant int kFbmSkyOctaves = 5;
constant float kFbmSkyLacunarity = 2.04f;
constant int kFbm4Octaves = 4;
constant float kFbm4Lacunarity = 2.05f;

// Architectural hero role thresholds matching CityVertexData.normalAndRole.w
constant float kRoleBackgroundThreshold = 0.5f;
constant float kRolePrimaryHost = 1.5f;
constant float kRoleBottleneckPeer = 2.5f;
constant float kRoleSecondaryPeer = 3.5f;
constant float kRoleTertiaryPeer = 4.5f;
constant float kHotActiveThreshold = 0.5f;
constant float kStandbyLoadThreshold = 0.005f;

// Building part-type thresholds matching CityVertexData.uvAndTowerMeta.w
constant float kViaductBldIdMin = 499.0f;
constant float kWallNormalYMax = 0.55f;
constant float kRefUpNormalYLimit = 0.92f;
constant float kPartPilasterMin = 0.5f;
constant float kPartMastMin = 1.5f;
constant float kPartMastMax = 2.5f;
constant float kPartCoveMin = 2.5f;
constant float kPartCoveMax = 3.5f;
constant float kPartLatticeMin = 3.5f;
constant float kPartLouverMin = 4.5f;
constant float kPartNetworkMin = 5.5f;
constant float kPartMemoryMin = 6.5f;
constant float kPartSsdMin = 7.5f;
constant float kPartHddMin = 8.5f;
constant float kPartFoundationMin = 9.5f;
constant float3 kFoundationStoneDark = float3(0.068f, 0.075f, 0.086f);
constant float3 kFoundationStoneLight = float3(0.115f, 0.124f, 0.138f);
constant float3 kFoundationDeckAlbedo = float3(0.056f, 0.063f, 0.074f);
constant float3 kFoundationTidalTint = float3(0.026f, 0.036f, 0.035f);
constant float kFoundationCourseHeight = 1.05f;
constant float kFoundationBlockWidth = 2.50f;
constant float kFoundationDeckGrid = 2.40f;
constant float kFoundationMetallic = 0.05f;
constant float kFoundationRoughMin = 0.68f;
constant float kFoundationRoughMax = 0.86f;

// Live CPU/GPU window load and hardware subsystem wing constants
constant uint kMaxHeroTelemetrySlotsU = 16u;
constant float kSatelliteIdMin = 49.5f;
constant float kSatelliteIdMax = 56.5f;
constant float kGpuZoneSplitNorm = 0.60f;
constant float kOccHeroMinLit = 0.08f;
constant float kOccHeroLoadRange = 0.56f;
constant float kOccHeroHotBonus = 0.06f;
constant float kOccHeroMaxLit = 0.72f;
constant uint kSaltRoomActivity = 17u;
constant uint kSaltPaneTiltX = 29u;
constant uint kSaltPaneTiltY = 31u;
constant float kPaneOilCanAmpX = 0.034f;
constant float kPaneOilCanAmpY = 0.028f;
constant float kMechFloorMinTowerH = 22.0f;
constant int kMechFloorPeriod = 12;
constant int kMechFloorOffset = 10;
constant float3 kSatOxideRustColor = float3(0.095f, 0.056f, 0.038f);
constant float3 kSatWeatheredGlassAlbedo = float3(0.032f, 0.038f, 0.044f);
constant float kSatWeatheredRoughness = 0.72f;
constant float kSatFlickerRoomThresh = 0.945f;
constant float3 kSatFlickerColor = float3(0.58f, 0.42f, 0.26f);
constant float kSatErodeDecayStart = 0.35f;
constant float kSatErodeHeightMin = 0.55f;
constant float kSatSurgeSplashExtra = 4.6f;
constant float kRackActivityGainBase = 0.04f;
constant float kRackActivityGainScale = 0.16f;
constant float kRoomActivityBreathAmp = 0.24f;
constant float kRoomActivityBreathCarrierSpeed = 3.2f;
constant float kGpuWaveCarrierSpeed = 4.6f;
constant float kGpuWaveYFreq = 0.16f;
constant float kGpuHotColorLow = 0.72f;
constant float kGpuHotColorHigh = 0.94f;
constant float3 kRoomGpuTensorCyan = float3(0.46f, 0.88f, 1.00f);
constant float3 kRoomGpuTensorViolet = float3(0.66f, 0.72f, 1.00f);
constant float kGpuRoomTintMix = 0.48f;

constant float3 kNetArrayAlbedo = float3(0.036f, 0.044f, 0.056f);
constant float kNetArrayMetallic = 0.88f;
constant float kNetArrayRoughness = 0.24f;
constant float kNetRingFreq = 10.0f;
constant float kNetWaveCount = 2.5f;
constant float kNetWaveCarrierSpeed = 2.45f;
constant float kNetDownlinkSpeedRatio = 0.86f;
constant float kNetWaveSharpness = 4.0f;
constant float kNetIdleGain = 0.14f;
constant float kNetActiveGain = 1.25f;
constant float kNetBeaconStartUv = 0.88f;
constant float kNetBeaconCarrierSpeed = 4.2f;
constant float kNetBeaconGain = 0.95f;
constant float3 kNetUplinkColor = float3(0.28f, 0.86f, 1.00f);
constant float3 kNetDownlinkColor = float3(0.76f, 0.95f, 1.00f);

constant float3 kMemChassisAlbedo = float3(0.032f, 0.038f, 0.048f);
constant float kMemChassisMetallic = 0.84f;
constant float kMemChassisRoughness = 0.28f;
constant float kMemSlotCount = 16.0f;
constant float kMemSlotEdgeLow = 0.16f;
constant float kMemSlotEdgeHigh = 0.84f;
constant float kMemFillFeather = 0.025f;
constant float kMemWarnStart = 0.74f;
constant float kMemWarnEnd = 0.88f;
constant float kMemCritStart = 0.88f;
constant float kMemCritEnd = 0.96f;
constant float3 kMemNormalColor = float3(0.22f, 0.72f, 1.00f);
constant float kMemBusPulseFreq = 3.0f;
constant float kMemBusPulseSpeed = 3.8f;
constant float kMemBusPulseBase = 0.74f;
constant float kMemBusPulseIdleAmp = 0.08f;
constant float kMemBusPulseActAmp = 0.34f;
constant float kMemBusBurstGain = 0.58f;
constant float kMemFillGain = 0.86f;
constant float kMemMeniscusSharpness = 26.0f;
constant float kMemMeniscusGain = 0.75f;
constant float kMemUnlitEdgeGain = 0.06f;

constant float3 kSsdChassisAlbedo = float3(0.024f, 0.032f, 0.038f);
constant float kSsdChassisMetallic = 0.82f;
constant float kSsdChassisRoughness = 0.22f;
constant float kSsdBayCount = 12.0f;
constant float kSsdBayEdgeLow = 0.14f;
constant float kSsdBayEdgeHigh = 0.86f;
constant float kSsdFillFeather = 0.025f;
constant float kSsdHighFillStart = 0.82f;
constant float kSsdHighFillEnd = 0.95f;
constant float3 kSsdFillColor = float3(0.14f, 0.92f, 0.68f);
constant float3 kSsdStrobeColor = float3(0.68f, 1.00f, 0.90f);
constant float kSsdStrobeFreq = 14.0f;
constant float kSsdStrobeCarrierSpeed = 7.4f;
constant float kSsdStrobeSharpness = 5.0f;
constant float kSsdFillGain = 0.76f;
constant float kSsdStrobeGain = 1.15f;
constant float kSsdUnlitEdgeGain = 0.05f;

constant float3 kHddChassisAlbedo = float3(0.038f, 0.040f, 0.044f);
constant float kHddChassisMetallic = 0.86f;
constant float kHddChassisRoughness = 0.34f;
constant float kHddPlatterCount = 10.0f;
constant float kHddPlatterEdgeLow = 0.18f;
constant float kHddPlatterEdgeHigh = 0.82f;
constant float kHddFillFeather = 0.025f;
constant float3 kHddFillColor = float3(0.96f, 0.66f, 0.18f);
constant float3 kHddSeekColor = float3(1.00f, 0.88f, 0.56f);
constant float kHddSpinCarrierSpeed = 4.2f;
constant float kHddSpinSharpness = 4.5f;
constant float kHddPlatterPhaseStep = 1.35f;
constant float kHddFillGain = 0.68f;
constant float kHddSpinGain = 0.98f;
constant float kHddUnlitEdgeGain = 0.04f;

// Cook-Torrance GGX PBR & Analytical Night-City Environment Map constants
constant float kSmithKDivisor = 8.0f;
constant float kDirectRoughnessFloor = 0.16f;
constant float kDirectSpecDenomFactor = 4.0f;
constant float kDirectSpecMaxClamp = 1.6f;

constant float kEnvHorizonExp = 4.5f;
constant float kEnvSkyZenithBoost = 1.12f;
constant float kEnvSkyHorizonBoost = 1.80f;
constant float kEnvSkyGradExp = 2.8f;
constant float kEnvCloudMinElev = 0.08f;
constant float kEnvCloudElevBias = 0.30f;
constant float kEnvCloudUvScale = 0.2875f;
constant float2 kEnvCloudDrift = float2(0.001f, -0.0005f);
constant float kEnvCloudLayer1Weight = 0.68f;
constant float kEnvCloudLayer2Weight = 0.34f;
constant float kEnvCloudMaskMin = 0.34f;
constant float kEnvCloudMaskMax = 0.84f;
constant float kEnvCloudHorizonFade = 0.22f;
constant float kEnvCloudZenithFade = 0.68f;
constant float kEnvCloudHorizonScale = 1.60f;
constant float3 kEnvCloudBaseTint = float3(0.042f, 0.058f, 0.088f);
constant float kEnvCloudPrimaryTint = 0.022f;
constant float kEnvCloudRoughAtten = 0.65f;
constant float kEnvBottleneckAzOffset = 0.55f;
constant float kEnvSecondaryAzOffset = 0.52f;
constant float kEnvUrbanAzScale = 2.6f;
constant float3 kEnvUrbanBaseColor = float3(0.075f, 0.088f, 0.115f);
constant float kEnvUrbanHorizonBoost = 1.05f;
constant float kEnvUrbanBottleneckWeight = 0.065f;
constant float kEnvUrbanPrimaryWeight = 0.040f;
constant float kEnvUrbanSecondaryWeight = 0.032f;
constant float kEnvUrbanBandElevCenter = 0.025f;
constant float kEnvUrbanBandElevDecay = 8.5f;
constant float3 kKeyMoonDir = float3(0.32f, 0.72f, 0.62f);
constant float kEnvMoonSpecSharp = 28.0f;
constant float kEnvMoonSpecRough = 3.5f;
constant float3 kEnvMoonSpecColor = float3(0.20f, 0.28f, 0.42f);
constant float kEnvGroundMaskHigh = 0.02f;
constant float kEnvGroundMaskLow = -0.16f;
constant float kEnvGroundZenithScale = 0.42f;
constant float3 kEnvGroundGlowColor = float3(0.045f, 0.055f, 0.075f);
constant float kEnvGroundGlowDecay = 3.5f;
constant float kEnvSmoothZenithScale = 0.65f;
constant float3 kEnvSmoothZenithTint = float3(0.010f, 0.014f, 0.022f);
constant float kEnvSmoothHorizonScale = 1.25f;
constant float3 kEnvSmoothHorizonTint = float3(0.024f, 0.028f, 0.038f);
constant float kEnvSmoothHorizWeight = 0.65f;
constant float kEnvSmoothUpWeight = 0.35f;
constant float kEnvRoughBlendScale = 1.15f;
constant float kEnvDiffuseOnlyRoughness = 0.74f;
constant float kStructuralNoiseTexScale = 0.055f;
constant float kDirectLightMinAtten = 0.02f;
constant float kMirrorAmbientScale = 0.35f;
constant float kMirrorInteriorScale = 0.82f;
constant float kMirrorRoomGridX = 2.5f;
constant float kMirrorRoomGridY = 1.65f;
constant float kMirrorFogDensity = 0.0042f;

// 3D Interior Room Raycasting, Occupancy, Server Cabinets & Color-Temperature Constants
constant uint kSaltRoomSeed = 1u;
constant uint kSaltFloorSeed = 2u;
constant uint kSaltSuiteSeed = 3u;
constant uint kSaltRoomDepth = 4u;
constant uint kSaltRoomTemp = 5u;
constant uint kSaltBlindSeed = 6u;
constant uint kSaltRoomBrightness = 7u;
constant uint kSaltArchetype = 11u;
constant uint kSaltBayWidth = 13u;
constant int kSuiteCellStride = 3;
constant float kLobbyMaxHeight = 9.8f;
constant float kOccDefault = 0.64f;
constant float kOccLobby = 0.22f;
constant float kOccStandbyHero = 2.0f;
constant float kOccHeroBase = 0.58f;
constant float kOccHeroLoadWeight = 0.16f;
constant float kOccHeroHotWeight = 0.14f;
constant float kOccBgFloorActiveThresh = 0.36f;
constant float kOccBgSuiteClusterThresh = 0.40f;
constant float kOccBgActive = 0.48f;
constant float kOccBgQuiet = 0.88f;
constant float kRoomDepthBase = 1.45f;
constant float kRoomDepthVar = 0.65f;
constant float kRoomRayXScale = 0.72f;
constant float kRoomRayZMax = -0.08f;
constant float3 kRoomWarmAlabaster = float3(1.00f, 0.88f, 0.71f);
constant float3 kRoomWarmTungsten = float3(0.98f, 0.75f, 0.48f);
constant float3 kRoomCoolSlateBlue = float3(0.74f, 0.84f, 0.94f);
constant float3 kRoomHeroCoreBlue = float3(0.70f, 0.82f, 0.94f);
constant float3 kRoomSecondaryMint = float3(0.78f, 0.89f, 0.88f);
constant float3 kRoomBottleneckOrange = float3(1.00f, 0.70f, 0.40f);
constant float3 kRoomBottleneckRedBias = float3(0.16f, 0.08f, 0.05f);
constant float kRoomTempTungstenMin = 0.36f;
constant float kRoomTempCoolMin = 0.62f;
constant float kLobbyWarmBlend = 0.55f;
constant float kPrimaryHostBlueBlend = 0.38f;
constant float kPrimaryHostHotWarmMix = 0.65f;
constant float kPrimaryHostHotBlend = 0.32f;
constant float kBottleneckHeatCenter = 0.52f;
constant float kBottleneckHeatWidth = 2.5f;
constant float kBottleneckHeatBase = 0.38f;
constant float kBottleneckHeatBandWeight = 0.32f;
constant float kBottleneckHeatHotWeight = 0.22f;
constant float kBottleneckCrimsonScale = 0.68f;
constant float kBottleneckCrimsonMix = 0.09f;
constant float kSecondaryPeerMintBlend = 0.42f;
constant float kTertiaryPeerWarmBlend = 0.45f;
constant float kStandbyRoomDim = 0.48f;
constant float kRoomCornerAoX = 0.28f;
constant float kRoomCornerAoY = 0.22f;
constant float kRoomDepthAttenRate = 1.15f;
constant float kCeilPanelXOuter = 0.86f;
constant float kCeilPanelXInner = 0.32f;
constant float kCeilPanelDepthFar = 0.95f;
constant float kCeilPanelDepthNear = 0.15f;
constant float3 kCeilBaseColor = float3(0.14f, 0.15f, 0.18f);
constant float kCeilWashBase = 0.62f;
constant float kCeilPanelBoost = 1.35f;
constant float kFloorPoolExp = 1.5f;
constant float kFloorPoolDepthFade = 0.55f;
constant float kFloorWashBase = 0.14f;
constant float kFloorPoolBoost = 0.24f;
constant float kWallDownwashLow = 0.30f;
constant float kWallDownwashHigh = 0.98f;
constant float kWallDownwashYMin = -0.95f;
constant float kWallDownwashYMax = 0.88f;
constant float kBackWallColStrength = 0.14f;
constant float kBackWallColStart = 0.86f;
constant float kBackWallColEnd = 0.96f;
constant float3 kBackWallTint = float3(0.52f, 0.50f, 0.48f);
constant float kSideWallDownwashLow = 0.28f;
constant float kSideWallDownwashHigh = 0.92f;
constant float3 kSideWallTint = float3(0.42f, 0.41f, 0.43f);
constant float kDetailFadeCutoff = 0.02f;
constant float kMidPartitionDepthFrac = 0.48f;
constant float kRackFreqX = 1.5f;
constant float kRackEdgeLow = 0.14f;
constant float kRackEdgeHigh = 0.26f;
constant float kRackTopLow = 0.76f;
constant float kRackTopHigh = 0.64f;
constant float kRackStatusBarY = 0.42f;
constant float kRackStatusBarSharpness = 14.0f;
constant float3 kRackCabinetBase = float3(0.035f, 0.042f, 0.054f);
constant float kRackStatusBarGain = 0.45f;
constant float kRackSilhouetteOpacity = 0.52f;
constant float kDeskTopY = -0.28f;
constant float kDeskBotY = -0.44f;
constant float kDeskEdgeOuter = 0.84f;
constant float kDeskEdgeInner = 0.66f;
constant float kPillarStartX = 0.66f;
constant float kPillarEndX = 0.80f;
constant float kPillarSeedThresh = 0.50f;
constant float kOfficeSilhouetteDarken = 0.58f;
constant float kBlindSeedThresh = 0.62f;
constant float kBlindDropBase = 0.28f;
constant float kBlindDropHashMul = 5.7f;
constant float kBlindDropVar = 0.36f;
constant float kBlindDefaultDrop = 0.06f;
constant float kBlindFeather = 0.05f;
constant float kBlindShadeAtten = 0.42f;
constant float3 kDarkInteriorBase = float3(0.014f, 0.020f, 0.030f);
constant float kRoomBrightnessBase = 0.78f;
constant float kRoomBrightnessVar = 0.42f;
constant float kLobbyBrightnessBoost = 1.24f;
constant float kBottleneckPulseAmp = 0.08f;
constant float kBottleneckPulseSpeed = 2.6f;
constant float kBottleneckPulseHeightFreq = 0.10f;
constant float kBottleneckPulseSpikeBoost = 0.18f;
constant float kAvgLitLuminanceScale = 0.46f;

// ACES Filmic tonemapping polynomial coefficients (Narkowicz fit)
constant float kAcesCoeffA = 2.51f;
constant float kAcesCoeffB = 0.03f;
constant float kAcesCoeffC = 2.43f;
constant float kAcesCoeffD = 0.59f;
constant float kAcesCoeffE = 0.14f;

// ---------------------------------------------------------------------------
// SHARED HASH, NOISE, PBR MICROFACET BRDF & ANALYTICAL NIGHT ENVIRONMENT
// ---------------------------------------------------------------------------

/**
 * Applies a 32-bit unsigned integer avalanche mix for artifact-free procedural room and building seeds.
 * - x: unsigned 32-bit seed integer.
 * - Returns: well-mixed unsigned 32-bit hash value.
 */
inline uint hashUint(uint x) {
   x = (x ^ kHashXorSeed) ^ (x >> kHashShift16);
   x *= kHashMul9;
   x = x ^ (x >> kHashShift4);
   x *= kHashMulPrime;
   x = x ^ (x >> kHashShift15);
   return x;
}

/**
 * Produces a deterministic [0, 1) float hash from signed room indices, building ID, and feature salt.
 * - a, b: signed integer cell coordinates.
 * - c:    unsigned building identifier.
 * - salt: independent feature channel salt.
 * - Returns: uniform pseudo-random float in [0, 1).
 */
inline float hashInt(int a, int b, uint c, uint salt) {
   uint h = hashUint(
      uint(a + kHashCoordBias) * kHashPrimeA
      ^ hashUint(uint(b + kHashCoordBias) * kHashPrimeB)
      ^ hashUint(c * kHashPrimeC + salt * kHashPrimeSalt)
   );
   return float(h & kHashMantissaMask) * kHashInvScale;
}

/**
 * Safely normalizes a 3D vector while guarding against zero-length NaN propagation.
 * - v:        input 3D vector to normalize.
 * - fallback: unit fallback vector returned when length squared <= kSafeLenSqEpsilon.
 * - Returns:  unit-length direction vector.
 */
inline float3 safeNormalize(float3 v, float3 fallback) {
   float lenSq = dot(v, v);
   return lenSq > kSafeLenSqEpsilon ? (v * rsqrt(lenSq)) : fallback;
}

/**
 * Clamps a linear HDR RGB color into [0, maxVal] and replaces NaN/Inf samples with black.
 * - c:      linear HDR RGB radiance.
 * - maxVal: upper radiance ceiling.
 * - Returns: finite clamped linear HDR RGB color.
 */
inline float3 sanitizeHdr(float3 c, float maxVal) {
   if (any(isnan(c)) || any(isinf(c))) {
      return float3(0.0f);
   }
   return clamp(c, float3(0.0f), float3(maxVal));
}

/**
 * Computes a lightweight 2D-to-1D float hash for continuous value noise in architectural shaders.
 * - p: 2D grid coordinates.
 * - Returns: pseudo-random scalar in [0, 1).
 */
inline float hash12(float2 p) {
   float3 p3 = fract(float3(p.x, p.y, p.x) * kFloatHashScale);
   p3 += dot(p3, p3.yzx + kFloatHashBias2D);
   return fract((p3.x + p3.y) * p3.z);
}

/**
 * Evaluates smooth cubic-Hermite 2D value noise using hash12 for clouds and architectural surface variation.
 * - p: continuous 2D coordinates.
 * - Returns: smoothly interpolated noise value in [0, 1].
 */
inline float noise2D(float2 p) {
   float2 i = floor(p);
   float2 f = fract(p);
   f = f * f * (kSmoothstepCubicA - kSmoothstepCubicB * f);
   return mix(
      mix(hash12(i), hash12(i + float2(1.0f, 0.0f)), f.x),
      mix(hash12(i + float2(0.0f, 1.0f)), hash12(i + float2(1.0f, 1.0f)), f.x),
      f.y
   );
}

/**
 * Computes a parameterized 2D-to-1D pseudo-random hash matching Windows HLSL sky, floor, and FX noise seeds.
 * - p:      2D integer lattice coordinate.
 * - scale:  hash dot-product scale pair.
 * - offset: hash dot-product bias scalar.
 * - Returns: pseudo-random scalar in [0, 1).
 */
inline float hash21Parameterized(float2 p, float2 scale, float offset) {
   p = fract(p * scale);
   p += dot(p, p + offset);
   return fract(p.x * p.y);
}

/**
 * Evaluates smooth 2D value noise using a caller-supplied parameterized lattice hash.
 * - p:      continuous 2D sampling coordinate.
 * - scale:  hash scale vector.
 * - offset: hash dot-product bias.
 * - Returns: interpolated noise sample in [0, 1].
 */
inline float valueNoiseParameterized(float2 p, float2 scale, float offset) {
   float2 i = floor(p);
   float2 f = fract(p);
   f = f * f * (kSmoothstepCubicA - kSmoothstepCubicB * f);
   return mix(
      mix(hash21Parameterized(i, scale, offset), hash21Parameterized(i + float2(1.0f, 0.0f), scale, offset), f.x),
      mix(hash21Parameterized(i + float2(0.0f, 1.0f), scale, offset), hash21Parameterized(i + float2(1.0f, 1.0f), scale, offset), f.x),
      f.y
   );
}

/**
 * Evaluates 5-octave rotated fractal Brownian motion tailored for high-altitude nocturnal clouds.
 * - p: 2D cloud-plane UV coordinate.
 * - Returns: accumulated FBM cloud density.
 */
inline float fbmSky(float2 p) {
   float v = 0.0f;
   float a = kHalfScale;
   float2x2 rot = float2x2(kFbmRotCos, -kFbmRotSin, kFbmRotSin, kFbmRotCos);
   for (int i = 0; i < kFbmSkyOctaves; i++) {
      v += a * valueNoiseParameterized(p, kSkyHashScale, kSkyHashOffset);
      p = rot * p * kFbmSkyLacunarity;
      a *= kHalfScale;
   }
   return v;
}

/**
 * Evaluates 4-octave fractal Brownian motion for holographic shockwave arcs and mist plumes.
 * - p: 2D sampling coordinate.
 * - Returns: accumulated FBM sample.
 */
inline float fbm4Fx(float2 p) {
   float v = 0.0f;
   float a = kHalfScale;
   for (int i = 0; i < kFbm4Octaves; i++) {
      v += a * valueNoiseParameterized(p, kFxHashScale, kFxHashOffset);
      p *= kFbm4Lacunarity;
      a *= kHalfScale;
   }
   return v;
}

/**
 * Resolves the live normalized compute load factor for a hero tower's encoded architectural role band.
 * - role: hero role identifier (1..5).
 * - u:    per-frame world uniforms containing heroLoads0 and heroLoads1.
 * - Returns: normalized compute load in [0, 1].
 */
inline float getHeroLoad(float role, constant MetropolisFrameUniforms &u) {
   if (role < kRolePrimaryHost) {
      return u.heroLoads0.x;
   }
   if (role < kRoleBottleneckPeer) {
      return u.heroLoads0.y;
   }
   if (role < kRoleSecondaryPeer) {
      return u.heroLoads0.z;
   }
   if (role < kRoleTertiaryPeer) {
      return u.heroLoads0.w;
   }
   return u.heroLoads1.x;
}

/**
 * Resolves the temporally smoothed thermal bottleneck intensity for a hero tower's architectural role band.
 * - role: hero role identifier (1..5).
 * - u:    per-frame world uniforms containing heroLoads1 and heroBottleneckB.
 * - Returns: normalized thermal envelope intensity in [0, 1].
 */
inline float getHeroBottleneck(float role, constant MetropolisFrameUniforms &u) {
   if (role < kRolePrimaryHost) {
      return u.heroLoads1.y;
   }
   if (role < kRoleBottleneckPeer) {
      return u.heroLoads1.z;
   }
   if (role < kRoleSecondaryPeer) {
      return u.heroLoads1.w;
   }
   if (role < kRoleTertiaryPeer) {
      return u.heroBottleneckB.x;
   }
   return u.heroBottleneckB.y;
}

/**
 * Maps a fleet citadel building ID (1..8) to its zero-based telemetry slot index, or -1 for non-fleet structures.
 * - bldIdU: unsigned building identifier from vertex metadata.
 * - Returns: slot index in [0..7], or -1 if out of range.
 */
inline int getHeroSlotIndex(uint bldIdU) {
   return (bldIdU >= 1u && bldIdU <= kMaxHeroTelemetrySlotsU) ? int(bldIdU - 1u) : -1;
}

/**
 * Computes the exact window occupancy threshold proportional to live CPU (lower/mid floors) and GPU (upper crown) load.
 * - role, wy, towerH, heroHot, telA, isLobby, isStandbyHero, floorSeed, suiteSeed: tower and room state.
 * - Returns: occupancy threshold in [0, 1] where lower threshold lights a higher percentage of windows.
 */
inline float computeOccupancyThreshold(
   float role,
   float wy,
   float towerH,
   float heroHot,
   float4 telA,
   bool isLobby,
   bool isStandbyHero,
   float floorSeed,
   float suiteSeed
) {
   if (isStandbyHero) {
      return kOccStandbyHero;
   }
   if (isLobby) {
      return kOccLobby;
   }
   if (role > kRoleBackgroundThreshold) {
      float hNorm = clamp(wy / max(towerH, 1.0f), 0.0f, 1.0f);
      bool isGpuZone = (telA.y >= 0.0f) && (hNorm >= kGpuZoneSplitNorm);
      float zoneLoad = isGpuZone ? clamp(telA.y, 0.0f, 1.0f) : clamp(telA.x, 0.0f, 1.0f);
      float baseLit = clamp(kOccHeroMinLit + zoneLoad * kOccHeroLoadRange + heroHot * kOccHeroHotBonus, kOccHeroMinLit, kOccHeroMaxLit);
      float suiteBias = (suiteSeed - kHalfScale) * 0.34f + (floorSeed - kHalfScale) * 0.22f;
      float clusteredLit = clamp(baseLit + suiteBias, 0.04f, 0.86f);
      return 1.0f - clusteredLit;
   }
   float floorActive = step(kOccBgFloorActiveThresh, floorSeed);
   float suiteCluster = step(kOccBgSuiteClusterThresh, suiteSeed);
   return (floorActive * suiteCluster > kHalfScale) ? kOccBgActive : kOccBgQuiet;
}

/**
 * Evaluates the Trowbridge-Reitz GGX microfacet normal distribution function (NDF).
 * - NdotH:     clamped cosine between normal and half-vector.
 * - roughness: perceptual surface roughness in (0, 1].
 * - Returns:   microfacet distribution density D.
 */
inline float distributionGGX(float NdotH, float roughness) {
   float a = roughness * roughness;
   float a2 = a * a;
   float denom = (NdotH * NdotH) * (a2 - 1.0f) + 1.0f;
   return a2 / max(kPi * denom * denom, kEpsilon);
}

/**
 * Evaluates the single-direction Schlick-GGX geometric masking term.
 * - NdotX:     clamped cosine between surface normal and view or light vector.
 * - roughness: perceptual surface roughness in (0, 1].
 * - Returns:   geometric attenuation factor in [0, 1].
 */
inline float geometrySchlickGGX(float NdotX, float roughness) {
   float r = roughness + 1.0f;
   float k = (r * r) / kSmithKDivisor;
   return NdotX / max(NdotX * (1.0f - k) + k, kEpsilon);
}

/**
 * Evaluates Smith's separable shadowing-masking geometry term combining view and light directions.
 * - NdotV:     view cosine.
 * - NdotL:     light cosine.
 * - roughness: perceptual surface roughness in (0, 1].
 * - Returns:   combined geometry visibility term G in [0, 1].
 */
inline float geometrySmith(float NdotV, float NdotL, float roughness) {
   return geometrySchlickGGX(NdotV, roughness) * geometrySchlickGGX(NdotL, roughness);
}

/**
 * Approximates Fresnel reflectance using Schlick's quintic curve.
 * - cosTheta: cosine of the angle between half-vector and view vector.
 * - F0:       surface reflectance at normal incidence.
 * - Returns:  RGB Fresnel reflectance factor.
 */
inline float3 fresnelSchlick(float cosTheta, float3 F0) {
   float t = clamp(1.0f - cosTheta, 0.0f, 1.0f);
   float t2 = t * t;
   return F0 + (1.0f - F0) * (t2 * t2 * t);
}

/**
 * Approximates roughness-attenuated Fresnel reflectance for indirect environment lighting.
 * - cosTheta:  view cosine.
 * - F0:        normal-incidence reflectance.
 * - roughness: perceptual surface roughness in [0, 1].
 * - Returns:   RGB environment Fresnel reflectance factor.
 */
inline float3 fresnelSchlickRoughness(float cosTheta, float3 F0, float roughness) {
   float t = clamp(1.0f - cosTheta, 0.0f, 1.0f);
   float t2 = t * t;
   float3 maxF = max(float3(1.0f - roughness), F0);
   return F0 + (maxF - F0) * (t2 * t2 * t);
}

/**
 * Computes Cook-Torrance direct PBR specular + Lambertian diffuse outgoing radiance with firefly clamping.
 * - N, V, L:   unit surface normal, view vector, and light direction.
 * - radiance:  incident light radiance RGB.
 * - albedo:    base surface albedo RGB.
 * - metallic:  metallic factor in [0, 1].
 * - roughness: perceptual roughness in [0, 1].
 * - F0:        normal-incidence Fresnel reflectance.
 * - Returns:   direct outgoing linear RGB radiance.
 */
inline float3 evalPbrDirect(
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

   float3 H = safeNormalize(V + L, N);
   float NdotV = max(dot(N, V), kDirectMinNdotV);
   float NdotH = max(dot(N, H), 0.0f);
   float HdotV = max(dot(H, V), 0.0f);

   float effRough = max(roughness, kDirectRoughnessFloor);
   float D = distributionGGX(NdotH, effRough);
   float G = geometrySmith(NdotV, NdotL, effRough);
   float3 F = fresnelSchlick(HdotV, F0);

   float3 spec = min((D * G * F) / max(kDirectSpecDenomFactor * NdotV * NdotL, kSmallEpsilon), float3(kDirectSpecMaxClamp));
   float3 kD = (1.0f - F) * (1.0f - metallic);
   return (kD * albedo / kPi + spec) * radiance * NdotL;
}

/**
 * Evaluates the low-frequency hemispherical diffuse nocturnal environment irradiance without cloud or specular evaluation.
 * - dir: unit surface normal or reflection direction.
 * - u:   per-frame world uniforms supplying palette colors.
 * - Returns: smooth linear RGB environment irradiance.
 */
inline float3 sampleNightEnvDiffuse(float3 dir, constant MetropolisFrameUniforms &u) {
   float elev = dir.y;
   float upMask = clamp(elev, 0.0f, 1.0f);
   float horiz = pow(max(1.0f - abs(elev), kEpsilon), kEnvHorizonExp);
   return mix(
      u.skyZenithAndPadding.xyz * kEnvSmoothZenithScale + kEnvSmoothZenithTint,
      u.skyHorizonAndPadding.xyz * kEnvSmoothHorizonScale + kEnvSmoothHorizonTint,
      horiz * kEnvSmoothHorizWeight + upMask * kEnvSmoothUpWeight
   );
}

/**
 * Evaluates a pre-baked-noise roughness-prefiltered nocturnal overcast sky and wet-ground environment reflection.
 * - R:         reflection or surface normal direction.
 * - roughness: perceptual surface roughness in [0, 1].
 * - time:      elapsed animation seconds for subtle cloud drift.
 * - u:         per-frame world uniforms supplying palette colors.
 * - noiseTex:  pre-baked 256x256 tileable FBM noise texture.
 * - wrapSamp:  bilinear repeat sampler for noise lookups.
 * - Returns:   prefiltered linear RGB environment radiance.
 */
inline float3 sampleNightEnv(
   float3 R,
   float roughness,
   float time,
   constant MetropolisFrameUniforms &u,
   texture2d<float> noiseTex,
   sampler wrapSamp
) {
   float3 smoothEnv = sampleNightEnvDiffuse(R, u);
   if (roughness >= kEnvDiffuseOnlyRoughness) {
      return smoothEnv;
   }

   float elev = R.y;
   float upMask = clamp(elev, 0.0f, 1.0f);
   float3 skyCol = mix(
      u.skyZenithAndPadding.xyz * kEnvSkyZenithBoost,
      u.skyHorizonAndPadding.xyz * kEnvSkyHorizonBoost,
      pow(max(1.0f - upMask, kEpsilon), kEnvSkyGradExp)
   );

   float2 cloudUv = R.xz / (max(elev, kEnvCloudMinElev) + kEnvCloudElevBias) * kEnvCloudUvScale + time * kEnvCloudDrift;
   float2 cloudSample = noiseTex.sample(wrapSamp, cloudUv).rg;
   float cloudVal = smoothstep(kEnvCloudMaskMin, kEnvCloudMaskMax, cloudSample.r * kEnvCloudLayer1Weight + cloudSample.g * kEnvCloudLayer2Weight)
      * smoothstep(0.0f, kEnvCloudHorizonFade, elev)
      * (1.0f - upMask * kEnvCloudZenithFade);
   float3 cloudLit = u.skyHorizonAndPadding.xyz * kEnvCloudHorizonScale + kEnvCloudBaseTint + u.primaryAndPadding.xyz * kEnvCloudPrimaryTint;
   skyCol += cloudLit * cloudVal * (1.0f - roughness * kEnvCloudRoughAtten);

   float az = atan2(R.x, -R.z);
   float bottleneckGlow = exp(-pow((az + kEnvBottleneckAzOffset) * kEnvUrbanAzScale, 2.0f));
   float secondaryGlow = exp(-pow((az - kEnvSecondaryAzOffset) * kEnvUrbanAzScale, 2.0f));
   float3 urbanBand = (
      kEnvUrbanBaseColor
      + u.skyHorizonAndPadding.xyz * kEnvUrbanHorizonBoost
      + u.crimsonAndPadding.xyz * (kEnvUrbanBottleneckWeight * bottleneckGlow)
      + u.primaryAndPadding.xyz * kEnvUrbanPrimaryWeight
      + u.secondaryAndPadding.xyz * (kEnvUrbanSecondaryWeight * secondaryGlow)
   ) * exp(-abs(elev - kEnvUrbanBandElevCenter) * kEnvUrbanBandElevDecay);
   skyCol += urbanBand;

   float3 moonDir = normalize(kKeyMoonDir);
   float moonSpec = pow(max(dot(R, moonDir), kEpsilon), mix(kEnvMoonSpecSharp, kEnvMoonSpecRough, roughness));
   skyCol += kEnvMoonSpecColor * moonSpec * (1.0f - roughness * kEnvCloudRoughAtten);

   float groundMask = smoothstep(kEnvGroundMaskHigh, kEnvGroundMaskLow, elev);
   float3 groundRefl = u.skyZenithAndPadding.xyz * kEnvGroundZenithScale + kEnvGroundGlowColor * exp(elev * kEnvGroundGlowDecay);

   float3 sharpEnv = mix(skyCol, groundRefl, groundMask);
   return mix(sharpEnv, smoothEnv, clamp(roughness * kEnvRoughBlendScale, 0.0f, 1.0f));
}

/**
 * Resolves the cohesive nocturnal architectural color temperature for a lit interior room cell.
 * - roomCell:      integer room (col, floor) coordinates.
 * - bldIdU:        unsigned building ID.
 * - role:          architectural hero role (0..5).
 * - wy:            world-space elevation above plaza.
 * - towerH:        total tower height.
 * - heroHot:       temporally smoothed thermal bottleneck intensity for this hero tower.
 * - isLobby:       true when this room sits within the ground-floor lobby zone.
 * - isStandbyHero: true when this hero tower has no active telemetry load.
 * - u:             per-frame world uniforms.
 * - Returns:       linear RGB interior lighting tint.
 */
inline float3 resolveRoomLightColor(
   int2 roomCell,
   uint bldIdU,
   float role,
   float wy,
   float towerH,
   float heroHot,
   bool isLobby,
   bool isStandbyHero,
   constant MetropolisFrameUniforms &u
) {
   float tempRnd = hashInt(roomCell.x, roomCell.y, bldIdU, kSaltRoomTemp);
   float3 roomLightCol = kRoomWarmAlabaster;
   if (tempRnd > kRoomTempTungstenMin && tempRnd <= kRoomTempCoolMin) {
      roomLightCol = kRoomWarmTungsten;
   } else if (tempRnd > kRoomTempCoolMin) {
      roomLightCol = kRoomCoolSlateBlue;
   }

   if (isLobby) {
      return mix(kRoomWarmTungsten, kRoomWarmAlabaster, kLobbyWarmBlend);
   }

   if (role > kRoleBackgroundThreshold && !isStandbyHero) {
      if (role < kRolePrimaryHost) {
         roomLightCol = mix(kRoomCoolSlateBlue, kRoomHeroCoreBlue, kPrimaryHostBlueBlend);
         return mix(roomLightCol, mix(u.crimsonAndPadding.xyz, kRoomWarmTungsten, kPrimaryHostHotWarmMix), heroHot * kPrimaryHostHotBlend);
      }
      if (role < kRoleBottleneckPeer || heroHot > kHotActiveThreshold) {
         float hNorm = clamp(wy / max(towerH, 1.0f), 0.0f, 1.0f);
         float heatBand = exp(-pow((hNorm - kBottleneckHeatCenter) * kBottleneckHeatWidth, 2.0f));
         float3 warmCompute = mix(
            kRoomWarmAlabaster,
            kRoomBottleneckOrange,
            clamp(kBottleneckHeatBase + heatBand * kBottleneckHeatBandWeight + heroHot * kBottleneckHeatHotWeight, 0.0f, 1.0f)
         );
         return mix(warmCompute, u.crimsonAndPadding.xyz * kBottleneckCrimsonScale + kRoomBottleneckRedBias, heroHot * kBottleneckCrimsonMix);
      }
      if (role < kRoleSecondaryPeer) {
         return mix(kRoomCoolSlateBlue, kRoomSecondaryMint, kSecondaryPeerMintBlend);
      }
      return mix(kRoomWarmAlabaster, kRoomWarmTungsten, kTertiaryPeerWarmBlend);
   }

   return isStandbyHero ? (kRoomCoolSlateBlue * kStandbyRoomDim) : roomLightCol;
}

/**
 * Raycasts into a 3D parallax-mapped architectural room cavity behind lit curtain-wall smoked glass panes,
 * with fast exits for unlit (~70%) and distant sub-pixel rooms matching Windows Direct3D 11 pixel-for-pixel.
 * - uvRoom:     2-bay room UV in [0, 1].
 * - uvPane:     single glass pane UV in [0, 1].
 * - roomCell:   integer room (col, floor) coordinates.
 * - bldIdU:     unsigned building ID.
 * - role:       architectural hero role (0..5).
 * - wy:         world-space elevation above plaza.
 * - towerH:     total tower height.
 * - heroLoad:   live normalized compute load for this hero tower.
 * - heroHot:    temporally smoothed thermal bottleneck intensity for this hero tower.
 * - I:          incoming unit view ray (-V).
 * - T, B, Ngeo: orthonormal facade tangent frame.
 * - detailFade: fwidth-derived micro-detail visibility in [0, 1].
 * - time:       elapsed animation seconds.
 * - spike:      bottleneck spike amplitude in [0, 1].
 * - u:          per-frame world uniforms.
 * - Returns:    linear RGB interior radiance transmitted toward the glass pane.
 */
inline float3 evalInteriorRoom(
   float2 uvRoom,
   float2 uvPane,
   int2 roomCell,
   uint bldIdU,
   float role,
   float wy,
   float towerH,
   float heroLoad,
   float heroHot,
   float4 telA,
   bool isStandbyHero,
   bool isMechFloor,
   float satPower,
   float satDecay,
   float3 I,
   float3 T,
   float3 B,
   float3 Ngeo,
   float detailFade,
   float time,
   float spike,
   constant MetropolisFrameUniforms &u
) {
   if (isStandbyHero || isMechFloor) {
      return kDarkInteriorBase;
   }

   float roomSeed = hashInt(roomCell.x, roomCell.y, bldIdU, kSaltRoomSeed);
   float floorSeed = hashInt(0, roomCell.y, bldIdU, kSaltFloorSeed);
   float suiteSeed = hashInt(roomCell.x / kSuiteCellStride, roomCell.y, bldIdU, kSaltSuiteSeed);

   bool isLobby = wy < kLobbyMaxHeight;
   float hNorm = clamp(wy / max(towerH, 1.0f), 0.0f, 1.0f);

   if (satPower < 0.999f || satDecay > 0.001f) {
      float emergeGate = smoothstep(hNorm - 0.14f, hNorm + 0.16f, satPower * 1.15f);
      float effectivePower = satPower * emergeGate;
      if (satDecay > 0.25f && satPower < 0.15f) {
         if (roomSeed > kSatFlickerRoomThresh) {
            float flk = 0.20f + 0.80f * step(0.32f, fract(sin(floor(time * 7.2f + roomSeed * 43.0f)) * 43758.5453f));
            return mix(kDarkInteriorBase, kSatFlickerColor * (0.28f * flk), 1.0f - satDecay * 0.55f);
         }
         return kDarkInteriorBase;
      }
      if (roomSeed < (1.0f - effectivePower * 0.72f) || effectivePower < 0.02f) {
         return kDarkInteriorBase;
      }
   }

   bool isGpuZone = (role > kRoleBackgroundThreshold) && !isLobby && !isStandbyHero && (telA.y >= 0.0f) && (hNorm >= kGpuZoneSplitNorm);
   float zoneLoad = (role > kRoleBackgroundThreshold && !isStandbyHero)
      ? (isGpuZone ? clamp(telA.y, 0.0f, 1.0f) : clamp(telA.x, 0.0f, 1.0f))
      : heroLoad;

   float occThreshold = computeOccupancyThreshold(role, wy, towerH, heroHot, telA, isLobby, isStandbyHero, floorSeed, suiteSeed);

   if (roomSeed < occThreshold) {
      return kDarkInteriorBase;
   }

   float3 roomLightCol = resolveRoomLightColor(roomCell, bldIdU, role, wy, towerH, heroHot, isLobby, isStandbyHero, u);
   if (isGpuZone) {
      float3 gpuTint = mix(kRoomGpuTensorCyan, kRoomGpuTensorViolet, hashInt(roomCell.x, roomCell.y, bldIdU, kSaltRoomTemp));
      gpuTint = mix(gpuTint, u.crimsonAndPadding.xyz, smoothstep(kGpuHotColorLow, kGpuHotColorHigh, zoneLoad));
      roomLightCol = mix(roomLightCol, gpuTint, kGpuRoomTintMix);
   }

   float activityPhase = hashInt(roomCell.x, roomCell.y, bldIdU, kSaltRoomActivity);
   float brightness = kRoomBrightnessBase + kRoomBrightnessVar * hashInt(roomCell.x, roomCell.y, bldIdU, kSaltRoomBrightness);
   if (isLobby) {
      brightness *= kLobbyBrightnessBoost;
   } else if (role > kRoleBackgroundThreshold && !isStandbyHero) {
      float roomActivityWave = kHalfScale + kHalfScale * sin(time * kRoomActivityBreathCarrierSpeed + activityPhase * kTwoPi);
      float gpuSweep = isGpuZone
         ? (kHalfScale + kHalfScale * sin(time * kGpuWaveCarrierSpeed - wy * kGpuWaveYFreq + activityPhase * kTwoPi))
         : roomActivityWave;
      brightness *= (1.0f + zoneLoad * kRoomActivityBreathAmp * mix(roomActivityWave, gpuSweep, isGpuZone ? 0.70f : 0.0f));
      if (role > kRolePrimaryHost && role < kRoleBottleneckPeer && heroHot > kHotActiveThreshold) {
         brightness *= (1.0f + kBottleneckPulseAmp * sin(time * kBottleneckPulseSpeed - wy * kBottleneckPulseHeightFreq) + spike * kBottleneckPulseSpikeBoost);
      }
   }

   float3 avgLit = roomLightCol * kAvgLitLuminanceScale * brightness;
   if (detailFade <= kDetailFadeCutoff) {
      return avgLit;
   }

   // Raycast into 3D architectural room cavity [-1, 1] x [-1, 1] x [-roomDepth, 0]
   float roomDepth = kRoomDepthBase + hashInt(roomCell.x, roomCell.y, bldIdU, kSaltRoomDepth) * kRoomDepthVar;
   float2 clampedRoomUv = clamp(uvRoom, float2(kUvClampMin), float2(kUvClampMax));
   float3 ro = float3(clampedRoomUv.x * kDoubleScale - 1.0f, clampedRoomUv.y * kDoubleScale - 1.0f, 0.0f);
   float3 rd = float3(dot(I, T), dot(I, B), dot(I, Ngeo));
   rd.x *= kRoomRayXScale;
   rd.z = min(rd.z, kRoomRayZMax);

   float tBack = -roomDepth / rd.z;
   float safeRdX = rd.x >= 0.0f ? max(rd.x, kSmallEpsilon) : min(rd.x, -kSmallEpsilon);
   float safeRdY = rd.y >= 0.0f ? max(rd.y, kSmallEpsilon) : min(rd.y, -kSmallEpsilon);
   float tWallX = ((rd.x >= 0.0f ? 1.0f : -1.0f) - ro.x) / safeRdX;
   float tWallY = ((rd.y >= 0.0f ? 1.0f : -1.0f) - ro.y) / safeRdY;

   float tHit = max(0.0f, min(tBack, min(tWallX, tWallY)));
   float3 hitP = clamp(ro + rd * tHit, float3(-1.0f, -1.0f, -roomDepth), float3(1.0f, 1.0f, 0.0f));
   float depthFrac = clamp(-hitP.z / roomDepth, 0.0f, 1.0f);

   // Physically plausible interior room plane shading
   float3 surfaceCol = float3(0.0f);
   float hx2 = hitP.x * hitP.x;
   float hy2 = hitP.y * hitP.y;
   float cornerAO = (1.0f - hx2 * hx2 * kRoomCornerAoX) * (1.0f - hy2 * hy2 * kRoomCornerAoY);
   float depthAtten = 1.0f / (1.0f + depthFrac * kRoomDepthAttenRate);

   if (tWallY <= tBack && tWallY <= tWallX) {
      if (hitP.y > 0.0f) {
         float centerPanel = smoothstep(kCeilPanelXOuter, kCeilPanelXInner, abs(hitP.x))
            * smoothstep(kCeilPanelDepthFar, kCeilPanelDepthNear, depthFrac);
         float3 ceilBase = kCeilBaseColor * depthAtten;
         surfaceCol = ceilBase + roomLightCol * (kCeilWashBase + centerPanel * kCeilPanelBoost * detailFade) * depthAtten;
      } else {
         float pool = exp(-hitP.x * hitP.x * kFloorPoolExp) * (1.0f - depthFrac * kFloorPoolDepthFade);
         surfaceCol = roomLightCol * (kFloorWashBase + pool * kFloorPoolBoost) * cornerAO;
      }
   } else if (tBack <= tWallX) {
      float downwash = mix(kWallDownwashLow, kWallDownwashHigh, smoothstep(kWallDownwashYMin, kWallDownwashYMax, hitP.y));
      float subtleColumn = 1.0f - kBackWallColStrength * smoothstep(kBackWallColStart, kBackWallColEnd, abs(hitP.x));
      surfaceCol = roomLightCol * kBackWallTint * downwash * subtleColumn * depthAtten * cornerAO;
   } else {
      float downwash = mix(kSideWallDownwashLow, kSideWallDownwashHigh, smoothstep(kWallDownwashYMin, kWallDownwashYMax, hitP.y));
      surfaceCol = roomLightCol * kSideWallTint * downwash * depthAtten * cornerAO;
   }

   // Mid-depth architectural server cabinet (hero towers) or office desk/pillar silhouettes
   float tMid = (-roomDepth * kMidPartitionDepthFrac) / rd.z;
   if (tMid > 0.0f && tMid < tHit) {
      float3 midP = ro + rd * tMid;
      if (abs(midP.x) < 1.0f && abs(midP.y) < 1.0f) {
         if (role > kRoleBackgroundThreshold && !isLobby) {
            float rackFrac = fract(midP.x * kRackFreqX + kHalfScale);
            float rackCabinet = smoothstep(kRackEdgeLow, kRackEdgeHigh, rackFrac)
               * smoothstep(1.0f - kRackEdgeLow, 1.0f - kRackEdgeHigh, rackFrac)
               * smoothstep(kRackTopLow, kRackTopHigh, midP.y);
            float statusBar = exp(-pow((midP.y - kRackStatusBarY) * kRackStatusBarSharpness, 2.0f)) * rackCabinet;
            float3 barCol = isGpuZone
               ? mix(kRoomHeroCoreBlue, kRoomWarmTungsten, smoothstep(kGpuHotColorLow, kGpuHotColorHigh, zoneLoad))
               : ((heroHot > kHotActiveThreshold || (role > kRolePrimaryHost && role < kRoleBottleneckPeer))
                  ? kRoomWarmTungsten
                  : kRoomHeroCoreBlue);
            float3 rackCol = kRackCabinetBase + barCol * statusBar * (kRackActivityGainBase + zoneLoad * kRackActivityGainScale);
            surfaceCol = mix(surfaceCol, rackCol, rackCabinet * kRackSilhouetteOpacity * detailFade);
         } else {
            float deskMask = smoothstep(kDeskTopY, kDeskBotY, midP.y) * smoothstep(kDeskEdgeOuter, kDeskEdgeInner, abs(midP.x));
            float pillarMask = smoothstep(kPillarStartX, kPillarEndX, abs(midP.x)) * step(kPillarSeedThresh, suiteSeed);
            float occSil = clamp(deskMask + pillarMask, 0.0f, 1.0f);
            surfaceCol *= (1.0f - occSil * kOfficeSilhouetteDarken * detailFade);
         }
      }
   }

   // Soft translucent roller shade at the top of select panes
   float blindSeed = hashInt(roomCell.x, roomCell.y, bldIdU, kSaltBlindSeed);
   float blindDrop = (blindSeed > kBlindSeedThresh && !isLobby)
      ? (kBlindDropBase + fract(blindSeed * kBlindDropHashMul) * kBlindDropVar)
      : kBlindDefaultDrop;
   float inBlind = smoothstep(1.0f - blindDrop - kBlindFeather, 1.0f - blindDrop + kBlindFeather, uvPane.y);
   surfaceCol *= mix(1.0f, kBlindShadeAtten, inBlind);

   return mix(avgLit, surfaceCol * brightness, detailFade);
}

/**
 * Evaluates photorealistic 3D interior-mapped architectural glass, concrete, steel, and telecom radome materials for hardware annexes.
 * Memory (+X), SSD (-X), and HDD (-Z) wings share the exact same 3D parallax room raycaster, oil-canning glass curvature, and mullions as main towers.
 */
inline void shadeHardwareWing(
   float partType,
   float2 uv,
   float3 wp,
   float wy,
   uint bldIdU,
   float role,
   float towerH,
   float heroLoad,
   float heroHot,
   float4 telA,
   float4 telB,
   float4 telC,
   bool isStandbyHero,
   bool isMirrorPass,
   float3 I,
   float3 T,
   float3 B,
   float3 Ngeo,
   float time,
   float spike,
   constant MetropolisFrameUniforms &u,
   thread float3 &N,
   thread float3 &albedo,
   thread float &metallic,
   thread float &roughness,
   thread float &surfaceAO,
   thread float3 &emissive,
   thread float &glassMask,
   thread float3 &glassInterior
) {
   float v = clamp(uv.y, 0.0f, 1.0f);
   surfaceAO = 1.0f;
   emissive = float3(0.0f);
   glassMask = 0.0f;
   glassInterior = float3(0.0f);

   if (partType < kPartMemoryMin) {
      float netRx = clamp(telB.x, 0.0f, 1.0f);
      float netTx = clamp(telB.y, 0.0f, 1.0f);
      float netPeak = max(netRx, netTx);
      float panelSeam = smoothstep(0.06f, 0.14f, abs(fract(uv.x * 2.0f) - 0.5f))
         * smoothstep(0.06f, 0.14f, abs(fract(v * 3.0f) - 0.5f));
      albedo = float3(0.088f, 0.098f, 0.112f) * (0.90f + 0.10f * panelSeam);
      metallic = 0.10f;
      roughness = 0.58f;
      surfaceAO = 0.78f + 0.22f * panelSeam;

      if (isStandbyHero) {
         return;
      }

      float topTip = smoothstep(0.90f, 0.99f, v);
      float avPulse = 0.35f + 0.65f * pow(0.5f + 0.5f * sin(time * 2.1f + float(bldIdU) * 1.4f), 2.0f);
      emissive += float3(1.0f, 0.14f, 0.06f) * topTip * avPulse * 1.25f;

      float2 ledPos = float2(0.84f, 0.50f);
      float2 dLed = float2((fract(uv.x) - ledPos.x) * 3.5f, (fract(v * 4.0f) - ledPos.y) * 3.5f);
      float ledDot = exp(-dot(dLed, dLed) * 28.0f) * (1.0f - topTip);
      float txBlink = pow(0.5f + 0.5f * sin(time * 4.6f + v * 12.0f), 4.0f) * netTx;
      float rxBlink = pow(0.5f + 0.5f * sin(time * 3.7f - v * 12.0f + 1.9f), 4.0f) * netRx;
      emissive += (float3(0.76f, 0.88f, 0.98f) * (0.04f + txBlink * 0.45f) + float3(0.95f, 0.97f, 1.0f) * (rxBlink * 0.38f))
         * ledDot * (0.30f + 0.70f * netPeak);
      return;
   }

   bool isHdd = partType > kPartHddMin;
   bool isSsd = !isHdd && (partType > kPartSsdMin);
   float horizCoord = isHdd ? (uv.x * 16.0f) : (abs(Ngeo.x) > kHalfScale ? wp.z : wp.x);
   float floorH = isHdd ? 1.75f : 1.65f;
   float bayW = isHdd ? 1.40f : 1.25f;
   float2 grid = float2(horizCoord / bayW, wy / floorH);
   float2 cell = floor(grid);
   float2 f = fract(grid);
   float2 fw = max(fwidth(grid), float2(0.002f, 0.002f));
   float maxFw = max(fw.x, fw.y);
   float mullionVis = 1.0f - smoothstep(0.28f, 0.72f, maxFw);
   float detailFade = 1.0f - smoothstep(0.14f, 0.58f, maxFw);

   float mullionW = isHdd ? 0.085f : 0.095f;
   float spandrelBot = isHdd ? 0.28f : 0.28f;
   float spandrelTop = isHdd ? 0.86f : 0.88f;
   float aaX = max(fw.x * 1.35f, 0.018f);
   float aaY = max(fw.y * 1.35f, 0.018f);
   float gx = smoothstep(mullionW - aaX, mullionW + aaX, f.x)
      * smoothstep(1.0f - mullionW + aaX, 1.0f - mullionW - aaX, f.x);
   float gy = smoothstep(spandrelBot - aaY, spandrelBot + aaY, f.y)
      * smoothstep(spandrelTop + aaY, spandrelTop - aaY, f.y);
   float avgGlass = (1.0f - 2.0f * mullionW) * (spandrelTop - spandrelBot);
   float roofBandFade = smoothstep(0.992f, 0.955f, v) * smoothstep(0.008f, 0.032f, v);
   glassMask = mix(avgGlass, gx * gy, mullionVis) * roofBandFade;

   float2 uvPane = clamp(
      float2((f.x - mullionW) / max(1.0f - 2.0f * mullionW, 0.1f), (f.y - spandrelBot) / max(spandrelTop - spandrelBot, 0.1f)),
      0.0f,
      1.0f
   );

   uint wingBldId = bldIdU + uint(rint(partType)) * 19u;
   if (!isMirrorPass) {
      float paneTiltX = (hashInt(int(cell.x), int(cell.y), wingBldId, kSaltPaneTiltX) - kHalfScale) * kPaneOilCanAmpX;
      float paneTiltY = (hashInt(int(cell.x), int(cell.y), wingBldId, kSaltPaneTiltY) - kHalfScale) * kPaneOilCanAmpY;
      float pillowX = ((uvPane.x - kHalfScale) * 0.014f + paneTiltX) * detailFade;
      float pillowY = ((uvPane.y - kHalfScale) * 0.012f + paneTiltY) * detailFade;
      N = safeNormalize(Ngeo + T * (pillowX * glassMask) + B * (pillowY * glassMask), Ngeo);
   }

   float3 frameAlbedo = isHdd
      ? float3(0.048f, 0.052f, 0.060f)
      : (isSsd ? (u.metalBaseAndPadding.xyz * 1.18f + float3(0.015f, 0.020f, 0.028f)) : (u.metalBaseAndPadding.xyz * 1.30f + float3(0.018f, 0.023f, 0.032f)));
   float frameMetallic = isHdd ? 0.10f : 0.78f;
   float frameRoughness = isHdd ? 0.72f : 0.34f;

   albedo = mix(frameAlbedo, float3(0.005f, 0.009f, 0.015f), glassMask);
   metallic = mix(frameMetallic, 0.04f, glassMask);
   roughness = clamp(mix(frameRoughness, 0.068f, glassMask) + (1.0f - mullionVis) * 0.18f, 0.068f, 0.85f);
   surfaceAO = mix(0.88f, 1.0f, glassMask);

   if (glassMask <= 0.01f) {
      return;
   }

   if (isStandbyHero) {
      glassInterior = kDarkInteriorBase;
      return;
   }

   float fillLevel = isHdd ? clamp(telC.z, 0.0f, 1.0f) : (isSsd ? clamp(telC.x, 0.0f, 1.0f) : clamp(telA.z, 0.0f, 1.0f));
   float wingAct = isHdd ? clamp(telC.w, 0.0f, 1.0f) : (isSsd ? clamp(telC.y, 0.0f, 1.0f) : clamp(telA.w, 0.0f, 1.0f));
   float fillMask = smoothstep(fillLevel + 0.10f, fillLevel - 0.08f, v);
   if (fillMask <= 0.02f) {
      glassInterior = kDarkInteriorBase;
      return;
   }

   int2 roomCell = int2(int(floor(cell.x * kHalfScale)), int(cell.y));
   float4 wingTelA = float4(clamp(0.22f + fillLevel * 0.65f, 0.18f, 0.92f), -1.0f, telA.z, wingAct);
   if (isMirrorPass) {
      float roomSeed = hashInt(roomCell.x, roomCell.y, wingBldId, kSaltRoomSeed);
      bool isLobby = wy < kLobbyMaxHeight;
      float occThresh = computeOccupancyThreshold(role, wy, towerH, heroHot, wingTelA, isLobby, false, 0.5f, 0.5f);
      if (roomSeed >= occThresh) {
         float3 lightCol = resolveRoomLightColor(roomCell, wingBldId, role, wy, towerH, heroHot, isLobby, false, u);
         glassInterior = lightCol * kAvgLitLuminanceScale * fillMask;
      } else {
         glassInterior = kDarkInteriorBase;
      }
      return;
   }

   float2 uvRoom = float2(fract(grid.x * kHalfScale), uvPane.y);
   float3 room3d = evalInteriorRoom(
      uvRoom, uvPane, roomCell, wingBldId, role, wy, towerH, max(heroLoad, fillLevel), heroHot, wingTelA, false, false, 1.0f, 0.0f,
      I, T, B, Ngeo, detailFade, time, spike, u
   );
   float activityPulse = 0.94f + 0.12f * wingAct * (kHalfScale + kHalfScale * sin(time * 2.6f + float(roomCell.y) * 1.1f + float(roomCell.x) * 0.7f));
   glassInterior = mix(kDarkInteriorBase, room3d * activityPulse, fillMask);
}

/**
 * Applies the fitted ACES Filmic tone-mapping curve mapping linear HDR radiance into [0, 1].
 * - x: input linear HDR RGB radiance.
 * - Returns: tonemapped display-referred linear RGB in [0, 1].
 */
inline float3 acesFilmic(float3 x) {
   return clamp((x * (kAcesCoeffA * x + kAcesCoeffB)) / (x * (kAcesCoeffC * x + kAcesCoeffD) + kAcesCoeffE), 0.0f, 1.0f);
}

// ---------------------------------------------------------------------------
// 1. FULLSCREEN TRIANGLE & PITCH-OBSIDIAN NIGHT SKY DOME
// ---------------------------------------------------------------------------
constant float kSkyFarPlaneZ = 0.9999f;
constant float kSkyHorizonPower = 3.2f;
constant float kSkyCloudProjBias = 0.22f;
constant float kSkyCloudUvScale = 1.45f;
constant float2 kSkyCloudDriftRate = float2(0.006f, -0.003f);
constant float kSkyCloudLayer1TexScale = 0.2875f;
constant float kSkyCloudLayer2TexScale = 0.29375f;
constant float2 kSkyCloudLayer2Drift = float2(0.0025f, 0.0f);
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
constant float kSkyCloudHorizGain = 1.32f;
constant float kSkyCloudPrimaryGain = 0.042f;
constant float kSkyCloudCrimsonGain = 0.048f;
constant float kSkyCloudSecondaryGain = 0.028f;
constant float kSkyCloudCompositeGain = 0.70f;
constant float kSkyMistElevDecay = 11.0f;
constant float kSkyMistHorizGain = 0.38f;
constant float kSkyMistPrimaryGain = 0.020f;
constant float kSkyMistCrimsonGain = 0.026f;
constant float kSkyNightDimFactor = 0.28f;
constant float3 kInternetMoonWorldPos = float3(-52.0f, 212.0f, -560.0f);
constant float kMoonDiscRadius = 0.028f;
constant float3 kMoonCoreColor = float3(1.18f, 1.28f, 1.44f);
constant float3 kMoonCoronaColor = float3(0.42f, 0.62f, 0.88f);
constant float3 kMoonCloudSilverTint = float3(0.68f, 0.84f, 1.04f);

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
 * Generates an oversized single-triangle fullscreen quad placed at the far depth plane for Early-Z sky rendering.
 * - vid: vertex index in {0, 1, 2}.
 * - Returns: FullscreenOut with screen-space UVs and far-plane clip coordinates.
 */
vertex FullscreenOut skyVertex(uint vid [[vertex_id]]) {
   FullscreenOut out;
   float2 uv = float2(float((vid & 1u) * 2u), float((vid >> 1u) * 2u));
   out.uv = uv;
   out.position = float4(uv.x * kDoubleScale - 1.0f, 1.0f - uv.y * kDoubleScale, kSkyFarPlaneZ, 1.0f);
   return out;
}

/**
 * Renders the pitch-obsidian night sky dome using pre-baked tileable FBM cloud noise and Early-Z depth rejection,
 * with a fast analytical horizon gradient path for planar reflections.
 * - in:       interpolated fullscreen triangle UV.
 * - u:        per-frame world uniforms containing inverse view-projection and palette colors.
 * - noiseTex: pre-baked 256x256 tileable FBM noise texture.
 * - wrapSamp: bilinear repeat sampler for cloud lookups.
 * - Returns:  linear HDR sky radiance RGBA.
 */
fragment half4 skyFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]],
   texture2d<float> noiseTex [[texture(0)]],
   sampler wrapSamp [[sampler(0)]]
) {
   float2 ndc = float2(in.uv.x * kDoubleScale - 1.0f, 1.0f - in.uv.y * kDoubleScale);
   float4 nearH = u.invViewProjection * float4(ndc, 0.0f, 1.0f);
   float4 farH = u.invViewProjection * float4(ndc, 1.0f, 1.0f);
   float3 wNear = nearH.xyz / max(abs(nearH.w), kEpsilon);
   float3 wFar = farH.xyz / max(abs(farH.w), kEpsilon);
   float3 rd = safeNormalize(wFar - wNear, float3(0.0f, 0.0f, -1.0f));
   bool isMirrorPass = u.flags.x < 0.0f;
   if (isMirrorPass) {
      rd.y = abs(rd.y);
   }

   float time = u.cameraPosAndTime.w;
   float night = u.flags.z;
   float elev = clamp(rd.y, 0.0f, 1.0f);
   float horiz = pow(max(1.0f - elev, kEpsilon), kSkyHorizonPower);
   half3 col = mix(half3(u.skyZenithAndPadding.xyz), half3(u.skyHorizonAndPadding.xyz), half(horiz));

   float3 moonDir = safeNormalize(kInternetMoonWorldPos - u.cameraPosAndTime.xyz, float3(-0.17f, 0.16f, -0.97f));
   float moonCos = clamp(dot(rd, moonDir), -1.0f, 1.0f);
   float moonAng = acos(moonCos);

   if (isMirrorPass) {
      half mirrorMist = half(exp(-elev * kSkyMistElevDecay));
      col += half3(u.skyHorizonAndPadding.xyz) * half(kSkyMistHorizGain) * mirrorMist;
      if (u.fogColorAndPadding.w > 0.5f) {
         float mirrorMoonCore = exp(-pow(moonAng / (kMoonDiscRadius * 1.18f), 2.3f)) * 0.72f;
         float mirrorMoonCorona = exp(-moonAng * 9.5f) * 0.26f;
         float mirrorMoonMask = smoothstep(-0.02f, 0.05f, elev);
         col += half3((kMoonCoreColor * mirrorMoonCore + kMoonCoronaColor * mirrorMoonCorona) * mirrorMoonMask);
      }
      col *= half(1.0f - night * kSkyNightDimFactor);
      return half4(col, half(1.0f));
   }

   float2 cloudUv = rd.xz / (rd.y + kSkyCloudProjBias) * kSkyCloudUvScale + time * kSkyCloudDriftRate;
   float c1 = noiseTex.sample(wrapSamp, cloudUv * kSkyCloudLayer1TexScale).r;
   float c2 = noiseTex.sample(wrapSamp, cloudUv * kSkyCloudLayer2TexScale - time * kSkyCloudLayer2Drift).g;
   float cloudRaw = c1 * kSkyCloudWeight1 + c2 * kSkyCloudWeight2;
   float cloudDensity = smoothstep(0.28f, 0.84f, cloudRaw);
   half cloudMask = half(
      smoothstep(kSkyCloudMaskLo, kSkyCloudMaskHi, cloudRaw)
      * smoothstep(0.0f, kSkyCloudElevHi, elev)
      * (1.0f - elev * kSkyCloudElevFade)
   );

   float az = atan2(rd.x, -rd.z);
   half centerGlow = half(exp(-pow(az * kSkyCenterAzScale, 2.0f)) * exp(-elev * kSkyCenterElevDecay));
   half westGlow = half(exp(-pow((az + kSkyWestAzOffset) * kSkyWestAzScale, 2.0f)) * exp(-elev * kSkyWestElevDecay));
   half eastGlow = half(exp(-pow((az - kSkyEastAzOffset) * kSkyEastAzScale, 2.0f)) * exp(-elev * kSkyEastElevDecay));

   half3 cloudTint = half3(u.skyHorizonAndPadding.xyz) * half(kSkyCloudHorizGain)
      + half3(u.primaryAndPadding.xyz) * (half(kSkyCloudPrimaryGain) * centerGlow)
      + half3(u.crimsonAndPadding.xyz) * (half(kSkyCloudCrimsonGain) * westGlow)
      + half3(u.secondaryAndPadding.xyz) * (half(kSkyCloudSecondaryGain) * eastGlow);

   col += cloudTint * cloudMask * half(kSkyCloudCompositeGain);

   // Luminous Internet Moon peeking behind the drifting cloud layer with subtle lunar maria and silver-lined Mie forward scatter
   if (u.fogColorAndPadding.w > 0.5f) {
      float moonHorizonMask = smoothstep(-0.02f, 0.04f, elev);
      float moonDisc = smoothstep(kMoonDiscRadius * 1.12f, kMoonDiscRadius * 0.70f, moonAng);
      float moonLimb = 0.74f + 0.26f * sqrt(max(1.0f - pow(clamp(moonAng / kMoonDiscRadius, 0.0f, 1.0f), 2.0f), 0.0f));
      float3 moonRight = safeNormalize(cross(float3(0.0f, 1.0f, 0.0f), moonDir), float3(1.0f, 0.0f, 0.0f));
      float3 moonUp = cross(moonDir, moonRight);
      float2 moonLocalUv = float2(dot(rd, moonRight), dot(rd, moonUp)) / max(kMoonDiscRadius, 0.001f) * 0.34f + float2(0.52f, 0.48f);
      float mareTex = noiseTex.sample(wrapSamp, moonLocalUv).r;
      float mareShade = 0.80f + 0.24f * smoothstep(0.28f, 0.78f, mareTex);
      float cloudTrans = pow(clamp(1.0f - cloudDensity * 0.88f, 0.0f, 1.0f), 1.65f);
      float innerCorona = exp(-moonAng * 14.5f) * (0.42f + 0.36f * cloudTrans);
      float outerHalo = exp(-moonAng * 3.6f) * 0.20f;
      float silverLining = smoothstep(0.18f, 0.64f, cloudDensity) * (1.0f - smoothstep(0.68f, 0.95f, cloudDensity) * 0.38f) * exp(-moonAng * 5.2f);
      float3 moonAuraTint = mix(kMoonCoronaColor, u.primaryAndPadding.xyz * 0.55f + float3(0.45f, 0.55f, 0.68f), 0.25f);
      col += half3((kMoonCoreColor * moonDisc * moonLimb * mareShade * cloudTrans
         + moonAuraTint * (innerCorona + outerHalo)
         + kMoonCloudSilverTint * silverLining * 0.76f) * moonHorizonMask);
   }

   half mistBand = half(exp(-elev * kSkyMistElevDecay));
   col += (half3(u.skyHorizonAndPadding.xyz) * half(kSkyMistHorizGain)
      + half3(u.primaryAndPadding.xyz) * half(kSkyMistPrimaryGain) * centerGlow
      + half3(u.crimsonAndPadding.xyz) * half(kSkyMistCrimsonGain) * westGlow) * mistBand;
   col *= half(1.0f - night * kSkyNightDimFactor);

   return half4(col, half(1.0f));
}

// ---------------------------------------------------------------------------
// 2. AAA PBR ARCHITECTURAL SKYSCRAPERS, ANODIZED LOUVERS & 3D INTERIOR MAPPING
// ---------------------------------------------------------------------------
constant float3 kDefaultAlbedoDark = float3(0.048f, 0.056f, 0.068f);
constant float3 kDefaultAlbedoLight = float3(0.074f, 0.082f, 0.094f);
constant float kDefaultMetallic = 0.62f;
constant float kDefaultRoughness = 0.36f;

constant float kViaductSeamScale = 0.16f;
constant float kViaductSeamMinFw = 0.008f;
constant float kViaductSeamFadeStart = 0.14f;
constant float kViaductSeamFadeEnd = 0.48f;
constant float kViaductSeamWidthMul = 1.5f;
constant float kViaductSeamWidthBias = 0.012f;
constant float3 kViaductRailAlbedo = float3(0.032f, 0.039f, 0.050f);
constant float kViaductRailSeamDarken = 0.22f;
constant float kViaductRailMetallic = 0.92f;
constant float kViaductRailRoughness = 0.22f;
constant float kViaductGlintUvY = 0.84f;
constant float kViaductGlintSharpness = 28.0f;
constant float3 kViaductGlintHighlight = float3(0.76f, 0.88f, 1.0f);
constant float kViaductGlintMix = 0.55f;
constant float kViaductGlintGain = 0.09f;
constant float3 kViaductSpineAlbedo = float3(0.016f, 0.021f, 0.029f);
constant float kViaductSpineSeamDarken = 0.28f;
constant float kViaductSpineMetallic = 0.86f;
constant float kViaductSpineRoughness = 0.28f;
constant float kViaductUndersideNormalY = -0.25f;
constant float kViaductUndersideAo = 0.45f;
constant float kViaductTopAo = 0.88f;

constant float kLouverHeightFreq = 4.5f;
constant float kLouverFadeStart = 0.18f;
constant float kLouverFadeEnd = 0.65f;
constant float3 kLouverAlbedo = float3(0.026f, 0.031f, 0.039f);
constant float kLouverMetallic = 0.72f;
constant float kLouverRoughness = 0.42f;
constant float kLouverAoBase = 0.64f;
constant float kLouverAoSpan = 0.36f;
constant float kLouverNormalPerturb = 0.16f;

constant float3 kOfflineLatticeAlbedo = float3(0.050f, 0.058f, 0.068f);
constant float kOfflineLatticeMetallic = 0.86f;
constant float kOfflineLatticeRoughness = 0.34f;

constant float kStructuralToneBase = 0.92f;
constant float kStructuralToneAmp = 0.14f;
constant float3 kRoofConcreteAlbedo = float3(0.026f, 0.030f, 0.037f);
constant float kRoofConcreteMetallic = 0.06f;
constant float kRoofRoughMin = 0.42f;
constant float kRoofRoughMax = 0.82f;
constant float kRoofRoughToneLow = 0.30f;
constant float kRoofRoughToneHigh = 0.75f;
constant float kStoneArchetypeMin = 0.48f;
constant float kStoneArchetypeMax = 0.78f;
constant float3 kStoneFrameAlbedo = float3(0.048f, 0.052f, 0.060f);
constant float kMetalFrameBoost = 1.45f;
constant float3 kMetalFrameBias = float3(0.024f, 0.030f, 0.040f);
constant float kStoneMetallic = 0.10f;
constant float kMetalFrameMetallic = 0.78f;
constant float kStoneRoughness = 0.74f;
constant float kMetalFrameRoughness = 0.34f;

constant float kHeroFloorHeight = 1.65f;
constant float kBgFloorHeightMin = 1.55f;
constant float kBgFloorHeightMax = 1.85f;
constant float kHeroBayWidth = 1.25f;
constant float kBgBayWidthMin = 1.08f;
constant float kBgBayWidthMax = 1.48f;
constant float2 kGridMinFwidth = float2(0.002f, 0.002f);
constant float kMullionFadeStart = 0.28f;
constant float kMullionFadeEnd = 0.72f;
constant float kDetailFadeStart = 0.14f;
constant float kDetailFadeEnd = 0.58f;
constant float kArchetypeSleekMax = 0.42f;
constant float kArchetypeClassicMax = 0.75f;
constant float kMullionWidthSleek = 0.080f;
constant float kMullionWidthClassic = 0.135f;
constant float kMullionWidthModern = 0.095f;
constant float kSpandrelBotLobby = 0.06f;
constant float kSpandrelBotSleek = 0.22f;
constant float kSpandrelBotStandard = 0.28f;
constant float kSpandrelTopSleek = 0.90f;
constant float kSpandrelTopStandard = 0.88f;
constant float kMullionAaScale = 1.35f;
constant float kMullionAaMin = 0.018f;
constant float kFacadeBaseFadeLow = 5.35f;
constant float kFacadeBaseFadeHigh = 5.65f;
constant float kFacadeTopFadeOuter = 0.55f;
constant float kFacadeTopFadeInner = 0.85f;
constant float kPaneDivisorFloor = 0.1f;
constant float kGlassPillowX = 0.014f;
constant float kGlassPillowY = 0.012f;
constant float kStonePierArchetypeMax = 0.72f;
constant float kFacadeMetalBoost = 1.30f;
constant float3 kFacadeMetalBias = float3(0.018f, 0.023f, 0.032f);
constant float3 kSmokedGlassAlbedo = float3(0.005f, 0.009f, 0.015f);
constant float kSmokedGlassMetallic = 0.04f;
constant float kFacadeStoneRough = 0.72f;
constant float kSmokedGlassRough = 0.068f;
constant float kSubpixelRoughLift = 0.18f;
constant float kFacadeRoughMax = 0.85f;
constant float kGlassMaskEpsilon = 0.01f;

constant float3 kCoveBezelAlbedo = float3(0.045f, 0.054f, 0.066f);
constant float kCoveBezelMetallic = 0.88f;
constant float kCoveBezelRoughness = 0.24f;
constant float kCoveSoftBase = 0.55f;
constant float kCoveSoftSpan = 0.45f;
constant float kCoveSoftExp = 0.6f;
constant float kCoveStandbyGain = 0.0f;
constant float kCovePrimaryPulseBase = 0.92f;
constant float kCovePrimaryPulseAmp = 0.08f;
constant float kCovePrimaryPulseSpeed = 1.8f;
constant float kCovePrimaryPulseYFreq = 0.08f;
constant float3 kCovePrimaryHighlight = float3(0.75f, 0.92f, 1.0f);
constant float kCovePrimaryMix = 0.45f;
constant float kCovePrimaryGain = 0.11f;
constant float kCoveBottleneckPulseBase = 0.92f;
constant float kCoveBottleneckPulseAmp = 0.12f;
constant float kCoveBottleneckPulseSpeed = 2.8f;
constant float kCoveBottleneckPulseYFreq = 0.10f;
constant float kCoveBottleneckSpikeBoost = 0.22f;
constant float3 kCoveBottleneckAccent = float3(1.0f, 0.42f, 0.16f);
constant float kCoveBottleneckMix = 0.35f;
constant float kCoveBottleneckGain = 0.14f;
constant float kCoveSecondaryGain = 0.11f;
constant float kCoveTertiaryMix = 0.30f;
constant float kCoveTertiaryGain = 0.11f;

constant float3 kMastAlbedo = float3(0.032f, 0.038f, 0.046f);
constant float kMastMetallic = 0.88f;
constant float kMastRoughness = 0.30f;
constant float kMastTipExtraHeight = 14.0f;
constant float kMastTipSmoothStart = 0.94f;
constant float kMastBeaconPulseSpeed = 2.2f;
constant float kMastBeaconPhaseMul = 1.7f;
constant float3 kMastBeaconColor = float3(1.0f, 0.14f, 0.06f);
constant float kMastBeaconGain = 1.35f;

constant float kCanyonAoMin = 0.32f;
constant float kCanyonAoHeight = 24.0f;
constant float kEnvSpecRoughAtten = 0.76f;
constant float kEnvSpecOpaqueGain = 0.78f;
constant float kEnvSpecGlassGain = 1.78f;
constant float kEnvDiffWeight = 0.65f;
constant float3 kRimLightDir = float3(-0.62f, 0.38f, -0.58f);
constant float3 kKeyLightRadiance = float3(0.44f, 0.54f, 0.74f) * 1.05f;
constant float3 kRimLightRadiance = float3(0.14f, 0.22f, 0.34f) * 0.72f;
constant float kBounceDecay = 0.038f;
constant float3 kBounceLightColor = float3(0.16f, 0.15f, 0.18f);

constant float kViaductSpillScale = 0.20f;
constant float kBuildingSpillScale = 0.32f;
constant float kPrimaryHostLightFalloff = 0.00120f;
constant float kPrimaryHostLightGain = 0.16f;
constant float kBottleneckPeerLightFalloff = 0.00125f;
constant float kBottleneckPeerLightPulseAmp = 0.05f;
constant float kBottleneckPeerLightPulseSpeed = 2.8f;
constant float kBottleneckPeerLightSpikeBoost = 0.14f;
constant float kBottleneckPeerLightGain = 0.14f;
constant float kSecondaryPeerLightFalloff = 0.00125f;
constant float kSecondaryPeerLightGain = 0.14f;

constant float3 kGlassInteriorTint = float3(0.84f, 0.86f, 0.90f);
constant float kNightInteriorDim = 0.16f;
constant float kNightEmissiveDim = 0.15f;
constant float kWaterLevelY = 2.2f;
constant float kDoubleWaterLevelY = 4.4f;
constant float kSplashBaseRise = 0.45f;
constant float kSplashLoadRise = 1.65f;
constant float kSplashWetMargin = 3.10f;
constant float2 kSplashWave0Dir = float2(0.80f, -0.60f);
constant float2 kSplashWave1Dir = float2(0.52f, -0.85f);
constant float kSplashWave0K = 0.1013417f;
constant float kSplashWave1K = 0.1653470f;
constant float kSplashWave0PhaseSpeed = 9.8390f;
constant float kSplashWave1PhaseSpeed = 7.7026f;
constant float kSplashWindwardBase = 0.34f;
constant float kSplashWindwardGain = 0.66f;
constant float kSplashNoiseUvScale = 0.34f;
constant float kSplashNoiseRiseSpeed = 0.28f;
constant float kSplashWetAlbedoScale = 0.48f;
constant float kSplashWetRoughness = 0.09f;
constant float3 kSplashFoamColor = float3(0.56f, 0.64f, 0.72f);
constant float kSplashFoamGain = 0.64f;
constant float kSplashFoamFogPunch = 0.40f;
constant float kDistFogDensity = 0.0024f;
constant float kDistFogExp = 1.68f;
constant float kGroundFogCeilingMin = 12.0f;
constant float kGroundFogCeilingMax = 26.0f;
constant float kGroundFogScaleDivisor = 0.52f;
constant float kGroundFogWindCarrier = 0.0086f;
constant float kGroundFogNoiseScaleA = 0.0072f;
constant float kGroundFogNoiseScaleB = 0.0155f;
constant float kGroundFogNoiseWeightA = 0.64f;
constant float kGroundFogNoiseWeightB = 0.36f;
constant float kGroundFogBaseOpacity = 0.46f;
constant float kGroundFogTurbOpacity = 0.34f;
constant float kGroundFogDistBase = 0.20f;
constant float kGroundFogDistGain = 0.80f;
constant float kGroundFogDistDensity = 0.0082f;
constant float kFogMaxAmt = 0.95f;
constant float kFogBaseBoost = 1.08f;
constant float kFogHorizonLiftMix = 0.30f;
constant float3 kGroundMistScatterTint = float3(0.068f, 0.092f, 0.125f);
constant float kGroundMistScatterMix = 0.56f;
constant float kFogBottleneckGain = 0.010f;
constant float kFogBottleneckDecay = 0.032f;
constant float kFogBottleneckSpikeBoost = 0.20f;
constant float kFogPrimaryGain = 0.010f;
constant float kFogPrimaryDecay = 0.030f;
constant float kFogSecondaryGain = 0.008f;
constant float kFogSecondaryDecay = 0.032f;
constant float kNightFogDim = 0.24f;

/**
 * Rasterizer output for architectural skyscrapers, hero peer towers, mechanical louvers, and lattices.
 * - position: clip-space vertex position.
 * - worldPos: world-space position (Y-mirrored during planar reflection pass).
 * - normal:   normalized world-space surface normal.
 * - uv:       facade metric UV coordinates.
 * - meta:     flat per-primitive metadata (x = bldId, y = role, z = towerH, w = partType).
 */
struct BuildingOut {
   float4 position [[position]];
   float3 worldPos;
   float3 normal;
   float2 uv;
   float localY;
   float4 meta [[flat]];
};

/**
 * Transforms architectural city mesh vertices into clip space, mirroring vertically for planar reflection passes.
 * Preserves building-local height (`localY`) anchored to moving structures so curtain-wall floors and windows travel 1:1 with rising/sinking satellites.
 * - vertices: device buffer of packed CityVertexData attributes.
 * - u:        per-frame world uniforms containing viewProjection and reflection sign flag.
 * - vid:      vertex index.
 * - Returns:  BuildingOut stage payload for buildingFragment.
 */
vertex BuildingOut buildingVertex(
   const device CityVertexData *vertices [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   constant SatelliteLifecycleUniforms &sat [[buffer(2)]],
   uint vid [[vertex_id]]
) {
   CityVertexData v = vertices[vid];
   float3 p = v.positionAndBldId.xyz;
   float3 n = v.normalAndRole.xyz;
   float localY = p.y;
   float4 meta = float4(v.positionAndBldId.w, v.normalAndRole.w, v.uvAndTowerMeta.z, v.uvAndTowerMeta.w);
   float bldId = v.positionAndBldId.w;
   if (bldId >= kSatelliteIdMin && bldId <= kSatelliteIdMax) {
      int satIdx = min(max(int(bldId - kSatelliteIdMin), 0), 7);
      float4 satA = sat.lifecycleA[satIdx];
      float2 anchor = sat.anchorAndLink[satIdx].xy;
      localY = p.y * satA.y;
      meta.z = v.uvAndTowerMeta.z * satA.y;
      float3 rel = float3(p.x - anchor.x, localY, p.z - anchor.y);

      float sx = sin(satA.z);
      float cx = cos(satA.z);
      float sz = sin(satA.w);
      float cz = cos(satA.w);

      float3 rX = float3(rel.x, rel.y * cx - rel.z * sx, rel.y * sx + rel.z * cx);
      float3 rXZ = float3(rX.x * cz - rX.y * sz, rX.x * sz + rX.y * cz, rX.z);
      p = float3(anchor.x + rXZ.x, rXZ.y + satA.x, anchor.y + rXZ.z);

      float3 nX = float3(n.x, n.y * cx - n.z * sx, n.y * sx + n.z * cx);
      n = float3(nX.x * cz - nX.y * sz, nX.x * sz + nX.y * cz, nX.z);
   }

   if (u.flags.x < 0.0f) {
      p.y = kDoubleWaterLevelY - p.y;
      n.y = -n.y;
   }

   BuildingOut out;
   out.worldPos = p;
   out.normal = safeNormalize(n, float3(0.0f, 1.0f, 0.0f));
   out.uv = v.uvAndTowerMeta.xy;
   out.localY = localY;
   out.meta = meta;
   out.position = u.viewProjection * float4(p, 1.0f);
   return out;
}

/**
 * Shades PBR skyscrapers, smoked glass curtain walls with 3D raycasted interiors, anodized steel mechanical louvers,
 * proud titanium/stone pilasters, offline structural lattices, recessed architectural light coves, aviation masts,
 * organic satellite lifecycle weathering/decay, pitch-black standby facades, and smooth atmospheric coastal fog.
 * - in: interpolated BuildingOut fragment payload.
 * - u:  per-frame world uniforms.
 * - Returns: sanitized linear HDR radiance RGBA.
 */
fragment float4 buildingFragment(
   BuildingOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]],
   constant float4 *heroTelemetryA [[buffer(1)]],
   constant float4 *heroTelemetryB [[buffer(2)]],
   constant float4 *heroTelemetryC [[buffer(3)]],
   constant SatelliteLifecycleUniforms &sat [[buffer(4)]],
   texture2d<float> noiseTex [[texture(0)]],
   sampler wrapSamp [[sampler(0)]]
) {
   float3 wp = in.worldPos;
   float3 Ngeo = safeNormalize(in.normal, float3(0.0f, 1.0f, 0.0f));
   float mirrorY = u.flags.x;
   float spike = u.flags.y;
   float night = u.flags.z;
   float fleetLoad = clamp(u.skyHorizonAndPadding.w, 0.0f, 1.0f);
   float time = u.cameraPosAndTime.w;
   float3 camPos = u.cameraPosAndTime.xyz;

   if (mirrorY < 0.0f) {
      if (wp.y > kWaterLevelY) {
         discard_fragment();
      }
      Ngeo.y = -Ngeo.y;
   }

   float wy = mirrorY < 0.0f ? max(0.0f, kDoubleWaterLevelY - wp.y) : max(0.0f, wp.y);
   float localY = max(0.0f, in.localY);
   float3 pEval = float3(wp.x, wy, wp.z);
   float3 camEval = mirrorY < 0.0f ? float3(camPos.x, kDoubleWaterLevelY - camPos.y, camPos.z) : camPos;
   float3 V = safeNormalize(camEval - pEval, float3(0.0f, 0.0f, 1.0f));
   float3 I = -V;

   float bldId = rint(in.meta.x);
   uint bldIdU = uint(max(0.0f, bldId));
   float role = in.meta.y;
   float towerH = max(in.meta.z, 1.0f);
   float partType = in.meta.w;
   bool isViaduct = bldId >= kViaductBldIdMin;
   float isWall = step(abs(Ngeo.y), kWallNormalYMax);

   float3 refUp = abs(Ngeo.y) < kRefUpNormalYLimit ? float3(0.0f, 1.0f, 0.0f) : float3(0.0f, 0.0f, 1.0f);
   float3 T = safeNormalize(cross(refUp, Ngeo), float3(1.0f, 0.0f, 0.0f));
   float3 B = safeNormalize(cross(Ngeo, T), float3(0.0f, 1.0f, 0.0f));
   if (B.y < 0.0f && isWall > kHalfScale) {
      B = -B;
      T = -T;
   }

   int slotIdx = getHeroSlotIndex(bldIdU);
   float4 telA = slotIdx >= 0 ? heroTelemetryA[slotIdx] : float4(0.0f, -1.0f, 0.0f, 0.0f);
   float4 telB = slotIdx >= 0 ? heroTelemetryB[slotIdx] : float4(0.0f);
   float4 telC = slotIdx >= 0 ? heroTelemetryC[slotIdx] : float4(0.0f);
   float heroLoad = slotIdx >= 0 ? max(clamp(telA.x, 0.0f, 1.0f), max(telA.y, 0.0f)) : (role > kRoleBackgroundThreshold ? getHeroLoad(role, u) : 0.0f);
   float heroHot = slotIdx >= 0 ? clamp(telB.w, 0.0f, 1.0f) : (role > kRoleBackgroundThreshold ? getHeroBottleneck(role, u) : 0.0f);
   bool isStandbyHero = slotIdx >= 0
      ? (telB.z > kHalfScale)
      : ((role > kRoleBackgroundThreshold) && (heroLoad <= kStandbyLoadThreshold) && (heroHot < kHotActiveThreshold));

   int satIdx = (bldId >= kSatelliteIdMin && bldId <= kSatelliteIdMax) ? min(max(int(bldId - kSatelliteIdMin), 0), 7) : -1;
   float satPower = satIdx >= 0 ? clamp(sat.lifecycleB[satIdx].x, 0.0f, 1.0f) : 1.0f;
   float satDecay = satIdx >= 0 ? clamp(sat.lifecycleB[satIdx].y, 0.0f, 1.0f) : 0.0f;
   float satSurge = satIdx >= 0 ? clamp(sat.lifecycleB[satIdx].z, 0.0f, 1.0f) : 0.0f;

   // Fast reflection-pass shading: skips 3D parallax raycasting and full GGX PBR for half-res blurred ocean reflections
   if (mirrorY < 0.0f) {
      float3 mirrorCol = sampleNightEnvDiffuse(Ngeo, u) * kDefaultAlbedoDark * kMirrorAmbientScale;
      if (!isViaduct && partType > kPartFoundationMin) {
         mirrorCol = sampleNightEnvDiffuse(Ngeo, u) * kFoundationStoneDark * kMirrorAmbientScale;
      } else if (!isViaduct && partType > kPartNetworkMin) {
         float3 wingN = Ngeo;
         float3 wingAlb;
         float wingMet;
         float wingRough;
         float wingAo;
         float3 wingEmissive;
         float wingGlassMask;
         float3 wingInterior;
         shadeHardwareWing(partType, in.uv, pEval, localY, bldIdU, role, towerH, heroLoad, heroHot, telA, telB, telC, isStandbyHero, true, I, T, B, Ngeo, time, spike, u, wingN, wingAlb, wingMet, wingRough, wingAo, wingEmissive, wingGlassMask, wingInterior);
         mirrorCol += (wingEmissive + wingInterior * wingGlassMask * kMirrorInteriorScale) * (1.0f - night * kNightEmissiveDim);
      } else if (!isViaduct && partType <= kPartPilasterMin && isWall > kHalfScale && !isStandbyHero) {
         int2 mirrorCell = int2(int(floor(in.uv.x / kMirrorRoomGridX)), int(floor(localY / kMirrorRoomGridY)));
         float roomSeed = hashInt(mirrorCell.x, mirrorCell.y, bldIdU, kSaltRoomSeed);
         bool isLobby = localY < kLobbyMaxHeight;
         float occThresh = computeOccupancyThreshold(role, localY, towerH, heroHot, telA, isLobby, isStandbyHero, 0.5f, 0.5f);
         float satMult = satIdx >= 0 ? satPower : 1.0f;
         if (roomSeed >= occThresh && satMult > 0.05f) {
            float3 lightCol = resolveRoomLightColor(mirrorCell, bldIdU, role, localY, towerH, heroHot, isLobby, isStandbyHero, u);
            mirrorCol += lightCol * kAvgLitLuminanceScale * kMirrorInteriorScale * satMult * (1.0f - night * kNightInteriorDim);
         }
      } else if (partType > kPartCoveMin && partType < kPartCoveMax && !isStandbyHero) {
         float3 coveCol = (role < kRolePrimaryHost && heroHot < kHotActiveThreshold)
            ? u.primaryAndPadding.xyz
            : ((role < kRoleBottleneckPeer || heroHot > kHotActiveThreshold)
               ? u.crimsonAndPadding.xyz
               : (role < kRoleSecondaryPeer ? u.secondaryAndPadding.xyz : u.amberAndPadding.xyz));
         mirrorCol += coveCol * kCovePrimaryGain * satPower * (1.0f - night * kNightEmissiveDim);
      } else if (partType > kPartMastMin && partType < kPartMastMax && !isStandbyHero) {
         float topTip = smoothstep(kMastTipSmoothStart, 1.0f, clamp(localY / (towerH + kMastTipExtraHeight), 0.0f, 1.0f));
         mirrorCol += kMastBeaconColor * topTip * kMastBeaconGain * satPower;
      }

      float mirrorDist = length(camPos - wp);
      float mirrorFog = min(1.0f - exp(-mirrorDist * kMirrorFogDensity), kFogMaxAmt);
      mirrorCol = mix(mirrorCol, u.fogColorAndPadding.xyz * kFogBaseBoost * (1.0f - night * kNightFogDim), mirrorFog);
      return float4(sanitizeHdr(mirrorCol, kHdrSceneMax), 1.0f);
   }

   float archetype = hashInt(1, 0, bldIdU, kSaltArchetype);

   float3 N = Ngeo;
   float3 albedo = mix(kDefaultAlbedoDark, kDefaultAlbedoLight, archetype);
   float metallic = kDefaultMetallic;
   float roughness = kDefaultRoughness;
   float3 F0 = kDielectricF0;
   float surfaceAO = 1.0f;
   float3 emissive = float3(0.0f);
   float3 glassInterior = float3(0.0f);
   float glassMask = 0.0f;

   if (isViaduct) {
      float seamCoord = in.uv.x * kViaductSeamScale;
      float seamFw = max(fwidth(seamCoord), kViaductSeamMinFw);
      float seamFade = 1.0f - smoothstep(kViaductSeamFadeStart, kViaductSeamFadeEnd, seamFw);
      float seamDist = min(fract(seamCoord), 1.0f - fract(seamCoord));
      float jointLine = (1.0f - smoothstep(seamFw * kHalfScale, seamFw * kViaductSeamWidthMul + kViaductSeamWidthBias, seamDist)) * seamFade;

      if (partType > kPartLouverMin) {
         albedo = kViaductRailAlbedo * (1.0f - jointLine * kViaductRailSeamDarken);
         metallic = kViaductRailMetallic;
         roughness = kViaductRailRoughness;
         float edgeGlint = exp(-pow((in.uv.y - kViaductGlintUvY) * kViaductGlintSharpness, 2.0f));
         emissive += mix(u.primaryAndPadding.xyz, kViaductGlintHighlight, kViaductGlintMix) * edgeGlint * kViaductGlintGain;
      } else {
         albedo = kViaductSpineAlbedo * (1.0f - jointLine * kViaductSpineSeamDarken);
         metallic = kViaductSpineMetallic;
         roughness = kViaductSpineRoughness;
         surfaceAO *= (Ngeo.y < kViaductUndersideNormalY) ? kViaductUndersideAo : kViaductTopAo;
      }
   } else if (partType > kPartFoundationMin) {
      // Battered weathered coastal granite / board-formed concrete marine seawall foundation & dry plinth terrace (zero glass windows)
      float2 stoneNoiseUv = (isWall > kHalfScale ? float2(in.uv.x, localY) : wp.xz) * 0.14f + bldId * 0.07f;
      float stoneGrainA = noiseTex.sample(wrapSamp, stoneNoiseUv).r;
      float stoneGrainB = noiseTex.sample(wrapSamp, stoneNoiseUv * 2.85f + float2(0.37f, 0.61f)).g;
      float stoneVar = stoneGrainA * 0.65f + stoneGrainB * 0.35f;

      if (isWall > kHalfScale) {
         float rowIdx = floor(localY / kFoundationCourseHeight);
         float2 ashlarGrid = float2((in.uv.x + rowIdx * (kFoundationBlockWidth * 0.5f)) / kFoundationBlockWidth, localY / kFoundationCourseHeight);
         float2 ashlarF = fract(ashlarGrid);
         float2 ashlarFw = max(fwidth(ashlarGrid), kGridMinFwidth);
         float jointFade = 1.0f - smoothstep(0.24f, 0.62f, max(ashlarFw.x, ashlarFw.y));
         float jx = smoothstep(0.018f, 0.042f + ashlarFw.x, min(ashlarF.x, 1.0f - ashlarF.x));
         float jy = smoothstep(0.024f, 0.056f + ashlarFw.y, min(ashlarF.y, 1.0f - ashlarF.y));
         float blockMask = mix(1.0f, jx * jy, jointFade);
         float blockTone = 0.86f + 0.28f * hash12(floor(ashlarGrid) + float2(bldId, 3.1f));

         float3 graniteCol = mix(kFoundationStoneDark, kFoundationStoneLight, stoneVar) * blockTone;
         float tidalBelt = smoothstep(kWaterLevelY + 2.8f, kWaterLevelY + 0.2f, wy) * smoothstep(0.28f, 0.78f, stoneGrainA);
         graniteCol = mix(graniteCol, kFoundationTidalTint, tidalBelt * 0.52f);
         albedo = graniteCol * mix(0.58f, 1.0f, blockMask);
         metallic = kFoundationMetallic;
         roughness = mix(kFoundationRoughMin, kFoundationRoughMax, stoneVar);
         surfaceAO *= mix(0.68f, 1.0f, blockMask);
         N = safeNormalize(Ngeo + B * ((jy - 0.5f) * 0.05f * jointFade) + T * ((stoneGrainB - 0.5f) * 0.04f), Ngeo);
      } else {
         float2 deckGrid = wp.xz / kFoundationDeckGrid;
         float2 deckF = fract(deckGrid);
         float2 deckFw = max(fwidth(deckGrid), kGridMinFwidth);
         float deckFade = 1.0f - smoothstep(0.22f, 0.58f, max(deckFw.x, deckFw.y));
         float seam = smoothstep(0.015f, 0.038f + deckFw.x, min(deckF.x, 1.0f - deckF.x))
            * smoothstep(0.015f, 0.038f + deckFw.y, min(deckF.y, 1.0f - deckF.y));
         albedo = kFoundationDeckAlbedo * (0.88f + 0.24f * stoneVar) * mix(0.70f, 1.0f, mix(1.0f, seam, deckFade));
         metallic = kFoundationMetallic;
         roughness = mix(0.56f, 0.76f, stoneVar);
         surfaceAO *= mix(0.80f, 1.0f, mix(1.0f, seam, deckFade));
      }
   } else if (partType > kPartNetworkMin) {
      // Photorealistic 3D interior-mapped architectural annexes: Telecom Radomes (6), Memory Glass Annex (7), SSD Vault Annex (8), HDD Rotunda (9)
      shadeHardwareWing(partType, in.uv, pEval, localY, bldIdU, role, towerH, heroLoad, heroHot, telA, telB, telC, isStandbyHero, false, I, T, B, Ngeo, time, spike, u, N, albedo, metallic, roughness, surfaceAO, emissive, glassMask, glassInterior);
   } else if (partType > kPartLouverMin) {
      // Dark matte anodized steel architectural mechanical louvers & chiller penthouses
      float louverFreq = localY * kLouverHeightFreq;
      float louverFw = fwidth(louverFreq);
      float louverFade = 1.0f - smoothstep(kLouverFadeStart, kLouverFadeEnd, louverFw);
      float louverWave = sin(louverFreq * kTwoPi) * louverFade;

      albedo = kLouverAlbedo;
      metallic = kLouverMetallic;
      roughness = kLouverRoughness;
      surfaceAO *= (kLouverAoBase + kLouverAoSpan * clamp(louverWave * kHalfScale + kHalfScale, 0.0f, 1.0f));
      N = safeNormalize(Ngeo + B * (louverWave * kLouverNormalPerturb), Ngeo);
   } else if (partType > kPartLatticeMin) {
      // Dark structural steel lattice mast for offline peer nodes
      albedo = kOfflineLatticeAlbedo;
      metallic = kOfflineLatticeMetallic;
      roughness = kOfflineLatticeRoughness;
   } else if (partType > kPartPilasterMin || isWall < kHalfScale) {
      // Architectural corner pilasters, setback ledges, rooftop concrete & mechanical trim
      float2 toneUv = (isWall > kHalfScale ? float2(in.uv.x, localY) : wp.xz) * kStructuralNoiseTexScale + bldId * kStructuralNoiseTexScale;
      float lowTone = kStructuralToneBase + kStructuralToneAmp * noiseTex.sample(wrapSamp, toneUv).b;
      if (isWall < kHalfScale) {
         albedo = kRoofConcreteAlbedo * lowTone;
         metallic = kRoofConcreteMetallic;
         roughness = mix(kRoofRoughMin, kRoofRoughMax, smoothstep(kRoofRoughToneLow, kRoofRoughToneHigh, lowTone));
      } else {
         bool isStoneFrame = archetype > kStoneArchetypeMin && archetype < kStoneArchetypeMax && role < kRoleBackgroundThreshold;
         albedo = isStoneFrame
            ? kStoneFrameAlbedo * lowTone
            : (u.metalBaseAndPadding.xyz * kMetalFrameBoost + kMetalFrameBias) * lowTone;
         metallic = isStoneFrame ? kStoneMetallic : kMetalFrameMetallic;
         roughness = isStoneFrame ? kStoneRoughness : kMetalFrameRoughness;
      }
   } else {
      // Curtain-wall facade anchored to building-local height (localY) so windows move 1:1 with rising/sinking structures
      float floorH = (role > kRoleBackgroundThreshold) ? kHeroFloorHeight : mix(kBgFloorHeightMin, kBgFloorHeightMax, archetype);
      float bayW = (role > kRoleBackgroundThreshold) ? kHeroBayWidth : mix(kBgBayWidthMin, kBgBayWidthMax, hashInt(2, 0, bldIdU, kSaltBayWidth));
      float2 grid = float2(in.uv.x / bayW, localY / floorH);
      float2 cell = floor(grid);
      float2 f = fract(grid);

      float2 fw = max(fwidth(grid), kGridMinFwidth);
      float maxFw = max(fw.x, fw.y);
      float mullionVis = 1.0f - smoothstep(kMullionFadeStart, kMullionFadeEnd, maxFw);
      float detailFade = 1.0f - smoothstep(kDetailFadeStart, kDetailFadeEnd, maxFw);

      bool isMechFloor = (localY >= kLobbyMaxHeight)
         && (towerH > kMechFloorMinTowerH)
         && (((int(cell.y) + int(bldIdU % 5u)) % kMechFloorPeriod) == kMechFloorOffset);

      float mullionW = (archetype < kArchetypeSleekMax)
         ? kMullionWidthSleek
         : ((archetype < kArchetypeClassicMax) ? kMullionWidthClassic : kMullionWidthModern);
      float spandrelBot = (localY < kLobbyMaxHeight)
         ? kSpandrelBotLobby
         : ((archetype < kArchetypeSleekMax) ? kSpandrelBotSleek : kSpandrelBotStandard);
      float spandrelTop = (archetype < kArchetypeSleekMax) ? kSpandrelTopSleek : kSpandrelTopStandard;

      float aaX = max(fw.x * kMullionAaScale, kMullionAaMin);
      float aaY = max(fw.y * kMullionAaScale, kMullionAaMin);
      float gx = smoothstep(mullionW - aaX, mullionW + aaX, f.x)
         * smoothstep(1.0f - mullionW + aaX, 1.0f - mullionW - aaX, f.x);
      float gy = smoothstep(spandrelBot - aaY, spandrelBot + aaY, f.y)
         * smoothstep(spandrelTop + aaY, spandrelTop - aaY, f.y);
      float heightBounds = smoothstep(kFacadeBaseFadeLow, kFacadeBaseFadeHigh, localY)
         * smoothstep(towerH - kFacadeTopFadeOuter, towerH - kFacadeTopFadeInner, localY);

      float avgGlassFrac = (1.0f - kDoubleScale * mullionW) * (spandrelTop - spandrelBot);
      glassMask = isMechFloor ? 0.0f : (mix(avgGlassFrac, gx * gy, mullionVis) * heightBounds);

      float2 uvPane = clamp(
         float2(
            (f.x - mullionW) / max(1.0f - kDoubleScale * mullionW, kPaneDivisorFloor),
            (f.y - spandrelBot) / max(spandrelTop - spandrelBot, kPaneDivisorFloor)
         ),
         0.0f,
         1.0f
      );

      float paneTiltX = (hashInt(int(cell.x), int(cell.y), bldIdU, kSaltPaneTiltX) - kHalfScale) * kPaneOilCanAmpX;
      float paneTiltY = (hashInt(int(cell.x), int(cell.y), bldIdU, kSaltPaneTiltY) - kHalfScale) * kPaneOilCanAmpY;
      float pillowX = ((uvPane.x - kHalfScale) * kGlassPillowX + paneTiltX) * detailFade;
      float pillowY = ((uvPane.y - kHalfScale) * kGlassPillowY + paneTiltY) * detailFade;
      N = safeNormalize(Ngeo + T * (pillowX * glassMask) + B * (pillowY * glassMask), Ngeo);

      bool stonePier = archetype >= kArchetypeSleekMax && archetype < kStonePierArchetypeMax && role < kRoleBackgroundThreshold;
      float3 frameAlbedo = isMechFloor
         ? kLouverAlbedo
         : (stonePier ? kStoneFrameAlbedo : (u.metalBaseAndPadding.xyz * kFacadeMetalBoost + kFacadeMetalBias));

      albedo = mix(frameAlbedo, kSmokedGlassAlbedo, glassMask);
      metallic = mix(isMechFloor ? kLouverMetallic : (stonePier ? kStoneMetallic : kMetalFrameMetallic), kSmokedGlassMetallic, glassMask);
      roughness = clamp(
         mix(isMechFloor ? kLouverRoughness : (stonePier ? kFacadeStoneRough : kMetalFrameRoughness), kSmokedGlassRough, glassMask) + (1.0f - mullionVis) * kSubpixelRoughLift,
         kSmokedGlassRough,
         kFacadeRoughMax
      );
      if (isMechFloor) {
         float louverWave = sin(localY * kLouverHeightFreq * kTwoPi) * mullionVis;
         surfaceAO *= (kLouverAoBase + kLouverAoSpan * clamp(louverWave * kHalfScale + kHalfScale, 0.0f, 1.0f));
         N = safeNormalize(Ngeo + B * (louverWave * kLouverNormalPerturb), Ngeo);
      }

      if (glassMask > kGlassMaskEpsilon) {
         int2 roomCell = int2(int(floor(cell.x * kHalfScale)), int(cell.y));
         float2 uvRoom = float2(fract(grid.x * kHalfScale), uvPane.y);
         glassInterior = evalInteriorRoom(
            uvRoom, uvPane, roomCell, bldIdU, role, localY, towerH, heroLoad, heroHot, telA, isStandbyHero, isMechFloor, satPower, satDecay,
            I, T, B, Ngeo, detailFade, time, spike, u
         );
      }
   }

   // Stage 2/3 organic weathering, salt-frosted matte glass, bronze-rust oxidation, and upper-bay erosion on decaying satellite pavilions
   if (satIdx >= 0 && satDecay > 0.005f) {
      float weatherPatch = noiseTex.sample(wrapSamp, float2(in.uv.x * 0.09f, localY * 0.09f + bldId * 0.17f)).r;
      float rustMask = satDecay * smoothstep(0.24f, 0.78f, weatherPatch) * (1.0f - glassMask * 0.72f);
      albedo = mix(albedo, kSatOxideRustColor, rustMask * 0.85f);
      albedo = mix(albedo, kSatWeatheredGlassAlbedo, satDecay * glassMask * 0.60f);
      metallic = mix(metallic, 0.18f, satDecay * 0.75f);
      roughness = mix(roughness, kSatWeatheredRoughness, satDecay * (0.62f + 0.32f * glassMask));
      surfaceAO *= (1.0f - satDecay * 0.24f * weatherPatch);

      float hNormSat = clamp(localY / max(towerH, 1.0f), 0.0f, 1.0f);
      if (satDecay > kSatErodeDecayStart && hNormSat > kSatErodeHeightMin && glassMask > kGlassMaskEpsilon) {
         float erodeMask = smoothstep(kSatErodeDecayStart, 0.92f, satDecay) * smoothstep(kSatErodeHeightMin, 0.94f, hNormSat) * smoothstep(0.42f, 0.76f, weatherPatch);
         glassInterior *= (1.0f - erodeMask * 0.85f);
         albedo *= (1.0f - erodeMask * 0.55f);
         roughness = mix(roughness, 0.88f, erodeMask * 0.70f);
      }
   }

   // Subtle hero tower recessed architectural light coves (pitch-black on standby no-telemetry machines)
   if (partType > kPartCoveMin && partType < kPartCoveMax) {
      albedo = kCoveBezelAlbedo;
      metallic = kCoveBezelMetallic;
      roughness = kCoveBezelRoughness;

      if (!isStandbyHero) {
         float coveSoft = kCoveSoftBase + kCoveSoftSpan * pow(max(dot(Ngeo, V), kEpsilon), kCoveSoftExp);
         float coveScale = satIdx >= 0 ? satPower : 1.0f;
         if (role < kRolePrimaryHost && heroHot < kHotActiveThreshold) {
            float pulse = kCovePrimaryPulseBase + kCovePrimaryPulseAmp * sin(time * kCovePrimaryPulseSpeed - localY * kCovePrimaryPulseYFreq);
            emissive += mix(u.primaryAndPadding.xyz, kCovePrimaryHighlight, kCovePrimaryMix) * kCovePrimaryGain * pulse * coveSoft * coveScale;
         } else if (role < kRoleBottleneckPeer || heroHot > kHotActiveThreshold) {
            float pulse = kCoveBottleneckPulseBase + kCoveBottleneckPulseAmp * sin(time * kCoveBottleneckPulseSpeed - localY * kCoveBottleneckPulseYFreq) + spike * kCoveBottleneckSpikeBoost;
            emissive += mix(u.crimsonAndPadding.xyz, kCoveBottleneckAccent, kCoveBottleneckMix) * kCoveBottleneckGain * pulse * coveSoft * coveScale;
         } else if (role < kRoleSecondaryPeer) {
            emissive += u.secondaryAndPadding.xyz * kCoveSecondaryGain * coveSoft * coveScale;
         } else {
            emissive += mix(u.amberAndPadding.xyz, u.primaryAndPadding.xyz, kCoveTertiaryMix) * kCoveTertiaryGain * coveSoft * coveScale;
         }
      }
   } else if (partType > kPartMastMin && partType < kPartMastMax) {
      // Dark structural steel aviation mast with crisp red pulsing warning tip (unlit on standby no-telemetry machines)
      albedo = kMastAlbedo;
      metallic = kMastMetallic;
      roughness = kMastRoughness;
      if (!isStandbyHero) {
         float topTip = smoothstep(kMastTipSmoothStart, 1.0f, clamp(localY / (towerH + kMastTipExtraHeight), 0.0f, 1.0f));
         float beaconPulse = kHalfScale + kHalfScale * sin(time * kMastBeaconPulseSpeed + bldId * kMastBeaconPhaseMul);
         emissive += kMastBeaconColor * topTip * kMastBeaconGain * beaconPulse * (satIdx >= 0 ? satPower : 1.0f);
      }
   }

   // Subtle architectural crown parapet grazing up-light on active fleet citadels
   if (!isViaduct && !isStandbyHero && satIdx < 0 && role > kRoleBackgroundThreshold && isWall > kHalfScale && partType <= kPartPilasterMin) {
      float crownBand = smoothstep(towerH - 2.4f, towerH - 0.35f, localY) * smoothstep(towerH + 0.2f, towerH - 0.15f, localY);
      emissive += float3(0.45f, 0.54f, 0.66f) * crownBand * 0.08f * (0.45f + 0.55f * heroLoad);
   }

   float canyonAO = mix(kCanyonAoMin, 1.0f, smoothstep(0.0f, kCanyonAoHeight, wy));
   float totalAO = surfaceAO * canyonAO;

   // Dramatic breaking-wave run-up, dark wet granite sheen, localized frothy waterline collar, and wispy sea-spray mist (zero solid white blocks or spikes)
   float waveClock = u.oceanClocks.x;
   float surfClock = u.oceanClocks.y;
   float fogClock = u.oceanClocks.z;
   float splashFoam = 0.0f;
   float surgeExtra = satSurge * (kSatSurgeSplashExtra * 0.45f);
   bool canSplash = !isViaduct && !(partType > kPartMastMin && partType < kPartMastMax);
   float maxSplashHeight = kWaterLevelY + kSplashBaseRise + kSplashLoadRise + kSplashWetMargin + surgeExtra + 2.2f;
   if (canSplash && wy < maxSplashHeight) {
      float2 wallNormXZ = normalize(Ngeo.xz + float2(kEpsilon, 0.0f));
      float2 swellDir0 = normalize(kSplashWave0Dir);
      float2 swellDir1 = normalize(kSplashWave1Dir);
      float windward = kSplashWindwardBase + kSplashWindwardGain * clamp(dot(-swellDir0, wallNormXZ) * 0.65f + dot(-swellDir1, wallNormXZ) * 0.35f, 0.0f, 1.0f);
      float swellPhase0 = kHalfScale + kHalfScale * sin(dot(swellDir0, wp.xz) * kSplashWave0K - kSplashWave0PhaseSpeed * waveClock);
      float swellPhase1 = kHalfScale + kHalfScale * sin(dot(swellDir1, wp.xz) * kSplashWave1K - kSplashWave1PhaseSpeed * waveClock);
      float waveMod = swellPhase0 * 0.62f + swellPhase1 * 0.38f;

      float sprayBillowA = noiseTex.sample(
         wrapSamp,
         float2((wp.x + wp.z) * 0.14f + surfClock * 0.06f, wy * 0.22f - surfClock * kSplashNoiseRiseSpeed)
      ).r;
      float sprayBillowB = noiseTex.sample(
         wrapSamp,
         float2((wp.x - wp.z) * kSplashNoiseUvScale - surfClock * 0.09f, wy * 0.48f - surfClock * 0.34f)
      ).g;
      float fineDroplet = noiseTex.sample(
         wrapSamp,
         float2((wp.x + wp.z) * 0.72f + surfClock * 0.11f, wy * 0.88f - surfClock * 0.40f)
      ).a;
      float organicSpray = sprayBillowA * 0.50f + sprayBillowB * 0.34f + fineDroplet * 0.16f;

      float waveLine = kWaterLevelY + (kSplashBaseRise + fleetLoad * kSplashLoadRise) * windward * (0.28f + 0.72f * waveMod) + surgeExtra * 0.65f;
      float wetZone = smoothstep(waveLine + kSplashWetMargin, waveLine - 0.10f, wy);
      albedo *= mix(1.0f, kSplashWetAlbedoScale, wetZone);
      roughness = mix(roughness, kSplashWetRoughness, wetZone * (partType > kPartFoundationMin ? 0.88f : 0.72f));

      float distFromCrest = wy - waveLine;
      float crestBelt = exp(-pow(distFromCrest / (0.48f + 0.38f * fleetLoad + 0.35f * satSurge), 2.0f));
      float foamLace = smoothstep(0.38f, 0.82f, organicSpray);
      float lipFoam = crestBelt * foamLace * (0.42f + 0.46f * windward * (0.35f + 0.65f * fleetLoad) + satSurge * 0.55f);

      float aboveCrest = max(distFromCrest, 0.0f);
      float sprayReach = 1.35f + fleetLoad * 2.25f * windward + surgeExtra * 0.95f;
      float plumeProfile = smoothstep(-0.25f, 0.20f, distFromCrest) * exp(-aboveCrest / max(sprayReach * 0.55f, 0.45f));
      float billowMask = smoothstep(0.46f, 0.84f, sprayBillowA * 0.62f + sprayBillowB * 0.38f) * (0.50f + 0.50f * fineDroplet);
      float sprayMist = plumeProfile * billowMask * (0.22f + 0.36f * windward * (0.30f + 0.70f * fleetLoad) + satSurge * 0.40f);

      float wallMask = 0.28f + 0.72f * isWall;
      splashFoam = clamp((lipFoam + sprayMist) * wallMask * 0.82f, 0.0f, 1.0f);
   }

   float3 dielectricF0 = mix(kDielectricF0, kGlassDielectricF0, glassMask);
   F0 = mix(dielectricF0, albedo, metallic);

   float NdotV = max(dot(N, V), kMinNdotV);
   float3 R = reflect(-V, N);

   float3 F_env = fresnelSchlickRoughness(NdotV, F0, roughness);
   float specAtten = 1.0f - roughness * kEnvSpecRoughAtten;
   float3 envSpec = sampleNightEnv(R, roughness, time, u, noiseTex, wrapSamp) * F_env * specAtten * mix(kEnvSpecOpaqueGain, kEnvSpecGlassGain, glassMask);
   float3 envDiff = sampleNightEnvDiffuse(N, u) * (1.0f - F_env) * (1.0f - metallic) * albedo;

   float3 col = (envDiff * kEnvDiffWeight + envSpec) * totalAO;

   float3 keyDir = normalize(kKeyMoonDir);
   float3 rimDir = normalize(kRimLightDir);
   col += evalPbrDirect(N, V, keyDir, kKeyLightRadiance, albedo, metallic, roughness, F0) * totalAO;
   col += evalPbrDirect(N, V, rimDir, kRimLightRadiance, albedo, metallic, roughness, F0) * totalAO;

   float bounceAtten = exp(-wy * kBounceDecay);
   if (bounceAtten > kDirectLightMinAtten) {
      col += evalPbrDirect(N, V, float3(0.0f, -1.0f, 0.0f), kBounceLightColor * bounceAtten, albedo, metallic, roughness, F0);
   }

   // Dynamic fleet spire point-light spill anchored to actual placed towers (zero phantom lights on 1-node clusters)
   float heroSpillMask = isStandbyHero ? 0.0f : 1.0f;
   float spillScale = (isViaduct ? kViaductSpillScale : kBuildingSpillScale) * heroSpillMask;

   float primaryIntensity = clamp(u.accentLightPrimary.w, 0.0f, 1.0f);
   float3 dPrimaryHost = u.accentLightPrimary.xyz - pEval;
   float attPrimaryHost = primaryIntensity > 0.005f ? (1.0f / (1.0f + dot(dPrimaryHost, dPrimaryHost) * kPrimaryHostLightFalloff)) : 0.0f;
   if (attPrimaryHost > kDirectLightMinAtten && heroSpillMask > kHalfScale) {
      col += evalPbrDirect(
         N, V, safeNormalize(dPrimaryHost, float3(0.0f, 1.0f, 0.0f)),
         u.primaryAndPadding.xyz * (kPrimaryHostLightGain * attPrimaryHost * primaryIntensity * spillScale),
         albedo, metallic, roughness, F0
      );
   }

   float bottleneckIntensity = clamp(u.accentLightAlert.w, 0.0f, 1.0f);
   float3 dBottleneckPeer = u.accentLightAlert.xyz - pEval;
   float attBottleneckPeer = bottleneckIntensity > 0.005f ? (1.0f / (1.0f + dot(dBottleneckPeer, dBottleneckPeer) * kBottleneckPeerLightFalloff)) : 0.0f;
   if (attBottleneckPeer > kDirectLightMinAtten && heroSpillMask > kHalfScale) {
      float bottleneckPulse = (1.0f + kBottleneckPeerLightPulseAmp * sin(time * kBottleneckPeerLightPulseSpeed) + spike * kBottleneckPeerLightSpikeBoost) * bottleneckIntensity;
      col += evalPbrDirect(
         N, V, safeNormalize(dBottleneckPeer, float3(0.0f, 1.0f, 0.0f)),
         u.crimsonAndPadding.xyz * (kBottleneckPeerLightGain * attBottleneckPeer * bottleneckPulse),
         albedo, metallic, roughness, F0
      );
   }

   float secondaryIntensity = clamp(u.accentLightSecondary.w, 0.0f, 1.0f);
   float3 dSecondaryPeer = u.accentLightSecondary.xyz - pEval;
   float attSecondaryPeer = secondaryIntensity > 0.005f ? (1.0f / (1.0f + dot(dSecondaryPeer, dSecondaryPeer) * kSecondaryPeerLightFalloff)) : 0.0f;
   if (attSecondaryPeer > kDirectLightMinAtten && heroSpillMask > kHalfScale) {
      col += evalPbrDirect(
         N, V, safeNormalize(dSecondaryPeer, float3(0.0f, 1.0f, 0.0f)),
         u.secondaryAndPadding.xyz * (kSecondaryPeerLightGain * attSecondaryPeer * secondaryIntensity),
         albedo, metallic, roughness, F0
      );
   }

   // Composite 3D interior room behind dark smoked architectural glass
   if (glassMask > kGlassMaskEpsilon) {
      float3 glassTrans = (1.0f - F_env) * kGlassInteriorTint;
      col += glassInterior * glassTrans * glassMask * (1.0f - night * kNightInteriorDim);
   }

   col += emissive * (1.0f - night * kNightEmissiveDim);

   // Add luminous whitewater surf spray splashing up the submerged building base
   if (splashFoam > 0.005f) {
      float3 localSplashLight = kSplashFoamColor * (0.45f + 0.40f * fleetLoad)
         + u.primaryAndPadding.xyz * (0.28f * attPrimaryHost * primaryIntensity)
         + u.crimsonAndPadding.xyz * (0.38f * attBottleneckPeer * bottleneckIntensity)
         + u.secondaryAndPadding.xyz * (0.26f * attSecondaryPeer * secondaryIntensity);
      col = mix(col, localSplashLight * kSplashFoamGain, splashFoam * (1.0f - night * kNightInteriorDim));
   }

   // Dense billowing low-altitude volumetric ground fog blanketing the building bases above the ocean
   float dist = length(camPos - wp);
   float distFog = 1.0f - exp(-pow(max(dist * kDistFogDensity, kEpsilon), kDistFogExp));
   float fogWispA = noiseTex.sample(wrapSamp, wp.xz * kGroundFogNoiseScaleA + float2(fogClock * kGroundFogWindCarrier, -fogClock * kGroundFogWindCarrier * 0.62f)).r;
   float fogWispB = noiseTex.sample(wrapSamp, wp.xz * kGroundFogNoiseScaleB - float2(fogClock * kGroundFogWindCarrier * 0.74f, fogClock * kGroundFogWindCarrier * 0.88f)).g;
   float fogTurb = fogWispA * kGroundFogNoiseWeightA + fogWispB * kGroundFogNoiseWeightB;
   float fogCeiling = mix(kGroundFogCeilingMin, kGroundFogCeilingMax, fogTurb);
   float heightAboveSea = max(wy - kWaterLevelY, 0.0f);
   float groundFogProfile = exp(-heightAboveSea / max(fogCeiling * kGroundFogScaleDivisor, 1.0f));
   float groundFog = clamp(
      groundFogProfile * (kGroundFogBaseOpacity + kGroundFogTurbOpacity * fogTurb)
         * (kGroundFogDistBase + kGroundFogDistGain * (1.0f - exp(-dist * kGroundFogDistDensity))),
      0.0f,
      1.0f
   );
   groundFog *= (1.0f - splashFoam * kSplashFoamFogPunch);
   float fogAmt = min(clamp(max(distFog, groundFog) + distFog * groundFog * 0.25f, 0.0f, 1.0f), kFogMaxAmt);

   float3 fogCol = mix(u.fogColorAndPadding.xyz * kFogBaseBoost, u.skyHorizonAndPadding.xyz * kFogBaseBoost, kFogHorizonLiftMix);
   fogCol = mix(fogCol, kGroundMistScatterTint, groundFog * kGroundMistScatterMix);
   if (bottleneckIntensity > 0.005f) {
      fogCol += u.crimsonAndPadding.xyz * kFogBottleneckGain * exp(-length(wp.xz - u.accentLightAlert.xz) * kFogBottleneckDecay) * bottleneckIntensity * (1.0f + spike * kFogBottleneckSpikeBoost);
   }
   if (primaryIntensity > 0.005f) {
      fogCol += u.primaryAndPadding.xyz * kFogPrimaryGain * exp(-length(wp.xz - u.accentLightPrimary.xz) * kFogPrimaryDecay) * primaryIntensity;
   }
   if (secondaryIntensity > 0.005f) {
      fogCol += u.secondaryAndPadding.xyz * kFogSecondaryGain * exp(-length(wp.xz - u.accentLightSecondary.xz) * kFogSecondaryDecay) * secondaryIntensity;
   }
   fogCol *= (1.0f - night * kNightFogDim);

   col = mix(col, fogCol, fogAmt);
   return float4(sanitizeHdr(col, kHdrSceneMax), 1.0f);
}

// ---------------------------------------------------------------------------
// 3. LOAD-REACTIVE 6-WAVE GERSTNER OCEAN, CRASHING BUILDING SURF & GROUND FOG
// ---------------------------------------------------------------------------
constant int kMaxBuildingFootprints = 64;
constant float kOceanGravity = 9.81f;
constant float kOceanMinLoadPow = 0.001f;
constant float kOceanLoadAmpExp = 1.50f;
constant float kOceanAmpScaleCalm = 0.52f;
constant float kOceanAmpScaleStorm = 2.05f;
constant float kOceanSteepScaleCalm = 0.48f;
constant float kOceanSteepScaleStorm = 0.94f;
constant float kOceanHorizonFadeStart = 300.0f;
constant float kOceanHorizonFadeEnd = 560.0f;
constant float kFootprintMinExtent = 0.25f;
constant float kLargeSdfDistance = 999.0f;
constant float kWallSurgeDecay = 0.34f;
constant float kWallSurgeAmpCalm = 0.78f;
constant float kWallSurgeAmpStorm = 2.95f;
constant float kWallSurgeBaseFactor = 0.28f;
constant float kWallSurgeImpactGain = 0.96f;
constant float kReflectRingFreq = 1.75f;
constant float kReflectRingCarrierSpeed = 3.10f;
constant float kReflectRingDecay = 0.13f;
constant float kReflectRingAmpCalm = 0.18f;
constant float kReflectRingAmpStorm = 0.62f;

constant float4 kWave0 = float4( 0.80f, -0.60f, 62.0f, 0.72f);
constant float4 kWave1 = float4( 0.52f, -0.85f, 38.0f, 0.48f);
constant float4 kWave2 = float4( 0.94f,  0.34f, 24.0f, 0.32f);
constant float4 kWave3 = float4(-0.36f, -0.93f, 15.5f, 0.21f);
constant float4 kWave4 = float4( 0.68f,  0.73f, 10.2f, 0.13f);
constant float4 kWave5 = float4(-0.82f, -0.57f,  6.8f, 0.08f);
constant float kWave0Steep = 0.26f;
constant float kWave1Steep = 0.24f;
constant float kWave2Steep = 0.22f;
constant float kWave3Steep = 0.18f;
constant float kWave4Steep = 0.15f;
constant float kWave5Steep = 0.12f;

constant float kCapStrengthCalm = 0.46f;
constant float kCapStrengthStorm = 0.88f;
constant float kCapDistDecay = 0.0024f;

constant float kReflDistortCalm = 0.032f;
constant float kReflDistortStorm = 0.082f;
constant float kReflDistortDistDecay = 0.0028f;
constant float kReflBlurCalm = 0.0044f;
constant float kReflBlurStorm = 0.0105f;
constant float kReflVertStretch = 2.75f;
constant float kReflMaxClamp = 1.65f;
constant float kWaterF0 = 0.024f;
constant float kWaterFresnelExp = 5.0f;
constant float kReflGainCalm = 1.05f;
constant float kReflGainStorm = 0.88f;
constant float kReflDistDecay = 0.0016f;
constant float3 kDeepWaterTint = float3(0.002f, 0.006f, 0.014f);
constant float3 kSssCrestTint = float3(0.012f, 0.044f, 0.062f);
constant float kSssHeightBias = 0.22f;
constant float kSssHeightScale = 0.46f;
constant float kSssHeightExp = 1.75f;
constant float kSssBaseGain = 0.08f;
constant float kSssLoadGain = 0.30f;
constant float kWaterGgxRoughCalm = 0.040f;
constant float kWaterGgxRoughStorm = 0.115f;
constant float kWaterGgxDistRoughGain = 0.095f;
constant float kWaterGgxDistRoughDecay = 0.0040f;
constant float kWaterGgxMoonGain = 0.54f;
constant float3 kMoonSpecColor = float3(0.68f, 0.79f, 0.94f);
constant float3 kSkyReflZenithTint = float3(0.006f, 0.012f, 0.022f);
constant float kSkyReflHorizonBoost = 0.95f;

constant float kSurfFoamScale1 = 0.135f;
constant float kSurfFoamScale2 = 0.340f;
constant float kSurfFoamScale3 = 0.780f;
constant float2 kSurfFoamDrift1 = float2( 0.036f, -0.026f);
constant float2 kSurfFoamDrift2 = float2(-0.028f,  0.034f);
constant float2 kSurfFoamDrift3 = float2( 0.052f,  0.020f);
constant float kSurfApronWidthCalm = 4.20f;
constant float kSurfApronWidthStorm = 9.80f;
constant float kSurfRingFreq = 1.65f;
constant float kSurfRingCarrierSpeed = 2.85f;
constant float kSurfLacyMin = 0.38f;
constant float kSurfLacyMax = 0.82f;
constant float kSurfTightBoost = 0.74f;
constant float kSurfApronGainCalm = 0.40f;
constant float kSurfApronGainStorm = 0.76f;
constant float kWhitecapLoadStart = 0.30f;
constant float kWhitecapLoadFull = 0.96f;
constant float kWhitecapCrestMin = 0.54f;
constant float kWhitecapCrestMax = 0.90f;
constant float kWhitecapHeightScale = 0.24f;
constant float kWhitecapMaxGain = 0.28f;
constant float3 kFoamBaseColor = float3(0.54f, 0.62f, 0.70f);
constant float kFoamAmbientLit = 0.38f;
constant float kFoamLoadLit = 0.24f;
constant float kFoamNightDim = 0.24f;

constant float kBottleneckPoolDecay = 0.044f;
constant float kBottleneckPoolBase = 0.010f;
constant float kBottleneckPoolSpike = 0.012f;
constant float kPrimaryPoolDecay = 0.048f;
constant float kPrimaryPoolGain = 0.012f;
constant float kSecondaryPoolDecay = 0.050f;
constant float kSecondaryPoolGain = 0.010f;

constant float kSeaFogNoiseScaleA = 0.0072f;
constant float kSeaFogNoiseScaleB = 0.0155f;
constant float kSeaFogWindCarrier = 0.0082f;
constant float kSeaFogWeightA = 0.62f;
constant float kSeaFogWeightB = 0.38f;
constant float kSeaFogBaseVeil = 0.06f;
constant float kSeaFogPatchAmp = 0.26f;
constant float kSeaFogNearWallBoost = 0.38f;
constant float kSeaFogNearWallRange = 24.0f;
constant float kSeaFogFoamPunch = 0.55f;
constant float kSeaFogCrestPunch = 0.36f;
constant float3 kSeaMistTint = float3(0.058f, 0.080f, 0.112f);
constant float kSeaMistTintMix = 0.56f;
constant float kFloorFogDensity = 0.0036f;
constant float kFloorFogExp = 1.54f;
constant float kFloorFogRadiusStart = 240.0f;
constant float kFloorFogRadiusEnd = 780.0f;
constant float kFloorFogHorizonBoost = 1.38f;
constant float kFloorNightFogDim = 0.28f;
constant float kFloorHdrMaxClamp = 1.85f;

/**
 * Evaluates the exact signed distance from 2D point p to an axis-aligned box with half-extents b.
 * - p: point relative to box center.
 * - b: box half-width and half-depth.
 * - Returns: signed Euclidean distance (<= 0 inside footprint, > 0 outside).
 */
inline float sdBox2D(float2 p, float2 b) {
   float2 q = abs(p) - b;
   return length(max(q, float2(0.0f))) + min(max(q.x, q.y), 0.0f);
}

/**
 * Evaluates exact signed distance to a box footprint (fp.w >= 0) or circular HDD silo footprint (fp.w < 0).
 * - xz: world XZ coordinate.
 * - fp: packed (cx, cz, halfW/radius, halfD or -1 sentinel).
 * - Returns: signed Euclidean distance to the footprint perimeter.
 */
inline float sdFootprint2D(float2 xz, float4 fp) {
   float2 rel = xz - fp.xy;
   return fp.w < 0.0f ? (length(rel) - fp.z) : sdBox2D(rel, fp.zw);
}

/**
 * Computes the exact outward 2D unit boundary normal of a box or circular silo footprint at xz.
 * - xz: world XZ coordinate.
 * - fp: packed footprint primitive.
 * - Returns: unit 2D outward normal pointing away from the structure wall.
 */
inline float2 footprintNormal2D(float2 xz, float4 fp) {
   float2 rel = xz - fp.xy;
   if (fp.w < 0.0f) {
      float len = length(rel);
      return len > kEpsilon ? (rel / len) : float2(0.0f, 1.0f);
   }
   float2 q = abs(rel) - fp.zw;
   float2 sgn = float2(rel.x >= 0.0f ? 1.0f : -1.0f, rel.y >= 0.0f ? 1.0f : -1.0f);
   if (q.x > 0.0f || q.y > 0.0f) {
      float2 outV = max(q, float2(0.0f)) * sgn;
      float len = length(outV);
      return len > kEpsilon ? (outV / len) : float2(0.0f, 1.0f);
   }
   return q.x > q.y ? float2(sgn.x, 0.0f) : float2(0.0f, sgn.y);
}

/**
 * Accumulates one directional Gerstner wave's 3D displacement, tangent derivatives, crest steepness, and directional momentum using a monotonic wave clock.
 * - wave:       (dirX, dirZ, wavelength, baseAmplitude).
 * - baseSteep:  per-wave base steepness factor.
 * - xz:         rest world XZ coordinate.
 * - waveClock:  integrated monotonic wave phase clock.
 * - ampScale:   load- and horizon-modulated wave amplitude multiplier.
 * - steepScale: load-modulated steepness multiplier.
 * - disp, tangent, binormal, crest, waveVelXZ: in-out wave accumulators.
 */
inline void accumulateGerstnerWave(
   float4 wave,
   float baseSteep,
   float2 xz,
   float waveClock,
   float ampScale,
   float steepScale,
   thread float3 &disp,
   thread float3 &tangent,
   thread float3 &binormal,
   thread float &crest,
   thread float2 &waveVelXZ
) {
   float2 dir = normalize(wave.xy);
   float k = kTwoPi / wave.z;
   float c = sqrt(kOceanGravity / k);
   float amp = wave.w * ampScale;
   float q = clamp(baseSteep * steepScale, 0.0f, 1.0f) / max(k * amp, 0.001f);
   q = min(q, 1.0f / max(k * amp * 6.0f, 0.001f));
   float qa = q * amp;
   float phase = k * (dot(dir, xz) - c * waveClock);
   float s = sin(phase);
   float cs = cos(phase);

   disp.x += dir.x * (qa * cs);
   disp.y += amp * s;
   disp.z += dir.y * (qa * cs);

   float wa = k * amp;
   float qwa = k * qa;
   tangent += float3(-dir.x * dir.x * qwa * s, dir.x * wa * cs, -dir.x * dir.y * qwa * s);
   binormal += float3(-dir.x * dir.y * qwa * s, dir.y * wa * cs, -dir.y * dir.y * qwa * s);
   crest += clamp(s, 0.0f, 1.0f) * baseSteep * steepScale;
   waveVelXZ += dir * (amp * (0.35f + 0.65f * clamp(s, 0.0f, 1.0f)));
}

/**
 * Evaluates exact analytical 8-wave ocean chop & capillary ripple XZ slope with distance anti-aliasing (zero 8-bit quantization).
 * - xz:        world XZ coordinate.
 * - surfClock: monotonic ocean surf phase.
 * - dist:      distance from camera to ocean fragment.
 * - Returns:   crisp analytical 2D water normal perturbation slope.
 */
inline float2 evalAnalyticalOceanSlope(float2 xz, float surfClock, float dist) {
   float2 slope = float2(0.0f);
   const float2 dirs[8] = {
      float2( 0.84f, -0.54f),
      float2( 0.52f, -0.85f),
      float2( 0.96f,  0.28f),
      float2(-0.34f, -0.94f),
      float2( 0.72f,  0.69f),
      float2(-0.82f, -0.57f),
      float2( 0.21f, -0.98f),
      float2(-0.62f,  0.78f)
   };
   const float freqs[8]  = { 0.78f, 1.24f, 1.92f, 2.85f, 4.15f, 5.90f, 8.40f, 11.80f };
   const float speeds[8] = { 1.45f, 1.88f, 2.35f, 2.90f, 3.55f, 4.25f, 5.10f, 6.05f };
   const float amps[8]   = { 0.175f, 0.140f, 0.110f, 0.084f, 0.062f, 0.044f, 0.030f, 0.020f };

   for (int i = 0; i < 8; i++) {
      float k = freqs[i];
      float nyquistAtten = exp(-dist * k * 0.0022f);
      float phase = dot(dirs[i], xz) * k - speeds[i] * surfClock + float(i) * 1.37f;
      float s = sin(phase);
      float c = cos(phase);
      float dWave = c * (1.0f + 0.26f * s);
      slope += dirs[i] * (dWave * amps[i] * nyquistAtten);
   }
   return slope;
}

/**
 * Samples the half-resolution planar skyscraper reflection with an anisotropic 9-tap liquid-ripple Gaussian kernel.
 */
inline float3 sampleWaterReflection(
   texture2d<float> reflTex,
   sampler linearSampler,
   float2 screenUv,
   float2 distort,
   float blurH,
   float blurV
) {
   float2 uv0 = screenUv + distort;
   float3 sum = reflTex.sample(linearSampler, clamp(uv0, kUvClampMin, kUvClampMax)).rgb * 0.22f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2( 0.0f,  blurV * 0.65f), kUvClampMin, kUvClampMax)).rgb * 0.14f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2( 0.0f, -blurV * 0.65f), kUvClampMin, kUvClampMax)).rgb * 0.14f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2( blurH,  blurV * 0.45f), kUvClampMin, kUvClampMax)).rgb * 0.09f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2(-blurH,  blurV * 0.45f), kUvClampMin, kUvClampMax)).rgb * 0.09f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2( blurH, -blurV * 0.45f), kUvClampMin, kUvClampMax)).rgb * 0.09f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2(-blurH, -blurV * 0.45f), kUvClampMin, kUvClampMax)).rgb * 0.09f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2( 0.0f,  blurV * 1.45f), kUvClampMin, kUvClampMax)).rgb * 0.07f;
   sum += reflTex.sample(linearSampler, clamp(uv0 + float2( 0.0f, -blurV * 1.45f), kUvClampMin, kUvClampMax)).rgb * 0.07f;
   return sum;
}

/**
 * Rasterizer output for the load-reactive 3D Gerstner ocean mesh.
 * - position: clip-space vertex position.
 * - worldPos: displaced world-space ocean surface coordinate.
 * - clipPos:  interpolated clip-space coordinate used for planar reflection lookup.
 * - waveNorm: analytic 3D Gerstner wave normal.
 * - waveMeta: x = vertical wave displacement, y = crest steepness, z = directional wall impact energy.
 */
struct FloorOut {
   float4 position [[position]];
   float3 worldPos;
   float4 clipPos;
   float3 waveNorm;
   float3 waveMeta;
};

/**
 * Displaces the concentric ocean grid with 6 directional Gerstner waves and directional building-perimeter wave run-up surge.
 * - positions:          device buffer of rest ocean grid vertex positions at mean sea level.
 * - u:                  per-frame world uniforms carrying fleet sea-load, monotonic clocks, and active footprint count.
 * - buildingFootprints: up to 32 packed tower/wing boxes and circular HDD silos.
 * - vid:                vertex index.
 * - Returns:            FloorOut stage payload for floorFragment.
 */
vertex FloorOut floorVertex(
   const device float4 *positions [[buffer(0)]],
   constant MetropolisFrameUniforms &u [[buffer(1)]],
   constant float4 *buildingFootprints [[buffer(2)]],
   uint vid [[vertex_id]]
) {
   float3 basePos = positions[vid].xyz;
   float2 xz = basePos.xz;
   float waveClock = u.oceanClocks.x;
   float surfClock = u.oceanClocks.y;
   float load = clamp(u.skyHorizonAndPadding.w, 0.0f, 1.0f);
   int fpCount = min(int(u.heroBottleneckB.z + kHalfScale), kMaxBuildingFootprints);

   float radialFade = 1.0f - smoothstep(kOceanHorizonFadeStart, kOceanHorizonFadeEnd, length(xz));
   float ampScale = mix(kOceanAmpScaleCalm, kOceanAmpScaleStorm, pow(max(load, kOceanMinLoadPow), kOceanLoadAmpExp)) * radialFade;
   float steepScale = mix(kOceanSteepScaleCalm, kOceanSteepScaleStorm, load) * radialFade;

   float3 disp = float3(0.0f);
   float3 tangent = float3(1.0f, 0.0f, 0.0f);
   float3 binormal = float3(0.0f, 0.0f, 1.0f);
   float crest = 0.0f;
   float2 waveVelXZ = float2(0.0f);

   accumulateGerstnerWave(kWave0, kWave0Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
   accumulateGerstnerWave(kWave1, kWave1Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
   accumulateGerstnerWave(kWave2, kWave2Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
   accumulateGerstnerWave(kWave3, kWave3Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
   accumulateGerstnerWave(kWave4, kWave4Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
   accumulateGerstnerWave(kWave5, kWave5Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);

   float dBuild = kLargeSdfDistance;
   float2 wallNormal = float2(0.0f, 1.0f);
   for (int i = 0; i < fpCount; i++) {
      float4 fp = buildingFootprints[i];
      if (fp.z > kFootprintMinExtent) {
         float d = sdFootprint2D(xz, fp);
         if (d < dBuild) {
            dBuild = d;
            wallNormal = footprintNormal2D(xz, fp);
         }
      }
   }

   float velLen = length(waveVelXZ);
   float2 waveDir = velLen > kEpsilon ? (waveVelXZ / velLen) : normalize(kWave0.xy);
   float windward = clamp(dot(-waveDir, wallNormal), 0.0f, 1.0f);
   float wallImpact = clamp((0.22f + 0.78f * windward) * clamp(0.32f + crest * 0.85f + max(disp.y, 0.0f) * 0.45f, 0.0f, 1.0f), 0.0f, 1.0f);

   float dPos = max(dBuild, 0.0f);
   float wallContact = exp(-dPos * kWallSurgeDecay);
   float surgeY = wallContact * mix(kWallSurgeAmpCalm, kWallSurgeAmpStorm, load) * (kWallSurgeBaseFactor + kWallSurgeImpactGain * wallImpact);
   float reflectRing = sin(dPos * kReflectRingFreq - surfClock * kReflectRingCarrierSpeed)
      * exp(-dPos * kReflectRingDecay)
      * mix(kReflectRingAmpCalm, kReflectRingAmpStorm, load)
      * (0.35f + 0.65f * windward);

   disp.y += surgeY + reflectRing;
   float3 worldPos = basePos + disp;
   float3 waveNorm = safeNormalize(cross(binormal, tangent), float3(0.0f, 1.0f, 0.0f));
   float4 clip = u.viewProjection * float4(worldPos, 1.0f);

   FloorOut out;
   out.worldPos = worldPos;
   out.clipPos = clip;
   out.position = clip;
   out.waveNorm = waveNorm;
   out.waveMeta = float3(disp.y, clamp(crest, 0.0f, 1.0f), wallImpact);
   return out;
}

/**
 * Renders the load-reactive midnight ocean with capillary micro-ripples, broken Fresnel skyscraper reflections,
 * backlit subsurface crest glow, directional crashing surf around every building/wing/silo base, wind whitecaps, and ground fog.
 * - in:                 interpolated FloorOut stage data.
 * - u:                  per-frame world uniforms.
 * - buildingFootprints: up to 32 packed tower/wing boxes and circular HDD silos.
 * - reflTex:            quarter-resolution planar reflection texture rendered around the ocean waterline.
 * - noiseTex:           pre-baked tileable RGBA8 noise texture.
 * - linearSampler:      bilinear clamp sampler for reflection lookups.
 * - wrapSampler:        bilinear repeat sampler for capillary, foam, and fog noise lookups.
 * - Returns:            sanitized linear HDR ocean + fog radiance RGBA.
 */
fragment float4 floorFragment(
   FloorOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]],
   constant float4 *buildingFootprints [[buffer(1)]],
   texture2d<float> reflTex [[texture(0)]],
   texture2d<float> noiseTex [[texture(1)]],
   sampler linearSampler [[sampler(0)]],
   sampler wrapSampler [[sampler(1)]]
) {
   float2 xz = in.worldPos.xz;
   float3 camPos = u.cameraPosAndTime.xyz;
   float surfClock = u.oceanClocks.y;
   float fogClock = u.oceanClocks.z;
   float spike = u.flags.y;
   float night = u.flags.z;
   float load = clamp(u.skyHorizonAndPadding.w, 0.0f, 1.0f);
   int fpCount = min(int(u.heroBottleneckB.z + kHalfScale), kMaxBuildingFootprints);

   float3 V = safeNormalize(camPos - in.worldPos, float3(0.0f, 1.0f, 0.0f));
   float dist = length(camPos - in.worldPos);
   float waveY = in.waveMeta.x;
   float crestSteep = in.waveMeta.y;
   float wallImpact = in.waveMeta.z;

   float dBuild = kLargeSdfDistance;
   for (int i = 0; i < fpCount; i++) {
      float4 fp = buildingFootprints[i];
      if (fp.z > kFootprintMinExtent) {
         dBuild = min(dBuild, sdFootprint2D(xz, fp));
      }
   }

   float2 capSlope = evalAnalyticalOceanSlope(xz, surfClock, dist);
   float capAmp = mix(kCapStrengthCalm, kCapStrengthStorm, load) * exp(-dist * kCapDistDecay);
   float3 floorN = safeNormalize(in.waveNorm + float3(capSlope.x * capAmp, 0.0f, capSlope.y * capAmp), float3(0.0f, 1.0f, 0.0f));
   float NdotV = max(dot(floorN, V), kMinNdotV);

   float2 ndc = in.clipPos.xy / max(abs(in.clipPos.w), kEpsilon);
   float2 screenUv = float2(ndc.x * kHalfScale + kHalfScale, kHalfScale - ndc.y * kHalfScale);
   float2 distort = float2(floorN.x * 1.10f, floorN.z * 1.65f) * mix(kReflDistortCalm, kReflDistortStorm, load) * exp(-dist * kReflDistortDistDecay);
   float blurH = mix(kReflBlurCalm, kReflBlurStorm, load);
   float blurV = blurH * kReflVertStretch;

   float3 refl = sampleWaterReflection(reflTex, linearSampler, screenUv, distort, blurH, blurV);
   refl = sanitizeHdr(refl, kReflMaxClamp);

   float3 R = reflect(-V, floorN);
   float3 skyRefl = mix(kSkyReflZenithTint, u.skyHorizonAndPadding.xyz * kSkyReflHorizonBoost, pow(max(1.0f - clamp(R.y, 0.0f, 1.0f), kEpsilon), 3.0f));
   float fresnel = kWaterF0 + (1.0f - kWaterF0) * pow(max(1.0f - NdotV, kEpsilon), kWaterFresnelExp);
   float reflAtten = mix(kReflGainCalm, kReflGainStorm, load) * exp(-dist * kReflDistDecay);

   float3 moonDir = normalize(kKeyMoonDir);
   float backlit = 0.30f + 0.70f * pow(clamp(dot(-V, moonDir), 0.0f, 1.0f), 2.0f);
   float sssMask = pow(clamp((waveY + kSssHeightBias) * kSssHeightScale, 0.0f, 1.0f), kSssHeightExp) * (kSssBaseGain + kSssLoadGain * load) * backlit;
   float3 waterBody = mix(kDeepWaterTint, u.floorBaseAndPadding.xyz * 0.35f, 0.20f) + kSssCrestTint * sssMask;
   float3 envRefl = max(refl, skyRefl * 0.42f);
   float3 col = mix(waterBody, envRefl, clamp(fresnel * 1.24f + 0.03f, 0.0f, 1.0f) * reflAtten);

   float3 moonH = safeNormalize(V + moonDir, float3(0.0f, 1.0f, 0.0f));
   float NdotH = max(dot(floorN, moonH), 0.0f);
   float waterRough = clamp(mix(kWaterGgxRoughCalm, kWaterGgxRoughStorm, load) + (1.0f - exp(-dist * kWaterGgxDistRoughDecay)) * kWaterGgxDistRoughGain, kWaterGgxRoughCalm, 0.24f);
   float a = waterRough * waterRough;
   float a2 = a * a;
   float ggxDenom = (NdotH * NdotH) * (a2 - 1.0f) + 1.0f;
   float ggxD = a2 / max(kPi * ggxDenom * ggxDenom, kEpsilon);
   float wideRough = min(waterRough * 2.8f, 0.46f);
   float wa = wideRough * wideRough;
   float wa2 = wa * wa;
   float wideDenom = (NdotH * NdotH) * (wa2 - 1.0f) + 1.0f;
   float wideD = wa2 / max(kPi * wideDenom * wideDenom, kEpsilon);
   float moonGlint = min((ggxD * kWaterGgxMoonGain + wideD * 0.28f) * (0.18f + 0.82f * fresnel), 1.60f);
   col += kMoonSpecColor * moonGlint;

   // Liquid moonlight reflection path shimmering across ocean ripples directly beneath the Internet Moon
   if (u.fogColorAndPadding.w > 0.5f) {
      float3 internetMoonDir = safeNormalize(kInternetMoonWorldPos - in.worldPos, float3(-0.17f, 0.16f, -0.97f));
      float3 internetMoonH = safeNormalize(V + internetMoonDir, float3(0.0f, 1.0f, 0.0f));
      float iNdotH = max(dot(floorN, internetMoonH), 0.0f);
      float iGgxDenom = (iNdotH * iNdotH) * (a2 - 1.0f) + 1.0f;
      float iGgxD = a2 / max(kPi * iGgxDenom * iGgxDenom, kEpsilon);
      float iWideDenom = (iNdotH * iNdotH) * (wa2 - 1.0f) + 1.0f;
      float iWideD = wa2 / max(kPi * iWideDenom * iWideDenom, kEpsilon);
      float internetMoonGlint = min((iGgxD * 0.42f + iWideD * 0.24f) * (0.22f + 0.78f * fresnel), 1.35f);
      col += kMoonSpecColor * internetMoonGlint;
   }

   float alertW = clamp(u.accentLightAlert.w, 0.0f, 1.0f);
   float primaryW = clamp(u.accentLightPrimary.w, 0.0f, 1.0f);
   float secondaryW = clamp(u.accentLightSecondary.w, 0.0f, 1.0f);
   float bottleneckPool = alertW > 0.005f ? (exp(-length(xz - u.accentLightAlert.xz) * kBottleneckPoolDecay) * (kBottleneckPoolBase + spike * kBottleneckPoolSpike) * alertW) : 0.0f;
   float primaryPool = primaryW > 0.005f ? (exp(-length(xz - u.accentLightPrimary.xz) * kPrimaryPoolDecay) * kPrimaryPoolGain * primaryW) : 0.0f;
   float secondaryPool = secondaryW > 0.005f ? (exp(-length(xz - u.accentLightSecondary.xz) * kSecondaryPoolDecay) * kSecondaryPoolGain * secondaryW) : 0.0f;
   float wavePoolShimmer = 0.55f + 0.55f * clamp(floorN.y * 0.5f + 0.5f, 0.0f, 1.0f) + 0.35f * sssMask;
   col += (u.crimsonAndPadding.xyz * bottleneckPool + u.brightAndPadding.xyz * primaryPool + u.secondaryAndPadding.xyz * secondaryPool) * wavePoolShimmer;

   float loadCurve = pow(max(load, kOceanMinLoadPow), 1.25f);
   float foamN1 = noiseTex.sample(wrapSampler, xz * kSurfFoamScale1 + surfClock * kSurfFoamDrift1).r;
   float foamN2 = noiseTex.sample(wrapSampler, xz * kSurfFoamScale2 + surfClock * kSurfFoamDrift2).g;
   float foamN3 = noiseTex.sample(wrapSampler, xz * kSurfFoamScale3 + surfClock * kSurfFoamDrift3).a;
   float foamCell = foamN1 * 0.40f + foamN2 * 0.36f + foamN3 * 0.24f;
   float lacyBreakup = smoothstep(0.32f, 0.74f, foamN2 * 0.50f + foamN3 * 0.50f) * (0.40f + 0.60f * foamN3);

   float dPos = max(dBuild, 0.0f);
   float impactBoost = 0.45f + 0.70f * wallImpact;
   float apronWidth = mix(kSurfApronWidthCalm, kSurfApronWidthStorm, loadCurve) * (0.72f + 0.48f * wallImpact);
   float surfWave = kHalfScale + kHalfScale * sin(dPos * kSurfRingFreq - surfClock * kSurfRingCarrierSpeed + foamN1 * 4.4f);
   float contactMeniscus = exp(-dPos * (2.6f - 0.9f * loadCurve)) * smoothstep(0.18f, 0.66f, foamCell + 0.26f + surfWave * 0.18f) * kSurfTightBoost * (0.65f + 0.35f * loadCurve);
   float surgingApron = (1.0f - smoothstep(0.0f, apronWidth, dPos))
      * smoothstep(kSurfLacyMin, kSurfLacyMax, foamCell + surfWave * 0.36f - dPos / max(apronWidth, 1.0f) * 0.52f)
      * lacyBreakup * mix(kSurfApronGainCalm, kSurfApronGainStorm, loadCurve) * impactBoost;
   float buildingSurf = clamp(contactMeniscus + surgingApron, 0.0f, 1.0f);

   float stormFactor = smoothstep(kWhitecapLoadStart, kWhitecapLoadFull, load);
   float foamDistAtten = exp(-dist * 0.0046f);
   float softCrestFoam = smoothstep(0.38f, 0.80f, foamN1 * 0.55f + foamN2 * 0.45f);
   float openWhitecap = smoothstep(kWhitecapCrestMin, kWhitecapCrestMax, crestSteep + waveY * kWhitecapHeightScale + (foamCell - 0.56f) * 0.48f)
      * softCrestFoam * stormFactor * kWhitecapMaxGain * foamDistAtten;
   float totalFoam = clamp(buildingSurf * (0.58f + 0.42f * foamDistAtten) + openWhitecap, 0.0f, 1.0f);

   if (totalFoam > 0.005f) {
      float3 foamCol = kFoamBaseColor * (kFoamAmbientLit + kFoamLoadLit * load)
         + refl * 0.24f
         + u.crimsonAndPadding.xyz * (bottleneckPool * 1.15f)
         + u.primaryAndPadding.xyz * (primaryPool * 1.10f)
         + u.secondaryAndPadding.xyz * (secondaryPool * 1.05f);
      foamCol *= (1.0f - night * kFoamNightDim);
      col = mix(col, foamCol, totalFoam);
   }

   float fogA = noiseTex.sample(wrapSampler, xz * kSeaFogNoiseScaleA + float2(fogClock * kSeaFogWindCarrier, -fogClock * kSeaFogWindCarrier * 0.60f)).r;
   float fogB = noiseTex.sample(wrapSampler, xz * kSeaFogNoiseScaleB - float2(fogClock * kSeaFogWindCarrier * 0.72f, fogClock * kSeaFogWindCarrier * 0.85f)).g;
   float fogPatch = fogA * kSeaFogWeightA + fogB * kSeaFogWeightB;
   float wallMistBoost = (1.0f - smoothstep(0.0f, kSeaFogNearWallRange, dPos)) * kSeaFogNearWallBoost;
   float nearClearFactor = 0.22f + 0.78f * smoothstep(26.0f, 210.0f, dist);
   float seaVeil = clamp((kSeaFogBaseVeil + fogPatch * kSeaFogPatchAmp + wallMistBoost) * nearClearFactor, 0.0f, 1.0f);
   seaVeil *= (1.0f - totalFoam * kSeaFogFoamPunch) * (1.0f - clamp(waveY * 0.35f, 0.0f, 1.0f) * kSeaFogCrestPunch);

   float distFog = clamp(1.0f - exp(-pow(max(dist * kFloorFogDensity, kEpsilon), kFloorFogExp)), 0.0f, 1.0f);
   float radialFog = smoothstep(kFloorFogRadiusStart, kFloorFogRadiusEnd, length(xz));
   float horizonBlend = clamp(max(radialFog, smoothstep(0.45f, 0.96f, distFog)), 0.0f, 1.0f);
   float fogAmt = clamp(max(max(distFog, radialFog), seaVeil), 0.0f, 1.0f);

   float3 nearMistCol = mix(u.fogColorAndPadding.xyz * 1.08f, kSeaMistTint, kSeaMistTintMix);
   float3 skyHorizonExact = u.skyHorizonAndPadding.xyz * kFloorFogHorizonBoost;
   float3 baseFog = mix(nearMistCol, skyHorizonExact, horizonBlend);
   baseFog += (u.crimsonAndPadding.xyz * bottleneckPool * 0.22f + u.primaryAndPadding.xyz * primaryPool * 0.20f + u.secondaryAndPadding.xyz * secondaryPool * 0.18f) * (1.0f - horizonBlend);
   baseFog *= (1.0f - night * kFloorNightFogDim);
   col = mix(col, baseFog, fogAmt);

   return float4(sanitizeHdr(col, kFloorHdrMaxClamp), 1.0f);
}

// ---------------------------------------------------------------------------
// 4. GOSSAMER TRANSPARENT OPTICAL ENERGY CONNECTIONS
// ---------------------------------------------------------------------------
constant float kHwyCongRouteLo = 0.38f;
constant float kHwyCongRouteHi = 0.94f;
constant float kHwyDistFadeDecay = 0.0012f;
constant float kHwyTermFadeIn = 0.09f;
constant float kHwyTermFadeOut = 0.91f;
constant float kHwySoftEdgeInner = 0.04f;
constant float kHwyVeilSharpness = 1.65f;
constant float kHwyCoreSharpness = 3.2f;
constant float kHwyCoreWeight = 0.08f;
constant float kConduitFlagThreshold = 0.5f;
constant float kHwyConduitFlowSpeed = 1.65f;
constant float kHwyRibbonFlowSpeed = 1.25f;
constant float kHwyCongSlowdown = 0.45f;
constant float kHwyWispADFreq = 1.15f;
constant float kHwyWispASWaveFreq = 0.028f;
constant float kHwyWispATimeWave = 0.42f;
constant float kHwyWispAWaveAmp = 0.45f;
constant float kHwyWispASScale = 0.042f;
constant float kHwyWispBDFreq = 1.85f;
constant float kHwyWispBSWaveFreq = 0.038f;
constant float kHwyWispBTimeWave = 0.34f;
constant float kHwyWispBWaveAmp = 0.40f;
constant float kHwyWispBSScale = 0.078f;
constant float kHwyWispBFlowScale = 1.35f;
constant float kHwyWispBPhaseOffset = 7.3f;
constant float kHwyOrganicLo = 0.24f;
constant float kHwyOrganicHi = 0.86f;
constant float kHwyWispAWeight = 0.60f;
constant float kHwyWispBWeight = 0.40f;
constant float3 kHwyPrimaryIceTint = float3(0.76f, 0.90f, 1.0f);
constant float kHwyPrimaryTintMix = 0.30f;
constant float kLaneSecondaryMin = 0.5f;
constant float kLaneSecondaryMax = 1.5f;
constant float kLaneCongestedMin = 1.5f;
constant float kHwySecondaryMix = 0.42f;
constant float kHwyAmberGain = 0.84f;
constant float kHwyCrimsonGain = 1.02f;
constant float kHwyMirrorScale = 0.30f;
constant float kHwyVeilBase = 0.14f;
constant float kHwyVeilOrganicAmp = 0.86f;
constant float kHwyCoreBase = 0.18f;
constant float kHwyCoreOrganicAmp = 0.82f;
constant float kHwyConduitAlphaGain = 0.25f;
constant float kHwyRibbonAlphaGain = 0.14f;
constant float kHwyAlphaDiscardMin = 0.002f;
constant float kHwyConduitColorGain = 0.40f;
constant float kHwyRibbonColorGain = 0.20f;
constant float kHwySpikeBoost = 0.14f;
constant float kHwyNightDim = 0.22f;
constant float kHwyHdrMax = 0.68f;

/**
 * Rasterizer output for gossamer optical energy connection ribbons.
 * - position:   clip-space vertex position.
 * - worldPos:   world-space ribbon position (Y-mirrored during reflection pass).
 * - tubeNormal: interpolated ribbon normal.
 * - uv:         ribbon cross-section and arc-length coordinates.
 * - routeMeta:  x = route U, y = lane type, z = congestion flag, w = conduit flag.
 */
struct HighwayOut {
   float4 position [[position]];
   float3 worldPos;
   float3 tubeNormal;
   float2 uv;
   float4 routeMeta;
};

/**
 * Transforms optical connection ribbon vertices into clip space with optional vertical reflection mirroring.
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
      p.y = kDoubleWaterLevelY - p.y;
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
 * - in: interpolated HighwayOut stage payload.
 * - u:  per-frame world uniforms.
 * - Returns: additive linear HDR radiance and alpha.
 */
constant float kHwyNoiseTexScale = 0.25f;

fragment float4 highwayFragment(
   HighwayOut in [[stage_in]],
   constant MetropolisFrameUniforms &u [[buffer(0)]],
   constant SatelliteLifecycleUniforms &sat [[buffer(1)]],
   texture2d<float> noiseTex [[texture(0)]],
   sampler wrapSamp [[sampler(0)]]
) {
   float x = in.uv.x;
   float s = in.uv.y;
   float uRoute = in.routeMeta.x;
   float rawLaneType = in.routeMeta.y;
   float congested = in.routeMeta.z;
   float isConduit = in.routeMeta.w;

   float satLinkOpacity = 1.0f;
   float laneType = rawLaneType;
   if (rawLaneType >= 9.5f) {
      int satParcel = min(max(int(floor(rawLaneType / 10.0f)) - 1, 0), 6);
      laneType = rawLaneType - float(satParcel + 1) * 10.0f;
      satLinkOpacity = clamp(sat.anchorAndLink[satParcel].z, 0.0f, 1.0f);
      if (satLinkOpacity < 0.004f) {
         discard_fragment();
      }
   }

   float time = u.cameraPosAndTime.w;
   float mirrorY = u.flags.x;
   float spike = u.flags.y;
   float night = u.flags.z;
   float bottleneck = clamp(u.flags.w, 0.0f, 1.0f);
   float congFactor = congested * smoothstep(kHwyCongRouteLo, kHwyCongRouteHi, uRoute) * bottleneck;
   float dist = length(u.cameraPosAndTime.xyz - in.worldPos);
   float distFade = exp(-dist * kHwyDistFadeDecay);
   float termFade = smoothstep(0.0f, kHwyTermFadeIn, uRoute) * smoothstep(1.0f, kHwyTermFadeOut, uRoute);

   float d = (x - kHalfScale) * kDoubleScale;
   float softEdge = smoothstep(1.0f, kHwySoftEdgeInner, abs(d));
   float veil = exp(-d * d * kHwyVeilSharpness) * softEdge;
   float coreWhisper = exp(-d * d * kHwyCoreSharpness) * kHwyCoreWeight * softEdge;

   bool conduitFlag = isConduit > kConduitFlagThreshold;
   float flowSpeed = (conduitFlag ? kHwyConduitFlowSpeed : kHwyRibbonFlowSpeed) * (1.0f - congFactor * kHwyCongSlowdown);
   float2 wispUvA = float2(
      d * kHwyWispADFreq + sin(s * kHwyWispASWaveFreq - time * kHwyWispATimeWave) * kHwyWispAWaveAmp,
      s * kHwyWispASScale - time * flowSpeed
   ) * kHwyNoiseTexScale;
   float2 wispUvB = float2(
      d * kHwyWispBDFreq - cos(s * kHwyWispBSWaveFreq + time * kHwyWispBTimeWave) * kHwyWispBWaveAmp,
      s * kHwyWispBSScale - time * (flowSpeed * kHwyWispBFlowScale) + kHwyWispBPhaseOffset
   ) * kHwyNoiseTexScale;
   float wispA = noiseTex.sample(wrapSamp, wispUvA).b;
   float wispB = noiseTex.sample(wrapSamp, wispUvB).a;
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
      profile * termFade * distFade * (conduitFlag ? kHwyConduitAlphaGain : kHwyRibbonAlphaGain) * mirrorScale * satLinkOpacity,
      0.0f,
      1.0f
   );
   if (alpha < kHwyAlphaDiscardMin) {
      discard_fragment();
   }

   float3 col = streamCol * profile * (conduitFlag ? kHwyConduitColorGain : kHwyRibbonColorGain)
      * termFade * distFade * mirrorScale * satLinkOpacity;
   col *= (1.0f + spike * kHwySpikeBoost) * (1.0f - night * kHwyNightDim);
   return float4(sanitizeHdr(col, kHwyHdrMax), alpha);
}

// ---------------------------------------------------------------------------
// 5. INSTANCED LUMINOUS DATA PACKETS
// ---------------------------------------------------------------------------
constant float kPacketTailEnd = 0.72f;
constant float kPacketTailPow = 1.35f;
constant float kPacketTailHeadCut = 0.58f;
constant float kPacketHeadCenter = 0.62f;
constant float kPacketHeadSharpness = 2.1f;
constant float kPacketAcrossCoreSharpness = 1.35f;
constant float kPacketAcrossHaloSharpness = 0.92f;
constant float kPacketEdgeXInner = 0.08f;
constant float kPacketEdgeYInner = 0.12f;
constant float kPacketTailWeight = 0.42f;
constant float kPacketHeadWeight = 0.54f;
constant float kPacketDistFadeDecay = 0.0030f;
constant float3 kPacketHotCoreWhite = float3(0.84f, 0.92f, 0.98f);
constant float kPacketHotCoreMix = 0.26f;
constant float kPacketColorGain = 0.28f;
constant float kPacketHdrMax = 0.52f;
constant float kPacketAlphaGain = 0.22f;
constant float kPacketAlphaDiscardMin = 0.003f;

/**
 * Rasterizer output for velocity-aligned billboarded optical data packet motes.
 * - position:      clip-space vertex position.
 * - localQuad:     local quad coordinates in [-1, 1].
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
      p.y = kDoubleWaterLevelY - p.y;
      t.y = -t.y;
   }

   float3 camPos = u.cameraPosAndTime.xyz;
   float3 toCam = safeNormalize(camPos - p, float3(0.0f, 0.0f, 1.0f));
   float3 side = cross(t, toCam);
   float sl = length(side);
   side = sl > kSmallEpsilon ? (side / sl) : float3(1.0f, 0.0f, 0.0f);

   float3 wp = p + t * (q.y * len * kHalfScale) + side * (q.x * wid);
   PacketOut out;
   out.localQuad = q;
   out.colorAndBoost = inst.colorAndBoost;
   out.dist = length(camPos - wp);
   out.position = u.viewProjection * float4(wp, 1.0f);
   return out;
}

/**
 * Shades an elongated drifting optical data mote with a luminous head and softly feathered tail.
 * - in: interpolated PacketOut stage payload.
 * - Returns: sanitized additive HDR packet color and alpha.
 */
fragment float4 packetFragment(PacketOut in [[stage_in]]) {
   float u = in.localQuad.y * kHalfScale + kHalfScale;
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
constant float kShockRing1Center = 0.42f;
constant float kShockRing1Sharpness = 3.8f;
constant float kShockRing2Center = 0.66f;
constant float kShockRing2Sharpness = 3.4f;
constant float kShockRing3Center = 0.82f;
constant float kShockRing3Sharpness = 3.6f;
constant float kShockWaveBaseSpeed = 0.16f;
constant float kShockWaveSpikeSpeed = 0.10f;
constant float kShockWaveParamOffset = 0.33f;
constant float kShockPulseStartR = 0.26f;
constant float kShockPulseSpanR = 0.68f;
constant float kShockPulseSharpness = 4.4f;
constant float kShockArcLo = 0.24f;
constant float kShockArcHi = 0.84f;
constant float kShockArcSwirl1Weight = 0.62f;
constant float kShockArcSwirl2Weight = 0.38f;
constant float kShockRing1Weight = 0.58f;
constant float kShockRing2Weight = 0.46f;
constant float kShockRing3Weight = 0.30f;
constant float kShockPulseWeight = 0.52f;
constant float kShockBodyBase = 0.16f;
constant float kShockBodyArcGain = 0.84f;
constant float kShockHaloOuterFade = 0.18f;
constant float kShockHaloInnerFade = 0.42f;
constant float kShockHaloWeight = 0.48f;
constant float kShockIntensityBase = 0.42f;
constant float kShockIntensitySpike = 0.24f;
constant float kShockColorRing1Mix = 0.35f;
constant float kShockColorPulseMix = 0.42f;
constant float kShockColorSwirl2Mix = 0.28f;
constant float kShockColorGain = 0.08f;
constant float kShockHdrMax = 0.24f;
constant float kShockAlphaScale = 0.06f;
constant float kShockAlphaDiscardMin = 0.003f;

constant float kHaloInnerRadius = 0.24f;
constant float kHaloSpinBase = 0.16f;
constant float kHaloSpinParam = 0.08f;
constant float kHaloMainCenter = 0.66f;
constant float kHaloMainSharpness = 3.4f;
constant float kHaloSubCenter = 0.52f;
constant float kHaloSubSharpness = 3.8f;
constant float kHaloSubWeight = 0.48f;
constant float kHaloSegLo = -0.55f;
constant float kHaloSegHi = 0.75f;
constant float kHaloSegFreq = 2.0f;
constant float kHaloSegAmp = 0.52f;
constant float kHaloSegBase = 0.48f;
constant float kHaloDiscardMin = 0.004f;
constant float kHaloColorGain = 0.07f;
constant float kHaloHdrMax = 0.20f;
constant float kHaloAlphaGain = 0.05f;

constant float kGodRayHorizPow = 2.2f;
constant float kGodRayVertFadeIn = 0.28f;
constant float kGodRayVertPow = 1.35f;
constant float kGodRayNoiseBase = 0.72f;
constant float kGodRayNoiseAmp = 0.28f;
constant float kGodRayNoiseFreqX = 4.5f;
constant float kGodRayNoiseParamX = 3.1f;
constant float kGodRayNoiseFreqY = 2.2f;
constant float kGodRayNoiseDriftY = 0.05f;
constant float kGodRayDiscardMin = 0.003f;
constant float kGodRayGain = 0.30f;
constant float kGodRayHdrMax = 0.80f;

constant float kMistCamFadeNear = 28.0f;
constant float kMistCamFadeFar = 74.0f;
constant float kMistRadFadePow = 2.05f;
constant float kMistWispFreqA = 2.4f;
constant float kMistWispFreqB = 4.1f;
constant float kMistWispSpeedX = 0.026f;
constant float kMistWispLoadSpeedGain = 1.45f;
constant float kMistWispParamX = 4.7f;
constant float kMistWispSpeedY = -0.010f;
constant float kMistWispLo = 0.20f;
constant float kMistWispHi = 0.84f;
constant float kMistWispWeightA = 0.62f;
constant float kMistWispWeightB = 0.38f;
constant float kMistDensityBase = 0.34f;
constant float kMistDensityLoadGain = 0.14f;
constant float kMistFogBaseMix = 0.52f;
constant float3 kMistScatterHighlight = float3(0.075f, 0.102f, 0.140f);
constant float kMistScatterMix = 0.44f;
constant float kMistNightAtten = 0.30f;
constant float kMistDensityDiscardMin = 0.003f;
constant float kMistHdrMax = 0.68f;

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
 * Rasterizer output for holographic FX quads (shockwave vortex, orbital halos, god-rays, mist, beacon).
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
      wp.y = kDoubleWaterLevelY - wp.y;
   }
   RingOut out;
   out.uv = v.posAndUv.zw;
   out.worldPos = wp.xyz;
   out.position = frame.viewProjection * wp;
   return out;
}

/**
 * Evaluates procedural holographic FX selected by fx.colorBAndType.w matching Windows Direct3D 11:
 * - 0: Bottleneck Peer molten shockwave vortex rings.
 * - 1: Primary Host spinning holographic orbital halos.
 * - 2: Primary Host diagonal volumetric god-ray shafts.
 * - 3: Camera-attenuated drifting low-altitude ground mist plumes.
 * - 4: Offline Lattice pulsing aviation warning beacon.
 * - in:    interpolated RingOut stage payload.
 * - frame: per-frame world uniforms.
 * - fx:    per-draw holographic FX uniform payload.
 * - Returns: linear HDR effect color and alpha.
 */
constant float kFxNoiseTexScale = 0.25f;
constant float kFxFineNoiseTexScale = 0.125f;

fragment float4 ringFragment(
   RingOut in [[stage_in]],
   constant MetropolisFrameUniforms &frame [[buffer(0)]],
   constant MetropolisFXUniforms &fx [[buffer(1)]],
   texture2d<float> noiseTex [[texture(0)]],
   sampler wrapSamp [[sampler(0)]]
) {
   float2 p = in.uv * kDoubleScale - 1.0f;
   float r = length(p);
   float ang = atan2(p.y, p.x);

   float time = frame.cameraPosAndTime.w;
   float spike = frame.flags.y;
   float fxParam = fx.colorAAndParam.w;
   int fxType = int(fx.colorBAndType.w + kHalfScale);
   float3 colorA = fx.colorAAndParam.xyz;
   float3 colorB = fx.colorBAndType.xyz;

   if (fxType == kFxTypeShockwave) {
      if (r > 1.0f || r < kShockInnerRadius) {
         discard_fragment();
      }
      float spin = time * (kShockSpinBase + spike * kShockSpinSpike) + fxParam * kShockSpinParam;
      float2 swUv1 = float2(
         ang * kShockSwirl1AngFreq - spin + r * kShockSwirl1RadTwist,
         r * kShockSwirl1RadFreq - time * kShockSwirl1TimeSpeed
      ) * kFxNoiseTexScale;
      float2 swUv2 = float2(
         ang * kShockSwirl2AngFreq + spin * kShockSwirl2SpinScale - r * kShockSwirl2RadTwist,
         r * kShockSwirl2RadFreq + time * kShockSwirl2TimeSpeed
      ) * kFxFineNoiseTexScale;
      float sw = noiseTex.sample(wrapSamp, swUv1).r;
      float sw2 = noiseTex.sample(wrapSamp, swUv2).g;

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
      float smoothFade = rawLoad * rawLoad * (kSmoothstepCubicA - kSmoothstepCubicB * rawLoad);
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
      if (r > 1.0f || r < kHaloInnerRadius) {
         discard_fragment();
      }
      // Soft cloud/mist atmospheric halo swirling around the spire (zero hard ring lines)
      float a = ang + time * (kHaloSpinBase + fxParam * kHaloSpinParam);
      float radialFeather = smoothstep(1.0f, 0.70f, r) * smoothstep(kHaloInnerRadius, kHaloInnerRadius + 0.28f, r);
      float rMain = exp(-pow((r - kHaloMainCenter) * kHaloMainSharpness, 2.0f));
      float rSub = exp(-pow((r - kHaloSubCenter) * kHaloSubSharpness, 2.0f)) * kHaloSubWeight;
      float2 cloudUvA = float2(a * 0.42f + fxParam * 1.7f, r * 1.4f - time * 0.06f) * kFxNoiseTexScale;
      float2 cloudUvB = float2(-a * 0.68f + time * 0.05f, r * 2.2f + fxParam * 2.3f) * kFxFineNoiseTexScale;
      float wisp = noiseTex.sample(wrapSamp, cloudUvA).r * 0.60f + noiseTex.sample(wrapSamp, cloudUvB).g * 0.40f;
      float cloudMod = smoothstep(0.22f, 0.84f, wisp);
      float segMask = smoothstep(kHaloSegLo, kHaloSegHi, sin(a * kHaloSegFreq + fxParam * 1.6f)) * kHaloSegAmp + kHaloSegBase;
      float val = (rMain + rSub) * radialFeather * cloudMod * segMask;
      if (val < kHaloDiscardMin) {
         discard_fragment();
      }
      float3 col = sanitizeHdr(mix(colorA, colorB, wisp * 0.65f) * val * kHaloColorGain, kHaloHdrMax);
      return float4(col, clamp(val * kHaloAlphaGain, 0.0f, 1.0f));
   } else if (fxType == kFxTypeGodRay) {
      float horizFade = pow(max(kEpsilon, 1.0f - abs(p.x)), kGodRayHorizPow);
      float vertFade = smoothstep(0.0f, kGodRayVertFadeIn, in.uv.y) * pow(max(kEpsilon, 1.0f - in.uv.y), kGodRayVertPow);
      float2 rayUv = float2(in.uv.x * kGodRayNoiseFreqX + fxParam * kGodRayNoiseParamX, in.uv.y * kGodRayNoiseFreqY - time * kGodRayNoiseDriftY) * kFxNoiseTexScale;
      float rayTex = kGodRayNoiseBase + kGodRayNoiseAmp * noiseTex.sample(wrapSamp, rayUv).b;
      float val = horizFade * vertFade * rayTex * fxParam;
      if (val < kGodRayDiscardMin) {
         discard_fragment();
      }
      return float4(sanitizeHdr(colorA * val * kGodRayGain, kGodRayHdrMax), clamp(val * kGodRayGain, 0.0f, 1.0f));
   } else if (fxType == kFxTypeMistPlume) {
      if (r > 1.0f) {
         discard_fragment();
      }
      float fleetLoad = clamp(frame.skyHorizonAndPadding.w, 0.0f, 1.0f);
      float nightAtten = 1.0f - frame.flags.z * kMistNightAtten;
      float camDist = length(in.worldPos - frame.cameraPosAndTime.xyz);
      float camFade = smoothstep(kMistCamFadeNear, kMistCamFadeFar, camDist);
      float radFade = pow(max(kEpsilon, 1.0f - r), kMistRadFadePow);
      float driftScale = 1.0f + fleetLoad * kMistWispLoadSpeedGain;
      float2 mistUvA = (in.uv * kMistWispFreqA + float2(time * kMistWispSpeedX * driftScale + fxParam * kMistWispParamX, time * kMistWispSpeedY)) * kFxNoiseTexScale;
      float2 mistUvB = (in.uv * kMistWispFreqB + float2(-time * kMistWispSpeedX * 0.72f * driftScale + fxParam * 2.3f, time * kMistWispSpeedY * 1.4f)) * kFxNoiseTexScale;
      float wisp = noiseTex.sample(wrapSamp, mistUvA).r * kMistWispWeightA + noiseTex.sample(wrapSamp, mistUvB).g * kMistWispWeightB;
      float density = clamp(radFade * smoothstep(kMistWispLo, kMistWispHi, wisp) * (kMistDensityBase + fleetLoad * kMistDensityLoadGain) * camFade * nightAtten, 0.0f, 1.0f);
      if (density < kMistDensityDiscardMin) {
         discard_fragment();
      }
      float3 fogTint = mix(mix(colorA, colorB * 1.45f, kMistFogBaseMix), kMistScatterHighlight, kMistScatterMix);
      return float4(sanitizeHdr(fogTint * density, kMistHdrMax), density);
   } else {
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
constant half kBloomBilinearWeight0 = half(0.227027f);
constant half kBloomBilinearWeight1 = half(0.3162162f);
constant float kBloomBilinearOffset1 = 1.3846154f;
constant half kBloomBilinearWeight2 = half(0.0702703f);
constant float kBloomBilinearOffset2 = 3.2307692f;
constant float3 kInterleavedDitherMagic = float3(0.06711056f, 0.00583715f, 52.9829189f);
constant float kCompChromaticAberration = 0.0014f;
constant float kCompBloomTightWeight = 0.16f;
constant float kCompBloomWideWeight = 0.18f;
constant float kCompEdrActiveThreshold = 1.05f;
constant float kCompHdrSceneClamp = 6.0f;
constant float kCompSdrSceneClamp = 3.0f;
constant float kCompHdrBloomClamp = 2.4f;
constant float kCompSdrBloomClamp = 1.2f;
constant float kCompExposureBase = 1.10f;
constant float kCompNightExposureDim = 0.14f;
constant float kCompVignetteInner = 0.30f;
constant float kCompVignetteOuter = 1.08f;
constant float2 kCompVignetteScale = float2(1.16f, 1.04f);
constant float kCompHdrVignetteFloor = 0.54f;
constant float kCompSdrVignetteFloor = 0.66f;
constant float kCompEdrPeakMax = 4.5f;
constant float kCompEdrHighlightKnee = 0.85f;
constant float kCompEdrHighlightRolloff = 0.45f;
constant float kCompExtendedLinearFlag = 0.5f;
constant float kCompSdrDitherAmp = 0.003f;

/**
 * Evaluates temporal-free interleaved gradient noise to eliminate 8-bit SDR banding without flicker.
 * - pixelPos: screen-space pixel coordinate.
 * - Returns: zero-mean dither offset in [-0.5, 0.5).
 */
inline float interleavedDither(float2 pixelPos) {
   return fract(kInterleavedDitherMagic.z * fract(dot(pixelPos, kInterleavedDitherMagic.xy))) - kHalfScale;
}

/**
 * Extracts soft-knee bright HDR highlights above kBloomThreshold in Apple Silicon native FP16 precision.
 * - in:            interpolated fullscreen UV.
 * - sceneTex:      main linear HDR scene color target.
 * - linearSampler: bilinear clamp sampler.
 * - Returns:       clamped bloom prefilter RGB radiance.
 */
fragment half4 bloomExtractFragment(
   FullscreenOut in [[stage_in]],
   texture2d<half> sceneTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   half3 c = sceneTex.sample(linearSampler, in.uv).rgb;
   if (any(isnan(c)) || any(isinf(c))) {
      return half4(half(0.0f), half(0.0f), half(0.0f), half(1.0f));
   }
   c = clamp(c, half3(0.0f), half3(kHdrSceneMax));
   half lum = dot(c, half3(kRec709Luminance));
   half rq = clamp(lum - half(kBloomThreshold) + half(kBloomSoftKnee), half(0.0f), half(kDoubleScale * kBloomSoftKnee));
   rq = (rq * rq) / half(kBloomKneeDenomFactor * kBloomSoftKnee + kSmallEpsilon);
   half w = max(rq, lum - half(kBloomThreshold)) / max(lum, half(kSmallEpsilon));
   return half4(min(c * max(w, half(0.0f)), half3(kBloomExtractMax)), half(1.0f));
}

/**
 * Performs a hardware-bilinear 5-tap separable Gaussian blur in native FP16 precision equivalent to a 9-tap kernel.
 * - in:            interpolated fullscreen UV.
 * - u:             blur pass uniforms carrying UV step vector.
 * - sourceTex:     input bloom mip texture.
 * - linearSampler: bilinear clamp sampler.
 * - Returns:       horizontally or vertically blurred bloom RGB.
 */
fragment half4 bloomBlurFragment(
   FullscreenOut in [[stage_in]],
   constant MetropolisBlurUniforms &u [[buffer(0)]],
   texture2d<half> sourceTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   float2 off1 = u.texelDirection * kBloomBilinearOffset1;
   float2 off2 = u.texelDirection * kBloomBilinearOffset2;
   half3 sum = sourceTex.sample(linearSampler, in.uv).rgb * kBloomBilinearWeight0;
   sum += (sourceTex.sample(linearSampler, in.uv + off1).rgb + sourceTex.sample(linearSampler, in.uv - off1).rgb) * kBloomBilinearWeight1;
   sum += (sourceTex.sample(linearSampler, in.uv + off2).rgb + sourceTex.sample(linearSampler, in.uv - off2).rgb) * kBloomBilinearWeight2;
   return half4(sum, half(1.0f));
}

/**
 * Combines the HDR scene buffer with tight and wide bloom passes, applies subtle panoramic radial chromatic
 * aberration, ACES Filmic tonemapping (with optional Apple EDR highlight shoulder), vignette, and SDR dithering.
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
   float2 centered = virtualUv - kHalfScale;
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
   float3 col = sanitizeHdr(hdr, hdrClamp) + sanitizeHdr(bloom, bloomClamp);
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
      baseLinear *= mix(kCompHdrVignetteFloor, 1.0f, vig) * u.luminanceScale;
      return float4(max(baseLinear, float3(0.0f)), 1.0f);
   }

   col = acesFilmic(col);
   col = pow(max(col, float3(kEpsilon)), float3(1.0f / kSrgbGamma));
   col *= mix(kCompSdrVignetteFloor, 1.0f, vig) * u.luminanceScale;
   col += interleavedDither(in.uv * u.resolution) * kCompSdrDitherAmp;
   return float4(clamp(col, 0.0f, 1.0f), 1.0f);
}

// ---------------------------------------------------------------------------
// 8. CORETEXT HUD OVERLAY COMPOSITE (WITH OLED DRIFT & LINEAR EDR CALIBRATION)
// ---------------------------------------------------------------------------

/**
 * Generates a fullscreen triangle at near depth Z = 0.0 for compositing the CoreText HUD overlay.
 * - vid: vertex index in {0, 1, 2}.
 * - Returns: FullscreenOut with screen-space UVs and near-plane clip coordinates.
 */
vertex FullscreenOut overlayVertex(uint vid [[vertex_id]]) {
   FullscreenOut out;
   float2 uv = float2(float((vid & 1u) * 2u), float((vid >> 1u) * 2u));
   out.uv = uv;
   out.position = float4(uv.x * kDoubleScale - 1.0f, 1.0f - uv.y * kDoubleScale, 0.0f, 1.0f);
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

// ---------------------------------------------------------------------------
// 9. PER-FRAME 120 HZ SMOOTH GPU HUD SPRITES (CALLOUTS, OVERLAY, SKY & CHROME)
// ---------------------------------------------------------------------------

constant float kHudSpriteAlphaEpsilon = 0.002f;
constant float kHudSpriteAaLineThreshold = -1.5f;
constant float kHudSpriteAaLineInnerEdge = 0.42f;

/**
 * Interpolated rasterizer payload for screen-space smooth HUD sprite quads and anti-aliased leader lines.
 */
struct HudSpriteOut {
   float4 position [[position]];
   float2 uv;
   float4 color;
};

/**
 * Projects continuous floating-point logical screen-point coordinates into Metal clip space for smooth 120 Hz motion.
 * - vertices: dynamic screen-space sprite vertex buffer.
 * - u:        HUD sprite viewport and EDR uniforms.
 * - vid:      vertex index within the draw slice.
 * - Returns:  HudSpriteOut with clip-space position, atlas UV (negative U for solid/AA vectors), and tint color.
 */
vertex HudSpriteOut hudSpriteVertex(
   device const MetropolisHudSpriteVertex *vertices [[buffer(0)]],
   constant MetropolisHudSpriteUniforms &u [[buffer(1)]],
   uint vid [[vertex_id]]
) {
   MetropolisHudSpriteVertex v = vertices[vid];
   float2 invSize = 1.0f / max(u.viewportPoints, float2(1.0f));
   float ndcX = (v.posPx.x * invSize.x) * kDoubleScale - 1.0f;
   float ndcY = 1.0f - (v.posPx.y * invSize.y) * kDoubleScale;
   HudSpriteOut out;
   out.position = float4(ndcX, ndcY, 0.0f, 1.0f);
   out.uv = v.uv;
   out.color = v.color;
   return out;
}

/**
 * Shades premultiplied CoreText HUD atlas sprites, roaming overlay panels, and analytically anti-aliased leader lines
 * with exact sRGB-to-linear Apple EDR calibration when rendering to an extended-range FP16 drawable.
 * - in:            interpolated HUD sprite vertex attributes.
 * - u:             HUD sprite viewport, EDR UI scale, and master opacity uniforms.
 * - hudTex:        premultiplied CoreText sprite atlas or roaming overlay texture.
 * - linearSampler: hardware bilinear clamp sampler for sub-pixel smooth motion.
 * - Returns:       premultiplied RGBA ready for (One, OneMinusSourceAlpha) blending.
 */
fragment float4 hudSpriteFragment(
   HudSpriteOut in [[stage_in]],
   constant MetropolisHudSpriteUniforms &u [[buffer(0)]],
   texture2d<float> hudTex [[texture(0)]],
   sampler linearSampler [[sampler(0)]]
) {
   if (in.uv.x >= 0.0f) {
      float4 sample = hudTex.sample(linearSampler, in.uv);
      float alpha = clamp(sample.a * in.color.a * u.opacity, 0.0f, 1.0f);
      if (alpha <= kHudSpriteAlphaEpsilon) {
         discard_fragment();
      }
      if (u.edrUiScale > 0.0f) {
         float3 unpremul = clamp((sample.rgb / max(sample.a, kSmallEpsilon)) * in.color.rgb, 0.0f, 1.0f);
         float3 linearRgb = pow(max(unpremul, float3(kEpsilon)), float3(kSrgbGamma)) * u.edrUiScale;
         return float4(linearRgb * alpha, alpha);
      }
      return float4(sample.rgb * in.color.rgb * in.color.a * u.opacity, alpha);
   }

   float edgeCoverage = in.uv.x < kHudSpriteAaLineThreshold
      ? (1.0f - smoothstep(kHudSpriteAaLineInnerEdge, 1.0f, abs(in.uv.y)))
      : 1.0f;
   float solidAlpha = clamp(in.color.a * u.opacity * edgeCoverage, 0.0f, 1.0f);
   if (solidAlpha <= kHudSpriteAlphaEpsilon) {
      discard_fragment();
   }
   if (u.edrUiScale > 0.0f) {
      float3 linearRgb = pow(max(in.color.rgb, float3(kEpsilon)), float3(kSrgbGamma)) * u.edrUiScale;
      return float4(linearRgb * solidAlpha, solidAlpha);
   }
   return float4(in.color.rgb * solidAlpha, solidAlpha);
}
