using System.Collections.Concurrent;
using SharpGen.Runtime;
using Vortice.D3DCompiler;
using Vortice.Direct3D;

namespace Vigilia.Windows;

/// <summary>
/// Houses all 15 HLSL Shader Model 5.0 sources for the Metropolis pipeline along with cached runtime compilation and validation helpers.
/// </summary>
internal static class MetropolisShaders
{
   private static readonly ConcurrentDictionary<string, ReadOnlyMemory<byte>> s_bytecodeCache = new(StringComparer.Ordinal);
   /// <summary>
   /// Vertex shader that synthesizes a fullscreen clip-space triangle from <c>SV_VertexID</c> with no vertex buffer.
   /// </summary>
   public const string FullscreenVertexSource = """
      static const uint UvMask = 2u;
      static const float NdcScale = 2.0;
      static const float NdcBias = 1.0;
      static const float FarPlaneDepth = 0.9999;

      struct VSOut
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      // Generates a fullscreen triangle vertex directly from SV_VertexID.
      // Inputs: vid - vertex index in [0..2].
      // Output: clip-space position at far plane depth and [0..1] screen UV.
      VSOut MainVS(uint vid : SV_VertexID)
      {
         VSOut o;
         float2 uv = float2((vid << 1) & UvMask, vid & UvMask);
         o.Uv = uv;
         o.Pos = float4(uv.x * NdcScale - NdcBias, NdcBias - uv.y * NdcScale, FarPlaneDepth, 1.0);
         return o;
      }
      """;

   /// <summary>
   /// Pixel shader that renders the nocturnal overcast sky dome using pre-baked tileable FBM noise and Early-Z rejection.
   /// </summary>
   public const string SkyPixelSource = """
      static const float NdcScale = 2.0;
      static const float NdcBias = 1.0;
      static const float SafeDivEpsilon = 1e-5;
      static const float HorizonExponent = 3.2;

      static const float CloudElevBias = 0.22;
      static const float CloudUvScale = 1.45;
      static const float2 CloudDriftSpeed = float2(0.006, -0.003);
      static const float CloudLayer1TexScale = 0.2875;
      static const float CloudLayer2TexScale = 0.29375;
      static const float CloudLayer2DriftX = 0.0025;
      static const float CloudLayer1Weight = 0.72;
      static const float CloudLayer2Weight = 0.35;
      static const float CloudMaskMin = 0.32;
      static const float CloudMaskMax = 0.82;
      static const float CloudHorizonFadeTop = 0.22;
      static const float CloudZenithAtten = 0.65;

      static const float CenterGlowAzScale = 2.4;
      static const float CenterGlowElevDecay = 5.0;
      static const float BottleneckGlowAzOffset = 0.52;
      static const float BottleneckGlowAzScale = 3.8;
      static const float BottleneckGlowElevDecay = 6.5;
      static const float SecondaryGlowAzOffset = 0.50;
      static const float SecondaryGlowAzScale = 3.8;
      static const float SecondaryGlowElevDecay = 6.8;

      static const float CloudHorizonBoost = 1.32;
      static const float CloudPrimaryGlowWeight = 0.042;
      static const float CloudBottleneckGlowWeight = 0.048;
      static const float CloudSecondaryGlowWeight = 0.028;
      static const float CloudCompositeWeight = 0.70;
      static const float MistBandElevDecay = 11.0;
      static const float MistHorizonWeight = 0.38;
      static const float MistPrimaryWeight = 0.020;
      static const float MistBottleneckWeight = 0.026;
      static const float NightDimFactor = 0.28;

      // Celestial Internet Moon sitting behind the drifting overcast cloud layer
      static const float3 InternetMoonWorldPos = float3(-52.0, 212.0, -560.0);
      static const float MoonDiscRadius = 0.028;
      static const float3 MoonCoreColor = float3(1.18, 1.28, 1.44);
      static const float3 MoonCoronaColor = float3(0.42, 0.62, 0.88);
      static const float3 MoonCloudSilverTint = float3(0.68, 0.84, 1.04);

      cbuffer SkyConstants : register(b0)
      {
         row_major float4x4 uInvVP;
         float4 uCamPosTime;      // xyz = camPos, w = time
         float4 uParams;          // x = mirrorY, y = night, z = spike, w = unused
         float4 uSkyZenith;
         float4 uSkyHorizon;
         float4 uPrimary;
         float4 uCrimson;
         float4 uSecondary;
      };

      Texture2D uNoiseTex : register(t0);
      SamplerState uLinearWrap : register(s0);

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      // Shades the sky dome, pre-baked overcast cloud layers, and directional fleet horizon glow (with fast mirror-pass exit).
      // Inputs: input - fullscreen pixel attributes with clip position and screen UV.
      // Output: linear HDR sky radiance color with opaque alpha.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 ndcXY = float2(input.Uv.x * NdcScale - NdcBias, NdcBias - input.Uv.y * NdcScale);
         float4 ndcNear = mul(float4(ndcXY, 0.0, 1.0), uInvVP);
         float4 ndcFar  = mul(float4(ndcXY, 1.0, 1.0), uInvVP);
         float3 wNear = ndcNear.xyz / max(abs(ndcNear.w), SafeDivEpsilon) * sign(ndcNear.w);
         float3 wFar  = ndcFar.xyz / max(abs(ndcFar.w), SafeDivEpsilon) * sign(ndcFar.w);
         float3 rd = normalize(wFar - wNear);
         bool isMirrorPass = uParams.x < 0.0;
         if(isMirrorPass)
         {
            rd.y = abs(rd.y);
         }

         float time = uCamPosTime.w;
         float night = uParams.y;
         float elev = saturate(rd.y);
         float horiz = pow(max(1.0 - elev, SafeDivEpsilon), HorizonExponent);
         float3 col = lerp(uSkyZenith.rgb, uSkyHorizon.rgb, horiz);

         float3 moonDir = normalize(InternetMoonWorldPos - uCamPosTime.xyz);
         float moonCos = clamp(dot(rd, moonDir), -1.0, 1.0);
         float moonAng = acos(moonCos);

         if(isMirrorPass)
         {
            float mirrorMist = exp(-elev * MistBandElevDecay);
            col += uSkyHorizon.rgb * MistHorizonWeight * mirrorMist;
            if(uParams.w > 0.5)
            {
               float mirrorMoonCore = exp(-pow(moonAng / (MoonDiscRadius * 1.18), 2.3)) * 0.72;
               float mirrorMoonCorona = exp(-moonAng * 9.5) * 0.26;
               col += (MoonCoreColor * mirrorMoonCore + MoonCoronaColor * mirrorMoonCorona) * smoothstep(-0.02, 0.05, elev);
            }
            col *= (1.0 - night * NightDimFactor);
            return float4(col, 1.0);
         }

         float2 cloudUv = rd.xz / (rd.y + CloudElevBias) * CloudUvScale + time * CloudDriftSpeed;
         float c1 = uNoiseTex.Sample(uLinearWrap, cloudUv * CloudLayer1TexScale).r;
         float c2 = uNoiseTex.Sample(uLinearWrap, cloudUv * CloudLayer2TexScale - float2(time * CloudLayer2DriftX, 0.0)).g;
         float cloudRaw = c1 * CloudLayer1Weight + c2 * CloudLayer2Weight;
         float cloudDensity = smoothstep(0.28, 0.84, cloudRaw);
         float cloudMask = smoothstep(CloudMaskMin, CloudMaskMax, cloudRaw)
            * smoothstep(0.0, CloudHorizonFadeTop, elev)
            * (1.0 - elev * CloudZenithAtten);

         float az = atan2(rd.x, -rd.z);
         float centerGlow = exp(-pow(az * CenterGlowAzScale, 2.0)) * exp(-elev * CenterGlowElevDecay);
         float bottleneckGlow = exp(-pow((az + BottleneckGlowAzOffset) * BottleneckGlowAzScale, 2.0)) * exp(-elev * BottleneckGlowElevDecay);
         float secondaryGlow  = exp(-pow((az - SecondaryGlowAzOffset) * SecondaryGlowAzScale, 2.0)) * exp(-elev * SecondaryGlowElevDecay);

         float3 cloudTint = uSkyHorizon.rgb * CloudHorizonBoost
            + uPrimary.rgb * (CloudPrimaryGlowWeight * centerGlow)
            + uCrimson.rgb * (CloudBottleneckGlowWeight * bottleneckGlow)
            + uSecondary.rgb * (CloudSecondaryGlowWeight * secondaryGlow);

         col += cloudTint * cloudMask * CloudCompositeWeight;

         // Luminous Internet Moon peeking behind the moving cloud veil with subtle lunar maria and silver-lined Mie forward scatter
         if(uParams.w > 0.5)
         {
            float moonHorizonMask = smoothstep(-0.02, 0.04, elev);
            float moonDisc = smoothstep(MoonDiscRadius * 1.12, MoonDiscRadius * 0.70, moonAng);
            float moonLimb = 0.74 + 0.26 * sqrt(max(1.0 - pow(saturate(moonAng / MoonDiscRadius), 2.0), 0.0));
            float3 moonRight = normalize(cross(float3(0.0, 1.0, 0.0), moonDir));
            float3 moonUp = cross(moonDir, moonRight);
            float2 moonLocalUv = float2(dot(rd, moonRight), dot(rd, moonUp)) / max(MoonDiscRadius, 0.001) * 0.34 + float2(0.52, 0.48);
            float mareTex = uNoiseTex.Sample(uLinearWrap, moonLocalUv).r;
            float mareShade = 0.80 + 0.24 * smoothstep(0.28, 0.78, mareTex);
            float cloudTrans = pow(saturate(1.0 - cloudDensity * 0.88), 1.65);
            float innerCorona = exp(-moonAng * 14.5) * (0.42 + 0.36 * cloudTrans);
            float outerHalo = exp(-moonAng * 3.6) * 0.20;
            float silverLining = smoothstep(0.18, 0.64, cloudDensity) * (1.0 - smoothstep(0.68, 0.95, cloudDensity) * 0.38) * exp(-moonAng * 5.2);
            float3 moonAuraTint = lerp(MoonCoronaColor, uPrimary.rgb * 0.55 + float3(0.45, 0.55, 0.68), 0.25);
            col += (MoonCoreColor * moonDisc * moonLimb * mareShade * cloudTrans
               + moonAuraTint * (innerCorona + outerHalo)
               + MoonCloudSilverTint * silverLining * 0.76) * moonHorizonMask;
         }

         float mistBand = exp(-elev * MistBandElevDecay);
         col += (uSkyHorizon.rgb * MistHorizonWeight
            + uPrimary.rgb * MistPrimaryWeight * centerGlow
            + uCrimson.rgb * MistBottleneckWeight * bottleneckGlow) * mistBand;
         col *= (1.0 - night * NightDimFactor);

         return float4(col, 1.0);
      }
      """;

   /// <summary>
   /// Vertex shader for procedural fleet towers, skyline buildings, and suspended optical viaducts.
   /// </summary>
   public const string BuildingVertexSource = """
      static const float DoubleWaterLevelY = 4.4;
      static const float SatelliteIdMin = 49.5;
      static const float SatelliteIdMax = 56.5;

      cbuffer BuildingConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;      // xyz = camPos, w = time
         float4 uParams;          // x = mirrorY, y = spike, z = night, w = fleetLoad
         float4 uSkyZenith;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uMetalBase;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uHeroLoads0;      // x=PrimaryHost, y=BottleneckPeer, z=SecondaryPeer, w=TertiaryPeer
         float4 uHeroLoads1;      // x=OfflineLattice, y=hotPrimaryHost, z=hotBottleneckPeer, w=hotSecondaryPeer
         float4 uHeroBottleneckB; // x=hotTertiaryPeer, y=hotOfflineLattice, z=unused, w=unused
         float4 uOceanClocks;     // x=waveClock, y=surfClock, z=fogClock, w=time
         float4 uAccentLightPrimary;   // xyz=primary host light pos, w=intensity
         float4 uAccentLightAlert;     // xyz=hottest/bottlenecked tower light pos, w=intensity
         float4 uAccentLightSecondary; // xyz=highest-load secondary peer light pos, w=intensity
         float4 uHeroTelemetryA[16]; // x=cpuLoad, y=gpuLoad (<0 if no GPU), z=ramLoad, w=ramActivity
         float4 uHeroTelemetryB[16]; // x=netRxActivity, y=netTxActivity, z=isStandby (>0.5), w=smoothedHot
         float4 uHeroTelemetryC[16]; // x=ssdUsed, y=ssdActivity, z=hddUsed, w=hddActivity
         float4 uSatLifecycleA[8];  // x=sinkOffsetY, y=heightScale, z=tiltX, w=tiltZ
         float4 uSatLifecycleB[8];  // x=powerLevel, y=decayFactor, z=surgeWake, w=baseHeight
         float4 uSatAnchor[8];      // x=anchorX, y=anchorZ, z=linkOpacity, w=reserved
      };

      struct VSIn
      {
         float3 Pos  : POSITION;
         float3 Norm : NORMAL;
         float2 Uv   : TEXCOORD0;
         float4 Meta : TEXCOORD1;
      };

      struct VSOut
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float3 Norm     : TEXCOORD1;
         float2 Uv       : TEXCOORD2;
         nointerpolation float4 Meta : TEXCOORD3;
         float LocalY    : TEXCOORD4;
      };

      // Transforms building vertices into clip space, applying smooth GPU surge/scale/tilt for satellite parcels and waterline mirroring during reflection passes.
      // Preserves building-local height (LocalY) anchored to moving structures so curtain-wall floors and windows travel 1:1 with rising/sinking satellites.
      // Inputs: input - object/world vertex position, normal, UV, and architectural metadata.
      // Output: interpolated world position, unit normal, UV, building-local Y, and flat metadata for pixel shading.
      VSOut MainVS(VSIn input)
      {
         float3 p = input.Pos;
         float3 n = input.Norm;
         float localY = p.y;
         float4 meta = input.Meta;
         float bldId = input.Meta.x;
         if(bldId >= SatelliteIdMin && bldId <= SatelliteIdMax)
         {
            int satIdx = min(max((int)(bldId - SatelliteIdMin), 0), 7);
            float4 satA = uSatLifecycleA[satIdx];
            float2 anchor = uSatAnchor[satIdx].xy;
            localY = p.y * satA.y;
            meta.z = input.Meta.z * satA.y;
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

         if(uParams.x < 0.0)
         {
            p.y = DoubleWaterLevelY - p.y;
            n.y = -n.y;
         }

         VSOut o;
         o.WorldPos = p;
         o.Norm = normalize(n);
         o.Uv = input.Uv;
         o.Meta = meta;
         o.LocalY = localY;
         o.Pos = mul(float4(p, 1.0), uVP);
         return o;
      }
      """;

   /// <summary>
   /// Pixel shader implementing physically based shading, analytical curtain-wall mullions, and 3D interior room mapping.
   /// </summary>
   public const string BuildingPixelSource = """
      // Mathematical and numerical safety constants
      static const float PI = 3.14159265;
      static const float TwoPi = 6.28318;
      static const float SafeLenSqEpsilon = 1e-10;
      static const float SafeDivEpsilon = 1e-5;
      static const float DirectLightEpsilon = 1e-4;
      static const float SmoothstepCubicA = 3.0;
      static const float SmoothstepCubicB = 2.0;
      static const float HalfScale = 0.5;
      static const float DoubleScale = 2.0;

      // Integer and float hash constants
      static const uint HashXorSeed = 61u;
      static const uint HashShift16 = 16u;
      static const uint HashMul9 = 9u;
      static const uint HashShift4 = 4u;
      static const uint HashMulPrime = 0x27d4eb2du;
      static const uint HashShift15 = 15u;
      static const int HashCoordBias = 65536;
      static const uint HashPrimeA = 374761393u;
      static const uint HashPrimeB = 668265263u;
      static const uint HashPrimeC = 2246822519u;
      static const uint HashPrimeSalt = 3266489917u;
      static const uint HashMantissaMask = 0x00FFFFFFu;
      static const float HashInvScale = 1.0 / 16777216.0;
      static const float FloatHashScale = 0.1031;
      static const float FloatHashBias2D = 33.33;
      static const float FloatHashBias3D = 31.32;

      // Architectural hero role bands and slot thresholds
      static const float RoleBackgroundThreshold = 0.5;
      static const float RolePrimaryHost = 1.5;
      static const float RoleBottleneckPeer = 2.5;
      static const float RoleSecondaryPeer = 3.5;
      static const float RoleTertiaryPeer = 4.5;
      static const float RoleOfflineLattice = 5.5;
      static const float HotActiveThreshold = 0.5;
      static const float StandbyLoadThreshold = 0.005;

      // Part type and viaduct classification thresholds
      static const float ViaductBuildingIdMin = 499.0;
      static const float WallNormalYMax = 0.55;
      static const float RefUpNormalYLimit = 0.92;
      static const float PartPilasterMin = 0.5;
      static const float PartMastMin = 1.5;
      static const float PartMastMax = 2.5;
      static const float PartCoveMin = 2.5;
      static const float PartCoveMax = 3.5;
      static const float PartLatticeMin = 3.5;
      static const float PartLouverMin = 4.5;
      static const float PartNetworkMin = 5.5;
      static const float PartMemoryMin = 6.5;
      static const float PartSsdMin = 7.5;
      static const float PartHddMin = 8.5;
      static const float PartFoundationMin = 9.5;
      static const float3 FoundationStoneDark = float3(0.068, 0.075, 0.086);
      static const float3 FoundationStoneLight = float3(0.115, 0.124, 0.138);
      static const float3 FoundationDeckAlbedo = float3(0.056, 0.063, 0.074);
      static const float3 FoundationTidalTint = float3(0.026, 0.036, 0.035);
      static const float FoundationCourseHeight = 1.05;
      static const float FoundationBlockWidth = 2.50;
      static const float FoundationDeckGrid = 2.40;
      static const float FoundationMetallic = 0.05;
      static const float FoundationRoughMin = 0.68;
      static const float FoundationRoughMax = 0.86;

      // Live CPU/GPU window load and hardware subsystem wing constants
      static const uint MaxHeroTelemetrySlotsU = 16u;
      static const float SatelliteIdMin = 49.5;
      static const float SatelliteIdMax = 56.5;
      static const float GpuZoneSplitNorm = 0.60;
      static const float OccHeroMinLit = 0.08;
      static const float OccHeroLoadRange = 0.56;
      static const float OccHeroHotBonus = 0.06;
      static const float OccHeroMaxLit = 0.72;
      static const uint SaltRoomActivity = 17u;
      static const uint SaltPaneTiltX = 29u;
      static const uint SaltPaneTiltY = 31u;
      static const float PaneOilCanAmpX = 0.034;
      static const float PaneOilCanAmpY = 0.028;
      static const float MechFloorMinTowerH = 22.0;
      static const int MechFloorPeriod = 12;
      static const int MechFloorOffset = 10;
      static const float3 SatOxideRustColor = float3(0.095, 0.056, 0.038);
      static const float3 SatWeatheredGlassAlbedo = float3(0.032, 0.038, 0.044);
      static const float SatWeatheredRoughness = 0.72;
      static const float SatFlickerRoomThresh = 0.945;
      static const float3 SatFlickerColor = float3(0.58, 0.42, 0.26);
      static const float SatErodeDecayStart = 0.35;
      static const float SatErodeHeightMin = 0.55;
      static const float SatSurgeSplashExtra = 4.6;
      static const float RackLedRowsFreq = 18.0;
      static const float RackActivityCarrierSpeed = 5.4;
      static const float RackActivityGainBase = 0.04;
      static const float RackActivityGainScale = 0.16;
      static const float RoomActivityBreathAmp = 0.24;
      static const float RoomActivityBreathCarrierSpeed = 3.2;
      static const float GpuWaveCarrierSpeed = 4.6;
      static const float GpuWaveYFreq = 0.16;
      static const float GpuHotColorLow = 0.72;
      static const float GpuHotColorHigh = 0.94;
      static const float3 RoomGpuTensorCyan = float3(0.46, 0.88, 1.00);
      static const float3 RoomGpuTensorViolet = float3(0.66, 0.72, 1.00);
      static const float GpuRoomTintMix = 0.48;

      static const float3 NetArrayAlbedo = float3(0.036, 0.044, 0.056);
      static const float NetArrayMetallic = 0.88;
      static const float NetArrayRoughness = 0.24;
      static const float NetRingFreq = 10.0;
      static const float NetWaveCount = 2.5;
      static const float NetWaveCarrierSpeed = 2.45;
      static const float NetDownlinkSpeedRatio = 0.86;
      static const float NetWaveSharpness = 4.0;
      static const float NetIdleGain = 0.14;
      static const float NetActiveGain = 1.25;
      static const float NetBeaconStartUv = 0.88;
      static const float NetBeaconCarrierSpeed = 4.2;
      static const float NetBeaconGain = 0.95;
      static const float3 NetUplinkColor = float3(0.28, 0.86, 1.00);
      static const float3 NetDownlinkColor = float3(0.76, 0.95, 1.00);

      static const float3 MemChassisAlbedo = float3(0.032, 0.038, 0.048);
      static const float MemChassisMetallic = 0.84;
      static const float MemChassisRoughness = 0.28;
      static const float MemSlotCount = 16.0;
      static const float MemSlotEdgeLow = 0.16;
      static const float MemSlotEdgeHigh = 0.84;
      static const float MemFillFeather = 0.025;
      static const float MemWarnStart = 0.74;
      static const float MemWarnEnd = 0.88;
      static const float MemCritStart = 0.88;
      static const float MemCritEnd = 0.96;
      static const float3 MemNormalColor = float3(0.22, 0.72, 1.00);
      static const float MemBusPulseFreq = 3.0;
      static const float MemBusPulseSpeed = 3.8;
      static const float MemBusPulseBase = 0.74;
      static const float MemBusPulseIdleAmp = 0.08;
      static const float MemBusPulseActAmp = 0.34;
      static const float MemBusBurstGain = 0.58;
      static const float MemFillGain = 0.86;
      static const float MemMeniscusSharpness = 26.0;
      static const float MemMeniscusGain = 0.75;
      static const float MemUnlitEdgeGain = 0.06;

      static const float3 SsdChassisAlbedo = float3(0.024, 0.032, 0.038);
      static const float SsdChassisMetallic = 0.82;
      static const float SsdChassisRoughness = 0.22;
      static const float SsdBayCount = 12.0;
      static const float SsdBayEdgeLow = 0.14;
      static const float SsdBayEdgeHigh = 0.86;
      static const float SsdFillFeather = 0.025;
      static const float SsdHighFillStart = 0.82;
      static const float SsdHighFillEnd = 0.95;
      static const float3 SsdFillColor = float3(0.14, 0.92, 0.68);
      static const float3 SsdStrobeColor = float3(0.68, 1.00, 0.90);
      static const float SsdStrobeFreq = 14.0;
      static const float SsdStrobeCarrierSpeed = 7.4;
      static const float SsdStrobeSharpness = 5.0;
      static const float SsdFillGain = 0.76;
      static const float SsdStrobeGain = 1.15;
      static const float SsdUnlitEdgeGain = 0.05;

      static const float3 HddChassisAlbedo = float3(0.038, 0.040, 0.044);
      static const float HddChassisMetallic = 0.86;
      static const float HddChassisRoughness = 0.34;
      static const float HddPlatterCount = 10.0;
      static const float HddPlatterEdgeLow = 0.18;
      static const float HddPlatterEdgeHigh = 0.82;
      static const float HddFillFeather = 0.025;
      static const float3 HddFillColor = float3(0.96, 0.66, 0.18);
      static const float3 HddSeekColor = float3(1.00, 0.88, 0.56);
      static const float HddSpinCarrierSpeed = 4.2;
      static const float HddSpinSharpness = 4.5;
      static const float HddPlatterPhaseStep = 1.35;
      static const float HddFillGain = 0.68;
      static const float HddSpinGain = 0.98;
      static const float HddUnlitEdgeGain = 0.04;

      // PBR microfacet and environment constants
      static const float SmithKDivisor = 8.0;
      static const float DirectMinNdotV = 0.002;
      static const float DirectRoughnessFloor = 0.16;
      static const float DirectSpecDenomFactor = 4.0;
      static const float3 DirectSpecMaxClamp = float3(1.6, 1.6, 1.6);
      static const float EnvHorizonExp = 4.5;
      static const float EnvSkyZenithBoost = 1.12;
      static const float EnvSkyHorizonBoost = 1.80;
      static const float EnvSkyGradExp = 2.8;
      static const float EnvCloudMinElev = 0.08;
      static const float EnvCloudElevBias = 0.30;
      static const float EnvCloudUvScale = 0.2875;
      static const float2 EnvCloudDrift = float2(0.001, -0.0005);
      static const float EnvCloudLayer1Weight = 0.68;
      static const float EnvCloudLayer2Weight = 0.34;
      static const float EnvCloudMaskMin = 0.34;
      static const float EnvCloudMaskMax = 0.84;
      static const float EnvCloudHorizonFade = 0.22;
      static const float EnvCloudZenithFade = 0.68;
      static const float EnvCloudHorizonScale = 1.60;
      static const float3 EnvCloudBaseTint = float3(0.042, 0.058, 0.088);
      static const float EnvCloudPrimaryTint = 0.022;
      static const float EnvCloudRoughAtten = 0.65;
      static const float EnvBottleneckAzOffset = 0.55;
      static const float EnvSecondaryAzOffset = 0.52;
      static const float EnvUrbanAzScale = 2.6;
      static const float3 EnvUrbanBaseColor = float3(0.075, 0.088, 0.115);
      static const float EnvUrbanHorizonBoost = 1.05;
      static const float EnvUrbanBottleneckWeight = 0.065;
      static const float EnvUrbanPrimaryWeight = 0.040;
      static const float EnvUrbanSecondaryWeight = 0.032;
      static const float EnvUrbanBandElevCenter = 0.025;
      static const float EnvUrbanBandElevDecay = 8.5;
      static const float3 KeyMoonDir = float3(0.32, 0.72, 0.62);
      static const float EnvMoonSpecSharp = 28.0;
      static const float EnvMoonSpecRough = 3.5;
      static const float3 EnvMoonSpecColor = float3(0.20, 0.28, 0.42);
      static const float EnvGroundMaskHigh = 0.02;
      static const float EnvGroundMaskLow = -0.16;
      static const float EnvGroundZenithScale = 0.42;
      static const float3 EnvGroundGlowColor = float3(0.045, 0.055, 0.075);
      static const float EnvGroundGlowDecay = 3.5;
      static const float EnvSmoothZenithScale = 0.65;
      static const float3 EnvSmoothZenithTint = float3(0.010, 0.014, 0.022);
      static const float EnvSmoothHorizonScale = 1.25;
      static const float3 EnvSmoothHorizonTint = float3(0.024, 0.028, 0.038);
      static const float EnvSmoothHorizWeight = 0.65;
      static const float EnvSmoothUpWeight = 0.35;
      static const float EnvRoughBlendScale = 1.15;
      static const float EnvDiffuseOnlyRoughness = 0.74;
      static const float StructuralNoiseTexScale = 0.055;
      static const float DirectLightMinAtten = 0.02;
      static const float MirrorAmbientScale = 0.35;
      static const float MirrorInteriorScale = 0.82;
      static const float MirrorRoomGridY = 1.65;
      static const float MirrorRoomGridX = 2.5;
      static const float MirrorFogDensity = 0.0042;

      // Interior room raycast, occupancy, and color-temperature constants
      static const uint SaltRoomSeed = 1u;
      static const uint SaltFloorSeed = 2u;
      static const uint SaltSuiteSeed = 3u;
      static const uint SaltRoomDepth = 4u;
      static const uint SaltRoomTemp = 5u;
      static const uint SaltBlindSeed = 6u;
      static const uint SaltRoomBrightness = 7u;
      static const uint SaltArchetype = 11u;
      static const uint SaltBayWidth = 13u;
      static const int SuiteCellStride = 3;
      static const float LobbyMaxHeight = 9.8;
      static const float OccDefault = 0.64;
      static const float OccLobby = 0.22;
      static const float OccStandbyHero = 2.0;
      static const float OccHeroBase = 0.58;
      static const float OccHeroLoadWeight = 0.16;
      static const float OccHeroHotWeight = 0.14;
      static const float OccBgFloorActiveThresh = 0.36;
      static const float OccBgSuiteClusterThresh = 0.40;
      static const float OccBgActive = 0.48;
      static const float OccBgQuiet = 0.88;
      static const float RoomDepthBase = 1.45;
      static const float RoomDepthVar = 0.65;
      static const float RoomUvClampMin = 0.002;
      static const float RoomUvClampMax = 0.998;
      static const float RoomRayXScale = 0.72;
      static const float RoomRayZMax = -0.08;
      static const float3 RoomWarmAlabaster = float3(1.00, 0.88, 0.71);
      static const float3 RoomWarmTungsten = float3(0.98, 0.75, 0.48);
      static const float3 RoomCoolSlateBlue = float3(0.74, 0.84, 0.94);
      static const float3 RoomHeroCoreBlue = float3(0.70, 0.82, 0.94);
      static const float3 RoomSecondaryMint = float3(0.78, 0.89, 0.88);
      static const float3 RoomBottleneckOrange = float3(1.00, 0.70, 0.40);
      static const float3 RoomBottleneckRedBias = float3(0.16, 0.08, 0.05);
      static const float RoomTempTungstenMin = 0.36;
      static const float RoomTempCoolMin = 0.62;
      static const float LobbyWarmBlend = 0.55;
      static const float PrimaryHostBlueBlend = 0.38;
      static const float PrimaryHostHotWarmMix = 0.65;
      static const float PrimaryHostHotBlend = 0.32;
      static const float BottleneckHeatCenter = 0.52;
      static const float BottleneckHeatWidth = 2.5;
      static const float BottleneckHeatBase = 0.38;
      static const float BottleneckHeatBandWeight = 0.32;
      static const float BottleneckHeatHotWeight = 0.22;
      static const float BottleneckCrimsonScale = 0.68;
      static const float BottleneckCrimsonMix = 0.09;
      static const float SecondaryPeerMintBlend = 0.42;
      static const float TertiaryPeerWarmBlend = 0.45;
      static const float StandbyRoomDim = 0.48;
      static const float RoomCornerAoX = 0.28;
      static const float RoomCornerAoY = 0.22;
      static const float RoomDepthAttenRate = 1.15;
      static const float CeilPanelXOuter = 0.86;
      static const float CeilPanelXInner = 0.32;
      static const float CeilPanelDepthFar = 0.95;
      static const float CeilPanelDepthNear = 0.15;
      static const float3 CeilBaseColor = float3(0.14, 0.15, 0.18);
      static const float CeilWashBase = 0.62;
      static const float CeilPanelBoost = 1.35;
      static const float FloorPoolExp = 1.5;
      static const float FloorPoolDepthFade = 0.55;
      static const float FloorWashBase = 0.14;
      static const float FloorPoolBoost = 0.24;
      static const float WallDownwashLow = 0.30;
      static const float WallDownwashHigh = 0.98;
      static const float WallDownwashYMin = -0.95;
      static const float WallDownwashYMax = 0.88;
      static const float BackWallColStrength = 0.14;
      static const float BackWallColStart = 0.86;
      static const float BackWallColEnd = 0.96;
      static const float3 BackWallTint = float3(0.52, 0.50, 0.48);
      static const float SideWallDownwashLow = 0.28;
      static const float SideWallDownwashHigh = 0.92;
      static const float3 SideWallTint = float3(0.42, 0.41, 0.43);
      static const float DetailFadeCutoff = 0.02;
      static const float MidPartitionDepthFrac = 0.48;
      static const float RackFreqX = 1.5;
      static const float RackEdgeLow = 0.14;
      static const float RackEdgeHigh = 0.26;
      static const float RackTopLow = 0.76;
      static const float RackTopHigh = 0.64;
      static const float RackStatusBarY = 0.42;
      static const float RackStatusBarSharpness = 14.0;
      static const float3 RackCabinetBase = float3(0.035, 0.042, 0.054);
      static const float RackStatusBarGain = 0.45;
      static const float RackSilhouetteOpacity = 0.52;
      static const float DeskTopY = -0.28;
      static const float DeskBotY = -0.44;
      static const float DeskEdgeOuter = 0.84;
      static const float DeskEdgeInner = 0.66;
      static const float PillarStartX = 0.66;
      static const float PillarEndX = 0.80;
      static const float PillarSeedThresh = 0.50;
      static const float OfficeSilhouetteDarken = 0.58;
      static const float BlindSeedThresh = 0.62;
      static const float BlindDropBase = 0.28;
      static const float BlindDropHashMul = 5.7;
      static const float BlindDropVar = 0.36;
      static const float BlindDefaultDrop = 0.06;
      static const float BlindFeather = 0.05;
      static const float BlindShadeAtten = 0.42;
      static const float3 DarkInteriorBase = float3(0.014, 0.020, 0.030);
      static const float DarkInteriorDepthMin = 0.58;
      static const float DarkInteriorDepthSpan = 0.42;
      static const float RoomBrightnessBase = 0.78;
      static const float RoomBrightnessVar = 0.42;
      static const float LobbyBrightnessBoost = 1.24;
      static const float BottleneckPulseAmp = 0.08;
      static const float BottleneckPulseSpeed = 2.6;
      static const float BottleneckPulseHeightFreq = 0.10;
      static const float BottleneckPulseSpikeBoost = 0.18;
      static const float AvgLitLuminanceScale = 0.46;

      // Material, curtain-wall facade, lighting, and fog constants
      static const float3 DefaultAlbedoDark = float3(0.048, 0.056, 0.068);
      static const float3 DefaultAlbedoLight = float3(0.074, 0.082, 0.094);
      static const float DefaultMetallic = 0.62;
      static const float DefaultRoughness = 0.36;
      static const float3 DielectricBaseF0 = float3(0.04, 0.04, 0.04);
      static const float3 GlassDielectricF0 = float3(0.068, 0.074, 0.084);

      static const float ViaductSeamScale = 0.16;
      static const float ViaductSeamMinFw = 0.008;
      static const float ViaductSeamFadeStart = 0.14;
      static const float ViaductSeamFadeEnd = 0.48;
      static const float ViaductSeamWidthMul = 1.5;
      static const float ViaductSeamWidthBias = 0.012;
      static const float3 ViaductRailAlbedo = float3(0.032, 0.039, 0.050);
      static const float ViaductRailSeamDarken = 0.22;
      static const float ViaductRailMetallic = 0.92;
      static const float ViaductRailRoughness = 0.22;
      static const float ViaductGlintUvY = 0.84;
      static const float ViaductGlintSharpness = 28.0;
      static const float3 ViaductGlintHighlight = float3(0.76, 0.88, 1.0);
      static const float ViaductGlintMix = 0.55;
      static const float ViaductGlintGain = 0.09;
      static const float3 ViaductSpineAlbedo = float3(0.016, 0.021, 0.029);
      static const float ViaductSpineSeamDarken = 0.28;
      static const float ViaductSpineMetallic = 0.86;
      static const float ViaductSpineRoughness = 0.28;
      static const float ViaductUndersideNormalY = -0.25;
      static const float ViaductUndersideAo = 0.45;
      static const float ViaductTopAo = 0.88;

      static const float LouverHeightFreq = 4.5;
      static const float LouverFadeStart = 0.18;
      static const float LouverFadeEnd = 0.65;
      static const float3 LouverAlbedo = float3(0.026, 0.031, 0.039);
      static const float LouverMetallic = 0.72;
      static const float LouverRoughness = 0.42;
      static const float LouverAoBase = 0.64;
      static const float LouverAoSpan = 0.36;
      static const float LouverNormalPerturb = 0.16;

      static const float3 OfflineLatticeAlbedo = float3(0.050, 0.058, 0.068);
      static const float OfflineLatticeMetallic = 0.86;
      static const float OfflineLatticeRoughness = 0.34;

      static const float StructuralToneBase = 0.92;
      static const float StructuralToneAmp = 0.14;
      static const float StructuralNoiseFreq = 0.22;
      static const float3 RoofConcreteAlbedo = float3(0.026, 0.030, 0.037);
      static const float RoofConcreteMetallic = 0.06;
      static const float RoofRoughMin = 0.42;
      static const float RoofRoughMax = 0.82;
      static const float RoofRoughToneLow = 0.30;
      static const float RoofRoughToneHigh = 0.75;
      static const float StoneArchetypeMin = 0.48;
      static const float StoneArchetypeMax = 0.78;
      static const float3 StoneFrameAlbedo = float3(0.048, 0.052, 0.060);
      static const float MetalFrameBoost = 1.45;
      static const float3 MetalFrameBias = float3(0.024, 0.030, 0.040);
      static const float StoneMetallic = 0.10;
      static const float MetalFrameMetallic = 0.78;
      static const float StoneRoughness = 0.74;
      static const float MetalFrameRoughness = 0.34;

      static const float HeroFloorHeight = 1.65;
      static const float BgFloorHeightMin = 1.55;
      static const float BgFloorHeightMax = 1.85;
      static const float HeroBayWidth = 1.25;
      static const float BgBayWidthMin = 1.08;
      static const float BgBayWidthMax = 1.48;
      static const float2 GridMinFwidth = float2(0.002, 0.002);
      static const float MullionFadeStart = 0.28;
      static const float MullionFadeEnd = 0.72;
      static const float DetailFadeStart = 0.14;
      static const float DetailFadeEnd = 0.58;
      static const float ArchetypeSleekMax = 0.42;
      static const float ArchetypeClassicMax = 0.75;
      static const float MullionWidthSleek = 0.080;
      static const float MullionWidthClassic = 0.135;
      static const float MullionWidthModern = 0.095;
      static const float SpandrelBotLobby = 0.06;
      static const float SpandrelBotSleek = 0.22;
      static const float SpandrelBotStandard = 0.28;
      static const float SpandrelTopSleek = 0.90;
      static const float SpandrelTopStandard = 0.88;
      static const float MullionAaScale = 1.35;
      static const float MullionAaMin = 0.018;
      static const float FacadeBaseFadeLow = 5.35;
      static const float FacadeBaseFadeHigh = 5.65;
      static const float FacadeTopFadeOuter = 0.55;
      static const float FacadeTopFadeInner = 0.85;
      static const float PaneDivisorFloor = 0.1;
      static const float GlassPillowX = 0.014;
      static const float GlassPillowY = 0.012;
      static const float StonePierArchetypeMax = 0.72;
      static const float FacadeMetalBoost = 1.30;
      static const float3 FacadeMetalBias = float3(0.018, 0.023, 0.032);
      static const float3 SmokedGlassAlbedo = float3(0.005, 0.009, 0.015);
      static const float SmokedGlassMetallic = 0.04;
      static const float FacadeStoneRough = 0.72;
      static const float SmokedGlassRough = 0.068;
      static const float SubpixelRoughLift = 0.18;
      static const float FacadeRoughMax = 0.85;
      static const float GlassMaskEpsilon = 0.01;

      static const float3 CoveBezelAlbedo = float3(0.045, 0.054, 0.066);
      static const float CoveBezelMetallic = 0.88;
      static const float CoveBezelRoughness = 0.24;
      static const float CoveSoftBase = 0.55;
      static const float CoveSoftSpan = 0.45;
      static const float CoveSoftExp = 0.6;
      static const float CoveStandbyGain = 0.0;
      static const float CovePrimaryPulseBase = 0.92;
      static const float CovePrimaryPulseAmp = 0.08;
      static const float CovePrimaryPulseSpeed = 1.8;
      static const float CovePrimaryPulseYFreq = 0.08;
      static const float3 CovePrimaryHighlight = float3(0.75, 0.92, 1.0);
      static const float CovePrimaryMix = 0.45;
      static const float CovePrimaryGain = 0.11;
      static const float CoveBottleneckPulseBase = 0.92;
      static const float CoveBottleneckPulseAmp = 0.12;
      static const float CoveBottleneckPulseSpeed = 2.8;
      static const float CoveBottleneckPulseYFreq = 0.10;
      static const float CoveBottleneckSpikeBoost = 0.22;
      static const float3 CoveBottleneckAccent = float3(1.0, 0.42, 0.16);
      static const float CoveBottleneckMix = 0.35;
      static const float CoveBottleneckGain = 0.14;
      static const float CoveSecondaryGain = 0.11;
      static const float CoveTertiaryMix = 0.30;
      static const float CoveTertiaryGain = 0.11;

      static const float3 MastAlbedo = float3(0.032, 0.038, 0.046);
      static const float MastMetallic = 0.88;
      static const float MastRoughness = 0.30;
      static const float MastTipExtraHeight = 14.0;
      static const float MastTipSmoothStart = 0.94;
      static const float MastBeaconPulseSpeed = 2.2;
      static const float MastBeaconPhaseMul = 1.7;
      static const float3 MastBeaconColor = float3(1.0, 0.14, 0.06);
      static const float MastBeaconGain = 1.35;

      static const float CanyonAoMin = 0.32;
      static const float CanyonAoHeight = 24.0;
      static const float MinNdotV = 0.001;
      static const float EnvSpecRoughAtten = 0.76;
      static const float EnvSpecOpaqueGain = 0.78;
      static const float EnvSpecGlassGain = 1.78;
      static const float EnvDiffRoughness = 0.94;
      static const float EnvDiffWeight = 0.65;
      static const float3 RimLightDir = float3(-0.62, 0.38, -0.58);
      static const float3 KeyLightRadiance = float3(0.44, 0.54, 0.74) * 1.05;
      static const float3 RimLightRadiance = float3(0.14, 0.22, 0.34) * 0.72;
      static const float BounceDecay = 0.038;
      static const float3 BounceLightColor = float3(0.16, 0.15, 0.18);

      static const float ViaductSpillScale = 0.20;
      static const float BuildingSpillScale = 0.32;
      static const float PrimaryHostLightFalloff = 0.00120;
      static const float PrimaryHostLightGain = 0.16;
      static const float BottleneckPeerLightFalloff = 0.00125;
      static const float BottleneckPeerPulseAmp = 0.05;
      static const float BottleneckPeerPulseSpeed = 2.8;
      static const float BottleneckPeerSpikeBoost = 0.14;
      static const float BottleneckPeerLightGain = 0.14;
      static const float SecondaryPeerLightFalloff = 0.00125;
      static const float SecondaryPeerLightGain = 0.14;

      static const float3 GlassInteriorTint = float3(0.84, 0.86, 0.90);
      static const float NightInteriorDim = 0.16;
      static const float NightEmissiveDim = 0.15;
      static const float WaterLevelY = 2.2;
      static const float DoubleWaterLevelY = 4.4;
      static const float SplashBaseRise = 0.45;
      static const float SplashLoadRise = 1.65;
      static const float SplashWetMargin = 3.10;
      static const float2 SplashWave0Dir = float2(0.80, -0.60);
      static const float2 SplashWave1Dir = float2(0.52, -0.85);
      static const float SplashWave0K = 0.1013417;
      static const float SplashWave1K = 0.1653470;
      static const float SplashWave0PhaseSpeed = 9.8390;
      static const float SplashWave1PhaseSpeed = 7.7026;
      static const float SplashWindwardBase = 0.34;
      static const float SplashWindwardGain = 0.66;
      static const float SplashNoiseUvScale = 0.34;
      static const float SplashNoiseRiseSpeed = 0.28;
      static const float SplashWetAlbedoScale = 0.48;
      static const float SplashWetRoughness = 0.09;
      static const float3 SplashFoamColor = float3(0.56, 0.64, 0.72);
      static const float SplashFoamGain = 0.64;
      static const float SplashFoamFogPunch = 0.40;
      static const float DistFogDensity = 0.0024;
      static const float DistFogExp = 1.68;
      static const float GroundFogCeilingMin = 12.0;
      static const float GroundFogCeilingMax = 26.0;
      static const float GroundFogScaleDivisor = 0.52;
      static const float GroundFogWindCarrier = 0.0086;
      static const float GroundFogNoiseScaleA = 0.0072;
      static const float GroundFogNoiseScaleB = 0.0155;
      static const float GroundFogNoiseWeightA = 0.64;
      static const float GroundFogNoiseWeightB = 0.36;
      static const float GroundFogBaseOpacity = 0.46;
      static const float GroundFogTurbOpacity = 0.34;
      static const float GroundFogDistBase = 0.20;
      static const float GroundFogDistGain = 0.80;
      static const float GroundFogDistDensity = 0.0082;
      static const float FogMaxAmt = 0.95;
      static const float FogBaseBoost = 1.08;
      static const float FogHorizonLiftMix = 0.30;
      static const float3 GroundMistScatterTint = float3(0.068, 0.092, 0.125);
      static const float GroundMistScatterMix = 0.56;
      static const float FogBottleneckGain = 0.010;
      static const float FogBottleneckDecay = 0.032;
      static const float FogBottleneckSpikeBoost = 0.20;
      static const float FogPrimaryGain = 0.010;
      static const float FogPrimaryDecay = 0.030;
      static const float FogSecondaryGain = 0.008;
      static const float FogSecondaryDecay = 0.032;
      static const float NightFogDim = 0.24;
      static const float BuildingHdrMaxClamp = 2.2;

      cbuffer BuildingConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;      // xyz = camPos, w = time
         float4 uParams;          // x = mirrorY, y = spike, z = night, w = fleetLoad
         float4 uSkyZenith;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uMetalBase;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uHeroLoads0;      // x=PrimaryHost, y=BottleneckPeer, z=SecondaryPeer, w=TertiaryPeer
         float4 uHeroLoads1;      // x=OfflineLattice, y=hotPrimaryHost, z=hotBottleneckPeer, w=hotSecondaryPeer
         float4 uHeroBottleneckB; // x=hotTertiaryPeer, y=hotOfflineLattice, z=unused, w=unused
         float4 uOceanClocks;     // x=waveClock, y=surfClock, z=fogClock, w=time
         float4 uAccentLightPrimary;   // xyz=primary host light pos, w=intensity
         float4 uAccentLightAlert;     // xyz=hottest/bottlenecked tower light pos, w=intensity
         float4 uAccentLightSecondary; // xyz=highest-load secondary peer light pos, w=intensity
         float4 uHeroTelemetryA[16]; // x=cpuLoad, y=gpuLoad (<0 if no GPU), z=ramLoad, w=ramActivity
         float4 uHeroTelemetryB[16]; // x=netRxActivity, y=netTxActivity, z=isStandby (>0.5), w=smoothedHot
         float4 uHeroTelemetryC[16]; // x=ssdUsed, y=ssdActivity, z=hddUsed, w=hddActivity
         float4 uSatLifecycleA[8];  // x=sinkOffsetY, y=heightScale, z=tiltX, w=tiltZ
         float4 uSatLifecycleB[8];  // x=powerLevel, y=decayFactor, z=surgeWake, w=baseHeight
         float4 uSatAnchor[8];      // x=anchorX, y=anchorZ, z=linkOpacity, w=reserved
      };

      Texture2D uNoiseTex : register(t0);
      SamplerState uLinearWrap : register(s0);

      struct PSIn
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float3 Norm     : TEXCOORD1;
         float2 Uv       : TEXCOORD2;
         nointerpolation float4 Meta : TEXCOORD3;
         float LocalY    : TEXCOORD4;
      };

      // Applies a 32-bit integer avalanche mix for artifact-free procedural seeding.
      // Inputs: x - unsigned 32-bit seed integer.
      // Output: well-mixed unsigned 32-bit hash value.
      uint HashUint(uint x)
      {
         x = (x ^ HashXorSeed) ^ (x >> HashShift16);
         x *= HashMul9;
         x = x ^ (x >> HashShift4);
         x *= HashMulPrime;
         x = x ^ (x >> HashShift15);
         return x;
      }

      // Produces a deterministic [0, 1) float hash from room/building integer indices and a salt.
      // Inputs: a, b - signed cell coordinates; c - building ID; salt - feature channel salt.
      // Output: uniform pseudo-random float in [0, 1).
      float HashInt(int a, int b, uint c, uint salt)
      {
         uint h = HashUint((uint)(a + HashCoordBias) * HashPrimeA
            ^ HashUint((uint)(b + HashCoordBias) * HashPrimeB)
            ^ HashUint(c * HashPrimeC + salt * HashPrimeSalt));
         return (float)(h & HashMantissaMask) * HashInvScale;
      }

      // Normalizes a 3D vector while guarding against zero-length NaN propagation.
      // Inputs: v - vector to normalize; fallback - unit fallback when v is degenerate.
      // Output: unit-length direction vector.
      float3 SafeNormalize(float3 v, float3 fallback)
      {
         float lenSq = dot(v, v);
         return lenSq > SafeLenSqEpsilon ? v * rsqrt(lenSq) : fallback;
      }

      // Clamps an HDR RGB color into [0, maxVal] and replaces NaN/Inf samples with black.
      // Inputs: c - linear HDR RGB value; maxVal - upper radiance clamp.
      // Output: finite clamped RGB radiance.
      float3 SanitizeHdr(float3 c, float maxVal)
      {
         if(any(isnan(c)) || any(isinf(c)))
         {
            return float3(0.0, 0.0, 0.0);
         }
         return min(max(c, float3(0.0, 0.0, 0.0)), float3(maxVal, maxVal, maxVal));
      }

      // Computes a lightweight 2D-to-1D float hash for continuous value noise.
      // Inputs: p - 2D grid coordinates.
      // Output: scalar pseudo-random value in [0, 1).
      float Hash12(float2 p)
      {
         float3 p3 = frac(float3(p.xyx) * FloatHashScale);
         p3 += dot(p3, p3.yzx + FloatHashBias2D);
         return frac((p3.x + p3.y) * p3.z);
      }

      // Computes a lightweight 3D-to-1D float hash.
      // Inputs: p3 - 3D coordinates.
      // Output: scalar pseudo-random value in [0, 1).
      float Hash13(float3 p3)
      {
         p3 = frac(p3 * FloatHashScale);
         p3 += dot(p3, p3.zyx + FloatHashBias3D);
         return frac((p3.x + p3.y) * p3.z);
      }

      // Evaluates smooth 2D value noise for architectural tone and cloud variation.
      // Inputs: p - continuous 2D noise coordinates.
      // Output: interpolated noise value in [0, 1].
      float Noise2D(float2 p)
      {
         float2 i = floor(p);
         float2 f = frac(p);
         f = f * f * (SmoothstepCubicA - SmoothstepCubicB * f);
         return lerp(
            lerp(Hash12(i), Hash12(i + float2(1.0, 0.0)), f.x),
            lerp(Hash12(i + float2(0.0, 1.0)), Hash12(i + float2(1.0, 1.0)), f.x),
            f.y);
      }

      // Resolves the live compute load factor for a hero tower's architectural role band.
      // Inputs: role - encoded hero slot band (Primary Host, Bottleneck Peer, Secondary Peer, Tertiary Peer, Offline Lattice).
      // Output: normalized [0, 1] compute load factor.
      float GetHeroLoad(float role)
      {
         if(role < RolePrimaryHost) return uHeroLoads0.x;
         if(role < RoleBottleneckPeer) return uHeroLoads0.y;
         if(role < RoleSecondaryPeer) return uHeroLoads0.z;
         if(role < RoleTertiaryPeer) return uHeroLoads0.w;
         return uHeroLoads1.x;
      }

      // Resolves the temporally smoothed thermal bottleneck intensity for a hero tower's role band.
      // Inputs: role - encoded hero slot band.
      // Output: normalized [0, 1] thermal envelope intensity.
      float GetHeroBottleneck(float role)
      {
         if(role < RolePrimaryHost) return uHeroLoads1.y;
         if(role < RoleBottleneckPeer) return uHeroLoads1.z;
         if(role < RoleSecondaryPeer) return uHeroLoads1.w;
         if(role < RoleTertiaryPeer) return uHeroBottleneckB.x;
         return uHeroBottleneckB.y;
      }

      // Maps a fleet citadel building ID (1..8) to its zero-based telemetry array index, or -1 for non-fleet structures.
      // Inputs: bldIdU - unsigned building identifier from vertex metadata.
      // Output: slot index in [0..7], or -1 if out of range.
      int GetHeroSlotIndex(uint bldIdU)
      {
         return (bldIdU >= 1u && bldIdU <= MaxHeroTelemetrySlotsU) ? (int)(bldIdU - 1u) : -1;
      }

      // Computes the exact window occupancy threshold (rooms with roomSeed >= threshold are lit) proportional to live CPU/GPU load
      // using suite-clustered office lighting and strictly pitch-black unlit facades on no-telemetry standby machines.
      // Inputs: role, wy, towerH, heroHot, telA, isLobby, isStandbyHero, floorSeed, suiteSeed - tower and cell state.
      // Output: occupancy threshold in [0, 2] where >= 1.5 guarantees zero lit windows.
      float ComputeOccupancyThreshold(
         float role,
         float wy,
         float towerH,
         float heroHot,
         float4 telA,
         bool isLobby,
         bool isStandbyHero,
         float floorSeed,
         float suiteSeed)
      {
         if(isStandbyHero)
         {
            return OccStandbyHero;
         }

         if(isLobby)
         {
            return OccLobby;
         }

         if(role > RoleBackgroundThreshold)
         {
            float hNorm = saturate(wy / max(towerH, 1.0));
            bool isGpuZone = (telA.y >= 0.0) && (hNorm >= GpuZoneSplitNorm);
            float zoneLoad = isGpuZone ? saturate(telA.y) : saturate(telA.x);
            float baseLit = clamp(OccHeroMinLit + zoneLoad * OccHeroLoadRange + heroHot * OccHeroHotBonus, OccHeroMinLit, OccHeroMaxLit);
            float suiteBias = (suiteSeed - HalfScale) * 0.34 + (floorSeed - HalfScale) * 0.22;
            float clusteredLit = clamp(baseLit + suiteBias, 0.04, 0.86);
            return 1.0 - clusteredLit;
         }

         float floorActive = step(OccBgFloorActiveThresh, floorSeed);
         float suiteCluster = step(OccBgSuiteClusterThresh, suiteSeed);
         return (floorActive * suiteCluster > HalfScale) ? OccBgActive : OccBgQuiet;
      }

      // Evaluates the Trowbridge-Reitz GGX normal distribution function.
      // Inputs: NdotH - cosine between normal and half vector; roughness - perceptual surface roughness.
      // Output: microfacet distribution density.
      float DistributionGGX(float NdotH, float roughness)
      {
         float a = roughness * roughness;
         float a2 = a * a;
         float denom = (NdotH * NdotH) * (a2 - 1.0) + 1.0;
         return a2 / max(PI * denom * denom, SafeDivEpsilon);
      }

      // Evaluates the Schlick-GGX single-direction geometric masking term.
      // Inputs: NdotV - view or light cosine; roughness - perceptual surface roughness.
      // Output: geometric attenuation factor in [0, 1].
      float GeometrySchlickGGX(float NdotV, float roughness)
      {
         float r = roughness + 1.0;
         float k = (r * r) / SmithKDivisor;
         return NdotV / max(NdotV * (1.0 - k) + k, SafeDivEpsilon);
      }

      // Combines view and light Schlick-GGX terms via Smith's separable shadowing-masking model.
      // Inputs: NdotV - view cosine; NdotL - light cosine; roughness - perceptual surface roughness.
      // Output: combined geometric shadowing-masking term.
      float GeometrySmith(float NdotV, float NdotL, float roughness)
      {
         return GeometrySchlickGGX(NdotV, roughness) * GeometrySchlickGGX(NdotL, roughness);
      }

      // Approximates Fresnel reflectance using Schlick's quintic curve.
      // Inputs: cosTheta - half-angle cosine; F0 - normal-incidence reflectance.
      // Output: RGB Fresnel reflectance factor.
      float3 FresnelSchlick(float cosTheta, float3 F0)
      {
         float t = saturate(1.0 - cosTheta);
         float t2 = t * t;
         return F0 + (1.0 - F0) * (t2 * t2 * t);
      }

      // Approximates roughness-attenuated Fresnel reflectance for indirect environment lighting.
      // Inputs: cosTheta - view cosine; F0 - normal-incidence reflectance; roughness - surface roughness.
      // Output: RGB environment Fresnel factor.
      float3 FresnelSchlickRoughness(float cosTheta, float3 F0, float roughness)
      {
         float t = saturate(1.0 - cosTheta);
         float t2 = t * t;
         float3 maxF = max(float3(1.0 - roughness, 1.0 - roughness, 1.0 - roughness), F0);
         return F0 + (maxF - F0) * (t2 * t2 * t);
      }

      // Computes Cook-Torrance direct PBR specular + Lambertian diffuse contribution with firefly clamping.
      // Inputs: N, V, L - unit surface normal, view, and light vectors; radiance - incident light; albedo, metallic, roughness, F0 - material params.
      // Output: direct outgoing RGB radiance.
      float3 EvalPbrDirect(float3 N, float3 V, float3 L, float3 radiance, float3 albedo, float metallic, float roughness, float3 F0)
      {
         float NdotL = max(dot(N, L), 0.0);
         if(NdotL <= DirectLightEpsilon)
         {
            return float3(0.0, 0.0, 0.0);
         }

         float3 H = SafeNormalize(V + L, N);
         float NdotV = max(dot(N, V), DirectMinNdotV);
         float NdotH = max(dot(N, H), 0.0);
         float HdotV = max(dot(H, V), 0.0);

         // Enforce physically bounded direct-light roughness floor so smooth glass never creates GGX fireflies
         float effRough = max(roughness, DirectRoughnessFloor);
         float D = DistributionGGX(NdotH, effRough);
         float G = GeometrySmith(NdotV, NdotL, effRough);
         float3 F = FresnelSchlick(HdotV, F0);

         float3 spec = min((D * G * F) / max(DirectSpecDenomFactor * NdotV * NdotL, DirectLightEpsilon), DirectSpecMaxClamp);
         float3 kD = (1.0 - F) * (1.0 - metallic);
         return (kD * albedo / PI + spec) * radiance * NdotL;
      }

      // Evaluates the low-frequency hemispherical diffuse nocturnal environment lighting without cloud or specular evaluation.
      // Inputs: dir - unit surface normal or reflection direction.
      // Output: smooth linear RGB environment irradiance.
      float3 SampleNightEnvDiffuse(float3 dir)
      {
         float elev = dir.y;
         float upMask = saturate(elev);
         float horiz = pow(max(1.0 - abs(elev), SafeDivEpsilon), EnvHorizonExp);
         return lerp(
            uSkyZenith.rgb * EnvSmoothZenithScale + EnvSmoothZenithTint,
            uSkyHorizon.rgb * EnvSmoothHorizonScale + EnvSmoothHorizonTint,
            horiz * EnvSmoothHorizWeight + upMask * EnvSmoothUpWeight);
      }

      // Evaluates a pre-baked-noise roughness-prefiltered nocturnal overcast sky and wet-ground environment reflection.
      // Inputs: R - reflection or normal direction; roughness - perceptual roughness; time - elapsed animation seconds.
      // Output: filtered RGB environment radiance.
      float3 SampleNightEnv(float3 R, float roughness, float time)
      {
         float3 smoothEnv = SampleNightEnvDiffuse(R);
         if(roughness >= EnvDiffuseOnlyRoughness)
         {
            return smoothEnv;
         }

         float elev = R.y;
         float upMask = saturate(elev);
         float3 skyCol = lerp(uSkyZenith.rgb * EnvSkyZenithBoost, uSkyHorizon.rgb * EnvSkyHorizonBoost, pow(max(1.0 - upMask, SafeDivEpsilon), EnvSkyGradExp));

         float2 cloudUv = R.xz / (max(elev, EnvCloudMinElev) + EnvCloudElevBias) * EnvCloudUvScale + time * EnvCloudDrift;
         float2 cloudSample = uNoiseTex.Sample(uLinearWrap, cloudUv).rg;
         float cloudVal = smoothstep(EnvCloudMaskMin, EnvCloudMaskMax, cloudSample.r * EnvCloudLayer1Weight + cloudSample.g * EnvCloudLayer2Weight)
            * smoothstep(0.0, EnvCloudHorizonFade, elev)
            * (1.0 - upMask * EnvCloudZenithFade);
         float3 cloudLit = uSkyHorizon.rgb * EnvCloudHorizonScale + EnvCloudBaseTint + uPrimary.rgb * EnvCloudPrimaryTint;
         skyCol += cloudLit * cloudVal * (1.0 - roughness * EnvCloudRoughAtten);

         float az = atan2(R.x, -R.z);
         float bottleneckGlow = exp(-pow((az + EnvBottleneckAzOffset) * EnvUrbanAzScale, 2.0));
         float secondaryGlow = exp(-pow((az - EnvSecondaryAzOffset) * EnvUrbanAzScale, 2.0));
         float3 urbanBand = (EnvUrbanBaseColor + uSkyHorizon.rgb * EnvUrbanHorizonBoost
            + uCrimson.rgb * (EnvUrbanBottleneckWeight * bottleneckGlow)
            + uPrimary.rgb * EnvUrbanPrimaryWeight
            + uSecondary.rgb * (EnvUrbanSecondaryWeight * secondaryGlow)) * exp(-abs(elev - EnvUrbanBandElevCenter) * EnvUrbanBandElevDecay);
         skyCol += urbanBand;

         float3 moonDir = normalize(KeyMoonDir);
         float moonSpec = pow(max(dot(R, moonDir), SafeDivEpsilon), lerp(EnvMoonSpecSharp, EnvMoonSpecRough, roughness));
         skyCol += EnvMoonSpecColor * moonSpec * (1.0 - roughness * EnvCloudRoughAtten);

         float groundMask = smoothstep(EnvGroundMaskHigh, EnvGroundMaskLow, elev);
         float3 groundRefl = uSkyZenith.rgb * EnvGroundZenithScale + EnvGroundGlowColor * exp(elev * EnvGroundGlowDecay);

         float3 sharpEnv = lerp(skyCol, groundRefl, groundMask);
         return lerp(sharpEnv, smoothEnv, saturate(roughness * EnvRoughBlendScale));
      }

      // Resolves the architectural interior color temperature for a lit room cell based on hero role and thermal state.
      // Inputs: roomCell, bldIdU, role, wy, towerH, heroHot, isLobby, isStandbyHero - room and tower metadata.
      // Output: linear RGB interior lighting tint.
      float3 ResolveRoomLightColor(
         int2 roomCell,
         uint bldIdU,
         float role,
         float wy,
         float towerH,
         float heroHot,
         bool isLobby,
         bool isStandbyHero)
      {
         float tempRnd = HashInt(roomCell.x, roomCell.y, bldIdU, SaltRoomTemp);
         float3 roomLightCol = RoomWarmAlabaster;
         if(tempRnd > RoomTempTungstenMin && tempRnd <= RoomTempCoolMin)
         {
            roomLightCol = RoomWarmTungsten;
         }
         else if(tempRnd > RoomTempCoolMin)
         {
            roomLightCol = RoomCoolSlateBlue;
         }

         if(isLobby)
         {
            return lerp(RoomWarmTungsten, RoomWarmAlabaster, LobbyWarmBlend);
         }

         if(role > RoleBackgroundThreshold && !isStandbyHero)
         {
            if(role < RolePrimaryHost)
            {
               roomLightCol = lerp(RoomCoolSlateBlue, RoomHeroCoreBlue, PrimaryHostBlueBlend);
               return lerp(roomLightCol, lerp(uCrimson.rgb, RoomWarmTungsten, PrimaryHostHotWarmMix), heroHot * PrimaryHostHotBlend);
            }

            if(role < RoleBottleneckPeer || heroHot > HotActiveThreshold)
            {
               float hNorm = saturate(wy / max(towerH, 1.0));
               float heatBand = exp(-pow((hNorm - BottleneckHeatCenter) * BottleneckHeatWidth, 2.0));
               float3 warmCompute = lerp(RoomWarmAlabaster, RoomBottleneckOrange, saturate(BottleneckHeatBase + heatBand * BottleneckHeatBandWeight + heroHot * BottleneckHeatHotWeight));
               return lerp(warmCompute, uCrimson.rgb * BottleneckCrimsonScale + RoomBottleneckRedBias, heroHot * BottleneckCrimsonMix);
            }

            if(role < RoleSecondaryPeer)
            {
               return lerp(RoomCoolSlateBlue, RoomSecondaryMint, SecondaryPeerMintBlend);
            }

            return lerp(RoomWarmAlabaster, RoomWarmTungsten, TertiaryPeerWarmBlend);
         }

         return isStandbyHero ? (RoomCoolSlateBlue * StandbyRoomDim) : roomLightCol;
      }

      // Raycasts into a 3D parallax-mapped architectural room cavity behind lit curtain-wall glass panes, with fast exits for unlit and distant rooms.
      // Inputs: uvRoom, uvPane - room/pane UVs; roomCell, bldIdU - integer room/building IDs; role, wy, towerH, heroLoad, heroHot, telA - tower telemetry; I, T, B, Ngeo - view ray and tangent frame; detailFade, time, spike - LOD and animation state.
      // Output: linear RGB interior radiance transmitted toward the glass pane.
      float3 EvaluateInteriorRoom(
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
         float spike)
      {
         if(isStandbyHero || isMechFloor)
         {
            return DarkInteriorBase;
         }

         float roomSeed = HashInt(roomCell.x, roomCell.y, bldIdU, SaltRoomSeed);
         float floorSeed = HashInt(0, roomCell.y, bldIdU, SaltFloorSeed);
         float suiteSeed = HashInt(roomCell.x / SuiteCellStride, roomCell.y, bldIdU, SaltSuiteSeed);

         bool isLobby = wy < LobbyMaxHeight;
         float hNorm = saturate(wy / max(towerH, 1.0));

         // Satellite pavilion organic emergence wave (bottom-to-top) and Stage 1/2 clustered power-down + rare solitary flicker
         if(satPower < 0.999 || satDecay > 0.001)
         {
            float emergeGate = smoothstep(hNorm - 0.14, hNorm + 0.16, satPower * 1.15);
            float effectivePower = satPower * emergeGate;
            if(satDecay > 0.25 && satPower < 0.15)
            {
               if(roomSeed > SatFlickerRoomThresh)
               {
                  float flk = 0.20 + 0.80 * step(0.32, frac(sin(floor(time * 7.2 + roomSeed * 43.0)) * 43758.5453));
                  return lerp(DarkInteriorBase, SatFlickerColor * (0.28 * flk), 1.0 - satDecay * 0.55);
               }
               return DarkInteriorBase;
            }
            if(roomSeed < (1.0 - effectivePower * 0.72) || effectivePower < 0.02)
            {
               return DarkInteriorBase;
            }
         }

         bool isGpuZone = (role > RoleBackgroundThreshold) && !isLobby && !isStandbyHero && (telA.y >= 0.0) && (hNorm >= GpuZoneSplitNorm);
         float zoneLoad = (role > RoleBackgroundThreshold && !isStandbyHero)
            ? (isGpuZone ? saturate(telA.y) : saturate(telA.x))
            : heroLoad;

         float occThreshold = ComputeOccupancyThreshold(role, wy, towerH, heroHot, telA, isLobby, isStandbyHero, floorSeed, suiteSeed);

         if(roomSeed < occThreshold)
         {
            return DarkInteriorBase;
         }

         float3 roomLightCol = ResolveRoomLightColor(roomCell, bldIdU, role, wy, towerH, heroHot, isLobby, isStandbyHero);
         if(isGpuZone)
         {
            float3 gpuTint = lerp(RoomGpuTensorCyan, RoomGpuTensorViolet, HashInt(roomCell.x, roomCell.y, bldIdU, SaltRoomTemp));
            gpuTint = lerp(gpuTint, uCrimson.rgb, smoothstep(GpuHotColorLow, GpuHotColorHigh, zoneLoad));
            roomLightCol = lerp(roomLightCol, gpuTint, GpuRoomTintMix);
         }

         float activityPhase = HashInt(roomCell.x, roomCell.y, bldIdU, SaltRoomActivity);
         float brightness = RoomBrightnessBase + RoomBrightnessVar * HashInt(roomCell.x, roomCell.y, bldIdU, SaltRoomBrightness);
         if(isLobby)
         {
            brightness *= LobbyBrightnessBoost;
         }
         else if(role > RoleBackgroundThreshold && !isStandbyHero)
         {
            float roomActivityWave = HalfScale + HalfScale * sin(time * RoomActivityBreathCarrierSpeed + activityPhase * TwoPi);
            float gpuSweep = isGpuZone
               ? (HalfScale + HalfScale * sin(time * GpuWaveCarrierSpeed - wy * GpuWaveYFreq + activityPhase * TwoPi))
               : roomActivityWave;
            brightness *= (1.0 + zoneLoad * RoomActivityBreathAmp * lerp(roomActivityWave, gpuSweep, isGpuZone ? 0.70 : 0.0));
            if(role > RolePrimaryHost && role < RoleBottleneckPeer && heroHot > HotActiveThreshold)
            {
               brightness *= (1.0 + BottleneckPulseAmp * sin(time * BottleneckPulseSpeed - wy * BottleneckPulseHeightFreq) + spike * BottleneckPulseSpikeBoost);
            }
         }

         float3 avgLit = roomLightCol * AvgLitLuminanceScale * brightness;
         if(detailFade <= DetailFadeCutoff)
         {
            return avgLit;
         }

         // Raycast into 3D architectural room cavity [-1,1] x [-1,1] x [-roomDepth, 0] with sign-preserving safe divisors
         float roomDepth = RoomDepthBase + HashInt(roomCell.x, roomCell.y, bldIdU, SaltRoomDepth) * RoomDepthVar;
         float2 clampedRoomUv = clamp(uvRoom, RoomUvClampMin, RoomUvClampMax);
         float3 ro = float3(clampedRoomUv.x * DoubleScale - 1.0, clampedRoomUv.y * DoubleScale - 1.0, 0.0);
         float3 rd = float3(dot(I, T), dot(I, B), dot(I, Ngeo));
         rd.x *= RoomRayXScale;
         rd.z = min(rd.z, RoomRayZMax);

         float tBack = -roomDepth / rd.z;
         float safeRdX = rd.x >= 0.0 ? max(rd.x, DirectLightEpsilon) : min(rd.x, -DirectLightEpsilon);
         float safeRdY = rd.y >= 0.0 ? max(rd.y, DirectLightEpsilon) : min(rd.y, -DirectLightEpsilon);
         float tWallX = ((rd.x >= 0.0 ? 1.0 : -1.0) - ro.x) / safeRdX;
         float tWallY = ((rd.y >= 0.0 ? 1.0 : -1.0) - ro.y) / safeRdY;

         float tHit = max(0.0, min(tBack, min(tWallX, tWallY)));
         float3 hitP = clamp(ro + rd * tHit, float3(-1.0, -1.0, -roomDepth), float3(1.0, 1.0, 0.0));
         float depthFrac = saturate(-hitP.z / roomDepth);

         // Smooth, physically plausible interior room shading
         float3 surfaceCol = float3(0.0, 0.0, 0.0);
         float hx2 = hitP.x * hitP.x;
         float hy2 = hitP.y * hitP.y;
         float cornerAO = (1.0 - hx2 * hx2 * RoomCornerAoX) * (1.0 - hy2 * hy2 * RoomCornerAoY);
         float depthAtten = 1.0 / (1.0 + depthFrac * RoomDepthAttenRate);

         if(tWallY <= tBack && tWallY <= tWallX)
         {
            if(hitP.y > 0.0)
            {
               float centerPanel = smoothstep(CeilPanelXOuter, CeilPanelXInner, abs(hitP.x)) * smoothstep(CeilPanelDepthFar, CeilPanelDepthNear, depthFrac);
               float3 ceilBase = CeilBaseColor * depthAtten;
               surfaceCol = ceilBase + roomLightCol * (CeilWashBase + centerPanel * CeilPanelBoost * detailFade) * depthAtten;
            }
            else
            {
               float pool = exp(-hitP.x * hitP.x * FloorPoolExp) * (1.0 - depthFrac * FloorPoolDepthFade);
               surfaceCol = roomLightCol * (FloorWashBase + pool * FloorPoolBoost) * cornerAO;
            }
         }
         else if(tBack <= tWallX)
         {
            float downwash = lerp(WallDownwashLow, WallDownwashHigh, smoothstep(WallDownwashYMin, WallDownwashYMax, hitP.y));
            float subtleColumn = 1.0 - BackWallColStrength * smoothstep(BackWallColStart, BackWallColEnd, abs(hitP.x));
            surfaceCol = roomLightCol * BackWallTint * downwash * subtleColumn * depthAtten * cornerAO;
         }
         else
         {
            float downwash = lerp(SideWallDownwashLow, SideWallDownwashHigh, smoothstep(WallDownwashYMin, WallDownwashYMax, hitP.y));
            surfaceCol = roomLightCol * SideWallTint * downwash * depthAtten * cornerAO;
         }

         // Low-frequency interior server cabinet or office partition silhouette
         float tMid = (-roomDepth * MidPartitionDepthFrac) / rd.z;
         if(tMid > 0.0 && tMid < tHit)
         {
            float3 midP = ro + rd * tMid;
            if(abs(midP.x) < 1.0 && abs(midP.y) < 1.0)
            {
               if(role > RoleBackgroundThreshold && !isLobby)
               {
                  float rackFrac = frac(midP.x * RackFreqX + HalfScale);
                  float rackCabinet = smoothstep(RackEdgeLow, RackEdgeHigh, rackFrac)
                     * smoothstep(1.0 - RackEdgeLow, 1.0 - RackEdgeHigh, rackFrac)
                     * smoothstep(RackTopLow, RackTopHigh, midP.y);
                  float statusBar = exp(-pow((midP.y - RackStatusBarY) * RackStatusBarSharpness, 2.0)) * rackCabinet;
                  float3 barCol = isGpuZone
                     ? lerp(RoomHeroCoreBlue, RoomWarmTungsten, smoothstep(GpuHotColorLow, GpuHotColorHigh, zoneLoad))
                     : ((heroHot > HotActiveThreshold || (role > RolePrimaryHost && role < RoleBottleneckPeer)) ? RoomWarmTungsten : RoomHeroCoreBlue);
                  float3 rackCol = RackCabinetBase + barCol * statusBar * (RackActivityGainBase + zoneLoad * RackActivityGainScale);
                  surfaceCol = lerp(surfaceCol, rackCol, rackCabinet * RackSilhouetteOpacity * detailFade);
               }
               else
               {
                  float deskMask = smoothstep(DeskTopY, DeskBotY, midP.y) * smoothstep(DeskEdgeOuter, DeskEdgeInner, abs(midP.x));
                  float pillarMask = smoothstep(PillarStartX, PillarEndX, abs(midP.x)) * step(PillarSeedThresh, suiteSeed);
                  float occSil = saturate(deskMask + pillarMask);
                  surfaceCol *= (1.0 - occSil * OfficeSilhouetteDarken * detailFade);
               }
            }
         }

         // Soft translucent roller shade at the top of select panes
         float blindSeed = HashInt(roomCell.x, roomCell.y, bldIdU, SaltBlindSeed);
         float blindDrop = (blindSeed > BlindSeedThresh && !isLobby) ? (BlindDropBase + frac(blindSeed * BlindDropHashMul) * BlindDropVar) : BlindDefaultDrop;
         float inBlind = smoothstep(1.0 - blindDrop - BlindFeather, 1.0 - blindDrop + BlindFeather, uvPane.y);
         surfaceCol *= lerp(1.0, BlindShadeAtten, inBlind);

         return lerp(avgLit, surfaceCol * brightness, detailFade);
      }

      // Evaluates photorealistic 3D interior-mapped architectural glass, concrete, steel, and telecom radome materials for hardware annexes.
      // Memory (+X), SSD (-X), and HDD (-Z) wings share the exact same 3D parallax room raycaster, oil-canning glass curvature, and mullions as main towers.
      void ShadeHardwareWing(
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
         inout float3 N,
         out float3 albedo,
         out float metallic,
         out float roughness,
         out float surfaceAO,
         out float3 emissive,
         out float glassMask,
         out float3 glassInterior)
      {
         float v = saturate(uv.y);
         surfaceAO = 1.0;
         emissive = float3(0.0, 0.0, 0.0);
         glassMask = 0.0;
         glassInterior = float3(0.0, 0.0, 0.0);

         if(partType < PartMemoryMin)
         {
            // Rooftop Telecom Radomes & Cellular Panels: weathered matte composite housings + authentic pinpoint aviation & link micro-LEDs
            float netRx = saturate(telB.x);
            float netTx = saturate(telB.y);
            float netPeak = max(netRx, netTx);
            float panelSeam = smoothstep(0.06, 0.14, abs(frac(uv.x * 2.0) - 0.5)) * smoothstep(0.06, 0.14, abs(frac(v * 3.0) - 0.5));
            albedo = float3(0.088, 0.098, 0.112) * (0.90 + 0.10 * panelSeam);
            metallic = 0.10;
            roughness = 0.58;
            surfaceAO = 0.78 + 0.22 * panelSeam;

            if(isStandbyHero)
            {
               return;
            }

            float topTip = smoothstep(0.90, 0.99, v);
            float avPulse = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(time * 2.1 + (float)bldIdU * 1.4), 2.0);
            emissive += float3(1.0, 0.14, 0.06) * topTip * avPulse * 1.25;

            float2 ledPos = float2(0.84, 0.50);
            float2 dLed = float2((frac(uv.x) - ledPos.x) * 3.5, (frac(v * 4.0) - ledPos.y) * 3.5);
            float ledDot = exp(-dot(dLed, dLed) * 28.0) * (1.0 - topTip);
            float txBlink = pow(0.5 + 0.5 * sin(time * 4.6 + v * 12.0), 4.0) * netTx;
            float rxBlink = pow(0.5 + 0.5 * sin(time * 3.7 - v * 12.0 + 1.9), 4.0) * netRx;
            emissive += (float3(0.76, 0.88, 0.98) * (0.04 + txBlink * 0.45) + float3(0.95, 0.97, 1.0) * (rxBlink * 0.38)) * ledDot * (0.30 + 0.70 * netPeak);
            return;
         }

         // Photorealistic face-aligned curtain-wall glazing matching the parent tower's floor grid, mullions, glass oil-canning, and 3D parallax interiors
         bool isHdd = partType > PartHddMin;
         bool isSsd = !isHdd && (partType > PartSsdMin);
         float horizCoord = isHdd ? (uv.x * 16.0) : (abs(Ngeo.x) > HalfScale ? wp.z : wp.x);
         float floorH = isHdd ? 1.75 : HeroFloorHeight;
         float bayW = isHdd ? 1.40 : HeroBayWidth;
         float2 grid = float2(horizCoord / bayW, wy / floorH);
         float2 cell = floor(grid);
         float2 f = frac(grid);
         float2 fw = max(fwidth(grid), GridMinFwidth);
         float maxFw = max(fw.x, fw.y);
         float mullionVis = 1.0 - smoothstep(MullionFadeStart, MullionFadeEnd, maxFw);
         float detailFade = 1.0 - smoothstep(DetailFadeStart, DetailFadeEnd, maxFw);

         float mullionW = isHdd ? 0.085 : MullionWidthModern;
         float spandrelBot = isHdd ? 0.28 : SpandrelBotStandard;
         float spandrelTop = isHdd ? 0.86 : SpandrelTopStandard;
         float aaX = max(fw.x * MullionAaScale, MullionAaMin);
         float aaY = max(fw.y * MullionAaScale, MullionAaMin);
         float gx = smoothstep(mullionW - aaX, mullionW + aaX, f.x) * smoothstep(1.0 - mullionW + aaX, 1.0 - mullionW - aaX, f.x);
         float gy = smoothstep(spandrelBot - aaY, spandrelBot + aaY, f.y) * smoothstep(spandrelTop + aaY, spandrelTop - aaY, f.y);
         float avgGlass = (1.0 - DoubleScale * mullionW) * (spandrelTop - spandrelBot);
         float roofBandFade = smoothstep(0.992, 0.955, v) * smoothstep(0.008, 0.032, v);
         glassMask = lerp(avgGlass, gx * gy, mullionVis) * roofBandFade;

         float2 uvPane = saturate(float2(
            (f.x - mullionW) / max(1.0 - DoubleScale * mullionW, PaneDivisorFloor),
            (f.y - spandrelBot) / max(spandrelTop - spandrelBot, PaneDivisorFloor)));

         uint wingBldId = bldIdU + (uint)round(partType) * 19u;
         if(!isMirrorPass)
         {
            float paneTiltX = (HashInt((int)cell.x, (int)cell.y, wingBldId, SaltPaneTiltX) - HalfScale) * PaneOilCanAmpX;
            float paneTiltY = (HashInt((int)cell.x, (int)cell.y, wingBldId, SaltPaneTiltY) - HalfScale) * PaneOilCanAmpY;
            float pillowX = ((uvPane.x - HalfScale) * GlassPillowX + paneTiltX) * detailFade;
            float pillowY = ((uvPane.y - HalfScale) * GlassPillowY + paneTiltY) * detailFade;
            N = SafeNormalize(Ngeo + T * (pillowX * glassMask) + B * (pillowY * glassMask), Ngeo);
         }

         float3 frameAlbedo = isHdd
            ? StoneFrameAlbedo
            : (isSsd ? (uMetalBase.rgb * 1.18 + float3(0.015, 0.020, 0.028)) : (uMetalBase.rgb * FacadeMetalBoost + FacadeMetalBias));
         float frameMetallic = isHdd ? StoneMetallic : MetalFrameMetallic;
         float frameRoughness = isHdd ? FacadeStoneRough : MetalFrameRoughness;

         albedo = lerp(frameAlbedo, SmokedGlassAlbedo, glassMask);
         metallic = lerp(frameMetallic, SmokedGlassMetallic, glassMask);
         roughness = clamp(lerp(frameRoughness, SmokedGlassRough, glassMask) + (1.0 - mullionVis) * SubpixelRoughLift, SmokedGlassRough, FacadeRoughMax);
         surfaceAO = lerp(0.88, 1.0, glassMask);

         if(glassMask <= GlassMaskEpsilon)
         {
            return;
         }

         if(isStandbyHero)
         {
            glassInterior = DarkInteriorBase;
            return;
         }

         float fillLevel = isHdd ? saturate(telC.z) : (isSsd ? saturate(telC.x) : saturate(telA.z));
         float wingAct = isHdd ? saturate(telC.w) : (isSsd ? saturate(telC.y) : saturate(telA.w));
         // Natural architectural fill envelope: occupied floors below capacity glow with true 3D parallax rooms; upper vacant floors stay dark
         float fillMask = smoothstep(fillLevel + 0.10, fillLevel - 0.08, v);
         if(fillMask <= 0.02)
         {
            glassInterior = DarkInteriorBase;
            return;
         }

         int2 roomCell = int2((int)floor(cell.x * HalfScale), (int)cell.y);
         float4 wingTelA = float4(clamp(0.22 + fillLevel * 0.65, 0.18, 0.92), -1.0, telA.z, wingAct);
         if(isMirrorPass)
         {
            float roomSeed = HashInt(roomCell.x, roomCell.y, wingBldId, SaltRoomSeed);
            bool isLobby = wy < LobbyMaxHeight;
            float occThresh = ComputeOccupancyThreshold(role, wy, towerH, heroHot, wingTelA, isLobby, false, 0.5, 0.5);
            if(roomSeed >= occThresh)
            {
               float3 lightCol = ResolveRoomLightColor(roomCell, wingBldId, role, wy, towerH, heroHot, isLobby, false);
               glassInterior = lightCol * AvgLitLuminanceScale * fillMask;
            }
            else
            {
               glassInterior = DarkInteriorBase;
            }
            return;
         }

         float2 uvRoom = float2(frac(grid.x * HalfScale), uvPane.y);
         float3 room3d = EvaluateInteriorRoom(
            uvRoom, uvPane, roomCell, wingBldId, role, wy, towerH, max(heroLoad, fillLevel), heroHot, wingTelA, false, false, 1.0, 0.0,
            I, T, B, Ngeo, detailFade, time, spike);
         float activityPulse = 0.94 + 0.12 * wingAct * (HalfScale + HalfScale * sin(time * 2.6 + (float)roomCell.y * 1.1 + (float)roomCell.x * 0.7));
         glassInterior = lerp(DarkInteriorBase, room3d * activityPulse, fillMask);
      }

      // Shades buildings, hero towers, architectural louvers, aviation masts, and optical viaducts with PBR + interior mapping + aerial fog.
      // Inputs: input - interpolated world geometry, normal, UV, and flat tower metadata.
      // Output: sanitized linear HDR pixel radiance with opaque alpha.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float3 wp = input.WorldPos;
         float3 Ngeo = SafeNormalize(input.Norm, float3(0.0, 1.0, 0.0));
         float mirrorY = uParams.x;
         float spike = uParams.y;
         float night = uParams.z;
         float fleetLoad = saturate(uParams.w);
         float time = uCamPosTime.w;
         float3 camPos = uCamPosTime.xyz;

         if(mirrorY < 0.0)
         {
            if(wp.y > WaterLevelY)
            {
               discard;
            }
            Ngeo.y = -Ngeo.y;
         }

         float wy = mirrorY < 0.0 ? max(0.0, DoubleWaterLevelY - wp.y) : max(0.0, wp.y);
         float localY = max(0.0, input.LocalY);
         float3 pEval = float3(wp.x, wy, wp.z);
         float3 camEval = mirrorY < 0.0 ? float3(camPos.x, DoubleWaterLevelY - camPos.y, camPos.z) : camPos;
         float3 V = SafeNormalize(camEval - pEval, float3(0.0, 0.0, 1.0));
         float3 I = -V;
         float bldId = round(input.Meta.x);
         uint bldIdU = (uint)max(0.0, bldId);
         float role = input.Meta.y;
         float towerH = max(input.Meta.z, 1.0);
         float partType = input.Meta.w;
         bool isViaduct = bldId >= ViaductBuildingIdMin;
         float isWall = step(abs(Ngeo.y), WallNormalYMax);

         float3 refUp = abs(Ngeo.y) < RefUpNormalYLimit ? float3(0.0, 1.0, 0.0) : float3(0.0, 0.0, 1.0);
         float3 T = SafeNormalize(cross(refUp, Ngeo), float3(1.0, 0.0, 0.0));
         float3 B = SafeNormalize(cross(Ngeo, T), float3(0.0, 1.0, 0.0));
         if(B.y < 0.0 && isWall > HalfScale)
         {
            B = -B;
            T = -T;
         }

         int slotIdx = GetHeroSlotIndex(bldIdU);
         float4 telA = slotIdx >= 0 ? uHeroTelemetryA[slotIdx] : float4(0.0, -1.0, 0.0, 0.0);
         float4 telB = slotIdx >= 0 ? uHeroTelemetryB[slotIdx] : float4(0.0, 0.0, 0.0, 0.0);
         float4 telC = slotIdx >= 0 ? uHeroTelemetryC[slotIdx] : float4(0.0, 0.0, 0.0, 0.0);
         float heroLoad = slotIdx >= 0
            ? max(saturate(telA.x), telA.y >= 0.0 ? saturate(telA.y) : 0.0)
            : (role > RoleBackgroundThreshold ? GetHeroLoad(role) : 0.0);
         float heroHot = slotIdx >= 0
            ? saturate(telB.w)
            : (role > RoleBackgroundThreshold ? GetHeroBottleneck(role) : 0.0);
         bool isStandbyHero = slotIdx >= 0
            ? (telB.z > HalfScale)
            : ((role > RoleBackgroundThreshold) && (heroLoad <= StandbyLoadThreshold) && (heroHot < HotActiveThreshold));

         int satIdx = (bldId >= SatelliteIdMin && bldId <= SatelliteIdMax) ? min(max((int)(bldId - SatelliteIdMin), 0), 7) : -1;
         float satPower = satIdx >= 0 ? saturate(uSatLifecycleB[satIdx].x) : 1.0;
         float satDecay = satIdx >= 0 ? saturate(uSatLifecycleB[satIdx].y) : 0.0;
         float satSurge = satIdx >= 0 ? saturate(uSatLifecycleB[satIdx].z) : 0.0;

         // Fast reflection-pass shading: skips 3D parallax raycasting and full GGX PBR for half-res blurred ocean reflections
         if(mirrorY < 0.0)
         {
            float3 mirrorCol = SampleNightEnvDiffuse(Ngeo) * DefaultAlbedoDark * MirrorAmbientScale;
            if(!isViaduct && partType > PartFoundationMin)
            {
               mirrorCol = SampleNightEnvDiffuse(Ngeo) * FoundationStoneDark * MirrorAmbientScale;
            }
            else if(!isViaduct && partType > PartNetworkMin)
            {
               float3 wingN = Ngeo;
               float3 wingAlb;
               float wingMet;
               float wingRough;
               float wingAo;
               float3 wingEmissive;
               float wingGlassMask;
               float3 wingInterior;
               ShadeHardwareWing(partType, input.Uv, pEval, localY, bldIdU, role, towerH, heroLoad, heroHot, telA, telB, telC, isStandbyHero, true, I, T, B, Ngeo, time, spike, wingN, wingAlb, wingMet, wingRough, wingAo, wingEmissive, wingGlassMask, wingInterior);
               mirrorCol += (wingEmissive + wingInterior * wingGlassMask * MirrorInteriorScale) * (1.0 - night * NightEmissiveDim);
            }
            else if(!isViaduct && partType <= PartPilasterMin && isWall > HalfScale && !isStandbyHero)
            {
               int2 mirrorCell = int2((int)floor(input.Uv.x / MirrorRoomGridX), (int)floor(localY / MirrorRoomGridY));
               float roomSeed = HashInt(mirrorCell.x, mirrorCell.y, bldIdU, SaltRoomSeed);
               bool isLobby = localY < LobbyMaxHeight;
               float occThresh = ComputeOccupancyThreshold(role, localY, towerH, heroHot, telA, isLobby, isStandbyHero, 0.5, 0.5);
               float satMult = satIdx >= 0 ? satPower : 1.0;
               if(roomSeed >= occThresh && satMult > 0.05)
               {
                  float3 lightCol = ResolveRoomLightColor(mirrorCell, bldIdU, role, localY, towerH, heroHot, isLobby, isStandbyHero);
                  mirrorCol += lightCol * AvgLitLuminanceScale * MirrorInteriorScale * satMult * (1.0 - night * NightInteriorDim);
               }
            }
            else if(partType > PartCoveMin && partType < PartCoveMax && !isStandbyHero)
            {
               float3 coveCol = (role < RolePrimaryHost && heroHot < HotActiveThreshold) ? uPrimary.rgb
                  : ((role < RoleBottleneckPeer || heroHot > HotActiveThreshold) ? uCrimson.rgb
                  : (role < RoleSecondaryPeer ? uSecondary.rgb : uAmber.rgb));
               mirrorCol += coveCol * CovePrimaryGain * satPower * (1.0 - night * NightEmissiveDim);
            }
            else if(partType > PartMastMin && partType < PartMastMax && !isStandbyHero)
            {
               float topTip = smoothstep(MastTipSmoothStart, 1.0, saturate(localY / (towerH + MastTipExtraHeight)));
               mirrorCol += MastBeaconColor * topTip * MastBeaconGain * satPower;
            }

            float mirrorDist = length(camPos - wp);
            float mirrorFog = min(1.0 - exp(-mirrorDist * MirrorFogDensity), FogMaxAmt);
            mirrorCol = lerp(mirrorCol, uFogColor.rgb * FogBaseBoost * (1.0 - night * NightFogDim), mirrorFog);
            return float4(SanitizeHdr(mirrorCol, BuildingHdrMaxClamp), 1.0);
         }

         float archetype = HashInt(1, 0, bldIdU, SaltArchetype);

         float3 N = Ngeo;
         float3 albedo = lerp(DefaultAlbedoDark, DefaultAlbedoLight, archetype);
         float metallic = DefaultMetallic;
         float roughness = DefaultRoughness;
         float3 F0 = DielectricBaseF0;
         float surfaceAO = 1.0;
         float3 emissive = float3(0.0, 0.0, 0.0);
         float3 glassInterior = float3(0.0, 0.0, 0.0);
         float glassMask = 0.0;

         if(isViaduct)
         {
            // Dark brushed-titanium & smoked-carbon suspended mainframe optical bus rail chassis
            float seamCoord = input.Uv.x * ViaductSeamScale;
            float seamFw = max(fwidth(seamCoord), ViaductSeamMinFw);
            float seamFade = 1.0 - smoothstep(ViaductSeamFadeStart, ViaductSeamFadeEnd, seamFw);
            float seamDist = min(frac(seamCoord), 1.0 - frac(seamCoord));
            float jointLine = (1.0 - smoothstep(seamFw * HalfScale, seamFw * ViaductSeamWidthMul + ViaductSeamWidthBias, seamDist)) * seamFade;

            if(partType > PartLouverMin)
            {
               albedo = ViaductRailAlbedo * (1.0 - jointLine * ViaductRailSeamDarken);
               metallic = ViaductRailMetallic;
               roughness = ViaductRailRoughness;
               float edgeGlint = exp(-pow((input.Uv.y - ViaductGlintUvY) * ViaductGlintSharpness, 2.0));
               emissive += lerp(uPrimary.rgb, ViaductGlintHighlight, ViaductGlintMix) * edgeGlint * ViaductGlintGain;
            }
            else
            {
               albedo = ViaductSpineAlbedo * (1.0 - jointLine * ViaductSpineSeamDarken);
               metallic = ViaductSpineMetallic;
               roughness = ViaductSpineRoughness;
               surfaceAO *= (Ngeo.y < ViaductUndersideNormalY) ? ViaductUndersideAo : ViaductTopAo;
            }
         }
         else if(partType > PartFoundationMin)
         {
            // Battered weathered coastal granite / board-formed concrete marine seawall foundation & dry plinth terrace (zero glass windows)
            float2 stoneNoiseUv = (isWall > HalfScale ? float2(input.Uv.x, localY) : wp.xz) * 0.14 + bldId * 0.07;
            float stoneGrainA = uNoiseTex.Sample(uLinearWrap, stoneNoiseUv).r;
            float stoneGrainB = uNoiseTex.Sample(uLinearWrap, stoneNoiseUv * 2.85 + float2(0.37, 0.61)).g;
            float stoneVar = stoneGrainA * 0.65 + stoneGrainB * 0.35;

            if(isWall > HalfScale)
            {
               float rowIdx = floor(localY / FoundationCourseHeight);
               float2 ashlarGrid = float2((input.Uv.x + rowIdx * (FoundationBlockWidth * 0.5)) / FoundationBlockWidth, localY / FoundationCourseHeight);
               float2 ashlarF = frac(ashlarGrid);
               float2 ashlarFw = max(fwidth(ashlarGrid), GridMinFwidth);
               float jointFade = 1.0 - smoothstep(0.24, 0.62, max(ashlarFw.x, ashlarFw.y));
               float jx = smoothstep(0.018, 0.042 + ashlarFw.x, min(ashlarF.x, 1.0 - ashlarF.x));
               float jy = smoothstep(0.024, 0.056 + ashlarFw.y, min(ashlarF.y, 1.0 - ashlarF.y));
               float blockMask = lerp(1.0, jx * jy, jointFade);
               float blockTone = 0.86 + 0.28 * Hash12(floor(ashlarGrid) + float2(bldId, 3.1));

               float3 graniteCol = lerp(FoundationStoneDark, FoundationStoneLight, stoneVar) * blockTone;
               float tidalBelt = smoothstep(WaterLevelY + 2.8, WaterLevelY + 0.2, wy) * smoothstep(0.28, 0.78, stoneGrainA);
               graniteCol = lerp(graniteCol, FoundationTidalTint, tidalBelt * 0.52);
               albedo = graniteCol * lerp(0.58, 1.0, blockMask);
               metallic = FoundationMetallic;
               roughness = lerp(FoundationRoughMin, FoundationRoughMax, stoneVar);
               surfaceAO *= lerp(0.68, 1.0, blockMask);
               N = SafeNormalize(Ngeo + B * ((jy - 0.5) * 0.05 * jointFade) + T * ((stoneGrainB - 0.5) * 0.04), Ngeo);
            }
            else
            {
               float2 deckGrid = wp.xz / FoundationDeckGrid;
               float2 deckF = frac(deckGrid);
               float2 deckFw = max(fwidth(deckGrid), GridMinFwidth);
               float deckFade = 1.0 - smoothstep(0.22, 0.58, max(deckFw.x, deckFw.y));
               float seam = smoothstep(0.015, 0.038 + deckFw.x, min(deckF.x, 1.0 - deckF.x))
                  * smoothstep(0.015, 0.038 + deckFw.y, min(deckF.y, 1.0 - deckF.y));
               albedo = FoundationDeckAlbedo * (0.88 + 0.24 * stoneVar) * lerp(0.70, 1.0, lerp(1.0, seam, deckFade));
               metallic = FoundationMetallic;
               roughness = lerp(0.56, 0.76, stoneVar);
               surfaceAO *= lerp(0.80, 1.0, lerp(1.0, seam, deckFade));
            }
         }
         else if(partType > PartNetworkMin)
         {
            // Photorealistic 3D interior-mapped architectural annexes: Telecom Radomes (6), Memory Glass Annex (7), SSD Vault Annex (8), HDD Rotunda (9)
            ShadeHardwareWing(partType, input.Uv, pEval, localY, bldIdU, role, towerH, heroLoad, heroHot, telA, telB, telC, isStandbyHero, false, I, T, B, Ngeo, time, spike, N, albedo, metallic, roughness, surfaceAO, emissive, glassMask, glassInterior);
         }
         else if(partType > PartLouverMin)
         {
            // Dark matte anodized steel architectural louvers & chiller penthouses
            float louverFreq = localY * LouverHeightFreq;
            float louverFw = fwidth(louverFreq);
            float louverFade = 1.0 - smoothstep(LouverFadeStart, LouverFadeEnd, louverFw);
            float louverWave = sin(louverFreq * TwoPi) * louverFade;

            albedo = LouverAlbedo;
            metallic = LouverMetallic;
            roughness = LouverRoughness;
            surfaceAO *= (LouverAoBase + LouverAoSpan * saturate(louverWave * HalfScale + HalfScale));
            N = normalize(Ngeo + B * (louverWave * LouverNormalPerturb));
         }
         else if(partType > PartLatticeMin)
         {
            // Dark structural steel lattice mast for Offline Lattice nodes
            albedo = OfflineLatticeAlbedo;
            metallic = OfflineLatticeMetallic;
            roughness = OfflineLatticeRoughness;
         }
         else if(partType > PartPilasterMin || isWall < HalfScale)
         {
            // Architectural corner pilasters, ledges, rooftop concrete & spires
            float2 toneUv = (isWall > HalfScale ? float2(input.Uv.x, localY) : wp.xz) * StructuralNoiseTexScale + bldId * StructuralNoiseTexScale;
            float lowTone = StructuralToneBase + StructuralToneAmp * uNoiseTex.Sample(uLinearWrap, toneUv).b;
            if(isWall < HalfScale)
            {
               albedo = RoofConcreteAlbedo * lowTone;
               metallic = RoofConcreteMetallic;
               roughness = lerp(RoofRoughMin, RoofRoughMax, smoothstep(RoofRoughToneLow, RoofRoughToneHigh, lowTone));
            }
            else
            {
               bool isStoneFrame = archetype > StoneArchetypeMin && archetype < StoneArchetypeMax && role < RoleBackgroundThreshold;
               albedo = isStoneFrame
                  ? StoneFrameAlbedo * lowTone
                  : (uMetalBase.rgb * MetalFrameBoost + MetalFrameBias) * lowTone;
               metallic = isStoneFrame ? StoneMetallic : MetalFrameMetallic;
               roughness = isStoneFrame ? StoneRoughness : MetalFrameRoughness;
            }
         }
         else
         {
            // Curtain-wall facade anchored to building-local height (localY) so windows move 1:1 with rising/sinking structures
            float floorH = (role > RoleBackgroundThreshold) ? HeroFloorHeight : lerp(BgFloorHeightMin, BgFloorHeightMax, archetype);
            float bayW = (role > RoleBackgroundThreshold) ? HeroBayWidth : lerp(BgBayWidthMin, BgBayWidthMax, HashInt(2, 0, bldIdU, SaltBayWidth));
            float2 grid = float2(input.Uv.x / bayW, localY / floorH);
            float2 cell = floor(grid);
            float2 f = frac(grid);

            float2 fw = max(fwidth(grid), GridMinFwidth);
            float maxFw = max(fw.x, fw.y);
            float mullionVis = 1.0 - smoothstep(MullionFadeStart, MullionFadeEnd, maxFw);
            float detailFade = 1.0 - smoothstep(DetailFadeStart, DetailFadeEnd, maxFw);

            bool isMechFloor = (localY >= LobbyMaxHeight)
               && (towerH > MechFloorMinTowerH)
               && ((((int)cell.y + (int)(bldIdU % 5u)) % MechFloorPeriod) == MechFloorOffset);

            float mullionW = (archetype < ArchetypeSleekMax) ? MullionWidthSleek : ((archetype < ArchetypeClassicMax) ? MullionWidthClassic : MullionWidthModern);
            float spandrelBot = (localY < LobbyMaxHeight) ? SpandrelBotLobby : ((archetype < ArchetypeSleekMax) ? SpandrelBotSleek : SpandrelBotStandard);
            float spandrelTop = (archetype < ArchetypeSleekMax) ? SpandrelTopSleek : SpandrelTopStandard;

            float aaX = max(fw.x * MullionAaScale, MullionAaMin);
            float aaY = max(fw.y * MullionAaScale, MullionAaMin);
            float gx = smoothstep(mullionW - aaX, mullionW + aaX, f.x)
               * smoothstep(1.0 - mullionW + aaX, 1.0 - mullionW - aaX, f.x);
            float gy = smoothstep(spandrelBot - aaY, spandrelBot + aaY, f.y)
               * smoothstep(spandrelTop + aaY, spandrelTop - aaY, f.y);
            float heightBounds = smoothstep(FacadeBaseFadeLow, FacadeBaseFadeHigh, localY) * smoothstep(towerH - FacadeTopFadeOuter, towerH - FacadeTopFadeInner, localY);

            float avgGlassFrac = (1.0 - DoubleScale * mullionW) * (spandrelTop - spandrelBot);
            glassMask = isMechFloor ? 0.0 : (lerp(avgGlassFrac, gx * gy, mullionVis) * heightBounds);

            float2 uvPane = saturate(float2(
               (f.x - mullionW) / max(1.0 - DoubleScale * mullionW, PaneDivisorFloor),
               (f.y - spandrelBot) / max(spandrelTop - spandrelBot, PaneDivisorFloor)));

            // Realistic curtain-wall glass panel oil-canning variance + subtle pane pillow curvature
            float paneTiltX = (HashInt((int)cell.x, (int)cell.y, bldIdU, SaltPaneTiltX) - HalfScale) * PaneOilCanAmpX;
            float paneTiltY = (HashInt((int)cell.x, (int)cell.y, bldIdU, SaltPaneTiltY) - HalfScale) * PaneOilCanAmpY;
            float pillowX = ((uvPane.x - HalfScale) * GlassPillowX + paneTiltX) * detailFade;
            float pillowY = ((uvPane.y - HalfScale) * GlassPillowY + paneTiltY) * detailFade;
            N = normalize(Ngeo + T * (pillowX * glassMask) + B * (pillowY * glassMask));

            bool stonePier = archetype >= ArchetypeSleekMax && archetype < StonePierArchetypeMax && role < RoleBackgroundThreshold;
            float3 frameAlbedo = isMechFloor
               ? LouverAlbedo
               : (stonePier ? StoneFrameAlbedo : (uMetalBase.rgb * FacadeMetalBoost + FacadeMetalBias));

            albedo = lerp(frameAlbedo, SmokedGlassAlbedo, glassMask);
            metallic = lerp(isMechFloor ? LouverMetallic : (stonePier ? StoneMetallic : MetalFrameMetallic), SmokedGlassMetallic, glassMask);
            roughness = clamp(lerp(isMechFloor ? LouverRoughness : (stonePier ? FacadeStoneRough : MetalFrameRoughness), SmokedGlassRough, glassMask) + (1.0 - mullionVis) * SubpixelRoughLift, SmokedGlassRough, FacadeRoughMax);
            if(isMechFloor)
            {
               float louverWave = sin(localY * LouverHeightFreq * TwoPi) * mullionVis;
               surfaceAO *= (LouverAoBase + LouverAoSpan * saturate(louverWave * HalfScale + HalfScale));
               N = normalize(Ngeo + B * (louverWave * LouverNormalPerturb));
            }

            if(glassMask > GlassMaskEpsilon)
            {
               int2 roomCell = int2((int)floor(cell.x * HalfScale), (int)cell.y);
               float2 uvRoom = float2(frac(grid.x * HalfScale), uvPane.y);
               glassInterior = EvaluateInteriorRoom(
                  uvRoom, uvPane, roomCell, bldIdU, role, localY, towerH, heroLoad, heroHot, telA, isStandbyHero, isMechFloor, satPower, satDecay,
                  I, T, B, Ngeo, detailFade, time, spike);
            }
         }

         // Stage 2/3 organic weathering, salt-frosted matte glass, bronze-rust oxidation, and upper-bay erosion on decaying satellite pavilions
         if(satIdx >= 0 && satDecay > 0.005)
         {
            float weatherPatch = uNoiseTex.Sample(uLinearWrap, float2(input.Uv.x * 0.09, localY * 0.09 + bldId * 0.17)).r;
            float rustMask = satDecay * smoothstep(0.24, 0.78, weatherPatch) * (1.0 - glassMask * 0.72);
            albedo = lerp(albedo, SatOxideRustColor, rustMask * 0.85);
            albedo = lerp(albedo, SatWeatheredGlassAlbedo, satDecay * glassMask * 0.60);
            metallic = lerp(metallic, 0.18, satDecay * 0.75);
            roughness = lerp(roughness, SatWeatheredRoughness, satDecay * (0.62 + 0.32 * glassMask));
            surfaceAO *= (1.0 - satDecay * 0.24 * weatherPatch);

            float hNormSat = saturate(localY / max(towerH, 1.0));
            if(satDecay > SatErodeDecayStart && hNormSat > SatErodeHeightMin && glassMask > GlassMaskEpsilon)
            {
               float erodeMask = smoothstep(SatErodeDecayStart, 0.92, satDecay) * smoothstep(SatErodeHeightMin, 0.94, hNormSat) * smoothstep(0.42, 0.76, weatherPatch);
               glassInterior *= (1.0 - erodeMask * 0.85);
               albedo *= (1.0 - erodeMask * 0.55);
               roughness = lerp(roughness, 0.88, erodeMask * 0.70);
            }
         }

         // Hero tower recessed light coves & optical docking port bezels (pitch-black on standby no-telemetry machines)
         if(partType > PartCoveMin && partType < PartCoveMax)
         {
            albedo = CoveBezelAlbedo;
            metallic = CoveBezelMetallic;
            roughness = CoveBezelRoughness;

            if(!isStandbyHero)
            {
               float coveSoft = CoveSoftBase + CoveSoftSpan * pow(max(dot(Ngeo, V), SafeDivEpsilon), CoveSoftExp);
               float coveScale = satIdx >= 0 ? satPower : 1.0;
               if(role < RolePrimaryHost && heroHot < HotActiveThreshold)
               {
                  float pulse = CovePrimaryPulseBase + CovePrimaryPulseAmp * sin(time * CovePrimaryPulseSpeed - localY * CovePrimaryPulseYFreq);
                  emissive += lerp(uPrimary.rgb, CovePrimaryHighlight, CovePrimaryMix) * CovePrimaryGain * pulse * coveSoft * coveScale;
               }
               else if(role < RoleBottleneckPeer || heroHot > HotActiveThreshold)
               {
                  float pulse = CoveBottleneckPulseBase + CoveBottleneckPulseAmp * sin(time * CoveBottleneckPulseSpeed - localY * CoveBottleneckPulseYFreq) + spike * CoveBottleneckSpikeBoost;
                  emissive += lerp(uCrimson.rgb, CoveBottleneckAccent, CoveBottleneckMix) * CoveBottleneckGain * pulse * coveSoft * coveScale;
               }
               else if(role < RoleSecondaryPeer)
               {
                  emissive += uSecondary.rgb * CoveSecondaryGain * coveSoft * coveScale;
               }
               else
               {
                  emissive += lerp(uAmber.rgb, uPrimary.rgb, CoveTertiaryMix) * CoveTertiaryGain * coveSoft * coveScale;
               }
            }
         }
         else if(partType > PartMastMin && partType < PartMastMax)
         {
            // Dark structural steel aviation mast with crisp red beacon at the top tip (unlit on standby no-telemetry machines)
            albedo = MastAlbedo;
            metallic = MastMetallic;
            roughness = MastRoughness;
            if(!isStandbyHero)
            {
               float topTip = smoothstep(MastTipSmoothStart, 1.0, saturate(localY / (towerH + MastTipExtraHeight)));
               float beaconPulse = HalfScale + HalfScale * sin(time * MastBeaconPulseSpeed + bldId * MastBeaconPhaseMul);
               emissive += MastBeaconColor * topTip * MastBeaconGain * beaconPulse * (satIdx >= 0 ? satPower : 1.0);
            }
         }

         // Subtle architectural crown parapet grazing up-light on active fleet citadels
         if(!isViaduct && !isStandbyHero && satIdx < 0 && role > RoleBackgroundThreshold && isWall > HalfScale && partType <= PartPilasterMin)
         {
            float crownBand = smoothstep(towerH - 2.4, towerH - 0.35, localY) * smoothstep(towerH + 0.2, towerH - 0.15, localY);
            emissive += float3(0.45, 0.54, 0.66) * crownBand * 0.08 * (0.45 + 0.55 * heroLoad);
         }

         float canyonAO = lerp(CanyonAoMin, 1.0, smoothstep(0.0, CanyonAoHeight, wy));
         float totalAO = surfaceAO * canyonAO;

         // Dramatic breaking-wave run-up, dark wet granite sheen, localized frothy waterline collar, and wispy sea-spray mist (zero solid white blocks or spikes)
         float waveClock = uOceanClocks.x;
         float surfClock = uOceanClocks.y;
         float fogClock = uOceanClocks.z;
         float splashFoam = 0.0;
         float surgeExtra = satSurge * (SatSurgeSplashExtra * 0.45);
         bool canSplash = !isViaduct && !(partType > PartMastMin && partType < PartMastMax);
         float maxSplashHeight = WaterLevelY + SplashBaseRise + SplashLoadRise + SplashWetMargin + surgeExtra + 2.2;
         if(canSplash && wy < maxSplashHeight)
         {
            float2 wallNormXZ = normalize(Ngeo.xz + float2(SafeDivEpsilon, 0.0));
            float2 swellDir0 = normalize(SplashWave0Dir);
            float2 swellDir1 = normalize(SplashWave1Dir);
            float windward = SplashWindwardBase + SplashWindwardGain * saturate(dot(-swellDir0, wallNormXZ) * 0.65 + dot(-swellDir1, wallNormXZ) * 0.35);
            float swellPhase0 = HalfScale + HalfScale * sin(dot(swellDir0, wp.xz) * SplashWave0K - SplashWave0PhaseSpeed * waveClock);
            float swellPhase1 = HalfScale + HalfScale * sin(dot(swellDir1, wp.xz) * SplashWave1K - SplashWave1PhaseSpeed * waveClock);
            float waveMod = swellPhase0 * 0.62 + swellPhase1 * 0.38;

            float sprayBillowA = uNoiseTex.Sample(uLinearWrap, float2((wp.x + wp.z) * 0.14 + surfClock * 0.06, wy * 0.22 - surfClock * SplashNoiseRiseSpeed)).r;
            float sprayBillowB = uNoiseTex.Sample(uLinearWrap, float2((wp.x - wp.z) * SplashNoiseUvScale - surfClock * 0.09, wy * 0.48 - surfClock * 0.34)).g;
            float fineDroplet = uNoiseTex.Sample(uLinearWrap, float2((wp.x + wp.z) * 0.72 + surfClock * 0.11, wy * 0.88 - surfClock * 0.40)).a;
            float organicSpray = sprayBillowA * 0.50 + sprayBillowB * 0.34 + fineDroplet * 0.16;

            // Wave crest height along this seawall; below waveLine stays DARK WET GRANITE (never solid white)
            float waveLine = WaterLevelY + (SplashBaseRise + fleetLoad * SplashLoadRise) * windward * (0.28 + 0.72 * waveMod) + surgeExtra * 0.65;
            float wetZone = smoothstep(waveLine + SplashWetMargin, waveLine - 0.10, wy);
            albedo *= lerp(1.0, SplashWetAlbedoScale, wetZone);
            roughness = lerp(roughness, SplashWetRoughness, wetZone * (partType > PartFoundationMin ? 0.88 : 0.72));

            // Layer 1: Crisp lacy whitewater foam belt tightly localized around the true wave crest (leaves wet concrete blocks visible!)
            float distFromCrest = wy - waveLine;
            float crestBelt = exp(-pow(distFromCrest / (0.48 + 0.38 * fleetLoad + 0.35 * satSurge), 2.0));
            float foamLace = smoothstep(0.38, 0.82, organicSpray);
            float lipFoam = crestBelt * foamLace * (0.42 + 0.46 * windward * (0.35 + 0.65 * fleetLoad) + satSurge * 0.55);

            // Layer 2: Soft translucent sea-spray mist plume splashing above the crest onto foundation ledges & lowest glass bays
            float aboveCrest = max(distFromCrest, 0.0);
            float sprayReach = 1.35 + fleetLoad * 2.25 * windward + surgeExtra * 0.95;
            float plumeProfile = smoothstep(-0.25, 0.20, distFromCrest) * exp(-aboveCrest / max(sprayReach * 0.55, 0.45));
            float billowMask = smoothstep(0.46, 0.84, sprayBillowA * 0.62 + sprayBillowB * 0.38) * (0.50 + 0.50 * fineDroplet);
            float sprayMist = plumeProfile * billowMask * (0.22 + 0.36 * windward * (0.30 + 0.70 * fleetLoad) + satSurge * 0.40);

            // Softly suppress foam on flat horizontal terrace tops so stone plaza decks read cleanly
            float wallMask = 0.28 + 0.72 * isWall;
            splashFoam = saturate((lipFoam + sprayMist) * wallMask * 0.82);
         }

         float3 dielectricF0 = lerp(DielectricBaseF0, GlassDielectricF0, glassMask);
         F0 = lerp(dielectricF0, albedo, metallic);

         float NdotV = max(dot(N, V), MinNdotV);
         float3 R = reflect(-V, N);

         float3 F_env = FresnelSchlickRoughness(NdotV, F0, roughness);
         float specAtten = (1.0 - roughness * EnvSpecRoughAtten);
         float3 envSpec = SampleNightEnv(R, roughness, time) * F_env * specAtten * lerp(EnvSpecOpaqueGain, EnvSpecGlassGain, glassMask);
         float3 envDiff = SampleNightEnvDiffuse(N) * (1.0 - F_env) * (1.0 - metallic) * albedo;

         float3 col = (envDiff * EnvDiffWeight + envSpec) * totalAO;

         float3 keyDir = normalize(KeyMoonDir);
         float3 rimDir = normalize(RimLightDir);
         col += EvalPbrDirect(N, V, keyDir, KeyLightRadiance, albedo, metallic, roughness, F0) * totalAO;
         col += EvalPbrDirect(N, V, rimDir, RimLightRadiance, albedo, metallic, roughness, F0) * totalAO;

         float bounceAtten = exp(-wy * BounceDecay);
         if(bounceAtten > DirectLightMinAtten)
         {
            col += EvalPbrDirect(N, V, float3(0.0, -1.0, 0.0), BounceLightColor * bounceAtten, albedo, metallic, roughness, F0);
         }

         // Physically shaded dynamic fleet accent point-light spill (zero phantom peer lights on 1-node clusters)
         float heroSpillMask = isStandbyHero ? 0.0 : 1.0;
         float spillScale = (isViaduct ? ViaductSpillScale : BuildingSpillScale) * heroSpillMask;

         float3 dPrimaryHost = uAccentLightPrimary.xyz - pEval;
         float primaryLightStrength = saturate(uAccentLightPrimary.w);
         float attPrimaryHost = (primaryLightStrength > 0.005) ? (primaryLightStrength / (1.0 + dot(dPrimaryHost, dPrimaryHost) * PrimaryHostLightFalloff)) : 0.0;
         if(attPrimaryHost > DirectLightMinAtten && heroSpillMask > HalfScale)
         {
            col += EvalPbrDirect(N, V, SafeNormalize(dPrimaryHost, float3(0.0, 1.0, 0.0)), uPrimary.rgb * (PrimaryHostLightGain * attPrimaryHost * spillScale), albedo, metallic, roughness, F0);
         }

         float3 dBottleneckPeer = uAccentLightAlert.xyz - pEval;
         float bottleneckIntensity = saturate(uAccentLightAlert.w);
         float attBottleneckPeer = (bottleneckIntensity > 0.005) ? (1.0 / (1.0 + dot(dBottleneckPeer, dBottleneckPeer) * BottleneckPeerLightFalloff)) : 0.0;
         if(attBottleneckPeer > DirectLightMinAtten && bottleneckIntensity > 0.005 && heroSpillMask > HalfScale)
         {
            float bottleneckPulse = (1.0 + BottleneckPeerPulseAmp * sin(time * BottleneckPeerPulseSpeed) + spike * BottleneckPeerSpikeBoost) * bottleneckIntensity;
            col += EvalPbrDirect(N, V, SafeNormalize(dBottleneckPeer, float3(0.0, 1.0, 0.0)), uCrimson.rgb * (BottleneckPeerLightGain * attBottleneckPeer * bottleneckPulse), albedo, metallic, roughness, F0);
         }

         float3 dSecondaryPeer = uAccentLightSecondary.xyz - pEval;
         float secondaryIntensity = saturate(uAccentLightSecondary.w);
         float attSecondaryPeer = (secondaryIntensity > 0.005) ? (1.0 / (1.0 + dot(dSecondaryPeer, dSecondaryPeer) * SecondaryPeerLightFalloff)) : 0.0;
         if(attSecondaryPeer > DirectLightMinAtten && secondaryIntensity > 0.005 && heroSpillMask > HalfScale)
         {
            col += EvalPbrDirect(N, V, SafeNormalize(dSecondaryPeer, float3(0.0, 1.0, 0.0)), uSecondary.rgb * (SecondaryPeerLightGain * attSecondaryPeer * secondaryIntensity), albedo, metallic, roughness, F0);
         }

         // Composite 3D interior room behind dark smoked architectural glass
         if(glassMask > GlassMaskEpsilon)
         {
            float3 glassTrans = (1.0 - F_env) * GlassInteriorTint;
            col += glassInterior * glassTrans * glassMask * (1.0 - night * NightInteriorDim);
         }

         col += emissive * (1.0 - night * NightEmissiveDim);

         // Add luminous whitewater surf spray splashing up the submerged building base
         if(splashFoam > 0.005)
         {
            float3 localSplashLight = SplashFoamColor * (0.45 + 0.40 * fleetLoad)
               + uPrimary.rgb * (0.28 * attPrimaryHost)
               + uCrimson.rgb * (0.38 * attBottleneckPeer * bottleneckIntensity)
               + uSecondary.rgb * (0.26 * attSecondaryPeer * secondaryIntensity);
            col = lerp(col, localSplashLight * SplashFoamGain, splashFoam * (1.0 - night * NightInteriorDim));
         }

         // Dense billowing low-altitude volumetric ground fog blanketing the building bases above the ocean
         float dist = length(camPos - wp);
         float distFog = 1.0 - exp(-pow(max(dist * DistFogDensity, SafeDivEpsilon), DistFogExp));
         float fogWispA = uNoiseTex.Sample(uLinearWrap, wp.xz * GroundFogNoiseScaleA + float2(fogClock * GroundFogWindCarrier, -fogClock * GroundFogWindCarrier * 0.62)).r;
         float fogWispB = uNoiseTex.Sample(uLinearWrap, wp.xz * GroundFogNoiseScaleB - float2(fogClock * GroundFogWindCarrier * 0.74, fogClock * GroundFogWindCarrier * 0.88)).g;
         float fogTurb = fogWispA * GroundFogNoiseWeightA + fogWispB * GroundFogNoiseWeightB;
         float fogCeiling = lerp(GroundFogCeilingMin, GroundFogCeilingMax, fogTurb);
         float heightAboveSea = max(wy - WaterLevelY, 0.0);
         float groundFogProfile = exp(-heightAboveSea / max(fogCeiling * GroundFogScaleDivisor, 1.0));
         float groundFog = saturate(groundFogProfile * (GroundFogBaseOpacity + GroundFogTurbOpacity * fogTurb) * (GroundFogDistBase + GroundFogDistGain * (1.0 - exp(-dist * GroundFogDistDensity))));
         groundFog *= (1.0 - splashFoam * SplashFoamFogPunch);
         float fogAmt = min(saturate(max(distFog, groundFog) + distFog * groundFog * 0.25), FogMaxAmt);

         float3 fogCol = lerp(uFogColor.rgb * FogBaseBoost, uSkyHorizon.rgb * FogBaseBoost, FogHorizonLiftMix);
         fogCol = lerp(fogCol, GroundMistScatterTint, groundFog * GroundMistScatterMix);
         if(bottleneckIntensity > 0.005)
         {
            fogCol += uCrimson.rgb * FogBottleneckGain * exp(-length(wp.xz - uAccentLightAlert.xz) * FogBottleneckDecay) * bottleneckIntensity * (1.0 + spike * FogBottleneckSpikeBoost);
         }
         if(primaryLightStrength > 0.005)
         {
            fogCol += uPrimary.rgb * FogPrimaryGain * exp(-length(wp.xz - uAccentLightPrimary.xz) * FogPrimaryDecay) * primaryLightStrength;
         }
         if(secondaryIntensity > 0.005)
         {
            fogCol += uSecondary.rgb * FogSecondaryGain * exp(-length(wp.xz - uAccentLightSecondary.xz) * FogSecondaryDecay) * secondaryIntensity;
         }
         fogCol *= (1.0 - night * NightFogDim);

         col = lerp(col, fogCol, fogAmt);
         return float4(SanitizeHdr(col, BuildingHdrMaxClamp), 1.0);
      }
      """;

   /// <summary>
   /// Vertex shader for the load-reactive 6-wave Gerstner ocean mesh with building-base wave surge and reflected ripples.
   /// </summary>
   public const string FloorVertexSource = """
      static const int MaxBuildingFootprints = 64;
      static const float TwoPi = 6.2831853;
      static const float Gravity = 9.81;
      static const float MinLoadPow = 0.001;
      static const float LoadAmpExp = 1.50;
      static const float AmpScaleCalm = 0.52;
      static const float AmpScaleStorm = 2.05;
      static const float SteepScaleCalm = 0.48;
      static const float SteepScaleStorm = 0.94;
      static const float HorizonWaveFadeStart = 300.0;
      static const float HorizonWaveFadeEnd = 560.0;
      static const float FootprintMinExtent = 0.25;
      static const float LargeSdfDistance = 999.0;
      static const float WallSurgeDecay = 0.34;
      static const float WallSurgeAmpCalm = 0.78;
      static const float WallSurgeAmpStorm = 2.95;
      static const float WallSurgeBaseFactor = 0.28;
      static const float WallSurgeImpactGain = 0.96;
      static const float ReflectRingFreq = 1.75;
      static const float ReflectRingCarrierSpeed = 3.10;
      static const float ReflectRingDecay = 0.13;
      static const float ReflectRingAmpCalm = 0.18;
      static const float ReflectRingAmpStorm = 0.62;
      static const float HalfScale = 0.5;
      static const float SafeLenEpsilon = 1e-5;

      // Six non-collinear Gerstner ocean wave components (dirX, dirZ, wavelength, baseAmplitude)
      static const float4 Wave0 = float4( 0.80, -0.60, 62.0, 0.72);
      static const float4 Wave1 = float4( 0.52, -0.85, 38.0, 0.48);
      static const float4 Wave2 = float4( 0.94,  0.34, 24.0, 0.32);
      static const float4 Wave3 = float4(-0.36, -0.93, 15.5, 0.21);
      static const float4 Wave4 = float4( 0.68,  0.73, 10.2, 0.13);
      static const float4 Wave5 = float4(-0.82, -0.57,  6.8, 0.08);
      static const float Wave0Steep = 0.26;
      static const float Wave1Steep = 0.24;
      static const float Wave2Steep = 0.22;
      static const float Wave3Steep = 0.18;
      static const float Wave4Steep = 0.15;
      static const float Wave5Steep = 0.12;

      cbuffer FloorConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = spike, y = night, z = fleetLoad, w = footprintCount
         float4 uFloorBase;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uOceanClocks; // x = waveClock, y = surfClock, z = fogClock, w = time
         float4 uAccentLightPrimary;
         float4 uAccentLightAlert;
         float4 uAccentLightSecondary;
         float4 uBuildingFootprints[MaxBuildingFootprints];
      };

      struct VSIn
      {
         float3 Pos : POSITION;
      };

      struct VSOut
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float4 ClipPos  : TEXCOORD1;
         float3 WaveNorm : TEXCOORD2;
         float3 WaveMeta : TEXCOORD3; // x = vertical displacement, y = crest steepness, z = directional wall impact
      };

      // Evaluates the exact signed distance from 2D point p to an axis-aligned box with half-extents b.
      // Inputs: p - point relative to box center; b - box half-width and half-depth.
      // Output: signed Euclidean distance (<= 0 inside footprint, > 0 outside).
      float SdBox2D(float2 p, float2 b)
      {
         float2 q = abs(p) - b;
         return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
      }

      // Evaluates exact signed distance to a box footprint (fp.w >= 0) or circular HDD silo footprint (fp.w < 0).
      // Inputs: xz - world XZ point; fp - packed (cx, cz, halfW/radius, halfD or -1 sentinel).
      // Output: signed distance to the footprint perimeter.
      float SdFootprint2D(float2 xz, float4 fp)
      {
         float2 rel = xz - fp.xy;
         return fp.w < 0.0 ? (length(rel) - fp.z) : SdBox2D(rel, fp.zw);
      }

      // Computes the exact outward 2D unit boundary normal of a box or circular silo footprint at xz.
      // Inputs: xz - world XZ point; fp - packed footprint primitive.
      // Output: unit 2D outward normal pointing away from the structure wall.
      float2 FootprintNormal2D(float2 xz, float4 fp)
      {
         float2 rel = xz - fp.xy;
         if(fp.w < 0.0)
         {
            float len = length(rel);
            return len > SafeLenEpsilon ? (rel / len) : float2(0.0, 1.0);
         }

         float2 q = abs(rel) - fp.zw;
         float2 sgn = float2(rel.x >= 0.0 ? 1.0 : -1.0, rel.y >= 0.0 ? 1.0 : -1.0);
         if(q.x > 0.0 || q.y > 0.0)
         {
            float2 outV = max(q, 0.0) * sgn;
            float len = length(outV);
            return len > SafeLenEpsilon ? (outV / len) : float2(0.0, 1.0);
         }

         return q.x > q.y ? float2(sgn.x, 0.0) : float2(0.0, sgn.y);
      }

      // Accumulates one trochoidal Gerstner wave's 3D displacement, tangent derivatives, crest steepness, and directional momentum using a monotonic wave clock.
      // Inputs: wave - (dirX, dirZ, wavelength, baseAmp); baseSteep - wave steepness; xz - rest XZ; waveClock - integrated monotonic clock; ampScale, steepScale - sea state; accumulators.
      void AccumulateGerstnerWave(
         float4 wave,
         float baseSteep,
         float2 xz,
         float waveClock,
         float ampScale,
         float steepScale,
         inout float3 disp,
         inout float3 tangent,
         inout float3 binormal,
         inout float crest,
         inout float2 waveVelXZ)
      {
         float2 dir = normalize(wave.xy);
         float k = TwoPi / wave.z;
         float c = sqrt(Gravity / k);
         float amp = wave.w * ampScale;
         float q = saturate(baseSteep * steepScale) / max(k * amp, 0.001);
         q = min(q, 1.0 / max(k * amp * 6.0, 0.001));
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
         crest += saturate(s) * baseSteep * steepScale;
         waveVelXZ += dir * (amp * (0.35 + 0.65 * saturate(s)));
      }

      // Displaces the concentric ocean grid with 6 Gerstner waves and directional building-perimeter wave run-up surge.
      // Inputs: input - rest ocean grid vertex position at mean sea level.
      // Output: displaced clip/world position, analytic wave normal, wave elevation, crest steepness, and wall impact energy.
      VSOut MainVS(VSIn input)
      {
         float2 xz = input.Pos.xz;
         float waveClock = uOceanClocks.x;
         float surfClock = uOceanClocks.y;
         float load = saturate(uParams.z);
         int fpCount = min((int)(uParams.w + HalfScale), MaxBuildingFootprints);

         float radialFade = 1.0 - smoothstep(HorizonWaveFadeStart, HorizonWaveFadeEnd, length(xz));
         float ampScale = lerp(AmpScaleCalm, AmpScaleStorm, pow(max(load, MinLoadPow), LoadAmpExp)) * radialFade;
         float steepScale = lerp(SteepScaleCalm, SteepScaleStorm, load) * radialFade;

         float3 disp = float3(0.0, 0.0, 0.0);
         float3 tangent = float3(1.0, 0.0, 0.0);
         float3 binormal = float3(0.0, 0.0, 1.0);
         float crest = 0.0;
         float2 waveVelXZ = float2(0.0, 0.0);

         AccumulateGerstnerWave(Wave0, Wave0Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
         AccumulateGerstnerWave(Wave1, Wave1Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
         AccumulateGerstnerWave(Wave2, Wave2Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
         AccumulateGerstnerWave(Wave3, Wave3Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
         AccumulateGerstnerWave(Wave4, Wave4Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);
         AccumulateGerstnerWave(Wave5, Wave5Steep, xz, waveClock, ampScale, steepScale, disp, tangent, binormal, crest, waveVelXZ);

         float dBuild = LargeSdfDistance;
         float2 wallNormal = float2(0.0, 1.0);
         [loop]
         for(int i = 0; i < fpCount; i++)
         {
            float4 fp = uBuildingFootprints[i];
            if(fp.z > FootprintMinExtent)
            {
               float d = SdFootprint2D(xz, fp);
               if(d < dBuild)
               {
                  dBuild = d;
                  wallNormal = FootprintNormal2D(xz, fp);
               }
            }
         }

         float velLen = length(waveVelXZ);
         float2 waveDir = velLen > SafeLenEpsilon ? (waveVelXZ / velLen) : normalize(Wave0.xy);
         float windward = saturate(dot(-waveDir, wallNormal));
         float wallImpact = saturate((0.22 + 0.78 * windward) * saturate(0.32 + crest * 0.85 + max(disp.y, 0.0) * 0.45));

         float dPos = max(dBuild, 0.0);
         float wallContact = exp(-dPos * WallSurgeDecay);
         float surgeY = wallContact * lerp(WallSurgeAmpCalm, WallSurgeAmpStorm, load) * (WallSurgeBaseFactor + WallSurgeImpactGain * wallImpact);
         float reflectRing = sin(dPos * ReflectRingFreq - surfClock * ReflectRingCarrierSpeed)
            * exp(-dPos * ReflectRingDecay)
            * lerp(ReflectRingAmpCalm, ReflectRingAmpStorm, load)
            * (0.35 + 0.65 * windward);

         disp.y += surgeY + reflectRing;
         float3 worldPos = input.Pos + disp;
         float3 n = cross(binormal, tangent);
         float nLen = length(n);
         float3 waveNorm = nLen > SafeLenEpsilon ? (n / nLen) : float3(0.0, 1.0, 0.0);

         VSOut o;
         o.WorldPos = worldPos;
         o.ClipPos = mul(float4(worldPos, 1.0), uVP);
         o.Pos = o.ClipPos;
         o.WaveNorm = waveNorm;
         o.WaveMeta = float3(disp.y, saturate(crest), wallImpact);
         return o;
      }
      """;

   /// <summary>
   /// Pixel shader for the load-reactive midnight ocean with broken skyscraper reflections, subsurface wave glow, crashing building surf, whitecaps, and swirling ground fog.
   /// </summary>
   public const string FloorPixelSource = """
      static const int MaxBuildingFootprints = 64;
      static const float HalfScale = 0.5;
      static const float InvSqrt2 = 0.7071;
      static const float SafeDivEpsilon = 1e-5;
      static const float MinNdotV = 0.001;
      static const float FootprintMinExtent = 0.25;
      static const float LargeSdfDistance = 999.0;

      // Analytical 8-wave capillary micro-ripple normal + smooth 9-tap half-res water reflection constants
      static const float CapStrengthCalm = 0.46;
      static const float CapStrengthStorm = 0.88;
      static const float CapDistDecay = 0.0024;

      // Water reflections, Fresnel, deep obsidian-navy body, dual-lobe GGX moonlight glitter, and backlit crest scatter
      static const float ReflDistortCalm = 0.032;
      static const float ReflDistortStorm = 0.082;
      static const float ReflDistortDistDecay = 0.0028;
      static const float ReflBlurCalm = 0.0044;
      static const float ReflBlurStorm = 0.0105;
      static const float ReflVertStretch = 2.75;
      static const float ReflUvClampMin = 0.002;
      static const float ReflUvClampMax = 0.998;
      static const float ReflMaxClamp = 1.65;
      static const float WaterF0 = 0.024;
      static const float WaterFresnelExp = 5.0;
      static const float ReflGainCalm = 1.05;
      static const float ReflGainStorm = 0.88;
      static const float ReflDistDecay = 0.0016;
      static const float3 DeepWaterTint = float3(0.002, 0.006, 0.014);
      static const float3 SssCrestTint = float3(0.012, 0.044, 0.062);
      static const float SssHeightBias = 0.22;
      static const float SssHeightScale = 0.46;
      static const float SssHeightExp = 1.75;
      static const float SssBaseGain = 0.08;
      static const float SssLoadGain = 0.30;
      static const float3 MoonLightDir = float3(0.32, 0.72, 0.62);
      static const float WaterGgxRoughCalm = 0.040;
      static const float WaterGgxRoughStorm = 0.115;
      static const float WaterGgxDistRoughGain = 0.095;
      static const float WaterGgxDistRoughDecay = 0.0040;
      static const float WaterGgxMoonGain = 0.54;
      static const float WaterGgxPi = 3.14159265;
      static const float3 MoonSpecColor = float3(0.68, 0.79, 0.94);
      static const float3 SkyReflZenithTint = float3(0.006, 0.012, 0.022);
      static const float SkyReflHorizonBoost = 0.95;

      // Photorealistic multi-layered shoreline sea-foam meniscus & wind-driven surf lace around building bases
      static const float SurfFoamScale1 = 0.135;
      static const float SurfFoamScale2 = 0.340;
      static const float SurfFoamScale3 = 0.780;
      static const float2 SurfFoamDrift1 = float2( 0.036, -0.026);
      static const float2 SurfFoamDrift2 = float2(-0.028,  0.034);
      static const float2 SurfFoamDrift3 = float2( 0.052,  0.020);
      static const float SurfInnerWidthCalm = 1.10;
      static const float SurfInnerWidthStorm = 2.35;
      static const float SurfApronWidthCalm = 4.20;
      static const float SurfApronWidthStorm = 9.80;
      static const float SurfRingFreq = 1.65;
      static const float SurfRingCarrierSpeed = 2.85;
      static const float SurfLacyMin = 0.38;
      static const float SurfLacyMax = 0.82;
      static const float SurfTightBoost = 0.74;
      static const float SurfApronGainCalm = 0.40;
      static const float SurfApronGainStorm = 0.76;
      static const float WhitecapLoadStart = 0.30;
      static const float WhitecapLoadFull = 0.96;
      static const float WhitecapCrestMin = 0.54;
      static const float WhitecapCrestMax = 0.90;
      static const float WhitecapHeightScale = 0.24;
      static const float WhitecapMaxGain = 0.28;
      static const float3 FoamBaseColor = float3(0.54, 0.62, 0.70);
      static const float FoamAmbientLit = 0.38;
      static const float FoamLoadLit = 0.24;
      static const float FoamNightDim = 0.24;

      // Dynamic fleet tower water light pools & celestial Internet Moon shimmer
      static const float3 InternetMoonWorldPos = float3(-52.0, 212.0, -560.0);
      static const float BottleneckPoolDecay = 0.044;
      static const float BottleneckPoolBase = 0.010;
      static const float BottleneckPoolSpike = 0.012;
      static const float PrimaryPoolDecay = 0.048;
      static const float PrimaryPoolGain = 0.012;
      static const float SecondaryPoolDecay = 0.050;
      static const float SecondaryPoolGain = 0.010;

      // Crystal-clear glossy foreground ocean + Beer-Lambert coastal sea-fog smoothly dissolving horizon into sky mist
      static const float SeaFogNoiseScaleA = 0.0072;
      static const float SeaFogNoiseScaleB = 0.0155;
      static const float SeaFogWindCarrier = 0.0082;
      static const float SeaFogWeightA = 0.62;
      static const float SeaFogWeightB = 0.38;
      static const float SeaFogBaseVeil = 0.06;
      static const float SeaFogPatchAmp = 0.26;
      static const float SeaFogNearWallBoost = 0.38;
      static const float SeaFogNearWallRange = 24.0;
      static const float SeaFogFoamPunch = 0.55;
      static const float SeaFogCrestPunch = 0.36;
      static const float3 SeaMistTint = float3(0.058, 0.080, 0.112);
      static const float SeaMistTintMix = 0.56;
      static const float FloorFogDensity = 0.0036;
      static const float FloorFogExp = 1.54;
      static const float FloorFogRadiusStart = 240.0;
      static const float FloorFogRadiusEnd = 780.0;
      static const float FloorFogHorizonBoost = 1.38;
      static const float NightFogDim = 0.28;
      static const float FloorHdrMaxClamp = 1.85;

      cbuffer FloorConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = spike, y = night, z = fleetLoad, w = footprintCount
         float4 uFloorBase;
         float4 uSkyHorizon;
         float4 uFogColor;
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uOceanClocks; // x = waveClock, y = surfClock, z = fogClock, w = time
         float4 uAccentLightPrimary;
         float4 uAccentLightAlert;
         float4 uAccentLightSecondary;
         float4 uBuildingFootprints[MaxBuildingFootprints];
      };

      Texture2D uReflTex : register(t0);
      Texture2D uNoiseTex : register(t1);
      SamplerState uLinearClamp : register(s0);
      SamplerState uLinearWrap : register(s1);

      struct PSIn
      {
         float4 Pos      : SV_POSITION;
         float3 WorldPos : TEXCOORD0;
         float4 ClipPos  : TEXCOORD1;
         float3 WaveNorm : TEXCOORD2;
         float3 WaveMeta : TEXCOORD3; // x = waveY, y = crestSteep, z = wallImpact
      };

      // Evaluates the exact signed distance from 2D point p to an axis-aligned box with half-extents b.
      // Inputs: p - point relative to box center; b - box half-width and half-depth.
      // Output: signed Euclidean distance (<= 0 inside footprint, > 0 outside).
      float SdBox2D(float2 p, float2 b)
      {
         float2 q = abs(p) - b;
         return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
      }

      // Evaluates exact signed distance to a box footprint (fp.w >= 0) or circular HDD silo footprint (fp.w < 0).
      // Inputs: xz - world XZ point; fp - packed (cx, cz, halfW/radius, halfD or -1 sentinel).
      // Output: signed distance to the footprint perimeter.
      float SdFootprint2D(float2 xz, float4 fp)
      {
         float2 rel = xz - fp.xy;
         return fp.w < 0.0 ? (length(rel) - fp.z) : SdBox2D(rel, fp.zw);
      }

      // Evaluates exact analytical multi-octave ocean chop & capillary ripple XZ slope with distance anti-aliasing (zero 8-bit quantization).
      // Inputs: xz - world XZ coordinate; surfClock - monotonic ocean surf phase; dist - camera distance.
      // Output: crisp analytical 2D water normal perturbation slope.
      float2 EvalAnalyticalOceanSlope(float2 xz, float surfClock, float dist)
      {
         float2 slope = float2(0.0, 0.0);
         float2 dirs[8] = {
            float2( 0.84, -0.54),
            float2( 0.52, -0.85),
            float2( 0.96,  0.28),
            float2(-0.34, -0.94),
            float2( 0.72,  0.69),
            float2(-0.82, -0.57),
            float2( 0.21, -0.98),
            float2(-0.62,  0.78)
         };
         float freqs[8]  = { 0.78, 1.24, 1.92, 2.85, 4.15, 5.90, 8.40, 11.80 };
         float speeds[8] = { 1.45, 1.88, 2.35, 2.90, 3.55, 4.25, 5.10, 6.05 };
         float amps[8]   = { 0.175, 0.140, 0.110, 0.084, 0.062, 0.044, 0.030, 0.020 };

         [unroll]
         for(int i = 0; i < 8; i++)
         {
            float k = freqs[i];
            float nyquistAtten = exp(-dist * k * 0.0022);
            float phase = dot(dirs[i], xz) * k - speeds[i] * surfClock + (float)i * 1.37;
            // Trochoidal sharpening: slightly sharper wave crests and flatter glossy troughs
            float s = sin(phase);
            float c = cos(phase);
            float dWave = c * (1.0 + 0.26 * s);
            slope += dirs[i] * (dWave * amps[i] * nyquistAtten);
         }
         return slope;
      }

      // Samples the half-resolution planar skyscraper reflection with an anisotropic 9-tap liquid-ripple Gaussian kernel.
      // Inputs: screenUv - base planar reflection UV; distort - ripple refraction offset; blurH - horizontal spread; blurV - vertical reflection spread.
      // Output: smooth, artifact-free linear HDR reflection color.
      float3 SampleWaterReflection(float2 screenUv, float2 distort, float blurH, float blurV)
      {
         float2 uv0 = screenUv + distort;
         float3 sum = uReflTex.Sample(uLinearClamp, clamp(uv0, ReflUvClampMin, ReflUvClampMax)).rgb * 0.22;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2( 0.0,  blurV * 0.65), ReflUvClampMin, ReflUvClampMax)).rgb * 0.14;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2( 0.0, -blurV * 0.65), ReflUvClampMin, ReflUvClampMax)).rgb * 0.14;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2( blurH,  blurV * 0.45), ReflUvClampMin, ReflUvClampMax)).rgb * 0.09;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2(-blurH,  blurV * 0.45), ReflUvClampMin, ReflUvClampMax)).rgb * 0.09;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2( blurH, -blurV * 0.45), ReflUvClampMin, ReflUvClampMax)).rgb * 0.09;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2(-blurH, -blurV * 0.45), ReflUvClampMin, ReflUvClampMax)).rgb * 0.09;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2( 0.0,  blurV * 1.45), ReflUvClampMin, ReflUvClampMax)).rgb * 0.07;
         sum += uReflTex.Sample(uLinearClamp, clamp(uv0 + float2( 0.0, -blurV * 1.45), ReflUvClampMin, ReflUvClampMax)).rgb * 0.07;
         return sum;
      }

      // Shades the dynamic midnight ocean with Gerstner + analytical micro-ripple normals, smooth half-res skyscraper reflections,
      // backlit subsurface crests, organic shoreline sea-foam collars, and crystal-clear foreground water dissolving into horizon mist.
      // Inputs: input - displaced world position, clip position, analytic wave normal, and wave height/crest/impact metadata.
      // Output: sanitized linear HDR ocean + fog radiance with opaque alpha.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 xz = input.WorldPos.xz;
         float3 camPos = uCamPosTime.xyz;
         float surfClock = uOceanClocks.y;
         float fogClock = uOceanClocks.z;
         float spike = uParams.x;
         float night = uParams.y;
         float load = saturate(uParams.z);
         int fpCount = min((int)(uParams.w + HalfScale), MaxBuildingFootprints);

         float3 V = normalize(camPos - input.WorldPos);
         float dist = length(camPos - input.WorldPos);
         float waveY = input.WaveMeta.x;
         float crestSteep = input.WaveMeta.y;
         float wallImpact = input.WaveMeta.z;

         // Per-pixel exact signed distance to nearest tower core, hardware wing, or circular HDD silo
         float dBuild = LargeSdfDistance;
         [loop]
         for(int i = 0; i < fpCount; i++)
         {
            float4 fp = uBuildingFootprints[i];
            if(fp.z > FootprintMinExtent)
            {
               dBuild = min(dBuild, SdFootprint2D(xz, fp));
            }
         }

         // Crisp analytical 8-wave capillary ripples + macro Gerstner normal (zero 8-bit texture quantization)
         float2 capSlope = EvalAnalyticalOceanSlope(xz, surfClock, dist);
         float capAmp = lerp(CapStrengthCalm, CapStrengthStorm, load) * exp(-dist * CapDistDecay);
         float3 N = normalize(input.WaveNorm + float3(capSlope.x * capAmp, 0.0, capSlope.y * capAmp));
         float NdotV = max(dot(N, V), MinNdotV);

         // Silky anisotropic 9-tap half-resolution skyscraper reflections distorted organically by liquid wave slopes
         float2 ndc = input.ClipPos.xy / max(input.ClipPos.w, SafeDivEpsilon);
         float2 screenUv = float2(ndc.x * HalfScale + HalfScale, HalfScale - ndc.y * HalfScale);
         float2 distort = float2(N.x * 1.10, N.z * 1.65) * lerp(ReflDistortCalm, ReflDistortStorm, load) * exp(-dist * ReflDistortDistDecay);
         float blurH = lerp(ReflBlurCalm, ReflBlurStorm, load);
         float blurV = blurH * ReflVertStretch;

         float3 refl = SampleWaterReflection(screenUv, distort, blurH, blurV);
         if(any(isnan(refl)) || any(isinf(refl)))
         {
            refl = float3(0.0, 0.0, 0.0);
         }
         refl = min(max(refl, 0.0), ReflMaxClamp);

         float3 R = reflect(-V, N);
         float3 skyRefl = lerp(SkyReflZenithTint, uSkyHorizon.rgb * SkyReflHorizonBoost, pow(max(1.0 - saturate(R.y), SafeDivEpsilon), 3.0));
         float fresnel = WaterF0 + (1.0 - WaterF0) * pow(max(1.0 - NdotV, SafeDivEpsilon), WaterFresnelExp);
         float reflAtten = lerp(ReflGainCalm, ReflGainStorm, load) * exp(-dist * ReflDistDecay);

         // Deep glossy obsidian-navy midnight water body + physically restrained backlit crest subsurface scattering
         float3 moonDir = normalize(MoonLightDir);
         float backlit = 0.30 + 0.70 * pow(saturate(dot(-V, moonDir)), 2.0);
         float sssMask = pow(saturate((waveY + SssHeightBias) * SssHeightScale), SssHeightExp) * (SssBaseGain + SssLoadGain * load) * backlit;
         float3 waterBody = lerp(DeepWaterTint, uFloorBase.rgb * 0.35, 0.20) + SssCrestTint * sssMask;
         float3 envRefl = max(refl, skyRefl * 0.42);
         float3 col = lerp(waterBody, envRefl, saturate(fresnel * 1.24 + 0.03) * reflAtten);

         // Dual-lobe Cook-Torrance GGX moonlight specular (crisp pinpoint glints + soft liquid moon-sheen across wave facets)
         float3 H = normalize(moonDir + V);
         float NdotH = max(dot(N, H), 0.0);
         float waterRough = clamp(lerp(WaterGgxRoughCalm, WaterGgxRoughStorm, load) + (1.0 - exp(-dist * WaterGgxDistRoughDecay)) * WaterGgxDistRoughGain, WaterGgxRoughCalm, 0.24);
         float a = waterRough * waterRough;
         float a2 = a * a;
         float ggxDenom = (NdotH * NdotH) * (a2 - 1.0) + 1.0;
         float ggxD = a2 / max(WaterGgxPi * ggxDenom * ggxDenom, SafeDivEpsilon);
         float wideRough = min(waterRough * 2.8, 0.46);
         float wa = wideRough * wideRough;
         float wa2 = wa * wa;
         float wideDenom = (NdotH * NdotH) * (wa2 - 1.0) + 1.0;
         float wideD = wa2 / max(WaterGgxPi * wideDenom * wideDenom, SafeDivEpsilon);
         float moonGlint = min((ggxD * WaterGgxMoonGain + wideD * 0.28) * (0.18 + 0.82 * fresnel), 1.60);
         col += MoonSpecColor * moonGlint;

         // Liquid moonlight reflection path shimmering across ocean ripples directly beneath the Internet Moon
         if(uSkyHorizon.w > 0.5)
         {
            float3 internetMoonDir = normalize(InternetMoonWorldPos - input.WorldPos);
            float3 internetMoonH = normalize(internetMoonDir + V);
            float iNdotH = max(dot(N, internetMoonH), 0.0);
            float iGgxDenom = (iNdotH * iNdotH) * (a2 - 1.0) + 1.0;
            float iGgxD = a2 / max(WaterGgxPi * iGgxDenom * iGgxDenom, SafeDivEpsilon);
            float iWideDenom = (iNdotH * iNdotH) * (wa2 - 1.0) + 1.0;
            float iWideD = wa2 / max(WaterGgxPi * iWideDenom * iWideDenom, SafeDivEpsilon);
            float internetMoonGlint = min((iGgxD * 0.42 + iWideD * 0.24) * (0.22 + 0.78 * fresnel), 1.35);
            col += MoonSpecColor * internetMoonGlint;
         }

         // Localized dynamic fleet tower light pools shimmering across wave troughs & crests
         float alertW = saturate(uAccentLightAlert.w);
         float primaryW = saturate(uAccentLightPrimary.w);
         float secondaryW = saturate(uAccentLightSecondary.w);
         float bottleneckPool = alertW > 0.005 ? (exp(-length(xz - uAccentLightAlert.xz) * BottleneckPoolDecay) * (BottleneckPoolBase + spike * BottleneckPoolSpike) * alertW) : 0.0;
         float primaryPool = primaryW > 0.005 ? (exp(-length(xz - uAccentLightPrimary.xz) * PrimaryPoolDecay) * PrimaryPoolGain * primaryW) : 0.0;
         float secondaryPool = secondaryW > 0.005 ? (exp(-length(xz - uAccentLightSecondary.xz) * SecondaryPoolDecay) * SecondaryPoolGain * secondaryW) : 0.0;
         float wavePoolShimmer = 0.55 + 0.55 * saturate(N.y * 0.5 + 0.5) + 0.35 * sssMask;
         col += (uCrimson.rgb * bottleneckPool + uBright.rgb * primaryPool + uSecondary.rgb * secondaryPool) * wavePoolShimmer;

         // Photorealistic multi-layer shoreline sea-foam collar & trailing surf lace hugging every building base
         float loadCurve = pow(max(load, 0.001), 1.25);
         float foamN1 = uNoiseTex.Sample(uLinearWrap, xz * SurfFoamScale1 + surfClock * SurfFoamDrift1).r;
         float foamN2 = uNoiseTex.Sample(uLinearWrap, xz * SurfFoamScale2 + surfClock * SurfFoamDrift2).g;
         float foamN3 = uNoiseTex.Sample(uLinearWrap, xz * SurfFoamScale3 + surfClock * SurfFoamDrift3).a;
         float foamCell = foamN1 * 0.40 + foamN2 * 0.36 + foamN3 * 0.24;
         float lacyBreakup = smoothstep(0.32, 0.74, foamN2 * 0.50 + foamN3 * 0.50) * (0.40 + 0.60 * foamN3);

         float dPos = max(dBuild, 0.0);
         float impactBoost = 0.45 + 0.70 * wallImpact;
         float innerWidth = lerp(SurfInnerWidthCalm, SurfInnerWidthStorm, loadCurve) * (0.78 + 0.40 * wallImpact);
         float apronWidth = lerp(SurfApronWidthCalm, SurfApronWidthStorm, loadCurve) * (0.72 + 0.48 * wallImpact);
         float surfWave = HalfScale + HalfScale * sin(dPos * SurfRingFreq - surfClock * SurfRingCarrierSpeed + foamN1 * 4.4);
         // Crisp frothy meniscus directly sealing the building-to-ocean contact seam + lacy trailing wave-wash apron
         float contactMeniscus = exp(-dPos * (2.6 - 0.9 * loadCurve)) * smoothstep(0.18, 0.66, foamCell + 0.26 + surfWave * 0.18) * SurfTightBoost * (0.65 + 0.35 * loadCurve);
         float surgingApron = (1.0 - smoothstep(0.0, apronWidth, dPos)) * smoothstep(SurfLacyMin, SurfLacyMax, foamCell + surfWave * 0.36 - dPos / max(apronWidth, 1.0) * 0.52)
            * lacyBreakup * lerp(SurfApronGainCalm, SurfApronGainStorm, loadCurve) * impactBoost;
         float buildingSurf = saturate(contactMeniscus + surgingApron);

         float stormFactor = smoothstep(WhitecapLoadStart, WhitecapLoadFull, load);
         float foamDistAtten = exp(-dist * 0.0046);
         float softCrestFoam = smoothstep(0.38, 0.80, foamN1 * 0.55 + foamN2 * 0.45);
         float openWhitecap = smoothstep(WhitecapCrestMin, WhitecapCrestMax, crestSteep + waveY * WhitecapHeightScale + (foamCell - 0.56) * 0.48)
            * softCrestFoam * stormFactor * WhitecapMaxGain * foamDistAtten;
         float totalFoam = saturate(buildingSurf * (0.58 + 0.42 * foamDistAtten) + openWhitecap);

         if(totalFoam > 0.005)
         {
            float3 foamCol = FoamBaseColor * (FoamAmbientLit + FoamLoadLit * load)
               + refl * 0.24
               + uCrimson.rgb * (bottleneckPool * 1.15)
               + uPrimary.rgb * (primaryPool * 1.10)
               + uSecondary.rgb * (secondaryPool * 1.05);
            foamCol *= (1.0 - night * FoamNightDim);
            col = lerp(col, foamCol, totalFoam);
         }

         // Crystal-clear foreground ocean + smooth Beer-Lambert coastal sea fog dissolving horizon seamlessly into sky mist
         float fogA = uNoiseTex.Sample(uLinearWrap, xz * SeaFogNoiseScaleA + float2(fogClock * SeaFogWindCarrier, -fogClock * SeaFogWindCarrier * 0.60)).r;
         float fogB = uNoiseTex.Sample(uLinearWrap, xz * SeaFogNoiseScaleB - float2(fogClock * SeaFogWindCarrier * 0.72, fogClock * SeaFogWindCarrier * 0.85)).g;
         float fogPatch = fogA * SeaFogWeightA + fogB * SeaFogWeightB;
         float wallMistBoost = (1.0 - smoothstep(0.0, SeaFogNearWallRange, dPos)) * SeaFogNearWallBoost;
         float nearClearFactor = 0.22 + 0.78 * smoothstep(26.0, 210.0, dist);
         float seaVeil = saturate((SeaFogBaseVeil + fogPatch * SeaFogPatchAmp + wallMistBoost) * nearClearFactor);
         seaVeil *= (1.0 - totalFoam * SeaFogFoamPunch) * (1.0 - saturate(waveY * 0.35) * SeaFogCrestPunch);

         float distFog = saturate(1.0 - exp(-pow(max(dist * FloorFogDensity, SafeDivEpsilon), FloorFogExp)));
         float radialFog = smoothstep(FloorFogRadiusStart, FloorFogRadiusEnd, length(xz));
         float horizonBlend = saturate(max(radialFog, smoothstep(0.45, 0.96, distFog)));
         float fogAmt = saturate(max(max(distFog, radialFog), seaVeil));

         float3 nearMistCol = lerp(uFogColor.rgb * 1.08, SeaMistTint, SeaMistTintMix);
         float3 skyHorizonExact = uSkyHorizon.rgb * FloorFogHorizonBoost;
         float3 baseFog = lerp(nearMistCol, skyHorizonExact, horizonBlend);
         baseFog += (uCrimson.rgb * bottleneckPool * 0.22 + uPrimary.rgb * primaryPool * 0.20 + uSecondary.rgb * secondaryPool * 0.18) * (1.0 - horizonBlend);
         baseFog *= (1.0 - night * NightFogDim);
         col = lerp(col, baseFog, fogAmt);

         return float4(min(max(col, 0.0), FloorHdrMaxClamp), 1.0);
      }
      """;

   /// <summary>
   /// Vertex shader for translucent inter-node optical link ribbons.
   /// </summary>
   public const string HighwayVertexSource = """
      static const float DoubleWaterLevelY = 4.4;

      cbuffer HighwayConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = mirrorY, y = spike, z = night, w = bottleneckBoost
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uFogColor;
         float4 uSatLinkOpacity0; // parcels 0..3
         float4 uSatLinkOpacity1; // parcels 4..6, w=1.0
      };

      struct VSIn
      {
         float3 Pos       : POSITION;
         float2 Uv        : TEXCOORD0;
         float  RouteU    : TEXCOORD1;
         float  LaneType  : TEXCOORD2;
         float  Congested : TEXCOORD3;
         float  IsConduit : TEXCOORD4;
      };

      struct VSOut
      {
         float4 Pos       : SV_POSITION;
         float3 WorldPos  : TEXCOORD0;
         float2 Uv        : TEXCOORD1;
         float4 RibbonInfo: TEXCOORD2; // x=routeU, y=laneType, z=congested, w=isConduit
      };

      // Projects optical ribbon vertices into clip space, mirroring Y during reflection passes.
      // Inputs: input - ribbon world position, cross/along UV, and route/lane telemetry metadata.
      // Output: clip position, world position, UV, and packed ribbon metadata.
      VSOut MainVS(VSIn input)
      {
         float3 p = input.Pos;
         if(uParams.x < 0.0)
         {
            p.y = DoubleWaterLevelY - p.y;
         }

         VSOut o;
         o.WorldPos = p;
         o.Uv = input.Uv;
         o.RibbonInfo = float4(input.RouteU, input.LaneType, input.Congested, input.IsConduit);
         o.Pos = mul(float4(p, 1.0), uVP);
         return o;
      }
      """;

   /// <summary>
   /// Pixel shader rendering delicate translucent gossamer optical energy links between fleet nodes.
   /// </summary>
   public const string HighwayPixelSource = """
      static const float StreamNoiseTexScale = 0.25;
      static const float HalfScale = 0.5;
      static const float DoubleScale = 2.0;

      static const float CongestedSmoothMin = 0.38;
      static const float CongestedSmoothMax = 0.94;
      static const float DistFadeDecay = 0.0012;
      static const float TerminalFadeLength = 0.09;
      static const float SoftEdgeInner = 0.04;
      static const float VeilGaussianExp = 1.65;
      static const float CoreWhisperExp = 3.2;
      static const float CoreWhisperWeight = 0.08;

      static const float ConduitThreshold = 0.5;
      static const float ConduitFlowSpeed = 1.65;
      static const float StandardFlowSpeed = 1.25;
      static const float CongestionSlowdown = 0.45;
      static const float WispAFreqX = 1.15;
      static const float WispAWaveFreqS = 0.028;
      static const float WispAWaveSpeed = 0.42;
      static const float WispAWaveAmp = 0.45;
      static const float WispAFreqS = 0.042;
      static const float WispBFreqX = 1.85;
      static const float WispBWaveFreqS = 0.038;
      static const float WispBWaveSpeed = 0.34;
      static const float WispBWaveAmp = 0.40;
      static const float WispBFreqS = 0.078;
      static const float WispBSpeedMul = 1.35;
      static const float WispBPhaseOffset = 7.3;
      static const float WispAWeight = 0.60;
      static const float WispBWeight = 0.40;
      static const float OrganicModMin = 0.24;
      static const float OrganicModMax = 0.86;

      static const float3 PrimaryStreamHighlight = float3(0.76, 0.90, 1.0);
      static const float PrimaryStreamHighlightMix = 0.30;
      static const float LaneTypeSecondaryMin = 0.5;
      static const float LaneTypeSecondaryMax = 1.5;
      static const float SecondaryStreamPrimaryMix = 0.42;
      static const float CongestedAmberGain = 0.84;
      static const float CongestedCrimsonGain = 1.02;

      static const float MirrorReflectionScale = 0.30;
      static const float VeilOrganicBase = 0.14;
      static const float VeilOrganicAmp = 0.86;
      static const float CoreOrganicBase = 0.18;
      static const float CoreOrganicAmp = 0.82;
      static const float ConduitAlphaGain = 0.25;
      static const float StandardAlphaGain = 0.14;
      static const float AlphaDiscardThresh = 0.002;
      static const float ConduitColorGain = 0.40;
      static const float StandardColorGain = 0.20;
      static const float SpikeBrightnessBoost = 0.14;
      static const float NightDimFactor = 0.22;
      static const float RibbonHdrMaxClamp = 0.68;

      static const float DoubleWaterLevelY = 4.4;

      cbuffer HighwayConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosTime;
         float4 uParams;      // x = mirrorY, y = spike, z = night, w = bottleneckBoost
         float4 uPrimary;
         float4 uBright;
         float4 uSecondary;
         float4 uAmber;
         float4 uCrimson;
         float4 uFogColor;
         float4 uSatLinkOpacity0; // parcels 0..3
         float4 uSatLinkOpacity1; // parcels 4..6, w=1.0
      };

      Texture2D uNoiseTex : register(t0);
      SamplerState uLinearWrap : register(s0);

      struct PSIn
      {
         float4 Pos       : SV_POSITION;
         float3 WorldPos  : TEXCOORD0;
         float2 Uv        : TEXCOORD1;
         float4 RibbonInfo: TEXCOORD2;
      };

      // Shades translucent gossamer optical energy links with pre-baked drift wisps and congestion tinting.
      // Inputs: input - world position, cross/along UVs, and route/lane/congestion attributes.
      // Output: premultiplied-style additive HDR stream color and soft alpha.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float x = input.Uv.x;
         float s = input.Uv.y;
         float u = input.RibbonInfo.x;
         float rawLaneType = input.RibbonInfo.y;
         float congested = input.RibbonInfo.z;
         float isConduit = input.RibbonInfo.w;

         float satLinkOpacity = 1.0;
         float laneType = rawLaneType;
         if(rawLaneType >= 9.5)
         {
            int satParcel = min(max((int)floor(rawLaneType / 10.0) - 1, 0), 6);
            laneType = rawLaneType - (float)(satParcel + 1) * 10.0;
            if(satParcel == 0) satLinkOpacity = uSatLinkOpacity0.x;
            else if(satParcel == 1) satLinkOpacity = uSatLinkOpacity0.y;
            else if(satParcel == 2) satLinkOpacity = uSatLinkOpacity0.z;
            else if(satParcel == 3) satLinkOpacity = uSatLinkOpacity0.w;
            else if(satParcel == 4) satLinkOpacity = uSatLinkOpacity1.x;
            else if(satParcel == 5) satLinkOpacity = uSatLinkOpacity1.y;
            else satLinkOpacity = uSatLinkOpacity1.z;
            if(satLinkOpacity < 0.004)
            {
               discard;
            }
         }

         float time = uCamPosTime.w;
         float mirrorY = uParams.x;
         float spike = uParams.y;
         float night = uParams.z;
         float bottleneckBoost = uParams.w;

         float congFactor = saturate(congested * bottleneckBoost) * smoothstep(CongestedSmoothMin, CongestedSmoothMax, u);
         float dist = length(uCamPosTime.xyz - input.WorldPos);
         float distFade = exp(-dist * DistFadeDecay);
         float termFade = smoothstep(0.0, TerminalFadeLength, u) * smoothstep(1.0, 1.0 - TerminalFadeLength, u);

         // Semi-transparent unstructured gossamer energy stream
         float d = (x - HalfScale) * DoubleScale;
         float softEdge = smoothstep(1.0, SoftEdgeInner, abs(d));
         float veil = exp(-d * d * VeilGaussianExp) * softEdge;
         float coreWhisper = exp(-d * d * CoreWhisperExp) * CoreWhisperWeight * softEdge;

         // Organic flowing drift wisps along the optical link via pre-baked noise texture
         float flowSpeed = (isConduit > ConduitThreshold ? ConduitFlowSpeed : StandardFlowSpeed) * (1.0 - congFactor * CongestionSlowdown);
         float2 wispUvA = float2(d * WispAFreqX + sin(s * WispAWaveFreqS - time * WispAWaveSpeed) * WispAWaveAmp, s * WispAFreqS - time * flowSpeed) * StreamNoiseTexScale;
         float2 wispUvB = float2(d * WispBFreqX - cos(s * WispBWaveFreqS + time * WispBWaveSpeed) * WispBWaveAmp, s * WispBFreqS - time * (flowSpeed * WispBSpeedMul) + WispBPhaseOffset) * StreamNoiseTexScale;
         float wispA = uNoiseTex.Sample(uLinearWrap, wispUvA).b;
         float wispB = uNoiseTex.Sample(uLinearWrap, wispUvB).a;
         float organicMod = smoothstep(OrganicModMin, OrganicModMax, wispA * WispAWeight + wispB * WispBWeight);

         float3 streamCol = lerp(uPrimary.rgb, PrimaryStreamHighlight, PrimaryStreamHighlightMix);
         if(laneType > LaneTypeSecondaryMin && laneType < LaneTypeSecondaryMax)
         {
            streamCol = lerp(uSecondary.rgb, uPrimary.rgb, SecondaryStreamPrimaryMix);
         }
         else if(laneType > LaneTypeSecondaryMax)
         {
            streamCol = lerp(uAmber.rgb * CongestedAmberGain, uCrimson.rgb * CongestedCrimsonGain, congFactor);
         }

         float mirrorScale = mirrorY < 0.0 ? MirrorReflectionScale : 1.0;
         float profile = (veil * (VeilOrganicBase + VeilOrganicAmp * organicMod) + coreWhisper * (CoreOrganicBase + CoreOrganicAmp * organicMod));
         float alpha = saturate(profile * termFade * distFade * (isConduit > ConduitThreshold ? ConduitAlphaGain : StandardAlphaGain) * mirrorScale * satLinkOpacity);
         if(alpha < AlphaDiscardThresh)
         {
            discard;
         }

         float3 col = streamCol * profile * (isConduit > ConduitThreshold ? ConduitColorGain : StandardColorGain) * termFade * distFade * mirrorScale * satLinkOpacity;
         col *= (1.0 + spike * SpikeBrightnessBoost) * (1.0 - night * NightDimFactor);
         col = min(max(col, 0.0), RibbonHdrMaxClamp);
         return float4(col, alpha);
      }
      """;

   /// <summary>
   /// Instanced vertex shader orienting camera-facing tangent-aligned quads for drifting optical data packets.
   /// </summary>
   public const string PacketVertexSource = """
      static const float SideLengthEpsilon = 1e-4;
      static const float3 FallbackSideAxis = float3(1.0, 0.0, 0.0);
      static const float HalfLengthScale = 0.5;
      static const float DoubleWaterLevelY = 4.4;

      cbuffer PacketConstants : register(b0)
      {
         row_major float4x4 uVP;
         float4 uCamPosMirror; // xyz = camPos, w = mirrorY
      };

      struct VSIn
      {
         float2 Quad   : POSITION;
         float3 IPos   : TEXCOORD0;
         float3 ITan   : TEXCOORD1;
         float2 ISize  : TEXCOORD2;
         float4 IColor : TEXCOORD3;
      };

      struct VSOut
      {
         float4 Pos   : SV_POSITION;
         float2 Local : TEXCOORD0;
         float4 Color : TEXCOORD1;
         float  Dist  : TEXCOORD2;
      };

      // Expands each instanced packet into a velocity-aligned camera-facing billboard quad.
      // Inputs: input - local quad corner and per-instance position, tangent, size, and color.
      // Output: clip position, local [-1..1] coordinates, instance color, and camera distance.
      VSOut MainVS(VSIn input)
      {
         float3 p = input.IPos;
         float3 t = normalize(input.ITan);
         if(uCamPosMirror.w < 0.0)
         {
            p.y = DoubleWaterLevelY - p.y;
            t.y = -t.y;
         }

         float3 camPos = uCamPosMirror.xyz;
         float3 toCam = normalize(camPos - p);
         float3 side = cross(t, toCam);
         float sl = length(side);
         side = sl > SideLengthEpsilon ? (side / sl) : FallbackSideAxis;

         float3 wp = p + t * (input.Quad.y * input.ISize.x * HalfLengthScale) + side * (input.Quad.x * input.ISize.y);
         VSOut o;
         o.Local = input.Quad;
         o.Color = input.IColor;
         o.Dist = length(camPos - wp);
         o.Pos = mul(float4(wp, 1.0), uVP);
         return o;
      }
      """;

   /// <summary>
   /// Pixel shader shaping instanced optical data packet motes with a bright head and feathered comet tail.
   /// </summary>
   public const string PacketPixelSource = """
      static const float HalfScale = 0.5;
      static const float SafeDivEpsilon = 1e-5;
      static const float TailRiseEnd = 0.72;
      static const float TailExponent = 1.35;
      static const float TailTipCut = 0.58;
      static const float HeadCenterU = 0.62;
      static const float HeadSharpness = 2.1;
      static const float AcrossCoreSharpness = 1.35;
      static const float AcrossHaloSharpness = 0.92;
      static const float EdgeFeatherX = 0.08;
      static const float EdgeFeatherY = 0.12;
      static const float TailIntensityWeight = 0.42;
      static const float HeadIntensityWeight = 0.54;
      static const float DistFadeDecay = 0.0030;
      static const float3 HeadHighlightColor = float3(0.84, 0.92, 0.98);
      static const float HeadHighlightMix = 0.26;
      static const float ColorOverallGain = 0.28;
      static const float PacketHdrMaxClamp = 0.52;
      static const float AlphaOverallGain = 0.22;
      static const float AlphaDiscardThresh = 0.003;

      struct PSIn
      {
         float4 Pos   : SV_POSITION;
         float2 Local : TEXCOORD0;
         float4 Color : TEXCOORD1;
         float  Dist  : TEXCOORD2;
      };

      // Shades a semi-transparent optical data packet mote with soft feathered tail and luminous head.
      // Inputs: input - local quad coordinates, instance RGBA color, and distance to camera.
      // Output: additive HDR packet color and alpha.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float u = input.Local.y * HalfScale + HalfScale;
         float tail = pow(max(smoothstep(0.0, TailRiseEnd, u), SafeDivEpsilon), TailExponent) * smoothstep(1.0, TailTipCut, u);
         float head = exp(-pow((u - HeadCenterU) * HeadSharpness, 2.0));
         float acrossCore = exp(-pow(input.Local.x * AcrossCoreSharpness, 2.0));
         float acrossHalo = exp(-pow(input.Local.x * AcrossHaloSharpness, 2.0));
         float edgeFeather = smoothstep(1.0, EdgeFeatherX, abs(input.Local.x)) * smoothstep(1.0, EdgeFeatherY, abs(input.Local.y));

         float core = (tail * TailIntensityWeight * acrossCore + head * HeadIntensityWeight * acrossHalo) * edgeFeather;
         float distFade = exp(-input.Dist * DistFadeDecay);
         float3 col = lerp(input.Color.rgb, HeadHighlightColor, head * acrossCore * HeadHighlightMix) * input.Color.a * core * distFade * ColorOverallGain;
         col = min(max(col, 0.0), PacketHdrMaxClamp);
         float alpha = saturate(core * distFade * AlphaOverallGain);
         if(alpha < AlphaDiscardThresh)
         {
            discard;
         }
         return float4(col, alpha);
      }
      """;

   /// <summary>
   /// Vertex shader transforming unit quads for holographic shockwaves, orbital rings, god-rays, mist plumes, and beacons.
   /// </summary>
   public const string FxVertexSource = """
      static const float DoubleWaterLevelY = 4.4;

      cbuffer FxConstants : register(b0)
      {
         row_major float4x4 uVP;
         row_major float4x4 uModel;
         float4 uParams;   // x = mirrorY, y = time, z = spike, w = param
         float4 uColorA;   // rgb = colorA, w = fxType (0..4)
         float4 uColorB;   // rgb = colorB, w = fadeScale (0..1)
         float4 uCamPos;   // xyz = camera world position, w = unused
      };

      struct VSIn
      {
         float3 Pos : POSITION;
         float2 Uv  : TEXCOORD0;
      };

      struct VSOut
      {
         float4 Pos      : SV_POSITION;
         float2 Uv       : TEXCOORD0;
         float3 WorldPos : TEXCOORD1;
      };

      // Transforms an FX billboard or ring quad vertex by its model and view-projection matrices.
      // Inputs: input - local quad position and UV.
      // Output: clip position, UV, and world-space coordinates (mirrored on Y during reflection passes).
      VSOut MainVS(VSIn input)
      {
         float4 wp = mul(float4(input.Pos, 1.0), uModel);
         if(uParams.x < 0.0)
         {
            wp.y = DoubleWaterLevelY - wp.y;
         }

         VSOut o;
         o.WorldPos = wp.xyz;
         o.Uv = input.Uv;
         o.Pos = mul(wp, uVP);
         return o;
      }
      """;

   /// <summary>
   /// Multi-effect pixel shader supporting shockwave rings, orbital rings, volumetric god-rays, mist plumes, and offline beacons.
   /// </summary>
   public const string FxPixelSource = """
      static const float SmoothstepCubicA = 3.0;
      static const float SmoothstepCubicB = 2.0;
      static const float FxNoiseTexScale = 0.25;
      static const float FxFineNoiseTexScale = 0.125;

      static const float DoubleScale = 2.0;
      static const float RoundHalfBias = 0.5;
      static const float SafeDivEpsilon = 1e-5;
      static const int FxTypeShockwave = 0;
      static const int FxTypeOrbitalRing = 1;
      static const int FxTypeGodRay = 2;
      static const int FxTypeMistPlume = 3;

      // Shockwave ring parameters (fxType == 0)
      static const float ShockwaveInnerRadius = 0.16;
      static const float ShockwaveSpinBase = 0.95;
      static const float ShockwaveSpinSpike = 0.55;
      static const float ShockwaveSpinPhaseMul = 2.1;
      static const float ShockwaveSwirl1AngFreq = 2.5;
      static const float ShockwaveSwirl1RadTwist = 4.5;
      static const float ShockwaveSwirl1RadFreq = 6.0;
      static const float ShockwaveSwirl1TimeSpeed = 1.1;
      static const float ShockwaveSwirl2AngFreq = 5.0;
      static const float ShockwaveSwirl2SpinMul = 1.4;
      static const float ShockwaveSwirl2RadTwist = 3.0;
      static const float ShockwaveSwirl2RadFreq = 9.0;
      static const float ShockwaveSwirl2TimeSpeed = 0.8;
      static const float ShockwaveRing1Center = 0.42;
      static const float ShockwaveRing1Sharp = 3.8;
      static const float ShockwaveRing1Weight = 0.58;
      static const float ShockwaveRing2Center = 0.66;
      static const float ShockwaveRing2Sharp = 3.4;
      static const float ShockwaveRing2Weight = 0.46;
      static const float ShockwaveRing3Center = 0.82;
      static const float ShockwaveRing3Sharp = 3.6;
      static const float ShockwaveRing3Weight = 0.30;
      static const float ShockwaveWaveSpeedBase = 0.16;
      static const float ShockwaveWaveSpeedSpike = 0.10;
      static const float ShockwaveWavePhaseStep = 0.33;
      static const float ShockwavePulseStartR = 0.26;
      static const float ShockwavePulseSpanR = 0.68;
      static const float ShockwavePulseSharp = 4.4;
      static const float ShockwavePulseWeight = 0.52;
      static const float ShockwaveArcSwirl1Weight = 0.62;
      static const float ShockwaveArcSwirl2Weight = 0.38;
      static const float ShockwaveArcMin = 0.24;
      static const float ShockwaveArcMax = 0.84;
      static const float ShockwaveBodyArcBase = 0.16;
      static const float ShockwaveBodyArcAmp = 0.84;
      static const float ShockwaveHaloOuter = 0.18;
      static const float ShockwaveHaloInnerEnd = 0.42;
      static const float ShockwaveHaloGain = 0.48;
      static const float ShockwaveIntensityBase = 0.42;
      static const float ShockwaveIntensitySpike = 0.24;
      static const float ShockwaveBlendRing1 = 0.35;
      static const float ShockwaveBlendPulse = 0.42;
      static const float ShockwaveBlendSwirl2 = 0.28;
      static const float ShockwaveColorGain = 0.08;
      static const float ShockwaveColorMax = 0.24;
      static const float ShockwaveAlphaGain = 0.06;
      static const float ShockwaveAlphaDiscard = 0.003;

      // Primary-host soft fog/cloud orbital halo parameters (fxType == 1)
      static const float OrbitalInnerRadius = 0.24;
      static const float OrbitalSpeedBase = 0.16;
      static const float OrbitalSpeedParam = 0.08;
      static const float OrbitalMainRadius = 0.66;
      static const float OrbitalMainSharp = 3.4;
      static const float OrbitalSubRadius = 0.52;
      static const float OrbitalSubSharp = 3.8;
      static const float OrbitalSubWeight = 0.48;
      static const float OrbitalSegFreq = 2.0;
      static const float OrbitalSegPhaseMul = 1.6;
      static const float OrbitalSegSmoothMin = -0.55;
      static const float OrbitalSegSmoothMax = 0.75;
      static const float OrbitalSegAmp = 0.52;
      static const float OrbitalSegBase = 0.48;
      static const float OrbitalColorGain = 0.07;
      static const float OrbitalColorMax = 0.20;
      static const float OrbitalValDiscard = 0.004;
      static const float OrbitalAlphaGain = 0.05;

      // Volumetric god-ray parameters (fxType == 2)
      static const float GodRayHorizExp = 2.2;
      static const float GodRayVertBottomFade = 0.28;
      static const float GodRayVertTopExp = 1.35;
      static const float GodRayTexBase = 0.72;
      static const float GodRayTexAmp = 0.28;
      static const float GodRayNoiseFreqX = 4.5;
      static const float GodRayNoisePhaseMul = 3.1;
      static const float GodRayNoiseFreqY = 2.2;
      static const float GodRayNoiseSpeed = 0.05;
      static const float GodRayDiscardThresh = 0.003;
      static const float GodRayGain = 0.30;
      static const float GodRayColorMax = 0.8;

      // Billowing low-altitude ground fog bank parameters (fxType == 3, premultiplied alpha blended)
      static const float MistCamFadeNear = 28.0;
      static const float MistCamFadeFar = 74.0;
      static const float MistRadialExp = 2.05;
      static const float MistWispUvScaleA = 2.4;
      static const float MistWispUvScaleB = 4.1;
      static const float MistWispSpeedX = 0.026;
      static const float MistWispLoadSpeedGain = 1.45;
      static const float MistWispPhaseMul = 4.7;
      static const float MistWispSpeedY = -0.010;
      static const float MistWispMin = 0.20;
      static const float MistWispMax = 0.84;
      static const float MistWispWeightA = 0.62;
      static const float MistWispWeightB = 0.38;
      static const float MistDensityBase = 0.34;
      static const float MistDensityLoadGain = 0.14;
      static const float MistFogBaseMix = 0.52;
      static const float3 MistScatterHighlight = float3(0.075, 0.102, 0.140);
      static const float MistScatterMix = 0.44;
      static const float MistDiscardThresh = 0.003;
      static const float MistColorMax = 0.68;

      // Offline lattice beacon parameters (fxType == 4)
      static const float BeaconPulseBase = 0.65;
      static const float BeaconPulseAmp = 0.35;
      static const float BeaconPulseSpeed = 2.6;
      static const float BeaconCoreExp = 72.0;
      static const float BeaconCoreGain = 1.15;
      static const float BeaconHaloExp = 6.5;
      static const float BeaconHaloGain = 0.42;
      static const float BeaconStreakExpY = 32.0;
      static const float BeaconStreakExpX = 4.2;
      static const float BeaconStreakGain = 0.28;
      static const float3 BeaconHotTint = float3(1.0, 0.62, 0.54);
      static const float BeaconCoreTintWeight = 0.35;
      static const float BeaconColorMax = 1.45;
      static const float BeaconAlphaGain = 0.85;

      static const float DoubleWaterLevelY = 4.4;

      cbuffer FxConstants : register(b0)
      {
         row_major float4x4 uVP;
         row_major float4x4 uModel;
         float4 uParams;   // x = mirrorY, y = time, z = spike, w = param
         float4 uColorA;   // rgb = colorA, w = fxType (0..4)
         float4 uColorB;   // rgb = colorB, w = fadeScale (0..1)
         float4 uCamPos;   // xyz = camera world position, w = unused
      };

      Texture2D uNoiseTex : register(t0);
      SamplerState uLinearWrap : register(s0);

      struct PSIn
      {
         float4 Pos      : SV_POSITION;
         float2 Uv       : TEXCOORD0;
         float3 WorldPos : TEXCOORD1;
      };

      // Dispatches procedural additive shading by fxType using pre-baked tileable FBM noise lookups.
      // Inputs: input - billboard UV and world position.
      // Output: additive linear HDR effect color and opacity.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 p = input.Uv * DoubleScale - 1.0;
         float r = length(p);
         float ang = atan2(p.y, p.x);
         float time = uParams.y;
         float spike = uParams.z;
         float param = uParams.w;
         int fxType = (int)(uColorA.w + RoundHalfBias);

         if(fxType == FxTypeShockwave)
         {
            if(r > 1.0 || r < ShockwaveInnerRadius)
            {
               discard;
            }
            float spin = time * (ShockwaveSpinBase + spike * ShockwaveSpinSpike) + param * ShockwaveSpinPhaseMul;
            float2 swUv1 = float2(ang * ShockwaveSwirl1AngFreq - spin + r * ShockwaveSwirl1RadTwist, r * ShockwaveSwirl1RadFreq - time * ShockwaveSwirl1TimeSpeed) * FxNoiseTexScale;
            float2 swUv2 = float2(ang * ShockwaveSwirl2AngFreq + spin * ShockwaveSwirl2SpinMul - r * ShockwaveSwirl2RadTwist, r * ShockwaveSwirl2RadFreq + time * ShockwaveSwirl2TimeSpeed) * FxFineNoiseTexScale;
            float sw = uNoiseTex.Sample(uLinearWrap, swUv1).r;
            float sw2 = uNoiseTex.Sample(uLinearWrap, swUv2).g;

            float ring1 = exp(-pow((r - ShockwaveRing1Center) * ShockwaveRing1Sharp, 2.0));
            float ring2 = exp(-pow((r - ShockwaveRing2Center) * ShockwaveRing2Sharp, 2.0));
            float ring3 = exp(-pow((r - ShockwaveRing3Center) * ShockwaveRing3Sharp, 2.0));
            float waveR = frac(time * (ShockwaveWaveSpeedBase + spike * ShockwaveWaveSpeedSpike) + param * ShockwaveWavePhaseStep);
            float pulseRing = exp(-pow((r - (ShockwavePulseStartR + waveR * ShockwavePulseSpanR)) * ShockwavePulseSharp, 2.0)) * (1.0 - waveR);

            float arcs = smoothstep(ShockwaveArcMin, ShockwaveArcMax, sw * ShockwaveArcSwirl1Weight + sw2 * ShockwaveArcSwirl2Weight);
            float body = (ring1 * ShockwaveRing1Weight + ring2 * ShockwaveRing2Weight + ring3 * ShockwaveRing3Weight + pulseRing * ShockwavePulseWeight) * (ShockwaveBodyArcBase + ShockwaveBodyArcAmp * arcs);
            float halo = smoothstep(1.0, ShockwaveHaloOuter, r) * smoothstep(ShockwaveInnerRadius, ShockwaveHaloInnerEnd, r) * sw * ShockwaveHaloGain;

            float fade = saturate(uColorB.w);
            float smoothFade = fade * fade * (SmoothstepCubicA - SmoothstepCubicB * fade);
            float intensity = (body + halo) * (ShockwaveIntensityBase + spike * ShockwaveIntensitySpike) * smoothFade;
            float3 col = min(lerp(uColorA.rgb, uColorB.rgb, saturate(ring1 * ShockwaveBlendRing1 + pulseRing * ShockwaveBlendPulse + sw2 * ShockwaveBlendSwirl2)) * intensity * ShockwaveColorGain, ShockwaveColorMax);
            float alpha = saturate(intensity * ShockwaveAlphaGain);
            if(alpha < ShockwaveAlphaDiscard)
            {
               discard;
            }
            return float4(col, alpha);
         }

         if(fxType == FxTypeOrbitalRing)
         {
            if(r > 1.0 || r < OrbitalInnerRadius)
            {
               discard;
            }
            // Soft cloud/mist atmospheric halo swirling around the spire (zero hard ring lines)
            float a = ang + time * (OrbitalSpeedBase + param * OrbitalSpeedParam);
            float radialFeather = smoothstep(1.0, 0.70, r) * smoothstep(OrbitalInnerRadius, OrbitalInnerRadius + 0.28, r);
            float rMain = exp(-pow((r - OrbitalMainRadius) * OrbitalMainSharp, 2.0));
            float rSub = exp(-pow((r - OrbitalSubRadius) * OrbitalSubSharp, 2.0)) * OrbitalSubWeight;
            float2 cloudUvA = float2(a * 0.42 + param * 1.7, r * 1.4 - time * 0.06) * FxNoiseTexScale;
            float2 cloudUvB = float2(-a * 0.68 + time * 0.05, r * 2.2 + param * 2.3) * FxFineNoiseTexScale;
            float wisp = uNoiseTex.Sample(uLinearWrap, cloudUvA).r * 0.60 + uNoiseTex.Sample(uLinearWrap, cloudUvB).g * 0.40;
            float cloudMod = smoothstep(0.22, 0.84, wisp);
            float segMask = smoothstep(OrbitalSegSmoothMin, OrbitalSegSmoothMax, sin(a * OrbitalSegFreq + param * OrbitalSegPhaseMul)) * OrbitalSegAmp + OrbitalSegBase;
            float val = (rMain + rSub) * radialFeather * cloudMod * segMask;
            if(val < OrbitalValDiscard)
            {
               discard;
            }
            float3 col = min(lerp(uColorA.rgb, uColorB.rgb, wisp * 0.65) * val * OrbitalColorGain, OrbitalColorMax);
            return float4(col, saturate(val * OrbitalAlphaGain));
         }

         if(fxType == FxTypeGodRay)
         {
            float horizFade = pow(max(SafeDivEpsilon, 1.0 - abs(p.x)), GodRayHorizExp);
            float vertFade = smoothstep(0.0, GodRayVertBottomFade, input.Uv.y) * pow(max(SafeDivEpsilon, 1.0 - input.Uv.y), GodRayVertTopExp);
            float2 rayUv = float2(input.Uv.x * GodRayNoiseFreqX + param * GodRayNoisePhaseMul, input.Uv.y * GodRayNoiseFreqY - time * GodRayNoiseSpeed) * FxNoiseTexScale;
            float rayTex = GodRayTexBase + GodRayTexAmp * uNoiseTex.Sample(uLinearWrap, rayUv).b;
            float val = horizFade * vertFade * rayTex * param;
            if(val < GodRayDiscardThresh)
            {
               discard;
            }
            return float4(min(uColorA.rgb * val * GodRayGain, GodRayColorMax), saturate(val * GodRayGain));
         }

         if(fxType == FxTypeMistPlume)
         {
            if(r > 1.0)
            {
               discard;
            }
            float fleetLoad = saturate(uCamPos.w);
            float distToCam = length(input.WorldPos - uCamPos.xyz);
            float camFade = smoothstep(MistCamFadeNear, MistCamFadeFar, distToCam);
            float radFade = pow(max(SafeDivEpsilon, 1.0 - r), MistRadialExp);
            float driftScale = 1.0 + fleetLoad * MistWispLoadSpeedGain;
            float2 mistUvA = (input.Uv * MistWispUvScaleA + float2(time * MistWispSpeedX * driftScale + param * MistWispPhaseMul, time * MistWispSpeedY)) * FxNoiseTexScale;
            float2 mistUvB = (input.Uv * MistWispUvScaleB + float2(-time * MistWispSpeedX * 0.72 * driftScale + param * 2.3, time * MistWispSpeedY * 1.4)) * FxNoiseTexScale;
            float wisp = uNoiseTex.Sample(uLinearWrap, mistUvA).r * MistWispWeightA + uNoiseTex.Sample(uLinearWrap, mistUvB).g * MistWispWeightB;
            float density = saturate(radFade * smoothstep(MistWispMin, MistWispMax, wisp) * (MistDensityBase + fleetLoad * MistDensityLoadGain) * camFade * saturate(uColorB.w));
            if(density < MistDiscardThresh)
            {
               discard;
            }
            float3 fogTint = lerp(lerp(uColorA.rgb, uColorB.rgb * 1.45, MistFogBaseMix), MistScatterHighlight, MistScatterMix);
            return float4(min(fogTint * density, MistColorMax), density);
         }

         if(r > 1.0)
         {
            discard;
         }
         float pulse = BeaconPulseBase + BeaconPulseAmp * sin(time * BeaconPulseSpeed);
         float core = exp(-r * r * BeaconCoreExp) * BeaconCoreGain;
         float haloB = exp(-r * BeaconHaloExp) * BeaconHaloGain;
         float streak = exp(-abs(p.y) * BeaconStreakExpY) * exp(-abs(p.x) * BeaconStreakExpX) * BeaconStreakGain;
         float beaconVal = (core + haloB + streak) * pulse;
         float3 beaconCol = min(lerp(uColorA.rgb, BeaconHotTint, saturate(core * BeaconCoreTintWeight)) * beaconVal, BeaconColorMax);
         return float4(beaconCol, saturate(beaconVal * BeaconAlphaGain));
      }
      """;

   /// <summary>
   /// Pixel shader extracting soft-knee high-luminance highlights for the dual-scale bloom pyramid.
   /// </summary>
   public const string BrightPassPixelSource = """
      static const float SceneInputMaxClamp = 2.2;
      static const float3 Rec709LumaWeights = float3(0.2126, 0.7152, 0.0722);
      static const float BloomSoftKnee = 0.22;
      static const float BloomThreshold = 0.88;
      static const float KneeDoubleScale = 2.0;
      static const float KneeQuadScale = 4.0;
      static const float SafeDivEpsilon = 1e-4;
      static const float BrightOutputMaxClamp = 1.4;

      Texture2D uScene : register(t0);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      // Extracts above-threshold HDR highlights using a smooth quadratic soft-knee response curve.
      // Inputs: input - fullscreen pixel UV.
      // Output: clamped bloom prefilter RGB radiance with opaque alpha.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float3 c = uScene.Sample(uLinearClamp, input.Uv).rgb;
         if(any(isnan(c)) || any(isinf(c)))
         {
            return float4(0.0, 0.0, 0.0, 1.0);
         }
         c = min(max(c, 0.0), SceneInputMaxClamp);
         float lum = dot(c, Rec709LumaWeights);
         float rq = clamp(lum - BloomThreshold + BloomSoftKnee, 0.0, KneeDoubleScale * BloomSoftKnee);
         rq = (rq * rq) / (KneeQuadScale * BloomSoftKnee + SafeDivEpsilon);
         float w = max(rq, lum - BloomThreshold) / max(lum, SafeDivEpsilon);
         return float4(min(c * max(w, 0.0), BrightOutputMaxClamp), 1.0);
      }
      """;

   /// <summary>
   /// Pixel shader performing a hardware-bilinear 5-tap separable Gaussian blur mathematically equivalent to a 9-tap kernel.
   /// </summary>
   public const string BlurPixelSource = """
      static const float BilinearWeight0 = 0.227027;
      static const float BilinearWeight1 = 0.3162162;
      static const float BilinearOffset1 = 1.3846154;
      static const float BilinearWeight2 = 0.0702703;
      static const float BilinearOffset2 = 3.2307692;

      cbuffer BlurConstants : register(b0)
      {
         float4 uDir; // xy = blur step direction
      };

      Texture2D uTex : register(t0);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      // Convolves the bound texture with a 5-tap hardware-bilinear separable Gaussian kernel equivalent to 9 taps.
      // Inputs: input - fullscreen pixel UV.
      // Output: blurred linear RGB color with opaque alpha.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 off1 = uDir.xy * BilinearOffset1;
         float2 off2 = uDir.xy * BilinearOffset2;
         float3 sum = uTex.Sample(uLinearClamp, input.Uv).rgb * BilinearWeight0;
         sum += (uTex.Sample(uLinearClamp, input.Uv + off1).rgb + uTex.Sample(uLinearClamp, input.Uv - off1).rgb) * BilinearWeight1;
         sum += (uTex.Sample(uLinearClamp, input.Uv + off2).rgb + uTex.Sample(uLinearClamp, input.Uv - off2).rgb) * BilinearWeight2;
         return float4(sum, 1.0);
      }
      """;

   /// <summary>
   /// Final post-processing pixel shader combining chromatic aberration, dual-scale bloom, ACES/HDR tone mapping, vignette, dithering, and cached Direct2D HUD overlay.
   /// </summary>
   public const string CompositePixelSource = """
      static const float AcesA = 2.51;
      static const float AcesB = 0.03;
      static const float AcesC = 2.43;
      static const float AcesD = 0.59;
      static const float AcesE = 0.14;

      static const float3 Rec709LumaWeights = float3(0.2126, 0.7152, 0.0722);
      static const float HdrHighlightKnee = 0.85;
      static const float HdrHighlightRolloff = 0.45;
      static const float SafeDivEpsilon = 1e-4;
      static const float GammaEpsilon = 1e-5;
      static const float SrgbGamma = 2.2;

      static const float3 InterleavedDitherMagic = float3(0.06711056, 0.00583715, 52.9829189);
      static const float HalfScale = 0.5;
      static const float ChromaticAberrationStrength = 0.0014;
      static const float BloomTightWeight = 0.16;
      static const float BloomWideWeight = 0.18;
      static const float HdrActiveThreshold = 0.5;
      static const float HdrSceneClamp = 6.0;
      static const float SdrSceneClamp = 3.0;
      static const float HdrBloomClamp = 2.4;
      static const float SdrBloomClamp = 1.2;
      static const float ExposureBase = 1.10;
      static const float ExposureNightAtten = 0.14;
      static const float VignetteInner = 0.30;
      static const float VignetteOuter = 1.08;
      static const float2 VignetteAspectScale = float2(1.16, 1.04);
      static const float HdrVignetteFloor = 0.54;
      static const float SdrVignetteFloor = 0.66;
      static const float SrgbInvGamma = 1.0 / 2.2;
      static const float SdrDitherAmplitude = 0.003;

      cbuffer CompositeConstants : register(b0)
      {
         float4 uParams;        // x = time, y = night, z = luminanceScale, w = hdrPeakScale (0 = SDR, >0 = scRGB linear HDR peak)
         float4 uResolution;    // xy = width, height, z = hdrPaperWhiteScale, w = unused
         float4 uVirtualUvRect; // xy = virtual UV offset, zw = virtual UV scale (for seamless multi-monitor vignette/CA)
         float4 uHudParams;     // reserved for post-process parity
      };

      Texture2D uScene      : register(t0);
      Texture2D uBloomTight : register(t1);
      Texture2D uBloomWide  : register(t2);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos : SV_POSITION;
         float2 Uv  : TEXCOORD0;
      };

      // Applies the fitted ACES filmic tone-mapping curve to linear HDR radiance.
      // Inputs: x - linear HDR RGB color.
      // Output: tone-mapped RGB color in [0, 1].
      float3 AcesFilm(float3 x)
      {
         return saturate((x * (AcesA * x + AcesB)) / (x * (AcesC * x + AcesD) + AcesE));
      }

      // Extended-range HDR filmic tone mapper preserving linear midtones and specular highlights up to peakNits/80.
      // Inputs: x - linear HDR RGB color; paperWhite - scRGB paper-white multiplier; peak - scRGB peak ceiling.
      // Output: linear scRGB HDR color clamped at peak.
      float3 HdrFilmicToneMap(float3 x, float paperWhite, float peak)
      {
         float3 baseLinear = AcesFilm(x) * paperWhite;
         float lum = dot(x, Rec709LumaWeights);
         float excess = max(0.0, lum - HdrHighlightKnee);
         float boost = (excess / (1.0 + excess * HdrHighlightRolloff)) * max(0.0, peak - paperWhite);
         float3 chroma = x / max(lum, SafeDivEpsilon);
         return min(baseLinear + chroma * boost, float3(peak, peak, peak));
      }

      // Evaluates temporal-free interleaved gradient noise to eliminate 8-bit SDR banding without flicker.
      // Inputs: pixelPos - screen-space pixel coordinates.
      // Output: zero-mean dither offset in [-0.5, 0.5).
      float InterleavedDither(float2 pixelPos)
      {
         return frac(InterleavedDitherMagic.z * frac(dot(pixelPos, InterleavedDitherMagic.xy))) - HalfScale;
      }

      // Composites scene radiance, dual-scale bloom, panoramic chromatic aberration, vignette, and HDR/SDR output encoding.
      // Inputs: input - fullscreen pixel UV.
      // Output: final display-ready scRGB HDR or gamma-encoded sRGB SDR color.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         float2 virtualUv = uVirtualUvRect.xy + input.Uv * uVirtualUvRect.zw;
         float2 centered = virtualUv - HalfScale;
         float r2 = dot(centered, centered);
         float2 caOff = centered * (ChromaticAberrationStrength * r2);

         float3 hdr;
         hdr.r = uScene.Sample(uLinearClamp, input.Uv + caOff).r;
         hdr.g = uScene.Sample(uLinearClamp, input.Uv).g;
         hdr.b = uScene.Sample(uLinearClamp, input.Uv - caOff).b;

         float3 bloom = uBloomTight.Sample(uLinearClamp, input.Uv).rgb * BloomTightWeight
            + uBloomWide.Sample(uLinearClamp, input.Uv).rgb * BloomWideWeight;

         if(any(isnan(hdr)) || any(isinf(hdr)))
         {
            hdr = float3(0.0, 0.0, 0.0);
         }
         if(any(isnan(bloom)) || any(isinf(bloom)))
         {
            bloom = float3(0.0, 0.0, 0.0);
         }

         float hdrPeak = uParams.w;
         float hdrClamp = hdrPeak > HdrActiveThreshold ? HdrSceneClamp : SdrSceneClamp;
         float bloomClamp = hdrPeak > HdrActiveThreshold ? HdrBloomClamp : SdrBloomClamp;
         float3 col = min(max(hdr, 0.0), hdrClamp) + min(max(bloom, 0.0), bloomClamp);
         col *= (ExposureBase - uParams.y * ExposureNightAtten);

         float vig = 1.0 - smoothstep(VignetteInner, VignetteOuter, length(centered * VignetteAspectScale));

         if(hdrPeak > HdrActiveThreshold)
         {
            float paperWhite = max(1.0, uResolution.z);
            col = HdrFilmicToneMap(col, paperWhite, hdrPeak);
            col *= lerp(HdrVignetteFloor, 1.0, vig);
            col *= uParams.z;
            return float4(max(col, 0.0), 1.0);
         }

         col = AcesFilm(col);
         col = pow(max(col, GammaEpsilon), SrgbInvGamma);
         col *= lerp(SdrVignetteFloor, 1.0, vig);
         col *= uParams.z;
         col += InterleavedDither(input.Uv * uResolution.xy) * SdrDitherAmplitude;
         return float4(saturate(col), 1.0);
      }
      """;

   /// <summary>
   /// HLSL vertex shader transforming sub-pixel screen-space HUD sprite and leader-line vertices into clip space.
   /// </summary>
   public const string HudSpriteVertexSource = """
      static const float NdcScale = 2.0;
      static const float OneVal = 1.0;
      static const float ZeroVal = 0.0;

      cbuffer HudSpriteConstants : register(b0)
      {
         float4 uViewport; // xy = width, height; z = hdrHudLinearScale (0 = SDR, >0 = linear scRGB HDR); w = unused
      };

      struct VSIn
      {
         float2 PosPx : POSITION;
         float2 Uv    : TEXCOORD0;
         float4 Color : COLOR0;
      };

      struct VSOut
      {
         float4 Pos   : SV_POSITION;
         float2 Uv    : TEXCOORD0;
         float4 Color : COLOR0;
      };

      // Projects continuous floating-point pixel coordinates into Direct3D NDC for smooth 165+ FPS HUD motion.
      // Inputs: input - screen-pixel position, atlas UV (negative U for solid/AA geometry), and RGBA tint.
      // Output: clip-space vertex attributes for HudSpritePS.
      VSOut MainVS(VSIn input)
      {
         VSOut o;
         float2 invSize = OneVal / max(uViewport.xy, float2(OneVal, OneVal));
         float ndcX = (input.PosPx.x * invSize.x) * NdcScale - OneVal;
         float ndcY = OneVal - (input.PosPx.y * invSize.y) * NdcScale;
         o.Pos = float4(ndcX, ndcY, ZeroVal, OneVal);
         o.Uv = input.Uv;
         o.Color = input.Color;
         return o;
      }
      """;

   /// <summary>
   /// HLSL pixel shader compositing bilinear-filtered cached HUD text sprites, overlay panels, and anti-aliased leader lines in SDR or scRGB HDR.
   /// </summary>
   public const string HudSpritePixelSource = """
      static const float ZeroVal = 0.0;
      static const float OneVal = 1.0;
      static const float HudAlphaEpsilon = 0.002;
      static const float SafeDivEpsilon = 1e-4;
      static const float GammaEpsilon = 1e-5;
      static const float SrgbGamma = 2.2;
      static const float HdrActiveThreshold = 0.1;
      static const float AaLineModeThreshold = -1.5;
      static const float AaLineInnerEdge = 0.42;

      cbuffer HudSpriteConstants : register(b0)
      {
         float4 uViewport; // xy = width, height; z = hdrHudLinearScale (0 = SDR, >0 = linear scRGB HDR); w = unused
      };

      Texture2D uHudAtlas : register(t0);
      SamplerState uLinearClamp : register(s0);

      struct PSIn
      {
         float4 Pos   : SV_POSITION;
         float2 Uv    : TEXCOORD0;
         float4 Color : COLOR0;
      };

      // Evaluates either a bilinear-filtered premultiplied HUD atlas sprite or an analytically anti-aliased solid vector quad.
      // Inputs: input - interpolated screen position, atlas UV (U < 0 selects solid/AA vector mode), and sRGB tint.
      // Output: premultiplied RGBA color in scRGB linear HDR or gamma-encoded sRGB ready for (One, InvSrcAlpha) blending.
      float4 MainPS(PSIn input) : SV_TARGET
      {
         if(input.Uv.x >= ZeroVal)
         {
            float4 tex = uHudAtlas.Sample(uLinearClamp, input.Uv);
            float alpha = saturate(tex.a * input.Color.a);
            if(alpha <= HudAlphaEpsilon)
            {
               discard;
            }

            if(uViewport.z > HdrActiveThreshold)
            {
               float3 unpremul = saturate((tex.rgb / max(tex.a, SafeDivEpsilon)) * input.Color.rgb);
               float3 linearRgb = pow(max(unpremul, GammaEpsilon), SrgbGamma) * uViewport.z;
               return float4(linearRgb * alpha, alpha);
            }

            return float4(tex.rgb * input.Color.rgb * input.Color.a, alpha);
         }

         float edgeCoverage = OneVal;
         if(input.Uv.x < AaLineModeThreshold)
         {
            edgeCoverage = OneVal - smoothstep(AaLineInnerEdge, OneVal, abs(input.Uv.y));
         }

         float solidAlpha = saturate(input.Color.a * edgeCoverage);
         if(solidAlpha <= HudAlphaEpsilon)
         {
            discard;
         }

         if(uViewport.z > HdrActiveThreshold)
         {
            float3 linearRgb = pow(max(input.Color.rgb, GammaEpsilon), SrgbGamma) * uViewport.z;
            return float4(linearRgb * solidAlpha, solidAlpha);
         }

         return float4(input.Color.rgb * solidAlpha, solidAlpha);
      }
      """;

   /// <summary>
   /// Compiles an HLSL shader source string into Direct3D bytecode with process-wide caching across multi-monitor renderers.
   /// </summary>
   public static ReadOnlyMemory<byte> Compile(string source, string entryPoint, string profile, string debugName)
   {
      string cacheKey = string.Concat(debugName, "|", entryPoint, "|", profile);
      return s_bytecodeCache.GetOrAdd(cacheKey, _ => CompileUncached(source, entryPoint, profile, debugName));
   }

   /// <summary>
   /// Invokes the D3DCompiler runtime to compile an HLSL shader source string without checking the bytecode cache.
   /// </summary>
   private static ReadOnlyMemory<byte> CompileUncached(string source, string entryPoint, string profile, string debugName)
   {
      Result result = Compiler.Compile(
         source,
         entryPoint,
         debugName,
         profile,
         out Blob? bytecode,
         out Blob? errorBlob);

      if(result.Failure || bytecode is null)
      {
         string errorText = errorBlob is not null ? errorBlob.AsString() : result.ToString();
         errorBlob?.Dispose();
         bytecode?.Dispose();
         throw new InvalidOperationException($"HLSL compile failed for {debugName} ({entryPoint}/{profile}): {errorText}");
      }

      using(bytecode)
      using(errorBlob)
      {
         return bytecode.AsBytes().ToArray();
      }
   }

   /// <summary>
   /// Compiles all 17 Metropolis vertex and pixel shaders to verify syntax and semantic validity, returning the shader count.
   /// </summary>
   public static int ValidateAllShaders()
   {
      (string Name, string Source, string Entry, string Profile)[] entries =
      [
         ("FullscreenVS", FullscreenVertexSource, "MainVS", "vs_5_0"),
         ("SkyPS", SkyPixelSource, "MainPS", "ps_5_0"),
         ("BuildingVS", BuildingVertexSource, "MainVS", "vs_5_0"),
         ("BuildingPS", BuildingPixelSource, "MainPS", "ps_5_0"),
         ("FloorVS", FloorVertexSource, "MainVS", "vs_5_0"),
         ("FloorPS", FloorPixelSource, "MainPS", "ps_5_0"),
         ("HighwayVS", HighwayVertexSource, "MainVS", "vs_5_0"),
         ("HighwayPS", HighwayPixelSource, "MainPS", "ps_5_0"),
         ("PacketVS", PacketVertexSource, "MainVS", "vs_5_0"),
         ("PacketPS", PacketPixelSource, "MainPS", "ps_5_0"),
         ("FxVS", FxVertexSource, "MainVS", "vs_5_0"),
         ("FxPS", FxPixelSource, "MainPS", "ps_5_0"),
         ("BrightPassPS", BrightPassPixelSource, "MainPS", "ps_5_0"),
         ("BlurPS", BlurPixelSource, "MainPS", "ps_5_0"),
         ("CompositePS", CompositePixelSource, "MainPS", "ps_5_0"),
         ("HudSpriteVS", HudSpriteVertexSource, "MainVS", "vs_5_0"),
         ("HudSpritePS", HudSpritePixelSource, "MainPS", "ps_5_0"),
      ];

      foreach((string name, string source, string entry, string profile) in entries)
      {
         ReadOnlyMemory<byte> bytes = Compile(source, entry, profile, name);
         if(bytes.Length == 0)
         {
            throw new InvalidOperationException($"Shader {name} compiled to empty bytecode.");
         }
      }

      return entries.Length;
   }
}
