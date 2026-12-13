using System.Diagnostics;
using System.Drawing.Imaging;
using System.Globalization;
using System.Numerics;
using System.Runtime.InteropServices;
using SharpGen.Runtime;
using Vigilia.Core;
using Vortice;
using Vortice.Direct2D1;
using Vortice.Direct3D;
using Vortice.Direct3D11;
using Vortice.DirectWrite;
using Vortice.DXGI;
using Vortice.Mathematics;
using D2D1AlphaMode = Vortice.DCommon.AlphaMode;
using D2D1FactoryType = Vortice.Direct2D1.FactoryType;
using D2D1PixelFormat = Vortice.DCommon.PixelFormat;
using D3D11Blend = Vortice.Direct3D11.Blend;
using D3D11BlendDescription = Vortice.Direct3D11.BlendDescription;
using D3D11BlendOperation = Vortice.Direct3D11.BlendOperation;
using D3D11FeatureLevel = Vortice.Direct3D.FeatureLevel;
using D3D11FillMode = Vortice.Direct3D11.FillMode;
using D3D11InputElementDescription = Vortice.Direct3D11.InputElementDescription;
using D3D11MapFlags = Vortice.Direct3D11.MapFlags;
using DWriteFontStretch = Vortice.DirectWrite.FontStretch;
using DWriteFontStyle = Vortice.DirectWrite.FontStyle;
using DWriteFontWeight = Vortice.DirectWrite.FontWeight;
using DWriteTextAlignment = Vortice.DirectWrite.TextAlignment;

namespace Vigilia.Windows;

/// <summary>
/// Direct3D 11 + Direct2D/DirectWrite renderer for the 3D Grand Mainframe Metropolis scene and telemetry HUD overlay.
/// </summary>
internal sealed class MetropolisD3D11Renderer : IDisposable
{
   private const int MinViewportDimension = 16;
   private const int MaxTrackedHeroSlots = 16;
   private const int MaxTrackedCalloutSlots = 24;
   private const float UnsetUiScale = -1f;
   private const float UnsetElapsedSeconds = -1f;
   private const float HdrPaperWhiteScale = 2.15f;
   private const float HdrPeakScale = 4.50f;
   private const float SdrPeakScale = 0.0f;
   private const float HdrHudLinearScale = 1.75f;
   private const float MinHdrPaperWhite = 0.5f;
   private const int RgbaChannelCount = 4;
   private const float SrgbGamma = 2.2f;
   private const float MaxByteChannelFloat = 255f;
   private const byte OpaqueByteAlpha = 255;
   private const uint VSyncPresentInterval = 1;
   private const float MirrorPassReflectionSign = -1.0f;
   private const float MirrorPassPrimarySign = 1.0f;
   private const int PreviewOverlayMinWidth = 320;
   private const uint FullscreenTriangleVertexCount = 3;
   private const uint QuadVertexCount = 6;
   private const float FloorHalfExtent = 1150f;
   private const int OceanGridCells = 160;
   private const float OceanGridLinearWeight = 0.24f;
   private const float OceanGridCubicWeight = 0.76f;
   private const int MaxBuildingFootprints = 64;
   private const int MaxHeroTelemetrySlots = 16;
   private const int MaxSatelliteSlots = 8;
   private const float NoGpuSentinel = -1.0f;
   private const float FleetLoadRiseRate = 1.25f;
   private const float FleetLoadDecayRate = 0.65f;
   private const float OceanWaveSpeedCalm = 0.52f;
   private const float OceanWaveSpeedStorm = 1.95f;
   private const float OceanSurfSpeedCalm = 0.65f;
   private const float OceanSurfSpeedStorm = 1.85f;
   private const float OceanFogSpeedCalm = 0.55f;
   private const float OceanFogSpeedStorm = 1.65f;
   private const int ConstantBufferAlignMask = 15;
   private const uint PreferredMsaaSampleCount = 2u;
   private const uint SingleSampleCount = 1u;
   private const uint SingleMipLevel = 1u;
   private const uint SingleArraySlice = 1u;
   private const uint DefaultSampleQuality = 0u;
   private const float StandardDpi = 96f;
   private const int MaxOffscreen3DEdge = 2560;
   private const int MaxOverlayCacheEdge = 2560;
   private const int CalloutAtlasWidth = 2048;
   private const int CalloutAtlasHeight = 1536;
   private const float CalloutAtlasGutterPx = 6f;
   private const float CalloutAtlasPadPx = 4f;
   private const float DiamondAtlasCellSize = 32f;
   private const float DiamondAtlasHalfExtent = 9f;
   private const int MaxHudSpriteQuads = 128;
   private const int MaxHudSpriteVertices = MaxHudSpriteQuads * (int)QuadVertexCount;
   private const float HudSpriteAaLineModeU = -2.0f;
   private const float HudSpriteLineAaInner = 0.42f;
   private const float HudSpriteMinLineHalfWidthPx = 1.15f;
   private const float HudSpriteMinLineLengthPx = 0.5f;
   private const float BannerBoxExtraWidth = 32f;
   private const float CalloutAtlasInvWidth = 1.0f / CalloutAtlasWidth;
   private const float CalloutAtlasInvHeight = 1.0f / CalloutAtlasHeight;
   private const int ReflectionTargetDivisor = 2;
   private const int ReflectionUpdateIntervalFrames = 1;
   private const int BloomTightTargetDivisor = 4;
   private const int BloomWideTargetDivisor = 8;
   private const float HudRefreshIntervalSeconds = 0.45f;
   private const float UnsetHudRefreshTime = -10.0f;
   private const int NoiseTextureSize = 256;
   private const int NoiseCloudBasePeriod = 4;
   private const int NoiseCloudFinePeriod = 8;
   private const int NoisePuddleMacroPeriod = 4;
   private const int NoiseRippleMicroPeriod = 12;
   private const int NoiseCloudOctaves = 5;
   private const int NoiseFineOctaves = 4;
   private const uint NoiseSeedCloud = 1013u;
   private const uint NoiseSeedFine = 4099u;
   private const uint NoiseSeedMacro = 7919u;
   private const uint NoiseSeedMicro = 15485u;
   private const uint NoiseHashMulX = 374761393u;
   private const uint NoiseHashMulY = 668265263u;
   private const uint NoiseHashMulSeed = 2246822519u;
   private const uint NoiseHashXor1 = 61u;
   private const uint NoiseHashMul2 = 9u;
   private const uint NoiseHashMul3 = 0x27d4eb2du;
   private const uint NoiseHashMask = 0x00FFFFFFu;
   private const float NoiseHashInvScale = 1.0f / 16777216.0f;
   private const int ScrimBitmapSize = 256;
   private const float ScrimVertFeatherFrac = 0.14f;
   private const uint FlipSwapChainBufferCount = 2;
   private const uint FallbackSwapChainBufferCount = 1;
   private const uint SwapChainBackBufferIndex = 0;

   private const int VertexOffset0 = 0;
   private const int VertexOffset8 = 8;
   private const int VertexOffset12 = 12;
   private const int VertexOffset16 = 16;
   private const int VertexOffset20 = 20;
   private const int VertexOffset24 = 24;
   private const int VertexOffset28 = 28;
   private const int VertexOffset32 = 32;
   private const int VertexBufferSlot = 0;
   private const int InstanceBufferSlot = 1;
   private const int InstanceDataStepRate = 1;

   private const int HeroSlotPrimaryHost = 0;
   private const int HeroSlotBottleneckPeer = 1;
   private const int HeroSlotSecondaryPeer = 2;
   private const int HeroSlotTertiaryPeer = 3;
   private const int HeroSlotOfflineLattice = 4;

   private const float BottleneckHotThreshold = 0.5f;
   private const float SpikeBoostThreshold = 0.2f;
   private const float BottleneckActiveBoost = 1.0f;
   private const float BottleneckIdleBoost = 0.25f;

   private const int FxTypeShockwave = 0;
   private const int FxTypeOrbitalRing = 1;
   private const int FxTypeGodRay = 2;
   private const int FxTypeMistPlume = 3;
   private const int FxTypeOfflineBeacon = 4;
   private const float OfflineBeaconHeightOffset = 3.4f;
   private const float OfflineBeaconSize = 13.5f;
   private const float ShockwaveMinHotFade = 0.004f;
   private const float ShockwaveRadiusScaleBase = 0.78f;
   private const float ShockwaveRadiusScaleRange = 0.22f;
   private const float ShockwaveTowerRadiusNorm = 10.0f;
   private const float ShockwaveTowerScaleMin = 0.72f;
   private const float ShockwaveTowerScaleMax = 1.38f;
   private const float ShockwaveRing0HeightRatio = 0.36f;
   private const float ShockwaveRing0BaseRadius = 30.0f;
   private const float ShockwaveRing0SpikeRadius = 6.0f;
   private const float ShockwaveRing0TiltX = 0.04f;
   private const float ShockwaveRing0TiltZ = -0.05f;
   private const float ShockwaveRing0Phase = 0.0f;
   private const float ShockwaveRing1HeightRatio = 0.43f;
   private const float ShockwaveRing1BaseRadius = 39.0f;
   private const float ShockwaveRing1SpikeRadius = 8.0f;
   private const float ShockwaveRing1TiltX = -0.05f;
   private const float ShockwaveRing1TiltZ = 0.04f;
   private const float ShockwaveRing1Phase = 1.0f;
   private const float ShockwaveRing2HeightRatio = 0.50f;
   private const float ShockwaveRing2BaseRadius = 24.0f;
   private const float ShockwaveRing2SpikeRadius = 5.0f;
   private const float ShockwaveRing2TiltX = 0.03f;
   private const float ShockwaveRing2TiltZ = 0.03f;
   private const float ShockwaveRing2Phase = 2.0f;

   private const float OrbitalTowerRadiusNorm = 10.5f;
   private const float OrbitalTowerScaleMin = 0.75f;
   private const float OrbitalTowerScaleMax = 1.35f;
   private const float OrbitalRing0HeightRatio = 0.90f;
   private const float OrbitalRing0BaseRadius = 14.5f;
   private const float OrbitalRing0TiltX = 0.18f;
   private const float OrbitalRing0TiltZ = -0.14f;
   private const float OrbitalRing0Phase = 0.0f;
   private const float OrbitalRing1HeightRatio = 0.95f;
   private const float OrbitalRing1BaseRadius = 11.8f;
   private const float OrbitalRing1TiltX = -0.22f;
   private const float OrbitalRing1TiltZ = 0.16f;
   private const float OrbitalRing1Phase = 1.4f;
   private const float OrbitalRing2HeightRatio = 0.85f;
   private const float OrbitalRing2BaseRadius = 16.5f;
   private const float OrbitalRing2TiltX = 0.08f;
   private const float OrbitalRing2TiltZ = 0.10f;
   private const float OrbitalRing2Phase = 2.8f;

   private const float GodRayNightAttenuation = 0.3f;
   private const float MistPlumeAspectRatio = 0.52f;

   private const float ThermalMaxDeltaSeconds = 0.25f;
   private const float ThermalRampStartLoad = 0.78f;
   private const float ThermalRampLoadSpan = 0.12f;
   private const float SmoothstepCubicA = 3f;
   private const float SmoothstepCubicB = 2f;
   private const float ThermalNonBottleneckScale = 0.55f;
   private const float ThermalWarmupRate = 0.85f;
   private const float ThermalCooldownRate = 0.42f;
   private const float ThermalZeroSnapEpsilon = 0.002f;

   private const float BloomTightOffsetPx = 1.35f;
   private const float BloomWidePass1OffsetPx = 2.0f;

   private const float UiReferenceHeight = 1080.0f;
   private const float MinUiScale = 0.72f;
   private const float MaxUiScale = 2.4f;
   private const float UiScaleRebuildEpsilon = 0.01f;
   private const float LabelBoldFontSize = 13.0f;
   private const float MissionTitleFontSize = 18.0f;
   private const float SectionHeaderFontSize = 12.0f;
   private const float FleetNodeFontSize = 13.5f;
   private const float FleetMetricFontSize = 12.0f;
   private const float AgentFontSize = 14.0f;
   private const float StreamFontSize = 13.5f;
   private const float BannerFontSize = 18.0f;
   private const float HotkeyFontSize = 11.0f;
   private const float TextMeasureMaxWidth = 2400f;
   private const float TextMeasureMaxHeight = 64f;

   private const int OverlayMinViewportWidth = 640;
   private const int OverlayMinViewportHeight = 360;
   private const float OverlayMarginBase = 28f;
   private const float OverlayMinWidth = 320f;
   private const float OverlayMinHeight = 220f;
   private const float OverlayWidthRatio = 0.56f;
   private const float OverlayHeightRatio = 0.60f;
   private const float CompactOverlayWidthRatio = 0.44f;
   private const float CompactOverlayHeightRatio = 0.38f;
   private const float OverlayVisibilityPadX = 88f;
   private const float OverlayVisibilityPadY = 56f;
   private const float OverlayExclusionPad = 32f;
   private const float OffscreenExclusionMin = -100f;
   private const float OffscreenExclusionMax = -99f;
   private const float OverlayMissionGap = 11f;
   private const float OverlayBand2Gap = 15f;
   private const float OverlayBand3Gap = 14f;
   private const float OverlayMinStreamHeight = 80f;

   private const float ScrimLeftPad = 56f;
   private const float ScrimRightPad = 84f;
   private const float ScrimTopPad = 12f;
   private const float ScrimBottomPad = 14f;
   private const float ScrimFeatherSpan = 40f;
   private const float ScrimSdrBaseR = 0.005f;
   private const float ScrimSdrBaseG = 0.010f;
   private const float ScrimSdrBaseB = 0.020f;
   private const float ScrimStop1Position = 0.09f;
   private const float ScrimStop1Alpha = 0.72f;
   private const float ScrimStop2Position = 0.80f;
   private const float ScrimStop2Alpha = 0.56f;
   private const float ScrimStop3Position = 0.93f;
   private const float ScrimStop3Alpha = 0.18f;

   private const float SectionHeaderHeight = 18f;
   private const float SectionDividerStrokeWidth = 1.0f;
   private const float FleetHeaderAlpha = 0.90f;
   private const float FleetDividerAlpha = 0.30f;
   private const float FleetDividerWidthRatio = 0.96f;
   private const float FleetRowTopGap = 7f;
   private const int MaxFleetColumns = 5;
   private const float FleetColumnGap = 12f;
   private const float FleetPulseBase = 0.60f;
   private const float FleetPulseAmp = 0.40f;
   private const float FleetPulseSpeed = 4.5f;
   private const float FleetBandRowHeight = 56f;
   private const float FleetDotRadius = 3.6f;
   private const float FleetDotCenterY = 8.5f;
   private const float FleetDotBottleneckBaseAlpha = 0.65f;
   private const float FleetDotBottleneckPulseAlpha = 0.35f;
   private const float FleetDotOfflineAlpha = 0.45f;
   private const float FleetDotOnlineAlpha = 0.95f;
   private const float FleetNameOffsetX = 12f;
   private const float FleetMinNameWidth = 40f;
   private const int FleetMaxNameLength = 12;
   private const float FleetNameHeight = 18f;
   private const float FleetNameAlpha = 0.96f;
   private const float FleetBadgeGap = 6f;
   private const float FleetBadgeMaxOffsetRatio = 0.56f;
   private const float FleetBadgeMinFitWidth = 44f;
   private const float FleetBadgeOverflowPad = 8f;
   private const float FleetBadgeOffsetY = 1f;
   private const float FleetBadgeMinWidth = 40f;
   private const float FleetBadgeExtraWidth = 6f;
   private const float FleetBadgeHeight = 16f;
   private const float FleetBadgeBaseAlpha = 0.78f;
   private const float FleetBadgePulseAlpha = 0.22f;
   private const float FleetLine2Y = 19f;
   private const float FleetLine3Y = 35f;
   private const float FleetBarY = 52f;
   private const float FleetBarMinHeight = 2.5f;
   private const float FleetBarHeight = 3.2f;
   private const float FleetMetricHeight = 16f;
   private const float FleetBarWidthRatio = 0.92f;
   private const float FleetSplitBarGap = 5f;
   private const float FleetStateTextAlpha = 0.86f;
   private const float FleetOfflineBarDim = 0.52f;
   private const float FleetComputeTextAlpha = 0.94f;
   private const float FleetMemTextAlpha = 0.82f;
   private const float FleetRamTotalValidThreshold = 0.5f;
   private const float PercentMax = 100f;
   private const int HighUtilizationThreshold = 85;
   private const float ProgressBarMinFillPx = 0.5f;
   private const float ProgressBarFillAlpha = 0.90f;
   private const float ProgressBarTrackAlpha = 0.36f;
   private const float ProgressBarTrackR = 0.18f;
   private const float ProgressBarTrackG = 0.26f;
   private const float ProgressBarTrackB = 0.36f;

   private const float MissionCharWidth = 11.2f;
   private const int MissionPrefixCharReserve = 18;
   private const int MissionMinHeadlineChars = 38;
   private const int MissionMaxHeadlineChars = 108;
   private const float MissionTitleHeight = 26f;
   private const float MissionTitleAlpha = 0.96f;
   private const float MissionHeaderAlpha = 0.88f;
   private const float MissionDividerAlpha = 0.26f;
   private const float MissionDividerWidthRatio = 0.82f;
   private const float AgentRowTopGap = 6f;
   private const float AgentRowStep = 21.5f;
   private const int MaxAgentRows = 4;
   private const int CompactMaxAgentRows = 2;
   private const int NightCompletedMaxTitleChars = 78;
   private const float NightCompletedAlpha = 0.88f;
   private const float AgentPulseBase = 0.55f;
   private const float AgentPulseAmp = 0.45f;
   private const float AgentPulseSpeed = 5.0f;
   private const float AgentDotRadius = 3.5f;
   private const float AgentDotCenterX = 5f;
   private const float AgentDotCenterY = 9.5f;
   private const float AgentDotRunningBaseAlpha = 0.48f;
   private const float AgentDotRunningPulseAlpha = 0.52f;
   private const float AgentDotIdleAlpha = 0.65f;
   private const int AgentMaxTitleChars = 64;
   private const float AgentTextOffsetX = 15f;
   private const float AgentPrefixPad = 8f;
   private const float AgentMinTitleWidth = 80f;
   private const float AgentTailMinGap = 20f;
   private const float AgentPrefixAlpha = 0.95f;
   private const float AgentTitleAlpha = 0.95f;
   private const float AgentTailAlpha = 0.86f;
   private const float StandbyRowAlpha = 0.76f;
   private const int NightWatchDigestMinChars = 28;
   private const int NightWatchDigestReserveChars = 18;

   private const float StreamHeaderAlpha = 0.84f;
   private const float StreamDividerAlpha = 0.28f;
   private const float StreamDividerWidthRatio = 0.96f;
   private const float StreamRowTopGap = 6f;
   private const float StreamRowStep = 19.5f;
   private const int StreamMinRows = 8;
   private const int StreamMaxRows = 20;
   private const int CompactStreamMinRows = 4;
   private const int CompactStreamMaxRows = 6;
   private const float StreamPulseBase = 0.50f;
   private const float StreamPulseAmp = 0.50f;
   private const float StreamPulseSpeed = 5.2f;
   private const float StreamMaxRowAlpha = 0.96f;
   private const float StreamRowAlphaDecay = 0.38f;
   private const float StreamMinRowAlpha = 0.56f;
   private const int StreamMaxProjectChars = 11;
   private const float StreamDotRadius = 3.1f;
   private const float StreamDotCenterX = 4.5f;
   private const float StreamDotCenterY = 8.8f;
   private const float StreamDotBaseAlpha = 0.55f;
   private const float StreamDotPulseAlpha = 0.45f;
   private const float StreamDotMinAlpha = 0.25f;
   private const float StreamColTimeOffset = 14f;
   private const float StreamColTimeWidth = 74f;
   private const float StreamColVerbStep = 76f;
   private const float StreamColVerbWidth = 56f;
   private const float StreamColProjStep = 58f;
   private const float StreamColProjWidth = 104f;
   private const float StreamColSummaryStep = 108f;
   private const float StreamMinSummaryWidth = 120f;
   private const float StreamSummaryCharWidth = 8.0f;
   private const int StreamMinSummaryChars = 36;
   private const int StreamMaxSummaryChars = 112;
   private const float StreamTimeAlphaFactor = 0.76f;
   private const float StreamVerbAlphaBoost = 1.06f;
   private const float StreamVerbMinAlpha = 0.35f;
   private const float StreamProjAlphaFactor = 0.88f;
   private const float StreamSummaryAlphaFactor = 0.95f;
   private const float FallbackRowBaseAlpha = 0.92f;
   private const float FallbackRowAlphaStep = 0.08f;
   private const float FallbackTimeAlphaFactor = 0.74f;
   private const float FallbackProjAlphaFactor = 0.86f;
   private const float FallbackSummaryAlphaFactor = 0.92f;
   private const int MaxOpsVerbLength = 5;

   private const float CalloutPadX = 24f;
   private const float CalloutPadY = 20f;
   private const float CalloutLabelHeight = 20f;
   private const float CalloutTipHeightOffset = 1.5f;
   private const float CalloutLabelHeightOffset = 8.5f;
   private const float CalloutMinTipY = -20f;
   private const float CalloutBottomCullPad = 48f;
   private const float CalloutBottomClampPad = 52f;
   private const float CalloutTextTopGap = 2f;
   private const float CalloutRectPadLeft = 6f;
   private const float CalloutRectPadTop = 4f;
   private const float CalloutRectPadRight = 10f;
   private const float CalloutRectPadBottom = 10f;
   private const float CalloutLineMinOffsetY = 6f;
   private const float CalloutLineMaxLengthY = 44f;
   private const float CalloutLineEndOffsetY = 5f;
   private const float CalloutLineStrokeWidth = 1.1f;
   private const float CalloutDiamondHalf = 3.0f;
   private const float CalloutDiamondCenterOffsetY = 4.5f;
   private const float CalloutDiamondRotationRad = MathF.PI * 0.25f;
   private const float CalloutShadowOffset = 1.2f;
   private const float CalloutTextExtraWidth = 16f;
   private const float CalloutShadowExtraHeight = 2f;
   private const float CalloutNameExtraWidth = 10f;
   private const float CalloutScrimPadX = 14f;
   private const float CalloutScrimPadY = 5f;
   private const float CalloutScrimAlpha = 0.76f;
   private const float CalloutFadeDurationSeconds = 0.25f;
   private const float CalloutFadeMaxDeltaSeconds = 0.15f;
   private const float CalloutFadeVisibleEpsilon = 0.005f;

   private const float HotkeyMargin = 24f;
   private const float HotkeyHeight = 18f;
   private const float HotkeySwaySpeedX = 0.045f;
   private const float HotkeySwayAmpX = 32f;
   private const float HotkeySwaySpeedY = 0.035f;
   private const float HotkeySwayAmpY = 4f;
   private const float HotkeyBottomOffsetY = 6f;
   private const float HotkeyShadowOffset = 1f;
   private const float HotkeyTextAlpha = 0.64f;

   private const double FpsSmoothingHistoryWeight = 0.88;
   private const double FpsSmoothingSampleWeight = 0.12;
   private const double FpsMinDeltaSeconds = 0.001;
   private const double FpsMaxDeltaSeconds = 1.0;
   private const double FpsMaxDisplayCap = 240.0;
   private const double FpsMinVisible = 0.5;
   private const double CaptureSyntheticFps = 60.0;
   private const float FpsMargin = 24f;
   private const float FpsHeight = 18f;
   private const float FpsSwaySpeedX = 0.042f;
   private const float FpsSwayAmpX = 24f;
   private const float FpsSwaySpeedY = 0.031f;
   private const float FpsSwayAmpY = 5f;
   private const float FpsTopOffsetY = 8f;
   private const float FpsTextAlpha = 0.72f;
   private const float FpsBoxExtraWidth = 16f;

   private const float BannerTopMargin = 24f;
   private const float BannerHeight = 30f;
   private const float BannerShadowOffset = 1.2f;
   private const float BannerTextAlpha = 0.92f;

   private const float ShadowTextOffset = 1.2f;
   private const float ShadowTextAlphaScale = 0.95f;
   private const float ShadowTextMaxAlpha = 0.94f;
   private const float ShadowTextBaseR = 0.006f;
   private const float ShadowTextBaseG = 0.012f;
   private const float ShadowTextBaseB = 0.024f;
   private const float HalfFactor = 0.5f;

   private static readonly Vector3 s_offlineBeaconColorA = new(1.0f, 0.12f, 0.05f);
   private static readonly Vector3 s_offlineBeaconColorB = new(1.0f, 0.85f, 0.80f);
   private static readonly Vector3 s_shockwaveHotColorB = new(1.0f, 0.24f, 0.03f);
   private static readonly Vector3 s_mistCrimsonScale = new(0.52f, 0.30f, 0.20f);
   private static readonly Vector3 s_mistBrightScale = new(0.32f, 0.40f, 0.48f);
   private static readonly Vector3 s_mistPrimaryScale = new(0.28f, 0.33f, 0.40f);
   private static readonly Vector3 s_mistSecondaryScale = new(0.22f, 0.36f, 0.30f);
   private static readonly Vector3 s_mistHorizonScale = new(1.12f, 1.22f, 1.32f);

   private static readonly RgbaColor s_bottleneckLineColor = new(1f, 0.30f, 0.21f, 0.60f);
   private static readonly RgbaColor s_offlineLineColor = new(1f, 0.32f, 0.26f, 0.45f);
   private static readonly RgbaColor s_verbAgentColor = new(0.62f, 0.90f, 1.0f, 1.0f);
   private static readonly RgbaColor s_verbToolColor = new(0.42f, 0.76f, 0.98f, 1.0f);
   private static readonly RgbaColor s_verbChkptColor = new(0.24f, 0.90f, 0.78f, 1.0f);
   private static readonly RgbaColor s_toneStandbyColor = new(0.56f, 0.72f, 0.88f, 0.88f);
   private static readonly RgbaColor s_toneOfflineColor = new(1f, 0.34f, 0.28f, 0.88f);

   private static readonly Color4 s_opaqueWhite = new(1f, 1f, 1f, 1f);
   private static readonly Color4 s_clearBlack = new(0f, 0f, 0f, 1f);
   private static readonly Color4 s_clearTransparent = new(0f, 0f, 0f, 0f);
   private static readonly Color4 s_calloutShadowColor = new(0.008f, 0.015f, 0.03f, 0.92f);
   private static readonly Color4 s_hotkeyShadowColor = new(0.004f, 0.008f, 0.016f, 0.78f);
   private static readonly Color4 s_bannerShadowColor = new(0.01f, 0.02f, 0.04f, 0.90f);

   private static readonly (float HeightRatio, float BaseRadius, float SpikeRadius, float TiltX, float TiltZ, float Phase)[] s_shockwaveRingSpecs =
   [
      (ShockwaveRing0HeightRatio, ShockwaveRing0BaseRadius, ShockwaveRing0SpikeRadius, ShockwaveRing0TiltX, ShockwaveRing0TiltZ, ShockwaveRing0Phase),
      (ShockwaveRing1HeightRatio, ShockwaveRing1BaseRadius, ShockwaveRing1SpikeRadius, ShockwaveRing1TiltX, ShockwaveRing1TiltZ, ShockwaveRing1Phase),
      (ShockwaveRing2HeightRatio, ShockwaveRing2BaseRadius, ShockwaveRing2SpikeRadius, ShockwaveRing2TiltX, ShockwaveRing2TiltZ, ShockwaveRing2Phase),
   ];

   private static readonly (float HeightRatio, float BaseRadius, float TiltX, float TiltZ, float Phase)[] s_orbitalRingSpecs =
   [
      (OrbitalRing0HeightRatio, OrbitalRing0BaseRadius, OrbitalRing0TiltX, OrbitalRing0TiltZ, OrbitalRing0Phase),
      (OrbitalRing1HeightRatio, OrbitalRing1BaseRadius, OrbitalRing1TiltX, OrbitalRing1TiltZ, OrbitalRing1Phase),
      (OrbitalRing2HeightRatio, OrbitalRing2BaseRadius, OrbitalRing2TiltX, OrbitalRing2TiltZ, OrbitalRing2Phase),
   ];

   private static readonly (string Verb, string Project, string Summary)[] s_fallbackOpsRows =
   [
      ("EXEC", "Vigilia", "d3d11-4xmsaa-pbr-interior-mapping pipeline online"),
      ("EDIT", "Vigilia", "windows/src/Vigilia.Windows/MetropolisShaders.cs"),
      ("AGENT", "Fleet", "listening on SSE http://127.0.0.1:19773/v1/stream"),
      ("TOOL", "Vigilia", "real-entity constellation + translucent optical links"),
      ("CHKPT", "Vigilia", "fleet citadels synchronized with tailscale peers"),
   ];

   private readonly MetropolisSceneData _scene;
   private readonly PacketInstanceData[] _packetInstances;
   private readonly string _fontFamilyName;
   private readonly uint _hdrMsaaSampleCount;

   private readonly ID3D11Device _device;
   private readonly ID3D11DeviceContext _context;
   private readonly IDXGISwapChain1 _swapChain;
   private readonly Format _swapChainFormat;
   private readonly bool _isHdrActive;
   private readonly float _hdrPaperWhiteScale;
   private readonly float _hdrPeakScale;
   private readonly ID2D1Factory1 _d2dFactory;
   private readonly ID2D1Device _d2dDevice;
   private readonly ID2D1DeviceContext _d2dContext;
   private readonly IDWriteFactory _dwriteFactory;
   private readonly ID2D1SolidColorBrush _brush;

   private ID3D11VertexShader _fullscreenVs = null!;
   private ID3D11PixelShader _skyPs = null!;
   private ID3D11VertexShader _buildingVs = null!;
   private ID3D11PixelShader _buildingPs = null!;
   private ID3D11InputLayout _buildingLayout = null!;
   private ID3D11VertexShader _floorVs = null!;
   private ID3D11PixelShader _floorPs = null!;
   private ID3D11InputLayout _floorLayout = null!;
   private ID3D11VertexShader _highwayVs = null!;
   private ID3D11PixelShader _highwayPs = null!;
   private ID3D11InputLayout _highwayLayout = null!;
   private ID3D11VertexShader _packetVs = null!;
   private ID3D11PixelShader _packetPs = null!;
   private ID3D11InputLayout _packetLayout = null!;
   private ID3D11VertexShader _fxVs = null!;
   private ID3D11PixelShader _fxPs = null!;
   private ID3D11InputLayout _fxLayout = null!;
   private ID3D11PixelShader _brightPassPs = null!;
   private ID3D11PixelShader _blurPs = null!;
   private ID3D11PixelShader _compositePs = null!;
   private ID3D11VertexShader _hudSpriteVs = null!;
   private ID3D11PixelShader _hudSpritePs = null!;
   private ID3D11InputLayout _hudSpriteLayout = null!;

   private ID3D11RasterizerState _rasterCullBack = null!;
   private ID3D11RasterizerState _rasterCullFront = null!;
   private ID3D11RasterizerState _rasterCullNone = null!;
   private ID3D11DepthStencilState _depthDisabled = null!;
   private ID3D11DepthStencilState _depthReadWrite = null!;
   private ID3D11DepthStencilState _depthReadOnly = null!;
   private ID3D11BlendState _blendOpaque = null!;
   private ID3D11BlendState _blendAdditive = null!;
   private ID3D11BlendState _blendPremulAlpha = null!;
   private ID3D11SamplerState _linearClampSampler = null!;
   private ID3D11SamplerState _linearWrapSampler = null!;
   private ID3D11Texture2D _noiseTex = null!;
   private ID3D11ShaderResourceView _noiseSrv = null!;
   private ID2D1Bitmap1? _scrimBitmap;

   private ID3D11Buffer _skyCb = null!;
   private ID3D11Buffer _buildingCb = null!;
   private ID3D11Buffer _floorCb = null!;
   private ID3D11Buffer _highwayCb = null!;
   private ID3D11Buffer _packetCb = null!;
   private ID3D11Buffer _fxCb = null!;
   private ID3D11Buffer _blurCb = null!;
   private ID3D11Buffer _compositeCb = null!;
   private ID3D11Buffer _hudSpriteCb = null!;

   private ID3D11Buffer _floorVb = null!;
   private ID3D11Buffer _floorIb = null!;
   private int _floorIndexCount;
   private ID3D11Buffer _fxQuadVb = null!;
   private ID3D11Buffer _packetQuadVb = null!;
   private ID3D11Buffer _packetInstanceVb = null!;
   private ID3D11Buffer _hudSpriteVb = null!;

   // Dynamically resolution-scaled DirectWrite formats (cached by viewport height)
   private IDWriteTextFormat _labelBoldFont = null!;
   private IDWriteTextFormat _missionTitleFont = null!;
   private IDWriteTextFormat _sectionHeaderFont = null!;
   private IDWriteTextFormat _fleetNodeFont = null!;
   private IDWriteTextFormat _fleetMetricFont = null!;
   private IDWriteTextFormat _agentFont = null!;
   private IDWriteTextFormat _streamFont = null!;
   private IDWriteTextFormat _bannerFont = null!;
   private IDWriteTextFormat _hotkeyFont = null!;
   private float _cachedUiScale = UnsetUiScale;
   private int _reflectionFrameCounter;
   private bool _hasValidReflection;

   private ID3D11Buffer? _heroTowersVb;
   private ID3D11Buffer? _heroTowersIb;
   private int _heroTowersIndexCount;
   private ID3D11Buffer? _ribbonVb;
   private ID3D11Buffer? _ribbonIb;
   private int _ribbonIndexCount;
   private MetropolisDynamicWorld? _dynamicWorld;
   private string _dynamicTopologyKey = string.Empty;
   private int _activePacketCount;
   private readonly float[] _smoothedHot = new float[MaxTrackedHeroSlots];
   private readonly Vector4[] _buildingFootprints = new Vector4[MaxBuildingFootprints];
   private readonly Vector4[] _heroTelemetryA = new Vector4[MaxHeroTelemetrySlots];
   private readonly Vector4[] _heroTelemetryB = new Vector4[MaxHeroTelemetrySlots];
   private readonly Vector4[] _heroTelemetryC = new Vector4[MaxHeroTelemetrySlots];
   private readonly SatelliteLifecycleManager _satelliteLifecycle = new();
   private readonly Vector4[] _satLifecycleA = new Vector4[MaxSatelliteSlots];
   private readonly Vector4[] _satLifecycleB = new Vector4[MaxSatelliteSlots];
   private readonly Vector4[] _satAnchor = new Vector4[MaxSatelliteSlots];
   private IReadOnlyList<MistPlumeSpec> _dynamicMistPlumes;
   private Vector4 _accentLightPrimary;
   private Vector4 _accentLightAlert;
   private Vector4 _accentLightSecondary;
   private int _activeFootprintCount;
   private float _smoothedFleetLoad;
   private float _oceanWaveClock;
   private float _oceanSurfClock;
   private float _oceanFogClock;
   private float _cameraClock;
   private float _lastElapsedSeconds = UnsetElapsedSeconds;
   private long _lastFpsTimestamp;
   private double _smoothedFps;

   private ID3D11RenderTargetView? _backBufferRtv;
   private ID3D11Texture2D? _overlayCacheTex;
   private ID3D11ShaderResourceView? _overlayCacheSrv;
   private ID2D1Bitmap1? _overlayCacheD2dBitmap;
   private int _overlayCacheWidth;
   private int _overlayCacheHeight;
   private float _overlayOriginOffsetX;
   private float _overlayOriginOffsetY;
   private float _overlayLogicalWidth;
   private float _overlayLogicalHeight;
   private bool _overlayHasContent;
   private ID3D11Texture2D? _calloutAtlasTex;
   private ID3D11ShaderResourceView? _calloutAtlasSrv;
   private ID2D1Bitmap1? _calloutAtlasD2dBitmap;
   private Vector4 _diamondSpriteUv;
   private readonly CachedCalloutSprite[] _cachedCalloutSprites = new CachedCalloutSprite[MaxTrackedCalloutSlots];
   private int _cachedCalloutSpriteCount;
   private CachedChromeSprite _fpsSprite;
   private CachedChromeSprite _hotkeySprite;
   private CachedChromeSprite _bannerSprite;
   private readonly HudSpriteVertex[] _hudSpriteVertices = new HudSpriteVertex[MaxHudSpriteVertices];
   private int _hudSpriteVertCount;
   private readonly List<RawRectF> _placedCalloutRects = new(MaxTrackedCalloutSlots);
   private readonly float[] _calloutOpacity = new float[MaxTrackedCalloutSlots];
   private float _lastCalloutFadeTime = UnsetElapsedSeconds;
   private float _lastHudRefreshTime = UnsetHudRefreshTime;
   private bool _hudHasContent;
   private VigiliaSnapshot? _lastHudSnapshot;
   private TelemetryConnectionState _lastHudConnectionState;
   private string _lastHudPaletteName = string.Empty;
   private MetropolisCameraMode _lastHudCameraMode;
   private HudDensityPreset _lastHudDensity;
   private bool _lastHudShowBuildingCallouts;
   private bool _lastHudShowFpsCounter;
   private bool _lastHudRedacted;
   private bool _lastHudNightWatch;
   private bool _lastHudShowDevHotkeys;

   private RenderTargetBundle? _hdrTarget;
   private RenderTargetBundle? _reflTarget;
   private RenderTargetBundle? _bloomTightA;
   private RenderTargetBundle? _bloomTightB;
   private RenderTargetBundle? _bloomWideA;
   private RenderTargetBundle? _bloomWideB;

   private int _width;
   private int _height;
   private bool _disposed;

   /// <summary>
   /// Initializes the Direct3D 11 device, HDR/SDR swap chain, Direct2D/DirectWrite interop, shaders, and GPU resources.
   /// </summary>
   public MetropolisD3D11Renderer(nint hwnd, int width, int height, string fontFamilyName)
   {
      _width = Math.Max(MinViewportDimension, width);
      _height = Math.Max(MinViewportDimension, height);
      _fontFamilyName = fontFamilyName;
      _scene = MetropolisSceneBuilder.BuildScene();
      _dynamicMistPlumes = _scene.MistPlumes;
      _packetInstances = new PacketInstanceData[MetropolisSceneBuilder.PacketCount];

      (_device, _context) = CreateD3D11Device();
      _hdrMsaaSampleCount = ProbeMsaaSampleCount(_device);

      using IDXGIDevice dxgiDevice = _device.QueryInterface<IDXGIDevice>();
      using IDXGIAdapter adapter = dxgiDevice.GetAdapter();
      using IDXGIFactory2 factory = adapter.GetParent<IDXGIFactory2>();

      bool displayHdrEnabled = DetectHdrDisplay(adapter);
      (_swapChain, _swapChainFormat, _isHdrActive) = CreateSwapChain(factory, _device, hwnd, _width, _height, displayHdrEnabled);
      _hdrPaperWhiteScale = HdrPaperWhiteScale;
      _hdrPeakScale = _isHdrActive ? HdrPeakScale : SdrPeakScale;
      factory.MakeWindowAssociation(hwnd, WindowAssociationFlags.IgnoreAll);

      _d2dFactory = D2D1.D2D1CreateFactory<ID2D1Factory1>(D2D1FactoryType.SingleThreaded);
      _d2dDevice = _d2dFactory.CreateDevice(dxgiDevice);
      _d2dContext = _d2dDevice.CreateDeviceContext(DeviceContextOptions.None);
      _d2dContext.TextAntialiasMode = Vortice.Direct2D1.TextAntialiasMode.Grayscale;
      _dwriteFactory = DWrite.DWriteCreateFactory<IDWriteFactory>();
      _brush = _d2dContext.CreateSolidColorBrush(s_opaqueWhite);

      EnsureScaledFonts();
      InitializeShadersAndLayouts();
      InitializePipelineStates();
      InitializeConstantAndGeometryBuffers();
      CreateProceduralNoiseTexture();
      CreatePrebakedScrimBitmap();
      CreateSizeDependentResources();
   }

   /// <summary>
   /// Resizes the swap chain and recreates all size-dependent render targets and scaled typography.
   /// </summary>
   public void Resize(int width, int height)
   {
      if(_disposed)
      {
         return;
      }

      int safeW = Math.Max(MinViewportDimension, width);
      int safeH = Math.Max(MinViewportDimension, height);
      if(safeW == _width && safeH == _height)
      {
         return;
      }

      _width = safeW;
      _height = safeH;

      DisposeSizeDependentResources();
      _context.OMSetRenderTargets(ReadOnlySpan<ID3D11RenderTargetView>.Empty);
      _context.Flush();
      _swapChain.ResizeBuffers(0, (uint)_width, (uint)_height, _swapChainFormat, SwapChainFlags.None);
      if(_isHdrActive)
      {
         TryApplyScRgbColorSpace(_swapChain);
      }

      EnsureScaledFonts();
      CreateSizeDependentResources();
   }

   /// <summary>
   /// Renders one complete 3D metropolis and Direct2D telemetry overlay frame and presents it via VSync.
   /// </summary>
   public void Render(
      float elapsedSeconds,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      CyberdeckPalette palette,
      MetropolisCameraMode cameraMode,
      MonitorRole role,
      bool redacted,
      bool forceBottleneckSpike,
      bool forceNightWatch,
      bool showDevHotkeys,
      bool isPreview,
      DisplaySpanViewport? displaySpan = null,
      HudDensityPreset hudDensity = HudDensityPreset.MissionControl,
      bool showBuildingCallouts = true,
      bool showFpsCounter = false,
      float cameraSpeed = VigiliaSettings.DefaultCameraSpeed,
      bool showInternetMoon = true)
   {
      if(!RenderFrameInternal(
         elapsedSeconds,
         snapshot,
         connectionState,
         palette,
         cameraMode,
         role,
         redacted,
         forceBottleneckSpike,
         forceNightWatch,
         showDevHotkeys,
         isPreview,
         displaySpan,
         hudDensity,
         showBuildingCallouts,
         showFpsCounter,
         forceHudRefresh: false,
         cameraSpeed: cameraSpeed,
         showInternetMoon: showInternetMoon))
      {
         return;
      }

      _swapChain.Present(VSyncPresentInterval, PresentFlags.None);
   }

   /// <summary>
   /// Renders a single frame offscreen, flushes the GPU queue, and saves the back buffer to a PNG file.
   /// </summary>
   public void RenderAndSavePng(
      string outputPath,
      float elapsedSeconds,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      CyberdeckPalette palette,
      MetropolisCameraMode cameraMode,
      MonitorRole role,
      bool redacted,
      bool forceBottleneckSpike,
      bool forceNightWatch,
      bool showDevHotkeys,
      DisplaySpanViewport? displaySpan = null,
      HudDensityPreset hudDensity = HudDensityPreset.MissionControl,
      bool showBuildingCallouts = true,
      bool showFpsCounter = false,
      float cameraSpeed = VigiliaSettings.DefaultCameraSpeed,
      bool showInternetMoon = true)
   {
      if(_smoothedFps < FpsMinVisible)
      {
         _smoothedFps = CaptureSyntheticFps;
      }

      if(!RenderFrameInternal(
         elapsedSeconds,
         snapshot,
         connectionState,
         palette,
         cameraMode,
         role,
         redacted,
         forceBottleneckSpike,
         forceNightWatch,
         showDevHotkeys,
         isPreview: false,
         displaySpan,
         hudDensity,
         showBuildingCallouts,
         showFpsCounter,
         forceHudRefresh: true,
         cameraSpeed: cameraSpeed,
         showInternetMoon: showInternetMoon))
      {
         throw new InvalidOperationException("Renderer is not initialized for offscreen capture.");
      }

      _context.Flush();
      SaveBackBufferToPng(outputPath);
   }

   /// <summary>
   /// Renders <paramref name="frames"/> consecutive frames offscreen without VSync and measures sustained GPU + CPU throughput.
   /// </summary>
   public (double TotalMs, double AvgFrameMs, double Fps) RunBenchmark(
      int frames,
      VigiliaSnapshot? snapshot,
      CyberdeckPalette palette,
      MetropolisCameraMode cameraMode,
      bool includeHud = true)
   {
      const int WarmupFrames = 10;
      const float FrameTimeStep = 1.0f / 60.0f;
      int count = Math.Max(1, frames);

      for(int w = 0; w < WarmupFrames; w++)
      {
         RenderFrameInternal(
            w * FrameTimeStep,
            snapshot,
            TelemetryConnectionState.Connected,
            palette,
            cameraMode,
            MonitorRole.Primary,
            redacted: false,
            forceBottleneckSpike: false,
            forceNightWatch: false,
            showDevHotkeys: true,
            isPreview: !includeHud,
            displaySpan: null);
      }

      WaitForGpuIdle();

      long startTicks = Stopwatch.GetTimestamp();
      for(int i = 0; i < count; i++)
      {
         RenderFrameInternal(
            (WarmupFrames + i) * FrameTimeStep,
            snapshot,
            TelemetryConnectionState.Connected,
            palette,
            cameraMode,
            MonitorRole.Primary,
            redacted: false,
            forceBottleneckSpike: false,
            forceNightWatch: false,
            showDevHotkeys: true,
            isPreview: !includeHud,
            displaySpan: null);
      }

      WaitForGpuIdle();
      double totalMs = (Stopwatch.GetTimestamp() - startTicks) * 1000.0 / Stopwatch.Frequency;
      double avgMs = totalMs / count;
      double fps = avgMs > 0.0 ? 1000.0 / avgMs : 0.0;
      return (totalMs, avgMs, fps);
   }

   /// <summary>
   /// Inserts a D3D11 event query and spins briefly until all previously submitted GPU commands have finished executing.
   /// </summary>
   private void WaitForGpuIdle()
   {
      using ID3D11Query query = _device.CreateQuery(new QueryDescription(QueryType.Event));
      _context.End(query);
      _context.Flush();
      while(!_context.GetData<int>(query, AsyncGetDataFlags.DoNotFlush, out _))
      {
         Thread.Yield();
      }
   }

   /// <summary>
   /// Executes the full multi-pass frame graph: 1/4-res planar reflection, 2x MSAA HDR world with Early-Z sky,
   /// 5-pass bilinear Gaussian bloom, 5 Hz cached Direct2D HUD refresh, and single-pass ACES/HDR + HUD composite.
   /// </summary>
   private bool RenderFrameInternal(
      float elapsedSeconds,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      CyberdeckPalette palette,
      MetropolisCameraMode cameraMode,
      MonitorRole role,
      bool redacted,
      bool forceBottleneckSpike,
      bool forceNightWatch,
      bool showDevHotkeys,
      bool isPreview,
      DisplaySpanViewport? displaySpan,
      HudDensityPreset hudDensity = HudDensityPreset.MissionControl,
      bool showBuildingCallouts = true,
      bool showFpsCounter = false,
      bool forceHudRefresh = false,
      float cameraSpeed = VigiliaSettings.DefaultCameraSpeed,
      bool showInternetMoon = true)
   {
      if(_disposed || _backBufferRtv is null || _hdrTarget is null || _reflTarget is null)
      {
         return false;
      }

      UpdateMeasuredFps();

      DisplaySpanViewport span = displaySpan ?? DisplaySpanViewport.SingleScreen(_width, _height);
      bool isNightWatch = forceNightWatch || (snapshot is not null && snapshot.IsNightWatch);
      float nightFactor = isNightWatch ? 1.0f : 0.0f;
      float luminanceScale = isNightWatch ? CyberdeckPalette.NightWatchLuminanceMultiplier : 1.0f;
      float spikeAmp = forceBottleneckSpike ? 1.0f : 0.0f;
      MetropolisThemeColors theme = palette.ToMetropolisColors();

      (float dt, bool isFirstFrame) = AdvanceFrameClocks(elapsedSeconds, cameraSpeed);
      _satelliteLifecycle.Update(snapshot, dt, DateTimeOffset.UtcNow);
      IReadOnlyList<MetropolisHeroBinding> heroBindings = MetropolisSceneBuilder.BindHeroNodes(snapshot, redacted, forceBottleneckSpike, _satelliteLifecycle);
      UpdateSmoothedThermalEnvelopes(snapshot, heroBindings, dt, isFirstFrame, elapsedSeconds, spikeAmp);
      (_accentLightPrimary, _accentLightAlert, _accentLightSecondary) = ComputeDynamicAccentLights(heroBindings, spikeAmp);
      _activeFootprintCount = MetropolisSceneBuilder.PackBuildingFootprints(heroBindings, _buildingFootprints);
      EnsureDynamicWorld(heroBindings, showInternetMoon);
      UpdateDynamicPackets(heroBindings, elapsedSeconds, theme, spikeAmp, nightFactor);

      CameraPose baseCam = MetropolisCamera.GetPose(_cameraClock, cameraMode, role);
      float clusterFraming = MetropolisCamera.ComputeClusterFramingScale(heroBindings);
      CameraPose framedCam = MetropolisCamera.ApplyClusterFramingScale(baseCam, clusterFraming);
      CameraPose cam = MetropolisCamera.ApplyCanvasZoomOut(framedCam, span);
      (_, _, Matrix4x4 vp, Matrix4x4 invVp) = MetropolisCamera.CreateViewProjection(cam, span);

      bool shouldUpdateReflection = forceHudRefresh || !_hasValidReflection || (_reflectionFrameCounter % ReflectionUpdateIntervalFrames == 0);
      _reflectionFrameCounter++;
      if(shouldUpdateReflection)
      {
         RenderWorldPass(_reflTarget, vp, invVp, cam.Eye, MirrorPassReflectionSign, theme, heroBindings, elapsedSeconds, spikeAmp, nightFactor, showInternetMoon);
         _hasValidReflection = true;
      }

      RenderWorldPass(_hdrTarget, vp, invVp, cam.Eye, MirrorPassPrimarySign, theme, heroBindings, elapsedSeconds, spikeAmp, nightFactor, showInternetMoon);
      _hdrTarget.ResolveIfNeeded(_context);

      bool hudEnabled = (!isPreview || _width >= PreviewOverlayMinWidth) && (hudDensity != HudDensityPreset.Pure3D || showDevHotkeys);
      if(hudEnabled)
      {
         RefreshHudCacheIfNeeded(
            span, theme, heroBindings, snapshot, connectionState,
            elapsedSeconds, isNightWatch, redacted, showDevHotkeys, cameraMode, palette.Name,
            hudDensity, showBuildingCallouts, showFpsCounter, forceHudRefresh);
      }

      RunPostProcess(elapsedSeconds, nightFactor, luminanceScale, span.VirtualUvRect);
      if(hudEnabled && _hudHasContent)
      {
         RenderSmoothHudSprites(vp, cam.Eye, span, heroBindings, connectionState, snapshot, elapsedSeconds, isNightWatch, showDevHotkeys, hudDensity, showBuildingCallouts, showFpsCounter);
      }

      return true;
   }

   /// <summary>
   /// Advances the frame delta and monotonic camera phase clock so changing camera speed never causes visual jumps.
   /// </summary>
   private (float DeltaSeconds, bool IsFirstFrame) AdvanceFrameClocks(float elapsedSeconds, float cameraSpeed)
   {
      float safeSpeed = Math.Clamp(cameraSpeed, VigiliaSettings.MinCameraSpeed, VigiliaSettings.MaxCameraSpeed);
      bool isFirstFrame = _lastElapsedSeconds < 0f || elapsedSeconds < _lastElapsedSeconds;
      float dt = isFirstFrame ? 0f : Math.Clamp(elapsedSeconds - _lastElapsedSeconds, 0f, ThermalMaxDeltaSeconds);
      _lastElapsedSeconds = elapsedSeconds;
      _cameraClock = isFirstFrame ? (elapsedSeconds * safeSpeed) : (_cameraClock + (dt * safeSpeed));
      return (dt, isFirstFrame);
   }

   /// <summary>
   /// Copies the swap chain back buffer to a CPU staging texture and writes an sRGB PNG image to disk.
   /// </summary>
   private void SaveBackBufferToPng(string outputPath)
   {
      string? parentDir = Path.GetDirectoryName(outputPath);
      if(!string.IsNullOrEmpty(parentDir))
      {
         Directory.CreateDirectory(parentDir);
      }

      using ID3D11Texture2D backBuffer = _swapChain.GetBuffer<ID3D11Texture2D>(SwapChainBackBufferIndex);
      var stagingDesc = new Texture2DDescription
      {
         Width = (uint)_width,
         Height = (uint)_height,
         MipLevels = SingleMipLevel,
         ArraySize = SingleArraySlice,
         Format = _swapChainFormat,
         SampleDescription = new SampleDescription(SingleSampleCount, DefaultSampleQuality),
         Usage = ResourceUsage.Staging,
         BindFlags = BindFlags.None,
         CPUAccessFlags = CpuAccessFlags.Read,
         MiscFlags = ResourceOptionFlags.None,
      };

      using ID3D11Texture2D staging = _device.CreateTexture2D(stagingDesc);
      _context.CopyResource(staging, backBuffer);

      MappedSubresource mapped = _context.Map(staging, 0, MapMode.Read, D3D11MapFlags.None);
      try
      {
         using var bitmap = new Bitmap(_width, _height, PixelFormat.Format32bppArgb);
         BitmapData bmpData = bitmap.LockBits(new Rectangle(0, 0, _width, _height), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
         try
         {
            if(_swapChainFormat == Format.R16G16B16A16_Float)
            {
               CopyMappedHdrRowsToSrgb(mapped, bmpData, _width, _height, _hdrPaperWhiteScale);
            }
            else
            {
               CopyMappedRows(mapped, bmpData, _width, _height);
            }
         }
         finally
         {
            bitmap.UnlockBits(bmpData);
         }

         bitmap.Save(outputPath, ImageFormat.Png);
      }
      finally
      {
         _context.Unmap(staging, 0);
      }
   }

   /// <summary>
   /// Converts mapped linear FP16 scRGB scanlines into gamma-encoded 8-bit BGRA bitmap rows.
   /// </summary>
   private static unsafe void CopyMappedHdrRowsToSrgb(MappedSubresource mapped, BitmapData bmpData, int width, int height, float paperWhite)
   {
      float invWhite = 1f / MathF.Max(MinHdrPaperWhite, paperWhite);
      float invGamma = 1f / SrgbGamma;
      byte* srcBase = (byte*)mapped.DataPointer;
      byte* dstBase = (byte*)bmpData.Scan0;
      for(int y = 0; y < height; y++)
      {
         var srcRow = (Half*)(srcBase + (y * mapped.RowPitch));
         byte* dstRow = dstBase + (y * bmpData.Stride);
         for(int x = 0; x < width; x++)
         {
            int si = x * RgbaChannelCount;
            int di = x * RgbaChannelCount;
            float r = Math.Clamp((float)srcRow[si] * invWhite, 0f, 1f);
            float g = Math.Clamp((float)srcRow[si + 1] * invWhite, 0f, 1f);
            float b = Math.Clamp((float)srcRow[si + 2] * invWhite, 0f, 1f);
            dstRow[di] = (byte)MathF.Round(MathF.Pow(b, invGamma) * MaxByteChannelFloat);
            dstRow[di + 1] = (byte)MathF.Round(MathF.Pow(g, invGamma) * MaxByteChannelFloat);
            dstRow[di + 2] = (byte)MathF.Round(MathF.Pow(r, invGamma) * MaxByteChannelFloat);
            dstRow[di + 3] = OpaqueByteAlpha;
         }
      }
   }

   /// <summary>
   /// Copies mapped 8-bit BGRA staging rows directly into a locked GDI+ bitmap.
   /// </summary>
   private static unsafe void CopyMappedRows(MappedSubresource mapped, BitmapData bmpData, int width, int height)
   {
      int rowBytes = width * RgbaChannelCount;
      byte* srcBase = (byte*)mapped.DataPointer;
      byte* dstBase = (byte*)bmpData.Scan0;
      for(int y = 0; y < height; y++)
      {
         Buffer.MemoryCopy(
            srcBase + (y * mapped.RowPitch),
            dstBase + (y * bmpData.Stride),
            rowBytes,
            rowBytes);
      }
   }

   /// <summary>
   /// Computes a clamped UI scale factor relative to a 1080p reference viewport height.
   /// </summary>
   private static float ComputeUiScale(float referenceHeight) => Math.Clamp(referenceHeight / UiReferenceHeight, MinUiScale, MaxUiScale);

   /// <summary>
   /// Rebuilds cached DirectWrite text formats whenever the resolved UI scale changes significantly.
   /// </summary>
   private void EnsureScaledFonts(float? referenceHeight = null)
   {
      float uiScale = ComputeUiScale(referenceHeight ?? _height);
      if(MathF.Abs(uiScale - _cachedUiScale) < UiScaleRebuildEpsilon)
      {
         return;
      }

      DisposeScaledFonts();
      _cachedUiScale = uiScale;

      _labelBoldFont = CreateTextFormat(_fontFamilyName, LabelBoldFontSize * uiScale, DWriteFontWeight.Bold);
      _missionTitleFont = CreateTextFormat(_fontFamilyName, MissionTitleFontSize * uiScale, DWriteFontWeight.Bold);
      _sectionHeaderFont = CreateTextFormat(_fontFamilyName, SectionHeaderFontSize * uiScale, DWriteFontWeight.Bold);
      _fleetNodeFont = CreateTextFormat(_fontFamilyName, FleetNodeFontSize * uiScale, DWriteFontWeight.Bold);
      _fleetMetricFont = CreateTextFormat(_fontFamilyName, FleetMetricFontSize * uiScale, DWriteFontWeight.SemiBold);
      _agentFont = CreateTextFormat(_fontFamilyName, AgentFontSize * uiScale, DWriteFontWeight.SemiBold);
      _streamFont = CreateTextFormat(_fontFamilyName, StreamFontSize * uiScale, DWriteFontWeight.Medium);

      _bannerFont = CreateTextFormat(_fontFamilyName, BannerFontSize * uiScale, DWriteFontWeight.Bold);
      _bannerFont.TextAlignment = DWriteTextAlignment.Center;

      _hotkeyFont = CreateTextFormat(_fontFamilyName, HotkeyFontSize * uiScale, DWriteFontWeight.Medium);
      _hotkeyFont.TextAlignment = DWriteTextAlignment.Trailing;
   }

   /// <summary>
   /// Disposes all currently cached DirectWrite text format objects.
   /// </summary>
   private void DisposeScaledFonts()
   {
      if(_cachedUiScale < 0f)
      {
         return;
      }

      _labelBoldFont.Dispose();
      _missionTitleFont.Dispose();
      _sectionHeaderFont.Dispose();
      _fleetNodeFont.Dispose();
      _fleetMetricFont.Dispose();
      _agentFont.Dispose();
      _streamFont.Dispose();
      _bannerFont.Dispose();
      _hotkeyFont.Dispose();
      _cachedUiScale = UnsetUiScale;
   }

   /// <summary>
   /// Compiles sky, building, and wet-floor shaders and constructs their input layouts.
   /// </summary>
   private void InitializeShadersAndLayouts()
   {
      ReadOnlyMemory<byte> fullVs = MetropolisShaders.Compile(MetropolisShaders.FullscreenVertexSource, "MainVS", "vs_5_0", "FullscreenVS");
      _fullscreenVs = _device.CreateVertexShader(fullVs.Span);
      _skyPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.SkyPixelSource, "MainPS", "ps_5_0", "SkyPS").Span);

      ReadOnlyMemory<byte> bldVs = MetropolisShaders.Compile(MetropolisShaders.BuildingVertexSource, "MainVS", "vs_5_0", "BuildingVS");
      _buildingVs = _device.CreateVertexShader(bldVs.Span);
      _buildingPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.BuildingPixelSource, "MainPS", "ps_5_0", "BuildingPS").Span);
      _buildingLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, VertexOffset0, VertexBufferSlot),
         new D3D11InputElementDescription("NORMAL", 0, Format.R32G32B32_Float, VertexOffset12, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32_Float, VertexOffset24, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 1, Format.R32G32B32A32_Float, VertexOffset32, VertexBufferSlot),
      ],
      bldVs.Span);

      ReadOnlyMemory<byte> floorVs = MetropolisShaders.Compile(MetropolisShaders.FloorVertexSource, "MainVS", "vs_5_0", "FloorVS");
      _floorVs = _device.CreateVertexShader(floorVs.Span);
      _floorPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.FloorPixelSource, "MainPS", "ps_5_0", "FloorPS").Span);
      _floorLayout = _device.CreateInputLayout([new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, VertexOffset0, VertexBufferSlot)], floorVs.Span);

      InitializeTransitAndPostShaders();
   }

   /// <summary>
   /// Compiles highway ribbon, instanced packet, holographic FX, and bloom/composite post-process shaders.
   /// </summary>
   private void InitializeTransitAndPostShaders()
   {
      ReadOnlyMemory<byte> hwyVs = MetropolisShaders.Compile(MetropolisShaders.HighwayVertexSource, "MainVS", "vs_5_0", "HighwayVS");
      _highwayVs = _device.CreateVertexShader(hwyVs.Span);
      _highwayPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.HighwayPixelSource, "MainPS", "ps_5_0", "HighwayPS").Span);
      _highwayLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, VertexOffset0, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32_Float, VertexOffset12, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 1, Format.R32_Float, VertexOffset20, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 2, Format.R32_Float, VertexOffset24, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 3, Format.R32_Float, VertexOffset28, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 4, Format.R32_Float, VertexOffset32, VertexBufferSlot),
      ],
      hwyVs.Span);

      ReadOnlyMemory<byte> pktVs = MetropolisShaders.Compile(MetropolisShaders.PacketVertexSource, "MainVS", "vs_5_0", "PacketVS");
      _packetVs = _device.CreateVertexShader(pktVs.Span);
      _packetPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.PacketPixelSource, "MainPS", "ps_5_0", "PacketPS").Span);
      _packetLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32_Float, VertexOffset0, VertexBufferSlot, InputClassification.PerVertexData, 0),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32B32_Float, VertexOffset0, InstanceBufferSlot, InputClassification.PerInstanceData, InstanceDataStepRate),
         new D3D11InputElementDescription("TEXCOORD", 1, Format.R32G32B32_Float, VertexOffset12, InstanceBufferSlot, InputClassification.PerInstanceData, InstanceDataStepRate),
         new D3D11InputElementDescription("TEXCOORD", 2, Format.R32G32_Float, VertexOffset24, InstanceBufferSlot, InputClassification.PerInstanceData, InstanceDataStepRate),
         new D3D11InputElementDescription("TEXCOORD", 3, Format.R32G32B32A32_Float, VertexOffset32, InstanceBufferSlot, InputClassification.PerInstanceData, InstanceDataStepRate),
      ],
      pktVs.Span);

      ReadOnlyMemory<byte> fxVs = MetropolisShaders.Compile(MetropolisShaders.FxVertexSource, "MainVS", "vs_5_0", "FxVS");
      _fxVs = _device.CreateVertexShader(fxVs.Span);
      _fxPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.FxPixelSource, "MainPS", "ps_5_0", "FxPS").Span);
      _fxLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32B32_Float, VertexOffset0, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32_Float, VertexOffset12, VertexBufferSlot),
      ],
      fxVs.Span);

      _brightPassPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.BrightPassPixelSource, "MainPS", "ps_5_0", "BrightPassPS").Span);
      _blurPs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.BlurPixelSource, "MainPS", "ps_5_0", "BlurPS").Span);
      _compositePs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.CompositePixelSource, "MainPS", "ps_5_0", "CompositePS").Span);

      ReadOnlyMemory<byte> hudVs = MetropolisShaders.Compile(MetropolisShaders.HudSpriteVertexSource, "MainVS", "vs_5_0", "HudSpriteVS");
      _hudSpriteVs = _device.CreateVertexShader(hudVs.Span);
      _hudSpritePs = _device.CreatePixelShader(MetropolisShaders.Compile(MetropolisShaders.HudSpritePixelSource, "MainPS", "ps_5_0", "HudSpritePS").Span);
      _hudSpriteLayout = _device.CreateInputLayout(
      [
         new D3D11InputElementDescription("POSITION", 0, Format.R32G32_Float, VertexOffset0, VertexBufferSlot),
         new D3D11InputElementDescription("TEXCOORD", 0, Format.R32G32_Float, VertexOffset8, VertexBufferSlot),
         new D3D11InputElementDescription("COLOR", 0, Format.R32G32B32A32_Float, VertexOffset16, VertexBufferSlot),
      ],
      hudVs.Span);
   }

   /// <summary>
   /// Creates rasterizer, depth-stencil, blend, and sampler pipeline states for opaque and additive rendering.
   /// </summary>
   private void InitializePipelineStates()
   {
      bool msaaEnabled = _hdrMsaaSampleCount > SingleSampleCount;
      _rasterCullBack = _device.CreateRasterizerState(new RasterizerDescription(CullMode.Back, D3D11FillMode.Solid) { FrontCounterClockwise = true, MultisampleEnable = msaaEnabled });
      _rasterCullFront = _device.CreateRasterizerState(new RasterizerDescription(CullMode.Front, D3D11FillMode.Solid) { FrontCounterClockwise = true, MultisampleEnable = msaaEnabled });
      _rasterCullNone = _device.CreateRasterizerState(new RasterizerDescription(CullMode.None, D3D11FillMode.Solid) { FrontCounterClockwise = true, MultisampleEnable = msaaEnabled });

      _depthDisabled = _device.CreateDepthStencilState(DepthStencilDescription.None);
      _depthReadWrite = _device.CreateDepthStencilState(new DepthStencilDescription(true, DepthWriteMask.All, ComparisonFunction.LessEqual));
      _depthReadOnly = _device.CreateDepthStencilState(new DepthStencilDescription(true, DepthWriteMask.Zero, ComparisonFunction.LessEqual));

      _blendOpaque = _device.CreateBlendState(D3D11BlendDescription.Opaque);
      var addBlend = new D3D11BlendDescription
      {
         AlphaToCoverageEnable = false,
         IndependentBlendEnable = false,
      };
      addBlend.RenderTarget[0] = new RenderTargetBlendDescription
      {
         BlendEnable = true,
         SourceBlend = D3D11Blend.SourceAlpha,
         DestinationBlend = D3D11Blend.One,
         BlendOperation = D3D11BlendOperation.Add,
         SourceBlendAlpha = D3D11Blend.One,
         DestinationBlendAlpha = D3D11Blend.One,
         BlendOperationAlpha = D3D11BlendOperation.Add,
         RenderTargetWriteMask = ColorWriteEnable.All,
      };
      _blendAdditive = _device.CreateBlendState(addBlend);

      var premulBlend = new D3D11BlendDescription
      {
         AlphaToCoverageEnable = false,
         IndependentBlendEnable = false,
      };
      premulBlend.RenderTarget[0] = new RenderTargetBlendDescription
      {
         BlendEnable = true,
         SourceBlend = D3D11Blend.One,
         DestinationBlend = D3D11Blend.InverseSourceAlpha,
         BlendOperation = D3D11BlendOperation.Add,
         SourceBlendAlpha = D3D11Blend.One,
         DestinationBlendAlpha = D3D11Blend.InverseSourceAlpha,
         BlendOperationAlpha = D3D11BlendOperation.Add,
         RenderTargetWriteMask = ColorWriteEnable.All,
      };
      _blendPremulAlpha = _device.CreateBlendState(premulBlend);

      _linearClampSampler = _device.CreateSamplerState(SamplerDescription.LinearClamp);
      _linearWrapSampler = _device.CreateSamplerState(SamplerDescription.LinearWrap);
   }

   /// <summary>
   /// Allocates shader constant buffers, static floor/billboard geometry, dynamic packet/HUD sprite buffers, and the HUD callout atlas.
   /// </summary>
   private void InitializeConstantAndGeometryBuffers()
   {
      _skyCb = CreateConstantBuffer<SkyConstants>();
      _buildingCb = CreateConstantBuffer<BuildingConstants>();
      _floorCb = CreateConstantBuffer<FloorConstants>();
      _highwayCb = CreateConstantBuffer<HighwayConstants>();
      _packetCb = CreateConstantBuffer<PacketConstants>();
      _fxCb = CreateConstantBuffer<FxConstants>();
      _blurCb = CreateConstantBuffer<BlurConstants>();
      _compositeCb = CreateConstantBuffer<CompositeConstants>();
      _hudSpriteCb = CreateConstantBuffer<HudSpriteConstants>();

      (Vector3[] oceanVerts, uint[] oceanIndices) = BuildOceanGridMesh();
      _floorVb = _device.CreateBuffer<Vector3>(oceanVerts, BindFlags.VertexBuffer);
      _floorIb = _device.CreateBuffer<uint>(oceanIndices, BindFlags.IndexBuffer);
      _floorIndexCount = oceanIndices.Length;

      FxQuadVertex[] fxQuadVerts =
      [
         new(new Vector3(-1f, -1f, 0f), new Vector2(0f, 0f)), new(new Vector3(1f, -1f, 0f), new Vector2(1f, 0f)), new(new Vector3(1f, 1f, 0f), new Vector2(1f, 1f)),
         new(new Vector3(-1f, -1f, 0f), new Vector2(0f, 0f)), new(new Vector3(1f, 1f, 0f), new Vector2(1f, 1f)), new(new Vector3(-1f, 1f, 0f), new Vector2(0f, 1f)),
      ];
      _fxQuadVb = _device.CreateBuffer<FxQuadVertex>(fxQuadVerts, BindFlags.VertexBuffer);

      Vector2[] pktQuadVerts = [new(-1f, -1f), new(1f, -1f), new(1f, 1f), new(-1f, -1f), new(1f, 1f), new(-1f, 1f)];
      _packetQuadVb = _device.CreateBuffer<Vector2>(pktQuadVerts, BindFlags.VertexBuffer);
      _packetInstanceVb = _device.CreateBuffer(new BufferDescription(
         (uint)(_packetInstances.Length * Marshal.SizeOf<PacketInstanceData>()),
         BindFlags.VertexBuffer,
         ResourceUsage.Dynamic,
         CpuAccessFlags.Write));
      _hudSpriteVb = _device.CreateBuffer(new BufferDescription(
         (uint)(MaxHudSpriteVertices * Marshal.SizeOf<HudSpriteVertex>()),
         BindFlags.VertexBuffer,
         ResourceUsage.Dynamic,
         CpuAccessFlags.Write));

      CreateCalloutAtlasTexture();
   }

   /// <summary>
   /// Generates a non-uniform concentric ocean mesh denser near the metropolis towers for crisp 3D Gerstner waves and crashing surf.
   /// </summary>
   private static (Vector3[] Vertices, uint[] Indices) BuildOceanGridMesh()
   {
      int stride = OceanGridCells + 1;
      var verts = new Vector3[stride * stride];
      float waterY = MetropolisSceneBuilder.OceanWaterLevelY;
      float invHalfCells = 2.0f / OceanGridCells;

      for(int iz = 0; iz <= OceanGridCells; iz++)
      {
         float tz = (iz * invHalfCells) - 1.0f;
         float wz = tz * (OceanGridLinearWeight + (OceanGridCubicWeight * tz * tz)) * FloorHalfExtent;
         int rowBase = iz * stride;
         for(int ix = 0; ix <= OceanGridCells; ix++)
         {
            float tx = (ix * invHalfCells) - 1.0f;
            float wx = tx * (OceanGridLinearWeight + (OceanGridCubicWeight * tx * tx)) * FloorHalfExtent;
            verts[rowBase + ix] = new Vector3(wx, waterY, wz);
         }
      }

      uint[] indices = new uint[OceanGridCells * OceanGridCells * (int)QuadVertexCount];
      int cursor = 0;
      for(int iz = 0; iz < OceanGridCells; iz++)
      {
         uint row0 = (uint)(iz * stride);
         uint row1 = (uint)((iz + 1) * stride);
         for(int ix = 0; ix < OceanGridCells; ix++)
         {
            uint ux = (uint)ix;
            uint i00 = row0 + ux;
            uint i10 = i00 + 1u;
            uint i01 = row1 + ux;
            uint i11 = i01 + 1u;
            indices[cursor++] = i00;
            indices[cursor++] = i01;
            indices[cursor++] = i11;
            indices[cursor++] = i00;
            indices[cursor++] = i11;
            indices[cursor++] = i10;
         }
      }

      return (verts, indices);
   }

   /// <summary>
   /// Creates the persistent BGRA8 Direct2D sprite atlas holding cached spire callout strips, diamond anchor, and corner chrome text.
   /// </summary>
   private void CreateCalloutAtlasTexture()
   {
      _calloutAtlasTex = _device.CreateTexture2D(CreateTexture2DDesc(
         CalloutAtlasWidth,
         CalloutAtlasHeight,
         Format.B8G8R8A8_UNorm,
         SingleSampleCount,
         BindFlags.RenderTarget | BindFlags.ShaderResource));
      _calloutAtlasSrv = _device.CreateShaderResourceView(_calloutAtlasTex);

      using IDXGISurface atlasSurface = _calloutAtlasTex.QueryInterface<IDXGISurface>();
      var bitmapProps = new BitmapProperties1(
         new D2D1PixelFormat(Format.B8G8R8A8_UNorm, D2D1AlphaMode.Premultiplied),
         StandardDpi,
         StandardDpi,
         BitmapOptions.Target | BitmapOptions.CannotDraw);
      _calloutAtlasD2dBitmap = _d2dContext.CreateBitmapFromDxgiSurface(atlasSurface, bitmapProps);
   }

   /// <summary>
   /// Rebuilds and uploads dynamic building and optical-link meshes whenever the fleet topology key changes.
   /// </summary>
   private void EnsureDynamicWorld(IReadOnlyList<MetropolisHeroBinding> bindings, bool showInternetMoon)
   {
      string key = string.Concat(MetropolisSceneBuilder.ComputeTopologyKey(bindings), showInternetMoon ? "|M1" : "|M0");
      if(string.Equals(key, _dynamicTopologyKey, StringComparison.Ordinal) && _dynamicWorld is not null)
      {
         return;
      }

      _heroTowersVb?.Dispose();
      _heroTowersIb?.Dispose();
      _heroTowersVb = null;
      _heroTowersIb = null;
      _heroTowersIndexCount = 0;

      _ribbonVb?.Dispose();
      _ribbonIb?.Dispose();
      _ribbonVb = null;
      _ribbonIb = null;
      _ribbonIndexCount = 0;

      MetropolisDynamicWorld world = MetropolisSceneBuilder.BuildDynamicWorld(bindings, showInternetMoon);
      if(world.BuildingsMesh.Indices.Length > 0)
      {
         _heroTowersVb = _device.CreateBuffer(world.BuildingsMesh.Vertices.Span, BindFlags.VertexBuffer);
         _heroTowersIb = _device.CreateBuffer(world.BuildingsMesh.Indices.Span, BindFlags.IndexBuffer);
         _heroTowersIndexCount = world.BuildingsMesh.Indices.Length;
      }

      if(world.ConnectionsMesh.RibbonIndices.Length > 0)
      {
         _ribbonVb = _device.CreateBuffer(world.ConnectionsMesh.RibbonVertices.Span, BindFlags.VertexBuffer);
         _ribbonIb = _device.CreateBuffer(world.ConnectionsMesh.RibbonIndices.Span, BindFlags.IndexBuffer);
         _ribbonIndexCount = world.ConnectionsMesh.RibbonIndices.Length;
      }

      _dynamicWorld = world;
      _dynamicMistPlumes = MetropolisSceneBuilder.BuildMistPlumes(bindings);
      _dynamicTopologyKey = key;
   }

   /// <summary>
   /// Advances packet fleet positions along active routes and uploads the updated instance buffer.
   /// </summary>
   private void UpdateDynamicPackets(
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float elapsedSeconds,
      MetropolisThemeColors theme,
      float spikeAmp,
      float nightFactor)
   {
      if(_dynamicWorld is null || _dynamicWorld.PacketFleet.Count == 0)
      {
         _activePacketCount = 0;
         return;
      }

      _activePacketCount = Math.Min(_packetInstances.Length, _dynamicWorld.PacketFleet.Count);
      MetropolisSceneBuilder.UpdatePacketInstances(
         _packetInstances.AsSpan(0, _activePacketCount),
         _dynamicWorld.PacketFleet,
         _dynamicWorld.Routes,
         heroBindings,
         elapsedSeconds,
         theme,
         spikeAmp,
         nightFactor);
      UploadDynamicPacketInstances();
   }

   /// <summary>
   /// Maps the dynamic packet vertex buffer with discard semantics and copies active instance data.
   /// </summary>
   private void UploadDynamicPacketInstances()
   {
      if(_activePacketCount <= 0)
      {
         return;
      }

      MappedSubresource mapped = _context.Map(_packetInstanceVb, 0, MapMode.WriteDiscard, D3D11MapFlags.None);
      try
      {
         unsafe
         {
            var dest = new Span<PacketInstanceData>((void*)mapped.DataPointer, _activePacketCount);
            _packetInstances.AsSpan(0, _activePacketCount).CopyTo(dest);
         }
      }
      finally
      {
         _context.Unmap(_packetInstanceVb, 0);
      }
   }

   /// <summary>
   /// Renders opaque buildings and wet floor first, then Early-Z sky dome, translucent optical links, packets, and holographic FX.
   /// </summary>
   private void RenderWorldPass(
      RenderTargetBundle target,
      Matrix4x4 vp,
      Matrix4x4 invVp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor,
      bool showInternetMoon)
   {
      _context.OMSetRenderTargets(target.Rtv, target.Dsv);
      _context.RSSetViewport(new Viewport(0f, 0f, target.Width, target.Height, 0f, 1f));
      _context.ClearRenderTargetView(target.Rtv, s_clearBlack);
      if(target.Dsv is not null)
      {
         _context.ClearDepthStencilView(target.Dsv, DepthStencilClearFlags.Depth, 1.0f, 0);
      }

      _context.OMSetBlendState(_blendOpaque);
      _context.IASetPrimitiveTopology(PrimitiveTopology.TriangleList);
      DrawBuildingsAndViaductsPass(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp, nightFactor);
      if(mirrorY > 0f && _reflTarget is not null)
      {
         DrawWetPcbFloorPass(vp, camPos, theme, time, spikeAmp, nightFactor, showInternetMoon);
      }

      DrawSkyDomePass(invVp, camPos, mirrorY, theme, time, spikeAmp, nightFactor, showInternetMoon);
      DrawHighwaysAndPacketsPass(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp, nightFactor);
      RenderHolographicFx(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp, nightFactor);

      _context.OMSetBlendState(_blendOpaque);
      _context.OMSetDepthStencilState(_depthReadWrite);
   }

   /// <summary>
   /// Draws the nocturnal sky dome at far-plane depth after opaque geometry so hardware Early-Z skips occluded building and floor pixels.
   /// </summary>
   private void DrawSkyDomePass(Matrix4x4 invVp, Vector3 camPos, float mirrorY, MetropolisThemeColors theme, float time, float spikeAmp, float nightFactor, bool showInternetMoon)
   {
      _context.OMSetDepthStencilState(_depthReadOnly);
      _context.OMSetBlendState(_blendOpaque);
      _context.RSSetState(_rasterCullNone);
      _context.IASetInputLayout(null);
      _context.IASetPrimitiveTopology(PrimitiveTopology.TriangleList);
      _context.VSSetShader(_fullscreenVs);
      _context.PSSetShader(_skyPs);

      var skyData = new SkyConstants
      {
         InvVP = invVp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(mirrorY, nightFactor, spikeAmp, showInternetMoon ? 1.0f : 0.0f),
         SkyZenith = new Vector4(theme.SkyZenith, 1f),
         SkyHorizon = new Vector4(theme.SkyHorizon, 1f),
         Primary = new Vector4(theme.Primary, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
      };
      _context.UpdateSubresource(in skyData, _skyCb);
      _context.PSSetConstantBuffer(0, _skyCb);
      _context.PSSetShaderResource(0, _noiseSrv);
      _context.PSSetSampler(0, _linearWrapSampler);
      _context.Draw(FullscreenTriangleVertexCount, 0);
      _context.PSSetShaderResource(0, null!);
   }


   /// <summary>
   /// Renders all procedural fleet towers, skyline buildings, and suspended optical rail chassis with PBR and interior mapping.
   /// </summary>
   private void DrawBuildingsAndViaductsPass(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      _context.OMSetDepthStencilState(_depthReadWrite);
      _context.RSSetState(mirrorY < 0f ? _rasterCullFront : _rasterCullBack);
      _context.IASetInputLayout(_buildingLayout);
      _context.VSSetShader(_buildingVs);
      _context.PSSetShader(_buildingPs);

      PackHeroTelemetryArrays(heroBindings);
      PackSatelliteLifecycleArrays();
      var bldData = new BuildingConstants
      {
         VP = vp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(mirrorY, spikeAmp, nightFactor, _smoothedFleetLoad),
         SkyZenith = new Vector4(theme.SkyZenith, 1f),
         SkyHorizon = new Vector4(theme.SkyHorizon, 1f),
         FogColor = new Vector4(theme.FogColor, 1f),
         MetalBase = new Vector4(theme.MetalBase, 1f),
         Primary = new Vector4(theme.Primary, 1f),
         Bright = new Vector4(theme.Bright, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
         Amber = new Vector4(theme.Amber, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
         HeroLoads0 = new Vector4(GetLoad(heroBindings, HeroSlotPrimaryHost), GetLoad(heroBindings, HeroSlotBottleneckPeer), GetLoad(heroBindings, HeroSlotSecondaryPeer), GetLoad(heroBindings, HeroSlotTertiaryPeer)),
         HeroLoads1 = new Vector4(GetLoad(heroBindings, HeroSlotOfflineLattice), GetSmoothedHot(HeroSlotPrimaryHost), GetSmoothedHot(HeroSlotBottleneckPeer), GetSmoothedHot(HeroSlotSecondaryPeer)),
         HeroBottleneckB = new Vector4(GetSmoothedHot(HeroSlotTertiaryPeer), GetSmoothedHot(HeroSlotOfflineLattice), 0f, 0f),
         OceanClocks = new Vector4(_oceanWaveClock, _oceanSurfClock, _oceanFogClock, time),
         AccentLightPrimary = _accentLightPrimary,
         AccentLightAlert = _accentLightAlert,
         AccentLightSecondary = _accentLightSecondary,
         TelemetryA = HeroTelemetryBlock16.FromSpan(_heroTelemetryA),
         TelemetryB = HeroTelemetryBlock16.FromSpan(_heroTelemetryB),
         TelemetryC = HeroTelemetryBlock16.FromSpan(_heroTelemetryC),
         SatLifecycleA = HeroTelemetryBlock.FromSpan(_satLifecycleA),
         SatLifecycleB = HeroTelemetryBlock.FromSpan(_satLifecycleB),
         SatAnchor = HeroTelemetryBlock.FromSpan(_satAnchor),
      };
      _context.UpdateSubresource(in bldData, _buildingCb);
      _context.VSSetConstantBuffer(0, _buildingCb);
      _context.PSSetConstantBuffer(0, _buildingCb);
      _context.PSSetShaderResource(0, _noiseSrv);
      _context.PSSetSampler(0, _linearWrapSampler);

      uint stride = (uint)Marshal.SizeOf<MetropolisVertex>();
      if(_heroTowersVb is not null && _heroTowersIb is not null && _heroTowersIndexCount > 0)
      {
         _context.IASetVertexBuffer(VertexBufferSlot, _heroTowersVb, stride);
         _context.IASetIndexBuffer(_heroTowersIb, Format.R32_UInt, 0);
         _context.DrawIndexed((uint)_heroTowersIndexCount, 0, 0);
      }

      _context.PSSetShaderResource(0, null!);
   }

   /// <summary>
   /// Packs per-host CPU, GPU, memory, directional network RX/TX, standby state, smoothed thermal envelope, SSD, and HDD telemetry vectors for up to 16 fleet slots.
   /// </summary>
   private void PackHeroTelemetryArrays(IReadOnlyList<MetropolisHeroBinding> heroBindings)
   {
      Array.Clear(_heroTelemetryA);
      Array.Clear(_heroTelemetryB);
      Array.Clear(_heroTelemetryC);
      for(int i = 0; i < heroBindings.Count; i++)
      {
         MetropolisHeroBinding b = heroBindings[i];
         int slotIdx = b.Slot.SlotIndex;
         if(b.IsSatellite || slotIdx < 0 || slotIdx >= MaxHeroTelemetrySlots)
         {
            continue;
         }

         _heroTelemetryA[slotIdx] = new Vector4(
            b.CpuLoad,
            b.HasGpu ? b.GpuLoad : NoGpuSentinel,
            b.RamLoad,
            b.RamActivity);
         _heroTelemetryB[slotIdx] = new Vector4(
            b.NetRxActivity,
            b.NetTxActivity,
            b.IsStandby ? 1.0f : 0.0f,
            GetSmoothedHot(slotIdx));
         _heroTelemetryC[slotIdx] = new Vector4(
            b.SsdUsedLoad,
            b.SsdActivity,
            b.HddUsedLoad,
            b.HddActivity);
      }
   }

   /// <summary>
   /// Packs organic satellite parcel elevation, scale, settling tilt, power, weathering decay, surge wake, and anchor coordinates for GPU shading.
   /// </summary>
   private void PackSatelliteLifecycleArrays()
   {
      IReadOnlyList<SatelliteParcelState> parcels = _satelliteLifecycle.Parcels;
      int count = Math.Min(parcels.Count, MaxSatelliteSlots);
      for(int i = 0; i < MaxSatelliteSlots; i++)
      {
         if(i < count && parcels[i].IsOccupied)
         {
            SatelliteParcelState p = parcels[i];
            Vector3 anchor = MetropolisSceneBuilder.SatelliteAnchors[i];
            _satLifecycleA[i] = new Vector4(p.SinkOffsetY, p.HeightScale, p.TiltX, p.TiltZ);
            _satLifecycleB[i] = new Vector4(p.PowerLevel, p.DecayFactor, p.SurgeWake, p.BaseHeight);
            _satAnchor[i] = new Vector4(anchor.X, anchor.Z, p.LinkOpacity, 0f);
         }
         else
         {
            _satLifecycleA[i] = new Vector4(0f, 1f, 0f, 0f);
            _satLifecycleB[i] = new Vector4(1f, 0f, 0f, 1f);
            _satAnchor[i] = new Vector4(0f, 0f, 1f, 0f);
         }
      }
   }

   /// <summary>
   /// Draws the rain-slicked obsidian ground plane sampling the planar reflection buffer and pre-baked puddle noise texture.
   /// </summary>
   private void DrawWetPcbFloorPass(Matrix4x4 vp, Vector3 camPos, MetropolisThemeColors theme, float time, float spikeAmp, float nightFactor, bool showInternetMoon)
   {
      if(_reflTarget is null)
      {
         return;
      }

      _context.RSSetState(_rasterCullNone);
      _context.IASetInputLayout(_floorLayout);
      _context.VSSetShader(_floorVs);
      _context.PSSetShader(_floorPs);

      var floorData = new FloorConstants
      {
         VP = vp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(spikeAmp, nightFactor, _smoothedFleetLoad, _activeFootprintCount),
         FloorBase = new Vector4(theme.FloorBase, 1f),
         SkyHorizon = new Vector4(theme.SkyHorizon, showInternetMoon ? 1.0f : 0.0f),
         FogColor = new Vector4(theme.FogColor, 1f),
         Primary = new Vector4(theme.Primary, 1f),
         Bright = new Vector4(theme.Bright, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
         Amber = new Vector4(theme.Amber, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
         OceanClocks = new Vector4(_oceanWaveClock, _oceanSurfClock, _oceanFogClock, time),
         AccentLightPrimary = _accentLightPrimary,
         AccentLightAlert = _accentLightAlert,
         AccentLightSecondary = _accentLightSecondary,
         Footprints = BuildingFootprintBlock.FromSpan(_buildingFootprints),
      };
      _context.UpdateSubresource(in floorData, _floorCb);
      _context.VSSetConstantBuffer(0, _floorCb);
      _context.PSSetConstantBuffer(0, _floorCb);
      _context.PSSetShaderResource(0, _reflTarget.Srv);
      _context.PSSetShaderResource(1, _noiseSrv);
      _context.PSSetSampler(0, _linearClampSampler);
      _context.PSSetSampler(1, _linearWrapSampler);
      _context.IASetVertexBuffer(VertexBufferSlot, _floorVb, (uint)Marshal.SizeOf<Vector3>());
      _context.IASetIndexBuffer(_floorIb, Format.R32_UInt, 0);
      _context.DrawIndexed((uint)_floorIndexCount, 0, 0);
      _context.PSSetShaderResource(0, null!);
      _context.PSSetShaderResource(1, null!);
   }

   /// <summary>
   /// Renders translucent optical data ribbons and (in the primary pass) instanced drifting data-packet motes with additive blending.
   /// </summary>
   private void DrawHighwaysAndPacketsPass(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      _context.RSSetState(_rasterCullNone);
      _context.OMSetBlendState(_blendAdditive);
      _context.OMSetDepthStencilState(_depthReadOnly);
      _context.IASetInputLayout(_highwayLayout);
      _context.VSSetShader(_highwayVs);
      _context.PSSetShader(_highwayPs);

      float bottleneckBoost = (HasAnyBottleneckedTower(heroBindings) || spikeAmp > SpikeBoostThreshold)
         ? BottleneckActiveBoost
         : BottleneckIdleBoost;
      IReadOnlyList<SatelliteParcelState> satParcels = _satelliteLifecycle.Parcels;
      var hwyData = new HighwayConstants
      {
         VP = vp,
         CamPosTime = new Vector4(camPos, time),
         Params = new Vector4(mirrorY, spikeAmp, nightFactor, bottleneckBoost),
         Primary = new Vector4(theme.Primary, 1f),
         Bright = new Vector4(theme.Bright, 1f),
         Secondary = new Vector4(theme.Secondary, 1f),
         Amber = new Vector4(theme.Amber, 1f),
         Crimson = new Vector4(theme.Crimson, 1f),
         FogColor = new Vector4(theme.FogColor, 1f),
         SatLinkOpacity0 = new Vector4(
            satParcels.Count > 0 ? satParcels[0].LinkOpacity : 1f,
            satParcels.Count > 1 ? satParcels[1].LinkOpacity : 1f,
            satParcels.Count > 2 ? satParcels[2].LinkOpacity : 1f,
            satParcels.Count > 3 ? satParcels[3].LinkOpacity : 1f),
         SatLinkOpacity1 = new Vector4(
            satParcels.Count > 4 ? satParcels[4].LinkOpacity : 1f,
            satParcels.Count > 5 ? satParcels[5].LinkOpacity : 1f,
            satParcels.Count > 6 ? satParcels[6].LinkOpacity : 1f,
            1f),
      };
      _context.UpdateSubresource(in hwyData, _highwayCb);
      _context.VSSetConstantBuffer(0, _highwayCb);
      _context.PSSetConstantBuffer(0, _highwayCb);
      _context.PSSetShaderResource(0, _noiseSrv);
      _context.PSSetSampler(0, _linearWrapSampler);
      if(_ribbonVb is not null && _ribbonIb is not null && _ribbonIndexCount > 0)
      {
         _context.IASetVertexBuffer(VertexBufferSlot, _ribbonVb, (uint)Marshal.SizeOf<HighwayRibbonVertex>());
         _context.IASetIndexBuffer(_ribbonIb, Format.R32_UInt, 0);
         _context.DrawIndexed((uint)_ribbonIndexCount, 0, 0);
      }

      _context.PSSetShaderResource(0, null!);

      if(mirrorY > 0f && _activePacketCount > 0)
      {
         _context.IASetInputLayout(_packetLayout);
         _context.VSSetShader(_packetVs);
         _context.PSSetShader(_packetPs);
         var pktData = new PacketConstants { VP = vp, CamPosMirror = new Vector4(camPos, mirrorY) };
         _context.UpdateSubresource(in pktData, _packetCb);
         _context.VSSetConstantBuffer(0, _packetCb);
         _context.IASetVertexBuffer(VertexBufferSlot, _packetQuadVb, (uint)Marshal.SizeOf<Vector2>());
         _context.IASetVertexBuffer(InstanceBufferSlot, _packetInstanceVb, (uint)Marshal.SizeOf<PacketInstanceData>());
         _context.DrawInstanced(QuadVertexCount, (uint)_activePacketCount, 0, 0);
      }
   }

   /// <summary>
   /// Renders holographic shockwaves, primary-host orbital rings, volumetric god-rays, mist plumes, and offline beacons.
   /// </summary>
   private void RenderHolographicFx(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      _context.IASetInputLayout(_fxLayout);
      _context.VSSetShader(_fxVs);
      _context.PSSetShader(_fxPs);
      _context.PSSetShaderResource(0, _noiseSrv);
      _context.PSSetSampler(0, _linearWrapSampler);
      _context.IASetVertexBuffer(VertexBufferSlot, _fxQuadVb, (uint)Marshal.SizeOf<FxQuadVertex>());

      DrawBottleneckShockwaveRings(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp);
      DrawPrimaryOrbitalRings(vp, camPos, mirrorY, theme, heroBindings, time, spikeAmp);
      if(mirrorY > 0f)
      {
         DrawGodRaysAndMistPlumes(vp, camPos, mirrorY, theme, time, spikeAmp, nightFactor);
      }

      foreach(MetropolisHeroBinding binding in heroBindings)
      {
         if(!binding.IsOffline)
         {
            continue;
         }

         var beaconPos = new Vector3(binding.Slot.Position.X, binding.Slot.Height + OfflineBeaconHeightOffset, binding.Slot.Position.Z);
         Matrix4x4 model = MetropolisSceneBuilder.CreateBillboardMatrix(beaconPos, camPos, OfflineBeaconSize, OfflineBeaconSize);
         DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, 1.0f, s_offlineBeaconColorA, s_offlineBeaconColorB, fxType: FxTypeOfflineBeacon);
      }

      _context.PSSetShaderResource(0, null!);
   }


   /// <summary>
   /// Draws animated thermal shockwave rings around bottlenecked or heavily loaded hero towers without per-frame heap allocations.
   /// </summary>
   private void DrawBottleneckShockwaveRings(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp)
   {
      foreach(MetropolisHeroBinding binding in heroBindings)
      {
         if(binding.IsOffline || binding.IsSatellite)
         {
            continue;
         }

         float hotFade = GetSmoothedHot(binding.Slot.SlotIndex);
         if(hotFade <= ShockwaveMinHotFade)
         {
            continue;
         }

         float radiusScale = ShockwaveRadiusScaleBase + (ShockwaveRadiusScaleRange * hotFade);
         float towerScale = Math.Clamp(binding.Slot.Radius / ShockwaveTowerRadiusNorm, ShockwaveTowerScaleMin, ShockwaveTowerScaleMax);
         float h = binding.Slot.Height;
         Vector3 pos = binding.Slot.Position;

         for(int i = 0; i < s_shockwaveRingSpecs.Length; i++)
         {
            (float heightRatio, float baseRadius, float spikeRadius, float tx, float tz, float phase) = s_shockwaveRingSpecs[i];
            float radius = (baseRadius + (spikeAmp * spikeRadius)) * radiusScale * towerScale;
            Matrix4x4 model = MetropolisSceneBuilder.CreateHorizontalRingMatrix(pos.X, h * heightRatio, pos.Z, radius, tx, tz);
            DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, phase, theme.Crimson, s_shockwaveHotColorB, fxType: FxTypeShockwave, fadeScale: hotFade);
         }
      }
   }

   /// <summary>
   /// Draws the three counter-rotating holographic orbital telemetry rings crowning the online primary host tower.
   /// </summary>
   private void DrawPrimaryOrbitalRings(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float time,
      float spikeAmp)
   {
      if(heroBindings.Count == 0 || heroBindings[HeroSlotPrimaryHost].IsOffline)
      {
         return;
      }

      MetropolisHeroSlot wsSlot = heroBindings[HeroSlotPrimaryHost].Slot;
      Vector3 wsPos = wsSlot.Position;
      float h = wsSlot.Height;
      float rScale = Math.Clamp(wsSlot.Radius / OrbitalTowerRadiusNorm, OrbitalTowerScaleMin, OrbitalTowerScaleMax);

      for(int i = 0; i < s_orbitalRingSpecs.Length; i++)
      {
         (float heightRatio, float baseRadius, float tx, float tz, float phase) = s_orbitalRingSpecs[i];
         Matrix4x4 model = MetropolisSceneBuilder.CreateHorizontalRingMatrix(wsPos.X, h * heightRatio, wsPos.Z, baseRadius * rScale, tx, tz);
         DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, phase, theme.Primary, theme.Bright, fxType: FxTypeOrbitalRing);
      }
   }

   /// <summary>
   /// Draws additive volumetric searchlight shafts and low-altitude urban mist plumes.
   /// </summary>
   private void DrawGodRaysAndMistPlumes(
      Matrix4x4 vp,
      Vector3 camPos,
      float mirrorY,
      MetropolisThemeColors theme,
      float time,
      float spikeAmp,
      float nightFactor)
   {
      foreach(GodRaySpec ray in _scene.GodRays)
      {
         Matrix4x4 model = MetropolisSceneBuilder.CreateGodRayMatrix(ray, camPos);
         DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, ray.Intensity * (1.0f - (nightFactor * GodRayNightAttenuation)), theme.GodRayColor, theme.Bright, fxType: FxTypeGodRay);
      }

      // Render billowing low-altitude ground fog banks with premultiplied alpha so they genuinely veil building bases above the ocean
      _context.OMSetBlendState(_blendPremulAlpha);
      foreach(MistPlumeSpec mp in _dynamicMistPlumes)
      {
         Vector3 tint = ResolveMistTint(mp.Tint, theme);
         Matrix4x4 model = MetropolisSceneBuilder.CreateBillboardMatrix(mp.Position, camPos, mp.Scale, mp.Scale * MistPlumeAspectRatio);
         DrawFxQuad(vp, model, camPos, mirrorY, time, spikeAmp, mp.Seed, tint, theme.FogColor, fxType: FxTypeMistPlume, fadeScale: 1.0f - (nightFactor * GodRayNightAttenuation));
      }

      _context.OMSetBlendState(_blendAdditive);
   }

   /// <summary>
   /// Updates the FX constant buffer and draws a single unit quad with the specified effect parameters.
   /// </summary>
   private void DrawFxQuad(
      Matrix4x4 vp,
      Matrix4x4 model,
      Vector3 camPos,
      float mirrorY,
      float time,
      float spikeAmp,
      float param,
      Vector3 colorA,
      Vector3 colorB,
      int fxType,
      float fadeScale = 1.0f)
   {
      var fxData = new FxConstants
      {
         VP = vp,
         Model = model,
         Params = new Vector4(mirrorY, time, spikeAmp, param),
         ColorAAndType = new Vector4(colorA, fxType),
         ColorB = new Vector4(colorB, fadeScale),
         CamPos = new Vector4(camPos, _smoothedFleetLoad),
      };
      _context.UpdateSubresource(in fxData, _fxCb);
      _context.VSSetConstantBuffer(0, _fxCb);
      _context.PSSetConstantBuffer(0, _fxCb);
      _context.Draw(QuadVertexCount, 0);
   }

   /// <summary>
   /// Smoothly integrates per-slot thermal envelopes, full-fleet ocean roughness, and monotonic wave/surf/fog phase clocks.
   /// </summary>
   private void UpdateSmoothedThermalEnvelopes(
      VigiliaSnapshot? snapshot,
      IReadOnlyList<MetropolisHeroBinding> bindings,
      float dt,
      bool isFirstFrame,
      float elapsedSeconds,
      float spikeAmp)
   {
      float targetFleetLoad = snapshot is not null
         ? MetropolisSceneBuilder.ComputeAggregateFleetLoad(snapshot, spikeAmp)
         : MetropolisSceneBuilder.ComputeAggregateFleetLoad(bindings, spikeAmp);
      if(isFirstFrame)
      {
         _smoothedFleetLoad = targetFleetLoad;
         _oceanWaveClock = elapsedSeconds * float.Lerp(OceanWaveSpeedCalm, OceanWaveSpeedStorm, _smoothedFleetLoad);
         _oceanSurfClock = elapsedSeconds * float.Lerp(OceanSurfSpeedCalm, OceanSurfSpeedStorm, _smoothedFleetLoad);
         _oceanFogClock = elapsedSeconds * float.Lerp(OceanFogSpeedCalm, OceanFogSpeedStorm, _smoothedFleetLoad);
      }
      else
      {
         float seaRate = targetFleetLoad > _smoothedFleetLoad ? FleetLoadRiseRate : FleetLoadDecayRate;
         _smoothedFleetLoad += (targetFleetLoad - _smoothedFleetLoad) * (1.0f - MathF.Exp(-dt * seaRate));
         _oceanWaveClock += dt * float.Lerp(OceanWaveSpeedCalm, OceanWaveSpeedStorm, _smoothedFleetLoad);
         _oceanSurfClock += dt * float.Lerp(OceanSurfSpeedCalm, OceanSurfSpeedStorm, _smoothedFleetLoad);
         _oceanFogClock += dt * float.Lerp(OceanFogSpeedCalm, OceanFogSpeedStorm, _smoothedFleetLoad);
      }

      Span<float> targets = stackalloc float[MaxTrackedHeroSlots];
      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         int slotIdx = b.Slot.SlotIndex;
         if(b.IsOffline || b.IsSatellite || slotIdx < 0 || slotIdx >= targets.Length)
         {
            continue;
         }

         float loadRamp = Math.Clamp((b.LoadFactor - ThermalRampStartLoad) / ThermalRampLoadSpan, 0f, 1f);
         float smoothRamp = loadRamp * loadRamp * (SmoothstepCubicA - (SmoothstepCubicB * loadRamp));
         targets[slotIdx] = b.IsBottlenecked ? 1.0f : (smoothRamp * ThermalNonBottleneckScale);
      }

      for(int s = 0; s < _smoothedHot.Length; s++)
      {
         float target = targets[s];
         if(isFirstFrame)
         {
            _smoothedHot[s] = target;
            continue;
         }

         float rate = target > _smoothedHot[s] ? ThermalWarmupRate : ThermalCooldownRate;
         float step = 1.0f - MathF.Exp(-dt * rate);
         _smoothedHot[s] += (target - _smoothedHot[s]) * step;
         if(_smoothedHot[s] < ThermalZeroSnapEpsilon && target <= 0f)
         {
            _smoothedHot[s] = 0f;
         }
      }
   }

   /// <summary>
   /// Returns the temporally smoothed thermal intensity for the specified hero slot index.
   /// </summary>
   private float GetSmoothedHot(int slotIndex) =>
      slotIndex >= 0 && slotIndex < _smoothedHot.Length ? _smoothedHot[slotIndex] : 0f;

   /// <summary>
   /// Computes dynamic world-space spire accent lights from actual placed fleet towers so 1..16-node clusters never emit phantom peer light pools.
   /// </summary>
   private (Vector4 Primary, Vector4 Alert, Vector4 Secondary) ComputeDynamicAccentLights(IReadOnlyList<MetropolisHeroBinding> bindings, float spikeAmp)
   {
      Vector4 primary = Vector4.Zero;
      Vector4 alert = Vector4.Zero;
      Vector4 secondary = Vector4.Zero;
      int alertSlot = -1;
      float bestAlertScore = 0f;
      float bestSecondaryLoad = -1f;

      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         if(b.IsSatellite || b.IsOffline || b.IsStandby || string.Equals(b.Tone, "standby", StringComparison.Ordinal))
         {
            continue;
         }

         int slotIdx = b.Slot.SlotIndex;
         Vector3 pos = b.Slot.Position;
         float hot = GetSmoothedHot(slotIdx);
         if(slotIdx == HeroSlotPrimaryHost)
         {
            primary = new Vector4(pos.X, b.Slot.Height * 0.42f, pos.Z, 1.0f);
         }

         float alertScore = (b.IsBottlenecked ? 1.0f : 0f) + hot + (slotIdx > HeroSlotPrimaryHost ? b.LoadFactor * 0.45f : 0f);
         if(alertScore > bestAlertScore && (b.IsBottlenecked || hot > 0.12f || (spikeAmp > SpikeBoostThreshold && slotIdx > HeroSlotPrimaryHost)))
         {
            bestAlertScore = alertScore;
            alertSlot = slotIdx;
            float intensity = Math.Clamp((b.LoadFactor * 0.48f) + (hot * 0.56f) + (spikeAmp * 0.25f), 0.12f, 1.0f);
            alert = new Vector4(pos.X, b.Slot.Height * 0.50f, pos.Z, intensity);
         }
      }

      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         int slotIdx = b.Slot.SlotIndex;
         if(b.IsSatellite || b.IsOffline || b.IsStandby || slotIdx == HeroSlotPrimaryHost || slotIdx == alertSlot || string.Equals(b.Tone, "standby", StringComparison.Ordinal))
         {
            continue;
         }

         if(b.LoadFactor > bestSecondaryLoad)
         {
            bestSecondaryLoad = b.LoadFactor;
            Vector3 pos = b.Slot.Position;
            float intensity = Math.Clamp(0.24f + (b.LoadFactor * 0.62f), 0.24f, 1.0f);
            secondary = new Vector4(pos.X, b.Slot.Height * 0.44f, pos.Z, intensity);
         }
      }

      return (primary, alert, secondary);
   }

   /// <summary>
   /// Returns whether any active non-satellite fleet tower is currently in a bottlenecked thermal state.
   /// </summary>
   private static bool HasAnyBottleneckedTower(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      for(int i = 0; i < bindings.Count; i++)
      {
         if(!bindings[i].IsSatellite && !bindings[i].IsOffline && bindings[i].IsBottlenecked)
         {
            return true;
         }
      }

      return false;
   }

   /// <summary>
   /// Executes the bright-pass extraction, 5-pass bilinear Gaussian bloom, and single-pass ACES/HDR scene composite.
   /// </summary>
   private void RunPostProcess(float time, float nightFactor, float luminanceScale, Vector4 virtualUvRect)
   {
      if(_hdrTarget is null || _bloomTightA is null || _bloomTightB is null || _bloomWideA is null || _bloomWideB is null || _backBufferRtv is null)
      {
         return;
      }

      _context.OMSetDepthStencilState(_depthDisabled);
      _context.OMSetBlendState(_blendOpaque);
      _context.RSSetState(_rasterCullNone);
      _context.IASetInputLayout(null);
      _context.IASetPrimitiveTopology(PrimitiveTopology.TriangleList);
      _context.VSSetShader(_fullscreenVs);
      _context.PSSetSampler(0, _linearClampSampler);

      _context.OMSetRenderTargets(_bloomTightA.Rtv);
      _context.RSSetViewport(new Viewport(0f, 0f, _bloomTightA.Width, _bloomTightA.Height, 0f, 1f));
      _context.PSSetShader(_brightPassPs);
      _context.PSSetShaderResource(0, _hdrTarget.Srv);
      _context.Draw(FullscreenTriangleVertexCount, 0);
      _context.PSSetShaderResource(0, null!);

      _context.PSSetShader(_blurPs);
      RunBlurPass(_bloomTightA, _bloomTightB, BloomTightOffsetPx / _bloomTightA.Width, 0f);
      RunBlurPass(_bloomTightB, _bloomTightA, 0f, BloomTightOffsetPx / _bloomTightA.Height);
      RunBlurPass(_bloomTightA, _bloomWideA, BloomWidePass1OffsetPx / _bloomWideA.Width, 0f);
      RunBlurPass(_bloomWideA, _bloomWideB, 0f, BloomWidePass1OffsetPx / _bloomWideA.Height);

      _context.OMSetRenderTargets(_backBufferRtv);
      _context.RSSetViewport(new Viewport(0f, 0f, _width, _height, 0f, 1f));
      _context.PSSetShader(_compositePs);

      var compData = new CompositeConstants
      {
         Params = new Vector4(time, nightFactor, luminanceScale, _isHdrActive ? _hdrPeakScale : SdrPeakScale),
         Resolution = new Vector4(_width, _height, _hdrPaperWhiteScale, 0f),
         VirtualUvRect = virtualUvRect,
         HudParams = Vector4.Zero,
      };
      _context.UpdateSubresource(in compData, _compositeCb);
      _context.PSSetConstantBuffer(0, _compositeCb);
      _context.PSSetShaderResource(0, _hdrTarget.Srv);
      _context.PSSetShaderResource(1, _bloomTightA.Srv);
      _context.PSSetShaderResource(2, _bloomWideB.Srv);
      _context.Draw(FullscreenTriangleVertexCount, 0);

      _context.PSSetShaderResource(0, null!);
      _context.PSSetShaderResource(1, null!);
      _context.PSSetShaderResource(2, null!);
   }

   /// <summary>
   /// Executes a single directional separable Gaussian blur pass from <paramref name="source"/> into <paramref name="dest"/>.
   /// </summary>
   private void RunBlurPass(RenderTargetBundle source, RenderTargetBundle dest, float dirX, float dirY)
   {
      _context.OMSetRenderTargets(dest.Rtv);
      _context.RSSetViewport(new Viewport(0f, 0f, dest.Width, dest.Height, 0f, 1f));
      var blurData = new BlurConstants { Dir = new Vector4(dirX, dirY, 0f, 0f) };
      _context.UpdateSubresource(in blurData, _blurCb);
      _context.PSSetConstantBuffer(0, _blurCb);
      _context.PSSetShaderResource(0, source.Srv);
      _context.Draw(FullscreenTriangleVertexCount, 0);
      _context.PSSetShaderResource(0, null!);
   }


   /// <summary>
   /// Refreshes the cached Direct2D roaming overlay bitmap and callout/chrome sprite atlas at ~2.2 Hz or immediately on state changes.
   /// </summary>
   private void RefreshHudCacheIfNeeded(
      DisplaySpanViewport span,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      float elapsedSeconds,
      bool isNightWatch,
      bool redacted,
      bool showDevHotkeys,
      MetropolisCameraMode cameraMode,
      string paletteName,
      HudDensityPreset hudDensity,
      bool showBuildingCallouts,
      bool showFpsCounter,
      bool forceRefresh)
   {
      if(_calloutAtlasD2dBitmap is null)
      {
         return;
      }

      bool stateChanged = !ReferenceEquals(snapshot, _lastHudSnapshot)
         || connectionState != _lastHudConnectionState
         || !string.Equals(paletteName, _lastHudPaletteName, StringComparison.Ordinal)
         || cameraMode != _lastHudCameraMode
         || hudDensity != _lastHudDensity
         || showBuildingCallouts != _lastHudShowBuildingCallouts
         || showFpsCounter != _lastHudShowFpsCounter
         || redacted != _lastHudRedacted
         || isNightWatch != _lastHudNightWatch
         || showDevHotkeys != _lastHudShowDevHotkeys;
      float sinceLastRefresh = MathF.Abs(elapsedSeconds - _lastHudRefreshTime);
      if(!forceRefresh && _hudHasContent && !stateChanged && sinceLastRefresh < HudRefreshIntervalSeconds)
      {
         return;
      }

      _lastHudRefreshTime = elapsedSeconds;
      _lastHudSnapshot = snapshot;
      _lastHudConnectionState = connectionState;
      _lastHudPaletteName = paletteName;
      _lastHudCameraMode = cameraMode;
      _lastHudDensity = hudDensity;
      _lastHudShowBuildingCallouts = showBuildingCallouts;
      _lastHudShowFpsCounter = showFpsCounter;
      _lastHudRedacted = redacted;
      _lastHudNightWatch = isNightWatch;
      _lastHudShowDevHotkeys = showDevHotkeys;
      _hudHasContent = true;

      EnsureScaledFonts(span.ReferenceHeight);
      float uiScale = ComputeUiScale(span.ReferenceHeight);
      float dim = isNightWatch ? CyberdeckPalette.NightWatchLuminanceMultiplier : 1.0f;

      _context.OMSetRenderTargets(ReadOnlySpan<ID3D11RenderTargetView>.Empty);
      RasterizeOverlayCache(span, theme, heroBindings, snapshot, uiScale, elapsedSeconds, isNightWatch, redacted, dim, hudDensity);
      RasterizeCalloutAtlas(theme, heroBindings, snapshot, connectionState, uiScale, showDevHotkeys, cameraMode, paletteName, hudDensity, showBuildingCallouts, showFpsCounter, dim);
   }

   /// <summary>
   /// Rasterizes the roaming telemetry overlay and feathered scrim at local texture origin so GPU positioning can glide at 165+ FPS.
   /// </summary>
   private void RasterizeOverlayCache(
      DisplaySpanViewport span,
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      float uiScale,
      float elapsedSeconds,
      bool isNightWatch,
      bool redacted,
      float dim,
      HudDensityPreset hudDensity)
   {
      if(hudDensity is HudDensityPreset.Cinematic or HudDensityPreset.Pure3D || _width < OverlayMinViewportWidth || _height < OverlayMinViewportHeight)
      {
         _overlayHasContent = false;
         return;
      }

      bool isCompact = hudDensity == HudDensityPreset.Compact;
      float widthRatio = isCompact ? CompactOverlayWidthRatio : OverlayWidthRatio;
      float heightRatio = isCompact ? CompactOverlayHeightRatio : OverlayHeightRatio;
      float margin = OverlayMarginBase * uiScale;
      float maxOverlayW = MathF.Max(OverlayMinWidth, span.RoamWidth - (margin * SmoothstepCubicB));
      float maxOverlayH = MathF.Max(OverlayMinHeight, span.RoamHeight - (margin * SmoothstepCubicB));
      float overlayW = MathF.Min(span.ReferenceWidth * widthRatio, maxOverlayW);
      float overlayH = MathF.Min(span.ReferenceHeight * heightRatio, maxOverlayH);

      float scrimLeft = ScrimLeftPad * uiScale;
      float scrimRight = ScrimRightPad * uiScale;
      float featherSpan = ScrimFeatherSpan * uiScale;
      float scrimTop = (ScrimTopPad * uiScale) + featherSpan;
      float scrimBottom = (ScrimBottomPad * uiScale) + featherSpan;
      float logicalW = overlayW + scrimLeft + scrimRight;
      float logicalH = overlayH + scrimTop + scrimBottom;

      float longestEdge = MathF.Max(logicalW, logicalH);
      float texScale = longestEdge > MaxOverlayCacheEdge ? MaxOverlayCacheEdge / longestEdge : 1.0f;
      int texW = Math.Max(MinViewportDimension, (int)MathF.Ceiling(logicalW * texScale));
      int texH = Math.Max(MinViewportDimension, (int)MathF.Ceiling(logicalH * texScale));

      EnsureOverlayCacheTexture(texW, texH);
      if(_overlayCacheD2dBitmap is null)
      {
         _overlayHasContent = false;
         return;
      }

      _overlayOriginOffsetX = scrimLeft;
      _overlayOriginOffsetY = scrimTop;
      _overlayLogicalWidth = logicalW;
      _overlayLogicalHeight = logicalH;

      _d2dContext.Target = _overlayCacheD2dBitmap;
      _d2dContext.BeginDraw();
      try
      {
         _d2dContext.Clear(s_clearTransparent);
         _d2dContext.Transform = Matrix3x2.CreateScale(texW / logicalW, texH / logicalH);
         DrawSixtyPercentOverlay(theme, heroBindings, snapshot, scrimLeft, scrimTop, overlayW, overlayH, uiScale, elapsedSeconds, isNightWatch, redacted, dim, isCompact);
      }
      finally
      {
         _d2dContext.EndDraw();
      }

      _overlayHasContent = true;
   }

   /// <summary>
   /// Allocates or resizes the offscreen BGRA8 Direct2D texture caching the roaming telemetry overlay.
   /// </summary>
   private void EnsureOverlayCacheTexture(int width, int height)
   {
      if(_overlayCacheTex is not null && _overlayCacheWidth == width && _overlayCacheHeight == height)
      {
         return;
      }

      DisposeOverlayCacheResources();
      _overlayCacheWidth = width;
      _overlayCacheHeight = height;
      _overlayCacheTex = _device.CreateTexture2D(CreateTexture2DDesc(width, height, Format.B8G8R8A8_UNorm, SingleSampleCount, BindFlags.RenderTarget | BindFlags.ShaderResource));
      _overlayCacheSrv = _device.CreateShaderResourceView(_overlayCacheTex);

      using IDXGISurface overlaySurface = _overlayCacheTex.QueryInterface<IDXGISurface>();
      var bitmapProps = new BitmapProperties1(
         new D2D1PixelFormat(Format.B8G8R8A8_UNorm, D2D1AlphaMode.Premultiplied),
         StandardDpi,
         StandardDpi,
         BitmapOptions.Target | BitmapOptions.CannotDraw);
      _overlayCacheD2dBitmap = _d2dContext.CreateBitmapFromDxgiSurface(overlaySurface, bitmapProps);
   }

   /// <summary>
   /// Releases the offscreen Direct2D roaming overlay texture and its associated views.
   /// </summary>
   private void DisposeOverlayCacheResources()
   {
      if(ReferenceEquals(_d2dContext.Target, _overlayCacheD2dBitmap))
      {
         _d2dContext.Target = null;
      }

      _overlayCacheD2dBitmap?.Dispose();
      _overlayCacheD2dBitmap = null;
      _overlayCacheSrv?.Dispose();
      _overlayCacheSrv = null;
      _overlayCacheTex?.Dispose();
      _overlayCacheTex = null;
      _overlayCacheWidth = 0;
      _overlayCacheHeight = 0;
      _overlayHasContent = false;
   }

   /// <summary>
   /// Rasterizes the white anti-aliased diamond glyph, all hero spire callout pills, and corner chrome text strips into the cached sprite atlas.
   /// </summary>
   private void RasterizeCalloutAtlas(
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      TelemetryConnectionState connectionState,
      float uiScale,
      bool showDevHotkeys,
      MetropolisCameraMode cameraMode,
      string paletteName,
      HudDensityPreset hudDensity,
      bool showBuildingCallouts,
      bool showFpsCounter,
      float dim)
   {
      if(_calloutAtlasD2dBitmap is null)
      {
         return;
      }

      float maxStripW = CalloutAtlasWidth - (CalloutAtlasGutterPx * SmoothstepCubicB);
      _cachedCalloutSpriteCount = 0;
      _fpsSprite = default;
      _hotkeySprite = default;
      _bannerSprite = default;

      _d2dContext.Target = _calloutAtlasD2dBitmap;
      _d2dContext.BeginDraw();
      try
      {
         _d2dContext.Clear(s_clearTransparent);
         _d2dContext.Transform = Matrix3x2.Identity;

         float cursorY = RasterizeDiamondAtlasGlyph();
         if(hudDensity != HudDensityPreset.Pure3D && showBuildingCallouts)
         {
            cursorY = RasterizeHeroCalloutStrips(theme, heroBindings, uiScale, dim, maxStripW, cursorY);
         }

         if(hudDensity != HudDensityPreset.Pure3D && showFpsCounter)
         {
            cursorY = RasterizeFpsAtlasStrip(theme, uiScale, dim, maxStripW, cursorY);
         }

         cursorY = RasterizeHotkeyAtlasStrip(theme, showDevHotkeys, cameraMode, paletteName, hudDensity, uiScale, dim, maxStripW, cursorY);
         if(hudDensity != HudDensityPreset.Pure3D)
         {
            RasterizeBannerAtlasStrip(theme, connectionState, snapshot, uiScale, dim, maxStripW, cursorY);
         }
      }
      finally
      {
         _d2dContext.EndDraw();
      }
   }

   /// <summary>
   /// Pre-rasterizes a white 45-degree rotated diamond glyph into the callout atlas for smooth bilinear sub-pixel tinting.
   /// </summary>
   private float RasterizeDiamondAtlasGlyph()
   {
      float cellX = CalloutAtlasGutterPx;
      float cellY = CalloutAtlasGutterPx;
      float centerX = cellX + (DiamondAtlasCellSize * HalfFactor);
      float centerY = cellY + (DiamondAtlasCellSize * HalfFactor);
      _brush.Color = s_opaqueWhite;
      _d2dContext.Transform = Matrix3x2.CreateRotation(CalloutDiamondRotationRad, new Vector2(centerX, centerY));
      _d2dContext.FillRectangle(
         new RawRectF(
            centerX - DiamondAtlasHalfExtent,
            centerY - DiamondAtlasHalfExtent,
            centerX + DiamondAtlasHalfExtent,
            centerY + DiamondAtlasHalfExtent),
         _brush);
      _d2dContext.Transform = Matrix3x2.Identity;
      _diamondSpriteUv = MakeAtlasUvRect(cellX, cellY, DiamondAtlasCellSize, DiamondAtlasCellSize);
      return cellY + DiamondAtlasCellSize + CalloutAtlasGutterPx;
   }

   /// <summary>
   /// Rasterizes each hero spire callout label strip with a soft feathered drop-scrim into its own horizontal atlas row.
   /// </summary>
   private float RasterizeHeroCalloutStrips(
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float uiScale,
      float dim,
      float maxStripW,
      float cursorY)
   {
      float labelH = CalloutLabelHeight * uiScale;
      float textExtraW = CalloutTextExtraWidth * uiScale;
      float nameExtraW = CalloutNameExtraWidth * uiScale;
      float padLeft = CalloutScrimPadX * uiScale;
      float padTop = CalloutScrimPadY * uiScale;
      int heroCount = Math.Min(heroBindings.Count, MaxTrackedCalloutSlots);

      for(int i = 0; i < heroCount; i++)
      {
         MetropolisHeroBinding binding = heroBindings[i];
         string name = binding.DisplayName;
         string suffix = string.Concat(" · ", binding.MetricsLine);
         float nameW = MeasureTextWidth(name, _labelBoldFont);
         float fullW = MeasureTextWidth(string.Concat(name, suffix), _labelBoldFont);
         float stripW = MathF.Min(maxStripW, MathF.Ceiling(fullW + textExtraW + (padLeft * SmoothstepCubicB) + CalloutShadowOffset + CalloutAtlasPadPx));
         float stripH = MathF.Ceiling(labelH + (padTop * SmoothstepCubicB) + CalloutShadowOffset + CalloutShadowExtraHeight + CalloutAtlasPadPx);
         if(cursorY + stripH + CalloutAtlasGutterPx > CalloutAtlasHeight)
         {
            break;
         }

         RgbaColor toneCol = ResolveToneColor(binding.Tone, theme);
         RgbaColor lineCol = binding.IsBottlenecked ? s_bottleneckLineColor : (binding.IsOffline ? s_offlineLineColor : theme.HudLine);
         float x = CalloutAtlasGutterPx;
         if(_scrimBitmap is not null)
         {
            _d2dContext.DrawBitmap(_scrimBitmap, new RawRectF(x, cursorY, x + stripW, cursorY + stripH), Math.Clamp(CalloutScrimAlpha * dim, 0f, 1f), BitmapInterpolationMode.Linear, null);
         }

         float tx = x + padLeft;
         float ty = cursorY + padTop;
         _brush.Color = s_calloutShadowColor;
         _d2dContext.DrawText(string.Concat(name, suffix), _labelBoldFont, new RawRectF(tx + CalloutShadowOffset, ty + CalloutShadowOffset, tx + fullW + textExtraW, ty + labelH + CalloutShadowExtraHeight), _brush);
         _brush.Color = ToColor4(theme.HudPrimary, dim);
         _d2dContext.DrawText(name, _labelBoldFont, new RawRectF(tx, ty, tx + nameW + nameExtraW, ty + labelH), _brush);
         _brush.Color = ToColor4(toneCol, dim);
         _d2dContext.DrawText(suffix, _labelBoldFont, new RawRectF(tx + nameW, ty, tx + fullW + textExtraW, ty + labelH), _brush);

         _cachedCalloutSprites[_cachedCalloutSpriteCount++] = new CachedCalloutSprite(
            binding.Slot.SlotIndex, fullW, stripW, stripH, padLeft, padTop, MakeAtlasUvRect(x, cursorY, stripW, stripH), toneCol, lineCol);
         cursorY += stripH + CalloutAtlasGutterPx;
      }

      return cursorY;
   }

   /// <summary>
   /// Rasterizes the live FPS and display-mode badge into the HUD sprite atlas when FPS data is available.
   /// </summary>
   private float RasterizeFpsAtlasStrip(MetropolisThemeColors theme, float uiScale, float dim, float maxStripW, float cursorY)
   {
      if(_smoothedFps < FpsMinVisible)
      {
         return cursorY;
      }

      string rangeTag = _isHdrActive ? "HDR" : "SDR";
      string fpsText = string.Format(
         CultureInfo.InvariantCulture,
         "{0} FPS · {1} · {2}×{3}",
         (int)Math.Round(_smoothedFps),
         rangeTag,
         _width,
         _height);
      float height = FpsHeight * uiScale;
      float textW = MeasureTextWidth(fpsText, _hotkeyFont) + (FpsBoxExtraWidth * uiScale);
      float stripW = MathF.Min(maxStripW, MathF.Ceiling(textW + ShadowTextOffset + CalloutAtlasPadPx));
      float stripH = MathF.Ceiling(height + ShadowTextOffset + CalloutAtlasPadPx);
      if(cursorY + stripH + CalloutAtlasGutterPx > CalloutAtlasHeight)
      {
         return cursorY;
      }

      DrawShadowedText(fpsText, _hotkeyFont, CalloutAtlasGutterPx, cursorY, textW, height, ToColor4(theme.HudAccent, FpsTextAlpha * dim));
      _fpsSprite = new CachedChromeSprite(true, textW, stripW, stripH, MakeAtlasUvRect(CalloutAtlasGutterPx, cursorY, stripW, stripH));
      return cursorY + stripH + CalloutAtlasGutterPx;
   }

   /// <summary>
   /// Rasterizes the interactive windowed hotkey legend strip into the HUD sprite atlas when enabled.
   /// </summary>
   private float RasterizeHotkeyAtlasStrip(
      MetropolisThemeColors theme,
      bool showDevHotkeys,
      MetropolisCameraMode cameraMode,
      string paletteName,
      HudDensityPreset hudDensity,
      float uiScale,
      float dim,
      float maxStripW,
      float cursorY)
   {
      if(!showDevHotkeys)
      {
         return cursorY;
      }

      string hdrTag = _isHdrActive ? " · HDR" : string.Empty;
      string hint = string.Format(
         CultureInfo.InvariantCulture,
         "[{0}{1}] {2} · {3} | 1-6 CAM · -/+ SPD · T THEME · H HUD · S SURGE · N NIGHT · R REDACT · ESC",
         VigiliaSettings.FormatCameraModeTag(cameraMode),
         hdrTag,
         paletteName.ToUpperInvariant(),
         VigiliaSettings.FormatHudDensityTag(hudDensity));
      float hintH = HotkeyHeight * uiScale;
      float hintW = MeasureTextWidth(hint, _hotkeyFont) + (FpsBoxExtraWidth * uiScale);
      float stripW = MathF.Min(maxStripW, MathF.Ceiling(hintW + HotkeyShadowOffset + CalloutAtlasPadPx));
      float stripH = MathF.Ceiling(hintH + HotkeyShadowOffset + CalloutAtlasPadPx);
      if(cursorY + stripH + CalloutAtlasGutterPx > CalloutAtlasHeight)
      {
         return cursorY;
      }

      float x = CalloutAtlasGutterPx;
      _brush.Color = s_hotkeyShadowColor;
      _d2dContext.DrawText(hint, _hotkeyFont, new RawRectF(x + HotkeyShadowOffset, cursorY + HotkeyShadowOffset, x + hintW + HotkeyShadowOffset, cursorY + hintH + HotkeyShadowOffset), _brush);
      _brush.Color = ToColor4(theme.HudPrimary, HotkeyTextAlpha * dim);
      _d2dContext.DrawText(hint, _hotkeyFont, new RawRectF(x, cursorY, x + hintW, cursorY + hintH), _brush);
      _hotkeySprite = new CachedChromeSprite(true, hintW, stripW, stripH, MakeAtlasUvRect(x, cursorY, stripW, stripH));
      return cursorY + stripH + CalloutAtlasGutterPx;
   }

   /// <summary>
   /// Rasterizes the centered daemon reconnecting warning banner into the HUD sprite atlas when disconnected.
   /// </summary>
   private void RasterizeBannerAtlasStrip(
      MetropolisThemeColors theme,
      TelemetryConnectionState connectionState,
      VigiliaSnapshot? snapshot,
      float uiScale,
      float dim,
      float maxStripW,
      float cursorY)
   {
      if(connectionState != TelemetryConnectionState.Reconnecting || snapshot is not null)
      {
         return;
      }

      const string Banner = "DAEMON LINK LOST — RECONNECTING";
      float bannerH = BannerHeight * uiScale;
      float bannerW = MeasureTextWidth(Banner, _bannerFont) + (BannerBoxExtraWidth * uiScale);
      float stripW = MathF.Min(maxStripW, MathF.Ceiling(bannerW + BannerShadowOffset + CalloutAtlasPadPx));
      float stripH = MathF.Ceiling(bannerH + BannerShadowOffset + CalloutAtlasPadPx);
      if(cursorY + stripH + CalloutAtlasGutterPx > CalloutAtlasHeight)
      {
         return;
      }

      float x = CalloutAtlasGutterPx;
      _brush.Color = s_bannerShadowColor;
      _d2dContext.DrawText(Banner, _bannerFont, new RawRectF(x + BannerShadowOffset, cursorY + BannerShadowOffset, x + bannerW + BannerShadowOffset, cursorY + bannerH + BannerShadowOffset), _brush);
      _brush.Color = ToColor4(theme.HudAmber, BannerTextAlpha * dim);
      _d2dContext.DrawText(Banner, _bannerFont, new RawRectF(x, cursorY, x + bannerW, cursorY + bannerH), _brush);
      _bannerSprite = new CachedChromeSprite(true, bannerW, stripW, stripH, MakeAtlasUvRect(x, cursorY, stripW, stripH));
   }

   /// <summary>
   /// Computes normalized atlas UV bounds <c>(u0, v0, u1, v1)</c> for a rectangular pixel region inside the callout atlas.
   /// </summary>
   private static Vector4 MakeAtlasUvRect(float x, float y, float width, float height)
   {
      return new Vector4(
         x * CalloutAtlasInvWidth,
         y * CalloutAtlasInvHeight,
         (x + width) * CalloutAtlasInvWidth,
         (y + height) * CalloutAtlasInvHeight);
   }

   /// <summary>
   /// Computes local viewport bounds, visibility, and spire-callout exclusion rectangle for the OLED-roaming telemetry overlay.
   /// </summary>
   private (float Left, float Top, float Width, float Height, bool IsVisible, RawRectF ExclusionZone) ComputeRoamingOverlayBounds(
      DisplaySpanViewport span,
      float uiScale,
      float elapsedSeconds,
      HudDensityPreset hudDensity)
   {
      if(hudDensity is HudDensityPreset.Cinematic or HudDensityPreset.Pure3D)
      {
         var offscreen = new RawRectF(OffscreenExclusionMin, OffscreenExclusionMin, OffscreenExclusionMax, OffscreenExclusionMax);
         return (0f, 0f, 0f, 0f, false, offscreen);
      }

      bool isCompact = hudDensity == HudDensityPreset.Compact;
      float widthRatio = isCompact ? CompactOverlayWidthRatio : OverlayWidthRatio;
      float heightRatio = isCompact ? CompactOverlayHeightRatio : OverlayHeightRatio;
      float margin = OverlayMarginBase * uiScale;
      float maxOverlayW = MathF.Max(OverlayMinWidth, span.RoamWidth - (margin * SmoothstepCubicB));
      float maxOverlayH = MathF.Max(OverlayMinHeight, span.RoamHeight - (margin * SmoothstepCubicB));
      float overlayW = MathF.Min(span.ReferenceWidth * widthRatio, maxOverlayW);
      float overlayH = MathF.Min(span.ReferenceHeight * heightRatio, maxOverlayH);

      (float virtualLeft, float virtualTop) = HudLayoutEngine.ComputeRoamingOverlayOrigin(span, overlayW, overlayH, margin, elapsedSeconds);
      float localLeft = virtualLeft - span.ScreenX;
      float localTop = virtualTop - span.ScreenY;

      float padX = OverlayVisibilityPadX * uiScale;
      float padY = OverlayVisibilityPadY * uiScale;
      bool isVisible = (localLeft + overlayW + padX > 0f)
         && (localLeft - padX < _width)
         && (localTop + overlayH + padY > 0f)
         && (localTop - padY < _height);

      float exPad = OverlayExclusionPad * uiScale;
      RawRectF exclusionZone = isVisible
         ? new RawRectF(
            MathF.Max(0f, localLeft - exPad),
            MathF.Max(0f, localTop - exPad),
            MathF.Min(_width, localLeft + overlayW + exPad),
            MathF.Min(_height, localTop + overlayH + exPad))
         : new RawRectF(OffscreenExclusionMin, OffscreenExclusionMin, OffscreenExclusionMax, OffscreenExclusionMax);
      return (localLeft, localTop, overlayW, overlayH, isVisible, exclusionZone);
   }

   /// <summary>
   /// Draws the canonical four-band telemetry overlay (Mission Digest, Fleet Telemetry Strip, Active Agents, and Live Ops Stream) over a feathered dark veil.
   /// </summary>
   private void DrawSixtyPercentOverlay(
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      float leftX,
      float topY,
      float overlayW,
      float overlayH,
      float uiScale,
      float elapsedSeconds,
      bool isNightWatch,
      bool redacted,
      float dim,
      bool isCompact)
   {
      DrawFeatheredOverlayScrim(leftX, topY, overlayW, overlayH, uiScale, dim);

      int maxAgentRows = isCompact ? CompactMaxAgentRows : MaxAgentRows;
      int minStreamRows = isCompact ? CompactStreamMinRows : StreamMinRows;
      int maxStreamRows = isCompact ? CompactStreamMaxRows : StreamMaxRows;

      float cursorY = DrawMissionHeadlineBand(theme, snapshot, leftX, topY, overlayW, uiScale, isNightWatch, redacted, dim);
      cursorY = DrawFleetTelemetryBand(theme, heroBindings, snapshot, leftX, cursorY + (OverlayMissionGap * uiScale), overlayW, uiScale, elapsedSeconds, dim);
      cursorY = DrawActiveAgentsBand(theme, snapshot, leftX, cursorY + (OverlayBand2Gap * uiScale), overlayW, uiScale, elapsedSeconds, isNightWatch, redacted, dim, maxAgentRows);

      float band4Top = cursorY + (OverlayBand3Gap * uiScale);
      float remainingH = MathF.Max(OverlayMinStreamHeight * uiScale, (topY + overlayH) - band4Top);
      DrawLiveOpsStreamBand(theme, snapshot?.OpsStream ?? [], leftX, band4Top, overlayW, remainingH, uiScale, elapsedSeconds, redacted, dim, minStreamRows, maxStreamRows);
   }

   /// <summary>
   /// Paints a four-sided feathered dark translucent backdrop behind the roaming telemetry overlay using the pre-baked scrim bitmap.
   /// </summary>
   private void DrawFeatheredOverlayScrim(float leftX, float topY, float overlayW, float overlayH, float uiScale, float dim)
   {
      if(_scrimBitmap is null)
      {
         return;
      }

      float rawLeft = leftX - (ScrimLeftPad * uiScale);
      float rawRight = leftX + overlayW + (ScrimRightPad * uiScale);
      float featherSpan = ScrimFeatherSpan * uiScale;
      float rawTop = topY - (ScrimTopPad * uiScale) - featherSpan;
      float rawBottom = topY + overlayH + (ScrimBottomPad * uiScale) + featherSpan;
      if(rawRight <= rawLeft || rawBottom <= rawTop)
      {
         return;
      }

      _d2dContext.DrawBitmap(
         _scrimBitmap,
         new RawRectF(rawLeft, rawTop, rawRight, rawBottom),
         Math.Clamp(dim, 0f, 1f),
         BitmapInterpolationMode.Linear,
         null);
   }

   /// <summary>
   /// Draws Band 1 of the overlay showing up to five fleet nodes with live utilization metrics and micro progress bars.
   /// </summary>
   private float DrawFleetTelemetryBand(
      MetropolisThemeColors theme,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      VigiliaSnapshot? snapshot,
      float leftX,
      float startY,
      float overlayW,
      float uiScale,
      float elapsedSeconds,
      float dim)
   {
      float headerH = SectionHeaderHeight * uiScale;
      DrawShadowedText("FLEET TELEMETRY · TAILSCALE MESH", _sectionHeaderFont, leftX, startY, overlayW, headerH, ToColor4(theme.HudAccent, FleetHeaderAlpha * dim));
      _brush.Color = ToColor4(theme.HudAccent, FleetDividerAlpha * dim);
      _d2dContext.DrawLine(new Vector2(leftX, startY + headerH), new Vector2(leftX + (overlayW * FleetDividerWidthRatio), startY + headerH), _brush, SectionDividerStrokeWidth * uiScale);

      float rowY = startY + headerH + (FleetRowTopGap * uiScale);
      var fleetNodes = new List<MetropolisHeroBinding>(heroBindings.Count);
      for(int i = 0; i < heroBindings.Count; i++)
      {
         if(!heroBindings[i].IsSatellite)
         {
            fleetNodes.Add(heroBindings[i]);
         }
      }

      int nodeCount = Math.Max(1, Math.Min(MaxFleetColumns, fleetNodes.Count));
      float colGap = FleetColumnGap * uiScale;
      float colW = (overlayW - (colGap * (nodeCount - 1))) / nodeCount;
      float pulse = FleetPulseBase + (FleetPulseAmp * MathF.Sin(elapsedSeconds * FleetPulseSpeed));

      for(int i = 0; i < nodeCount && i < fleetNodes.Count; i++)
      {
         MetropolisHeroBinding binding = fleetNodes[i];
         NodeTelemetry? rawNode = ResolveNodeTelemetry(snapshot, binding.Slot.SlotIndex);
         float colX = leftX + (i * (colW + colGap));
         DrawFleetNodeColumn(theme, binding, rawNode, colX, rowY, colW, uiScale, pulse, dim);
      }

      return rowY + (FleetBandRowHeight * uiScale);
   }

   /// <summary>
   /// Draws a single fleet node column header, status indicator, bottleneck badge, and metric block.
   /// </summary>
   private void DrawFleetNodeColumn(
      MetropolisThemeColors theme,
      MetropolisHeroBinding binding,
      NodeTelemetry? node,
      float x,
      float y,
      float colW,
      float uiScale,
      float pulse,
      float dim)
   {
      RgbaColor toneCol = ResolveToneColor(binding.Tone, theme);
      float dotR = FleetDotRadius * uiScale;
      float dotAlpha = binding.IsBottlenecked
         ? (FleetDotBottleneckBaseAlpha + (FleetDotBottleneckPulseAlpha * pulse))
         : (binding.IsOffline ? FleetDotOfflineAlpha : FleetDotOnlineAlpha);
      _brush.Color = ToColor4(toneCol, dotAlpha * dim);
      _d2dContext.FillEllipse(new Ellipse(new Vector2(x + dotR, y + (FleetDotCenterY * uiScale)), dotR, dotR), _brush);

      float textX = x + (FleetNameOffsetX * uiScale);
      float textW = MathF.Max(FleetMinNameWidth, colW - (FleetNameOffsetX * uiScale));
      string nodeName = Truncate(binding.DisplayName, FleetMaxNameLength);
      DrawShadowedText(nodeName, _fleetNodeFont, textX, y, textW, FleetNameHeight * uiScale, ToColor4(theme.HudPrimary, FleetNameAlpha * dim));

      if(binding.IsBottlenecked)
      {
         float nameW = MeasureTextWidth(nodeName, _fleetNodeFont);
         float badgeX = textX + MathF.Min(nameW + (FleetBadgeGap * uiScale), textW * FleetBadgeMaxOffsetRatio);
         if(badgeX + (FleetBadgeMinFitWidth * uiScale) <= x + colW + (FleetBadgeOverflowPad * uiScale))
         {
            float badgeW = MathF.Max(FleetBadgeMinWidth, (x + colW) - badgeX + (FleetBadgeExtraWidth * uiScale));
            float badgeAlpha = (FleetBadgeBaseAlpha + (FleetBadgePulseAlpha * pulse)) * dim;
            DrawShadowedText("BOTTLENECK", _sectionHeaderFont, badgeX, y + (FleetBadgeOffsetY * uiScale), badgeW, FleetBadgeHeight * uiScale, ToColor4(theme.HudCrimson, badgeAlpha));
         }
      }

      DrawFleetNodeMetrics(theme, binding, node, toneCol, x, y, colW, uiScale, dim);
   }

   /// <summary>
   /// Draws the CPU, GPU, RAM, active-agent counts, and split utilization bars beneath a fleet node header.
   /// </summary>
   private void DrawFleetNodeMetrics(
      MetropolisThemeColors theme,
      MetropolisHeroBinding binding,
      NodeTelemetry? node,
      RgbaColor toneCol,
      float x,
      float y,
      float colW,
      float uiScale,
      float dim)
   {
      float line2Y = y + (FleetLine2Y * uiScale);
      float line3Y = y + (FleetLine3Y * uiScale);
      float barY = y + (FleetBarY * uiScale);
      float barH = MathF.Max(FleetBarMinHeight, FleetBarHeight * uiScale);
      float metricH = FleetMetricHeight * uiScale;

      bool isStandby = string.Equals(binding.Tone, "standby", StringComparison.Ordinal);
      if(binding.IsOffline || isStandby || node is null)
      {
         string stateStr = binding.IsOffline ? "OFFLINE" : "NO TELEMETRY";
         DrawShadowedText(stateStr, _fleetMetricFont, x, line2Y, colW, metricH, ToColor4(toneCol, FleetStateTextAlpha * dim));
         DrawMicroProgressBar(x, barY, colW * FleetBarWidthRatio, barH, 0f, toneCol, dim * FleetOfflineBarDim);
         return;
      }

      int cpuInt = (int)MathF.Round(Math.Clamp(node.CpuPercent, 0f, PercentMax));
      int? gpuInt = node.GpuPercent is float g ? (int)MathF.Round(Math.Clamp(g, 0f, PercentMax)) : null;
      string computeLine = gpuInt is int gv
         ? string.Format(CultureInfo.InvariantCulture, "CPU {0}% · GPU {1}%", cpuInt, gv)
         : string.Format(CultureInfo.InvariantCulture, "CPU {0}%", cpuInt);

      string ramPart = node.RamTotalGb > FleetRamTotalValidThreshold
         ? string.Format(CultureInfo.InvariantCulture, "RAM {0:0}/{1:0}G", node.RamUsedGb, node.RamTotalGb)
         : string.Format(CultureInfo.InvariantCulture, "RAM {0:0}%", node.RamPercent);
      string memAgentLine = node.ActiveAgents > 0
         ? string.Format(CultureInfo.InvariantCulture, "{0} · {1} AGT", ramPart, node.ActiveAgents)
         : ramPart;

      DrawShadowedText(computeLine, _fleetMetricFont, x, line2Y, colW, metricH, ToColor4(binding.IsBottlenecked ? theme.HudCrimson : theme.HudPrimary, FleetComputeTextAlpha * dim));
      DrawShadowedText(memAgentLine, _fleetMetricFont, x, line3Y, colW, metricH, ToColor4(theme.HudPrimary, FleetMemTextAlpha * dim));

      float splitGap = FleetSplitBarGap * uiScale;
      float halfBarW = ((colW * FleetBarWidthRatio) - splitGap) * HalfFactor;
      RgbaColor cpuBarCol = cpuInt >= HighUtilizationThreshold ? theme.HudCrimson : theme.HudAccent;
      DrawMicroProgressBar(x, barY, halfBarW, barH, cpuInt / PercentMax, cpuBarCol, dim);

      float secondFrac = gpuInt is int gVal ? gVal / PercentMax : Math.Clamp(node.RamPercent / PercentMax, 0f, 1f);
      RgbaColor secondCol = (gpuInt ?? 0) >= HighUtilizationThreshold ? theme.HudCrimson : theme.HudSecondary;
      DrawMicroProgressBar(x + halfBarW + splitGap, barY, halfBarW, barH, secondFrac, secondCol, dim);
   }

   /// <summary>
   /// Draws a compact horizontal utilization bar with a subtle translucent track and colored fill.
   /// </summary>
   private void DrawMicroProgressBar(float x, float y, float width, float height, float fraction, RgbaColor fillCol, float dim)
   {
      _brush.Color = new Color4(ProgressBarTrackR, ProgressBarTrackG, ProgressBarTrackB, ProgressBarTrackAlpha * dim);
      _d2dContext.FillRectangle(new RawRectF(x, y, x + width, y + height), _brush);

      float fillW = Math.Clamp(fraction, 0f, 1f) * width;
      if(fillW > ProgressBarMinFillPx)
      {
         _brush.Color = ToColor4(fillCol, ProgressBarFillAlpha * dim);
         _d2dContext.FillRectangle(new RawRectF(x, y, x + fillW, y + height), _brush);
      }
   }

   /// <summary>
   /// Draws Band 1 of the overlay containing the prominent Mission Digest headline.
   /// </summary>
   private float DrawMissionHeadlineBand(
      MetropolisThemeColors theme,
      VigiliaSnapshot? snapshot,
      float leftX,
      float startY,
      float overlayW,
      float uiScale,
      bool isNightWatch,
      bool redacted,
      float dim)
   {
      int maxHeadlineChars = Math.Clamp((int)(overlayW / (MissionCharWidth * uiScale)) - MissionPrefixCharReserve, MissionMinHeadlineChars, MissionMaxHeadlineChars);
      string missionTitle = FormatMissionDigest(snapshot, isNightWatch, redacted, maxHeadlineChars);
      float titleH = MissionTitleHeight * uiScale;
      DrawShadowedText(missionTitle, _missionTitleFont, leftX, startY, overlayW, titleH, ToColor4(theme.HudPrimary, MissionTitleAlpha * dim));
      return startY + titleH;
   }

   /// <summary>
   /// Draws Band 3 of the overlay containing active agent threads or completed Night Watch rows.
   /// </summary>
   private float DrawActiveAgentsBand(
      MetropolisThemeColors theme,
      VigiliaSnapshot? snapshot,
      float leftX,
      float startY,
      float overlayW,
      float uiScale,
      float elapsedSeconds,
      bool isNightWatch,
      bool redacted,
      float dim,
      int maxAgentRows)
   {
      int totalAgents = ComputeActiveAgentCount(snapshot);
      string header = isNightWatch
         ? "NIGHT WATCH · LAST COMPLETED"
         : string.Format(CultureInfo.InvariantCulture, "ACTIVE AGENTS [{0}] · LIVE T3 WORK", totalAgents);

      float subH = SectionHeaderHeight * uiScale;
      DrawShadowedText(header, _sectionHeaderFont, leftX, startY, overlayW, subH, ToColor4(theme.HudAccent, MissionHeaderAlpha * dim));
      _brush.Color = ToColor4(theme.HudAccent, MissionDividerAlpha * dim);
      _d2dContext.DrawLine(new Vector2(leftX, startY + subH), new Vector2(leftX + (overlayW * MissionDividerWidthRatio), startY + subH), _brush, SectionDividerStrokeWidth * uiScale);

      float y = startY + subH + (AgentRowTopGap * uiScale);
      float rowStep = AgentRowStep * uiScale;

      if(isNightWatch)
      {
         return DrawNightWatchCompletedRows(theme, snapshot?.Mission.RecentCompleted ?? [], leftX, y, overlayW, rowStep, redacted, dim, maxAgentRows);
      }

      IReadOnlyList<ThreadSummary> threads = snapshot?.Mission.ActiveThreads ?? [];
      int threadRows = Math.Min(maxAgentRows, threads.Count);
      if(threadRows == 0)
      {
         return DrawStandbyAgentRow(theme, leftX, y, overlayW, rowStep, dim);
      }

      float pulse = AgentPulseBase + (AgentPulseAmp * MathF.Sin(elapsedSeconds * AgentPulseSpeed));
      for(int i = 0; i < threadRows; i++)
      {
         DrawActiveThreadRow(theme, threads[i], leftX, y, overlayW, rowStep, uiScale, pulse, redacted, dim);
         y += rowStep;
      }

      return y;
   }

   /// <summary>
   /// Renders recently completed Night Watch tasks or a standby placeholder row when none are available.
   /// </summary>
   private float DrawNightWatchCompletedRows(
      MetropolisThemeColors theme,
      IReadOnlyList<CompletedTask> completed,
      float leftX,
      float startY,
      float overlayW,
      float rowStep,
      bool redacted,
      float dim,
      int maxRows)
   {
      float y = startY;
      int rows = Math.Min(maxRows, completed.Count);
      for(int i = 0; i < rows; i++)
      {
         CompletedTask item = completed[i];
         string proj = redacted ? "PROJ" : (string.IsNullOrWhiteSpace(item.Project) ? "OPS" : item.Project.ToUpperInvariant());
         string title = redacted ? "Completed task [redacted]" : Truncate(item.Title, NightCompletedMaxTitleChars);
         string line = string.Format(CultureInfo.InvariantCulture, "✓ [{0}]  {1}", proj, title);
         DrawShadowedText(line, _agentFont, leftX, y, overlayW, rowStep, ToColor4(theme.HudPrimary, NightCompletedAlpha * dim));
         y += rowStep;
      }

      return rows > 0 ? y : DrawStandbyAgentRow(theme, leftX, y, overlayW, rowStep, dim);
   }

   /// <summary>
   /// Draws one active T3 agent thread row with a pulsing run indicator, project/branch tag, title, and model badge.
   /// </summary>
   private void DrawActiveThreadRow(
      MetropolisThemeColors theme,
      ThreadSummary thread,
      float leftX,
      float y,
      float overlayW,
      float rowH,
      float uiScale,
      float pulse,
      bool redacted,
      float dim)
   {
      bool isRunning = string.Equals(thread.Status, "running", StringComparison.OrdinalIgnoreCase);
      RgbaColor dotColor = isRunning ? theme.HudSecondary : theme.HudAccent;
      float dotR = AgentDotRadius * uiScale;
      float dotAlpha = (isRunning ? (AgentDotRunningBaseAlpha + (AgentDotRunningPulseAlpha * pulse)) : AgentDotIdleAlpha) * dim;
      _brush.Color = ToColor4(dotColor, dotAlpha);
      _d2dContext.FillEllipse(new Ellipse(new Vector2(leftX + (AgentDotCenterX * uiScale), y + (AgentDotCenterY * uiScale)), dotR, dotR), _brush);

      string proj = redacted ? "PROJECT" : (string.IsNullOrWhiteSpace(thread.Project) ? "FLEET" : thread.Project);
      string branch = redacted || string.IsNullOrWhiteSpace(thread.Branch) ? string.Empty : string.Concat(" (", thread.Branch, ")");
      string prefix = string.Format(CultureInfo.InvariantCulture, "[{0}{1}]  ", proj, branch);
      string title = redacted ? "Autonomous agent workstream" : Truncate(thread.Title, AgentMaxTitleChars);
      string sub = thread.ActiveSubagents > 0
         ? string.Format(CultureInfo.InvariantCulture, " · {0} sub", thread.ActiveSubagents)
         : string.Empty;
      string modelTag = string.IsNullOrWhiteSpace(thread.Model)
         ? (string.IsNullOrWhiteSpace(thread.Provider) ? "agent" : thread.Provider)
         : string.Format(CultureInfo.InvariantCulture, "{0}/{1}", thread.Provider, thread.Model);
      string tail = string.Format(CultureInfo.InvariantCulture, "  ·  {0}{1}", modelTag, sub);

      float x = leftX + (AgentTextOffsetX * uiScale);
      float availW = overlayW - (AgentTextOffsetX * uiScale);
      float prefixW = MeasureTextWidth(prefix, _agentFont);
      float titleW = MeasureTextWidth(title, _agentFont);

      DrawShadowedText(prefix, _agentFont, x, y, prefixW + (AgentPrefixPad * uiScale), rowH, ToColor4(theme.HudAccent, AgentPrefixAlpha * dim));
      DrawShadowedText(title, _agentFont, x + prefixW, y, MathF.Max(AgentMinTitleWidth, availW - prefixW), rowH, ToColor4(theme.HudPrimary, AgentTitleAlpha * dim));
      if(prefixW + titleW + (AgentTailMinGap * uiScale) < availW)
      {
         DrawShadowedText(tail, _agentFont, x + prefixW + titleW, y, availW - prefixW - titleW, rowH, ToColor4(theme.HudSecondary, AgentTailAlpha * dim));
      }
   }

   /// <summary>
   /// Renders a single standby line when no active agent threads are present in the current snapshot.
   /// </summary>
   private float DrawStandbyAgentRow(MetropolisThemeColors theme, float leftX, float y, float overlayW, float rowStep, float dim)
   {
      DrawShadowedText("[STANDBY]  Awaiting live vigilia-daemon SSE stream", _agentFont, leftX, y, overlayW, rowStep, ToColor4(theme.HudPrimary, StandbyRowAlpha * dim));
      return y + rowStep;
   }

   /// <summary>
   /// Draws Band 4 of the overlay showing a vertically fading chronological stream of code, tool, and telemetry ops.
   /// </summary>
   private void DrawLiveOpsStreamBand(
      MetropolisThemeColors theme,
      IReadOnlyList<OpsEvent> ops,
      float leftX,
      float startY,
      float overlayW,
      float availableH,
      float uiScale,
      float elapsedSeconds,
      bool redacted,
      float dim,
      int minRows,
      int maxRows)
   {
      float headerH = SectionHeaderHeight * uiScale;
      DrawShadowedText("LIVE OPS · CODE, TOOL & TELEMETRY STREAM", _sectionHeaderFont, leftX, startY, overlayW, headerH, ToColor4(theme.HudPrimary, StreamHeaderAlpha * dim));
      _brush.Color = ToColor4(theme.HudPrimary, StreamDividerAlpha * dim);
      _d2dContext.DrawLine(new Vector2(leftX, startY + headerH), new Vector2(leftX + (overlayW * StreamDividerWidthRatio), startY + headerH), _brush, SectionDividerStrokeWidth * uiScale);

      float topGap = StreamRowTopGap * uiScale;
      float y = startY + headerH + topGap;
      float rowStep = StreamRowStep * uiScale;
      int maxFitRows = Math.Clamp((int)MathF.Floor((availableH - headerH - topGap) / rowStep), minRows, maxRows);
      float pulse = StreamPulseBase + (StreamPulseAmp * MathF.Sin(elapsedSeconds * StreamPulseSpeed));

      if(ops.Count == 0)
      {
         DrawFallbackOpsRows(theme, leftX, y, overlayW, rowStep, uiScale, dim);
         return;
      }

      int count = Math.Min(maxFitRows, ops.Count);
      for(int i = 0; i < count; i++)
      {
         OpsEvent ev = ops[i];
         float fadeT = count > 1 ? (float)i / (count - 1) : 0f;
         float rowAlpha = Math.Clamp(StreamMaxRowAlpha - (fadeT * StreamRowAlphaDecay), StreamMinRowAlpha, StreamMaxRowAlpha) * dim;
         DrawOpsStreamRow(theme, ev, leftX, y, overlayW, rowStep, uiScale, pulse, rowAlpha, redacted);
         y += rowStep;
      }
   }

   /// <summary>
   /// Draws a single timestamped ops-stream entry with verb color coding, project tag, and truncated summary.
   /// </summary>
   private void DrawOpsStreamRow(
      MetropolisThemeColors theme,
      OpsEvent ev,
      float leftX,
      float y,
      float overlayW,
      float rowH,
      float uiScale,
      float pulse,
      float alpha,
      bool redacted)
   {
      bool isRunning = string.Equals(ev.Status, "running", StringComparison.OrdinalIgnoreCase);
      string timeText = FormatOpsTimestamp(ev.Timestamp);
      string verb = NormalizeOpsVerb(ev.Verb);
      string project = redacted ? "PROJ" : Truncate(string.IsNullOrWhiteSpace(ev.Project) ? "SYS" : ev.Project, StreamMaxProjectChars);
      RgbaColor verbColor = ResolveVerbColor(verb, ev.Status, theme);

      if(isRunning)
      {
         float dotR = StreamDotRadius * uiScale;
         _brush.Color = ToColor4(verbColor, Math.Clamp(alpha * (StreamDotBaseAlpha + (StreamDotPulseAlpha * pulse)), StreamDotMinAlpha, 1.0f));
         _d2dContext.FillEllipse(new Ellipse(new Vector2(leftX + (StreamDotCenterX * uiScale), y + (StreamDotCenterY * uiScale)), dotR, dotR), _brush);
      }

      float colTime = leftX + (StreamColTimeOffset * uiScale);
      float colVerb = colTime + (StreamColVerbStep * uiScale);
      float colProj = colVerb + (StreamColProjStep * uiScale);
      float colSummary = colProj + (StreamColSummaryStep * uiScale);
      float summaryW = MathF.Max(StreamMinSummaryWidth, overlayW - (colSummary - leftX));
      int maxSummaryChars = Math.Clamp((int)(summaryW / (StreamSummaryCharWidth * uiScale)), StreamMinSummaryChars, StreamMaxSummaryChars);
      string summary = redacted ? "[redacted]" : Truncate(ev.Summary, maxSummaryChars);

      DrawShadowedText(timeText, _streamFont, colTime, y, StreamColTimeWidth * uiScale, rowH, ToColor4(theme.HudPrimary, alpha * StreamTimeAlphaFactor));
      DrawShadowedText(verb, _streamFont, colVerb, y, StreamColVerbWidth * uiScale, rowH, ToColor4(verbColor, Math.Clamp(alpha * StreamVerbAlphaBoost, StreamVerbMinAlpha, 1.0f)));
      DrawShadowedText(string.Concat("[", project, "]"), _streamFont, colProj, y, StreamColProjWidth * uiScale, rowH, ToColor4(theme.HudAccent, alpha * StreamProjAlphaFactor));
      DrawShadowedText(summary, _streamFont, colSummary, y, summaryW, rowH, ToColor4(theme.HudPrimary, alpha * StreamSummaryAlphaFactor));
   }

   /// <summary>
   /// Renders static fallback status rows in Band 3 before live daemon ops events arrive.
   /// </summary>
   private void DrawFallbackOpsRows(MetropolisThemeColors theme, float leftX, float startY, float overlayW, float rowStep, float uiScale, float dim)
   {
      float y = startY;
      float colTime = leftX + (StreamColTimeOffset * uiScale);
      float colVerb = colTime + (StreamColVerbStep * uiScale);
      float colProj = colVerb + (StreamColProjStep * uiScale);
      float colSummary = colProj + (StreamColSummaryStep * uiScale);

      for(int i = 0; i < s_fallbackOpsRows.Length; i++)
      {
         (string verb, string project, string summary) = s_fallbackOpsRows[i];
         float alpha = (FallbackRowBaseAlpha - (i * FallbackRowAlphaStep)) * dim;
         RgbaColor verbCol = ResolveVerbColor(verb, "ok", theme);
         DrawShadowedText("--:--:--", _streamFont, colTime, y, StreamColTimeWidth * uiScale, rowStep, ToColor4(theme.HudPrimary, alpha * FallbackTimeAlphaFactor));
         DrawShadowedText(verb, _streamFont, colVerb, y, StreamColVerbWidth * uiScale, rowStep, ToColor4(verbCol, alpha));
         DrawShadowedText(string.Concat("[", project, "]"), _streamFont, colProj, y, StreamColProjWidth * uiScale, rowStep, ToColor4(theme.HudAccent, alpha * FallbackProjAlphaFactor));
         DrawShadowedText(summary, _streamFont, colSummary, y, MathF.Max(StreamMinSummaryWidth, overlayW - (colSummary - leftX)), rowStep, ToColor4(theme.HudPrimary, alpha * FallbackSummaryAlphaFactor));
         y += rowStep;
      }
   }

   /// <summary>
   /// Renders all HUD elements (hero spire callouts with smooth fade, roaming telemetry overlay, FPS counter, hotkeys, and banners)
   /// every frame as continuous floating-point sub-pixel GPU sprites for silky 165+ FPS motion.
   /// </summary>
   private void RenderSmoothHudSprites(
      Matrix4x4 vp,
      Vector3 camEye,
      DisplaySpanViewport span,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      TelemetryConnectionState connectionState,
      VigiliaSnapshot? snapshot,
      float elapsedSeconds,
      bool isNightWatch,
      bool showDevHotkeys,
      HudDensityPreset hudDensity,
      bool showBuildingCallouts,
      bool showFpsCounter)
   {
      if(_backBufferRtv is null || _calloutAtlasSrv is null)
      {
         return;
      }

      float uiScale = ComputeUiScale(span.ReferenceHeight);
      float dim = isNightWatch ? CyberdeckPalette.NightWatchLuminanceMultiplier : 1.0f;
      (float driftX, float driftY) = HudLayoutEngine.ComputeOledDrift(elapsedSeconds);
      (float overlayLeft, float overlayTop, _, _, bool overlayVisible, RawRectF exclusionZone) =
         ComputeRoamingOverlayBounds(span, uiScale, elapsedSeconds, hudDensity);

      _hudSpriteVertCount = 0;

      // Slice 1: Hero spire leader lines, anti-aliased diamond anchors, and callout text sprites (callout atlas).
      int calloutStart = _hudSpriteVertCount;
      if(hudDensity != HudDensityPreset.Pure3D && showBuildingCallouts)
      {
         AppendHeroCalloutSprites(vp, camEye, heroBindings, exclusionZone, uiScale, elapsedSeconds, driftX, driftY, dim);
      }

      int calloutCount = _hudSpriteVertCount - calloutStart;

      // Slice 2: Roaming telemetry overlay + feathered scrim (overlay cache texture).
      int overlayStart = _hudSpriteVertCount;
      if(overlayVisible && _overlayHasContent && _overlayCacheSrv is not null && _width >= OverlayMinViewportWidth && _height >= OverlayMinViewportHeight)
      {
         float x0 = overlayLeft - _overlayOriginOffsetX;
         float y0 = overlayTop - _overlayOriginOffsetY;
         AppendTexturedQuad(x0, y0, x0 + _overlayLogicalWidth, y0 + _overlayLogicalHeight, Vector4.UnitZ + Vector4.UnitW, Vector4.One);
      }

      int overlayCount = _hudSpriteVertCount - overlayStart;

      // Slice 3: Corner chrome (FPS counter, dev hotkeys, reconnecting banner) (callout atlas).
      int chromeStart = _hudSpriteVertCount;
      AppendChromeSprites(connectionState, snapshot, uiScale, elapsedSeconds, driftX, driftY, showDevHotkeys, hudDensity, showFpsCounter);
      int chromeCount = _hudSpriteVertCount - chromeStart;

      if(_hudSpriteVertCount == 0)
      {
         return;
      }

      FlushHudSprites(calloutStart, calloutCount, overlayStart, overlayCount, chromeStart, chromeCount);
   }

   /// <summary>
   /// Projects hero tower spire tips using the live frame matrix and appends smoothly fading continuous floating-point callout sprites.
   /// </summary>
   private void AppendHeroCalloutSprites(
      Matrix4x4 vp,
      Vector3 camEye,
      IReadOnlyList<MetropolisHeroBinding> bindings,
      RawRectF overlayExclusion,
      float uiScale,
      float elapsedSeconds,
      float driftX,
      float driftY,
      float dim)
   {
      bool isFirstFadeFrame = _lastCalloutFadeTime < 0f;
      float dt = isFirstFadeFrame ? CalloutFadeDurationSeconds : Math.Clamp(elapsedSeconds - _lastCalloutFadeTime, 0f, CalloutFadeMaxDeltaSeconds);
      _lastCalloutFadeTime = elapsedSeconds;
      float fadeStep = dt / CalloutFadeDurationSeconds;

      float diamondHalfQuad = (CalloutDiamondHalf * uiScale) * ((DiamondAtlasCellSize * HalfFactor) / DiamondAtlasHalfExtent);
      float lineHalfWidth = MathF.Max(HudSpriteMinLineHalfWidthPx, (CalloutLineStrokeWidth * uiScale * HalfFactor) / HudSpriteLineAaInner);

      _placedCalloutRects.Clear();

      for(int i = 0; i < _cachedCalloutSpriteCount; i++)
      {
         CachedCalloutSprite sprite = _cachedCalloutSprites[i];
         int bindingIndex = FindHeroBindingIndexBySlot(bindings, sprite.SlotIndex);
         if(bindingIndex < 0)
         {
            continue;
         }

         bool is3DOccluded = CalloutOcclusionSolver.IsBuildingOccluded(camEye, bindings, bindingIndex);
         AppendSingleHeroCalloutSprite(vp, bindings[bindingIndex], is3DOccluded, sprite, overlayExclusion, uiScale, driftX, driftY, dim, diamondHalfQuad, lineHalfWidth, fadeStep, isFirstFadeFrame);
      }
   }

   /// <summary>
   /// Projects one hero or satellite tower spire, applies true 3D building depth occlusion and organic lifecycle fade, and emits its callout sprites.
   /// </summary>
   private void AppendSingleHeroCalloutSprite(
      Matrix4x4 vp,
      MetropolisHeroBinding binding,
      bool is3DOccluded,
      CachedCalloutSprite sprite,
      RawRectF overlayExclusion,
      float uiScale,
      float driftX,
      float driftY,
      float dim,
      float diamondHalfQuad,
      float lineHalfWidth,
      float fadeStep,
      bool snapFade)
   {
      MetropolisHeroSlot slot = binding.Slot;
      float padX = CalloutPadX * uiScale;
      float padY = CalloutPadY * uiScale;
      float labelH = CalloutLabelHeight * uiScale;
      int fadeSlotIdx = binding.IsSatellite
         ? Math.Clamp(MaxHeroTelemetrySlots + binding.SatelliteParcelIndex, MaxHeroTelemetrySlots, MaxTrackedCalloutSlots - 1)
         : Math.Clamp(slot.SlotIndex, 0, MaxHeroTelemetrySlots - 1);

      float effectiveTop = binding.EffectiveSpireTop;
      ProjectedPoint? pTip = MetropolisCamera.ProjectToScreen(new Vector3(slot.Position.X, effectiveTop + CalloutTipHeightOffset, slot.Position.Z), vp, _width, _height);
      ProjectedPoint? pLbl = MetropolisCamera.ProjectToScreen(new Vector3(slot.Position.X, effectiveTop + CalloutLabelHeightOffset, slot.Position.Z), vp, _width, _height);
      if(pTip is null || pLbl is null)
      {
         _calloutOpacity[fadeSlotIdx] = snapFade ? 0f : MathF.Max(0f, _calloutOpacity[fadeSlotIdx] - fadeStep);
         return;
      }

      bool inViewport = pLbl.Value.X >= padX && pLbl.Value.X <= _width - padX && pTip.Value.Y >= CalloutMinTipY && pLbl.Value.Y <= _height - (CalloutBottomCullPad * uiScale);
      float lx = Math.Clamp(pLbl.Value.X + driftX, padX, MathF.Max(padX, _width - padX));
      float ly = Math.Clamp(pLbl.Value.Y + driftY, padY + labelH, MathF.Max(padY + labelH, _height - (CalloutBottomClampPad * uiScale)));
      float startX = Math.Clamp(lx - (sprite.FullWidth * HalfFactor), padX, MathF.Max(padX, _width - sprite.FullWidth - padX));
      float textY = MathF.Max(padY, ly - labelH - (CalloutTextTopGap * uiScale));

      var labelRect = new RawRectF(startX - (CalloutRectPadLeft * uiScale), textY - (CalloutRectPadTop * uiScale), startX + sprite.FullWidth + (CalloutRectPadRight * uiScale), ly + (CalloutRectPadBottom * uiScale));
      bool unoccluded = inViewport && !is3DOccluded && !RectsIntersect(labelRect, overlayExclusion) && !HasRectCollision(labelRect, _placedCalloutRects);
      if(unoccluded && binding.CalloutOpacity > CalloutFadeVisibleEpsilon)
      {
         _placedCalloutRects.Add(labelRect);
      }

      float targetFade = unoccluded ? binding.CalloutOpacity : 0f;
      float nextFade = snapFade ? targetFade : (_calloutOpacity[fadeSlotIdx] + Math.Clamp(targetFade - _calloutOpacity[fadeSlotIdx], -fadeStep, fadeStep));
      _calloutOpacity[fadeSlotIdx] = nextFade;
      float smoothFade = nextFade * nextFade * (SmoothstepCubicA - (SmoothstepCubicB * nextFade));
      if(smoothFade <= CalloutFadeVisibleEpsilon)
      {
         return;
      }

      float lineStartY = MathF.Max(ly + (CalloutLineMinOffsetY * uiScale), MathF.Min(pTip.Value.Y + driftY, ly + (CalloutLineMaxLengthY * uiScale)));
      AppendAntiAliasedLineQuad(pTip.Value.X + driftX, lineStartY, lx, ly + (CalloutLineEndOffsetY * uiScale), lineHalfWidth, new Vector4(sprite.LineColor.R, sprite.LineColor.G, sprite.LineColor.B, sprite.LineColor.A * dim * smoothFade));

      float diamondY = ly + (CalloutDiamondCenterOffsetY * uiScale);
      AppendTexturedQuad(lx - diamondHalfQuad, diamondY - diamondHalfQuad, lx + diamondHalfQuad, diamondY + diamondHalfQuad, _diamondSpriteUv, new Vector4(sprite.ToneColor.R, sprite.ToneColor.G, sprite.ToneColor.B, dim * smoothFade));
      AppendTexturedQuad(startX - sprite.PadLeft, textY - sprite.PadTop, startX - sprite.PadLeft + sprite.SpriteWidth, textY - sprite.PadTop + sprite.SpriteHeight, sprite.UvRect, new Vector4(1f, 1f, 1f, smoothFade));
   }

   /// <summary>
   /// Resolves the list index of the live <see cref="MetropolisHeroBinding"/> matching a cached callout's hero slot index.
   /// </summary>
   private static int FindHeroBindingIndexBySlot(IReadOnlyList<MetropolisHeroBinding> bindings, int slotIndex)
   {
      for(int i = 0; i < bindings.Count; i++)
      {
         if(bindings[i].Slot.SlotIndex == slotIndex)
         {
            return i;
         }
      }

      return -1;
   }

   /// <summary>
   /// Appends smooth sub-pixel corner chrome sprites for the live FPS readout, optional dev hotkey legend, and reconnecting banner.
   /// </summary>
   private void AppendChromeSprites(
      TelemetryConnectionState connectionState,
      VigiliaSnapshot? snapshot,
      float uiScale,
      float elapsedSeconds,
      float driftX,
      float driftY,
      bool showDevHotkeys,
      HudDensityPreset hudDensity,
      bool showFpsCounter)
   {
      if(hudDensity != HudDensityPreset.Pure3D && connectionState == TelemetryConnectionState.Reconnecting && snapshot is null && _bannerSprite.IsValid)
      {
         float top = (BannerTopMargin * uiScale) + driftY;
         float left = ((_width - _bannerSprite.ContentWidth) * HalfFactor) + driftX;
         AppendTexturedQuad(left, top, left + _bannerSprite.SpriteWidth, top + _bannerSprite.SpriteHeight, _bannerSprite.UvRect, Vector4.One);
      }

      if(showDevHotkeys && _hotkeySprite.IsValid)
      {
         float margin = HotkeyMargin * uiScale;
         float hintH = HotkeyHeight * uiScale;
         float swayX = MathF.Sin(elapsedSeconds * HotkeySwaySpeedX) * HotkeySwayAmpX * uiScale;
         float swayY = MathF.Cos(elapsedSeconds * HotkeySwaySpeedY) * HotkeySwayAmpY * uiScale;
         float hintY = _height - margin - hintH + (HotkeyBottomOffsetY * uiScale) + swayY;
         float rightEdge = MathF.Min(_width - margin, _width - margin + swayX);
         float leftEdge = rightEdge - _hotkeySprite.ContentWidth;
         AppendTexturedQuad(leftEdge, hintY, leftEdge + _hotkeySprite.SpriteWidth, hintY + _hotkeySprite.SpriteHeight, _hotkeySprite.UvRect, Vector4.One);
      }

      if(hudDensity != HudDensityPreset.Pure3D && showFpsCounter && _fpsSprite.IsValid)
      {
         float margin = FpsMargin * uiScale;
         float swayX = MathF.Sin(elapsedSeconds * FpsSwaySpeedX) * FpsSwayAmpX * uiScale;
         float swayY = MathF.Cos(elapsedSeconds * FpsSwaySpeedY) * FpsSwayAmpY * uiScale;
         float left = Math.Clamp(_width - margin - _fpsSprite.ContentWidth - (FpsSwayAmpX * uiScale) + swayX, margin, MathF.Max(margin, _width - margin - _fpsSprite.ContentWidth));
         float top = MathF.Max(margin, margin + (FpsTopOffsetY * uiScale) + swayY);
         AppendTexturedQuad(left, top, left + _fpsSprite.SpriteWidth, top + _fpsSprite.SpriteHeight, _fpsSprite.UvRect, Vector4.One);
      }
   }

   /// <summary>
   /// Appends a screen-space textured quad (6 vertices) to the current frame's HUD sprite batch.
   /// </summary>
   private void AppendTexturedQuad(float x0, float y0, float x1, float y1, Vector4 uvRect, Vector4 color)
   {
      if(_hudSpriteVertCount + (int)QuadVertexCount > MaxHudSpriteVertices)
      {
         return;
      }

      var tl = new HudSpriteVertex(new Vector2(x0, y0), new Vector2(uvRect.X, uvRect.Y), color);
      var tr = new HudSpriteVertex(new Vector2(x1, y0), new Vector2(uvRect.Z, uvRect.Y), color);
      var br = new HudSpriteVertex(new Vector2(x1, y1), new Vector2(uvRect.Z, uvRect.W), color);
      var bl = new HudSpriteVertex(new Vector2(x0, y1), new Vector2(uvRect.X, uvRect.W), color);

      _hudSpriteVertices[_hudSpriteVertCount++] = tl;
      _hudSpriteVertices[_hudSpriteVertCount++] = tr;
      _hudSpriteVertices[_hudSpriteVertCount++] = br;
      _hudSpriteVertices[_hudSpriteVertCount++] = tl;
      _hudSpriteVertices[_hudSpriteVertCount++] = br;
      _hudSpriteVertices[_hudSpriteVertCount++] = bl;
   }

   /// <summary>
   /// Appends an analytically anti-aliased thin leader-line ribbon quad (6 vertices) between two floating-point screen coordinates.
   /// </summary>
   private void AppendAntiAliasedLineQuad(float x0, float y0, float x1, float y1, float halfWidth, Vector4 color)
   {
      if(_hudSpriteVertCount + (int)QuadVertexCount > MaxHudSpriteVertices)
      {
         return;
      }

      float dx = x1 - x0;
      float dy = y1 - y0;
      float len = MathF.Sqrt((dx * dx) + (dy * dy));
      if(len < HudSpriteMinLineLengthPx)
      {
         return;
      }

      float nx = (-dy / len) * halfWidth;
      float ny = (dx / len) * halfWidth;

      var uvNeg = new Vector2(HudSpriteAaLineModeU, -1f);
      var uvPos = new Vector2(HudSpriteAaLineModeU, 1f);

      var v0 = new HudSpriteVertex(new Vector2(x0 - nx, y0 - ny), uvNeg, color);
      var v1 = new HudSpriteVertex(new Vector2(x0 + nx, y0 + ny), uvPos, color);
      var v2 = new HudSpriteVertex(new Vector2(x1 + nx, y1 + ny), uvPos, color);
      var v3 = new HudSpriteVertex(new Vector2(x1 - nx, y1 - ny), uvNeg, color);

      _hudSpriteVertices[_hudSpriteVertCount++] = v0;
      _hudSpriteVertices[_hudSpriteVertCount++] = v1;
      _hudSpriteVertices[_hudSpriteVertCount++] = v2;
      _hudSpriteVertices[_hudSpriteVertCount++] = v0;
      _hudSpriteVertices[_hudSpriteVertCount++] = v2;
      _hudSpriteVertices[_hudSpriteVertCount++] = v3;
   }

   /// <summary>
   /// Uploads the dynamic HUD sprite vertex buffer once and draws the callout, roaming overlay, and chrome slices with premultiplied alpha.
   /// </summary>
   private unsafe void FlushHudSprites(
      int calloutStart,
      int calloutCount,
      int overlayStart,
      int overlayCount,
      int chromeStart,
      int chromeCount)
   {
      if(_backBufferRtv is null)
      {
         return;
      }

      MappedSubresource mapped = _context.Map(_hudSpriteVb, 0, MapMode.WriteDiscard, D3D11MapFlags.None);
      try
      {
         var dst = new Span<HudSpriteVertex>((void*)mapped.DataPointer, _hudSpriteVertCount);
         _hudSpriteVertices.AsSpan(0, _hudSpriteVertCount).CopyTo(dst);
      }
      finally
      {
         _context.Unmap(_hudSpriteVb, 0);
      }

      var cbData = new HudSpriteConstants
      {
         Viewport = new Vector4(_width, _height, _isHdrActive ? HdrHudLinearScale : SdrPeakScale, 0f),
      };
      _context.UpdateSubresource(in cbData, _hudSpriteCb);

      _context.OMSetRenderTargets(_backBufferRtv);
      _context.RSSetViewport(new Viewport(0f, 0f, _width, _height, 0f, 1f));
      _context.OMSetDepthStencilState(_depthDisabled);
      _context.OMSetBlendState(_blendPremulAlpha);
      _context.RSSetState(_rasterCullNone);
      _context.IASetInputLayout(_hudSpriteLayout);
      _context.IASetPrimitiveTopology(PrimitiveTopology.TriangleList);
      _context.IASetVertexBuffer(VertexBufferSlot, _hudSpriteVb, (uint)Marshal.SizeOf<HudSpriteVertex>());
      _context.VSSetShader(_hudSpriteVs);
      _context.VSSetConstantBuffer(0, _hudSpriteCb);
      _context.PSSetShader(_hudSpritePs);
      _context.PSSetConstantBuffer(0, _hudSpriteCb);
      _context.PSSetSampler(0, _linearClampSampler);

      if(calloutCount > 0 && _calloutAtlasSrv is not null)
      {
         _context.PSSetShaderResource(0, _calloutAtlasSrv);
         _context.Draw((uint)calloutCount, (uint)calloutStart);
      }

      if(overlayCount > 0 && _overlayCacheSrv is not null)
      {
         _context.PSSetShaderResource(0, _overlayCacheSrv);
         _context.Draw((uint)overlayCount, (uint)overlayStart);
      }

      if(chromeCount > 0 && _calloutAtlasSrv is not null)
      {
         _context.PSSetShaderResource(0, _calloutAtlasSrv);
         _context.Draw((uint)chromeCount, (uint)chromeStart);
      }

      _context.PSSetShaderResource(0, null!);
      _context.OMSetBlendState(_blendOpaque);
   }

   /// <summary>
   /// Checks whether a candidate callout rectangle overlaps any previously placed callout rectangle.
   /// </summary>
   private static bool HasRectCollision(RawRectF candidate, List<RawRectF> existingRects)
   {
      foreach(RawRectF existing in existingRects)
      {
         if(RectsIntersect(candidate, existing))
         {
            return true;
         }
      }

      return false;
   }

   /// <summary>
   /// Updates the exponentially smoothed wall-clock frame rate counter for the live FPS readout.
   /// </summary>
   private void UpdateMeasuredFps()
   {
      long now = Stopwatch.GetTimestamp();
      if(_lastFpsTimestamp > 0)
      {
         double dt = (double)(now - _lastFpsTimestamp) / Stopwatch.Frequency;
         if(dt >= FpsMinDeltaSeconds && dt <= FpsMaxDeltaSeconds)
         {
            double instantFps = Math.Min(FpsMaxDisplayCap, 1.0 / dt);
            _smoothedFps = _smoothedFps < FpsMinVisible
               ? instantFps
               : (_smoothedFps * FpsSmoothingHistoryWeight) + (instantFps * FpsSmoothingSampleWeight);
         }
      }

      _lastFpsTimestamp = now;
   }

   /// <summary>
   /// Renders crisp DirectWrite text with a subtle dark drop shadow for legibility over bright 3D geometry.
   /// </summary>
   private void DrawShadowedText(string text, IDWriteTextFormat format, float x, float y, float w, float h, Color4 color)
   {
      _brush.Color = new Color4(ShadowTextBaseR, ShadowTextBaseG, ShadowTextBaseB, Math.Clamp(color.A * ShadowTextAlphaScale, 0f, ShadowTextMaxAlpha));
      _d2dContext.DrawText(text, format, new RawRectF(x + ShadowTextOffset, y + ShadowTextOffset, x + w + ShadowTextOffset, y + h + ShadowTextOffset), _brush);
      _brush.Color = color;
      _d2dContext.DrawText(text, format, new RawRectF(x, y, x + w, y + h), _brush);
   }

   /// <summary>
   /// Resolves the raw <see cref="NodeTelemetry"/> corresponding to a hero tower slot index.
   /// </summary>
   private static NodeTelemetry? ResolveNodeTelemetry(VigiliaSnapshot? snapshot, int slotIndex)
   {
      if(snapshot is null)
      {
         return null;
      }

      if(slotIndex == HeroSlotPrimaryHost)
      {
         return snapshot.LocalNode;
      }

      int peerIndex = slotIndex - 1;
      return peerIndex >= 0 && peerIndex < snapshot.Peers.Count ? snapshot.Peers[peerIndex] : null;
   }

   /// <summary>
   /// Tests whether two axis-aligned rectangles overlap.
   /// </summary>
   private static bool RectsIntersect(RawRectF a, RawRectF b)
   {
      return a.Left < b.Right && a.Right > b.Left && a.Top < b.Bottom && a.Bottom > b.Top;
   }

   /// <summary>
   /// Computes the total number of active agents across local and peer nodes, bounded below by active thread count.
   /// </summary>
   private static int ComputeActiveAgentCount(VigiliaSnapshot? snapshot)
   {
      if(snapshot is null)
      {
         return 0;
      }

      int sum = snapshot.LocalNode.ActiveAgents;
      foreach(NodeTelemetry peer in snapshot.Peers)
      {
         sum += peer.ActiveAgents;
      }

      return Math.Max(sum, snapshot.Mission.ActiveThreads.Count);
   }

   /// <summary>
   /// Formats an ISO-8601 ops event timestamp into local <c>HH:mm:ss</c> display form.
   /// </summary>
   private static string FormatOpsTimestamp(string timestamp)
   {
      if(DateTimeOffset.TryParse(timestamp, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out DateTimeOffset dto))
      {
         return dto.ToLocalTime().ToString("HH:mm:ss", CultureInfo.InvariantCulture);
      }

      return "--:--:--";
   }

   /// <summary>
   /// Normalizes an ops event verb to a compact uppercase token up to five characters long.
   /// </summary>
   private static string NormalizeOpsVerb(string verb)
   {
      if(string.IsNullOrWhiteSpace(verb))
      {
         return "OPS";
      }

      string upper = verb.Trim().ToUpperInvariant();
      return string.Equals(upper, "CHECKPOINT", StringComparison.Ordinal) ? "CHKPT" : Truncate(upper, MaxOpsVerbLength);
   }

   /// <summary>
   /// Maps an ops stream verb and status into its semantic HUD accent color.
   /// </summary>
   private static RgbaColor ResolveVerbColor(string verb, string status, MetropolisThemeColors theme)
   {
      if(string.Equals(status, "error", StringComparison.OrdinalIgnoreCase)
         || string.Equals(verb, "ERR", StringComparison.Ordinal))
      {
         return theme.HudCrimson;
      }

      return verb switch
      {
         "EXEC" => theme.HudAccent,
         "EDIT" => theme.HudSecondary,
         "AGENT" => s_verbAgentColor,
         "TOOL" => s_verbToolColor,
         "CHKPT" => s_verbChkptColor,
         "WARN" => theme.HudAmber,
         _ => theme.HudPrimary,
      };
   }

   /// <summary>
   /// Truncates a string to at most <paramref name="maxLen"/> characters, appending an ellipsis when clipped.
   /// </summary>
   private static string Truncate(string value, int maxLen)
   {
      if(string.IsNullOrEmpty(value) || value.Length <= maxLen)
      {
         return value;
      }

      return string.Concat(value.AsSpan(0, Math.Max(1, maxLen - 1)), "…");
   }

   /// <summary>
   /// Formats the Band 2 Mission Digest headline respecting redaction, standby, and Night Watch states.
   /// </summary>
   private static string FormatMissionDigest(VigiliaSnapshot? snapshot, bool isNightWatch, bool redacted, int maxHeadlineChars)
   {
      if(redacted)
      {
         return isNightWatch
            ? "MISSION DIGEST // NIGHT WATCH · STANDING BY [REDACTED]"
            : "MISSION DIGEST // LIVE 3D MAINFRAME METROPOLIS [REDACTED]";
      }

      if(snapshot is null)
      {
         return "MISSION DIGEST // GRAND MAINFRAME METROPOLIS · STANDBY";
      }

      if(isNightWatch)
      {
         if(snapshot.Mission.RecentCompleted.Count > 0)
         {
            CompletedTask last = snapshot.Mission.RecentCompleted[0];
            return string.Format(
               CultureInfo.InvariantCulture,
               "MISSION DIGEST // NIGHT WATCH · LAST: {0}",
               Truncate(last.Title, Math.Max(NightWatchDigestMinChars, maxHeadlineChars - NightWatchDigestReserveChars)));
         }

         return "MISSION DIGEST // NIGHT WATCH · FLEET QUIET";
      }

      string headline = string.IsNullOrWhiteSpace(snapshot.Mission.Headline)
         ? "Fleet telemetry active"
         : Truncate(snapshot.Mission.Headline, maxHeadlineChars);
      return string.Concat("MISSION DIGEST // ", headline);
   }

   /// <summary>
   /// Measures the exact rendered pixel width of <paramref name="text"/> using DirectWrite text layout metrics.
   /// </summary>
   private float MeasureTextWidth(string text, IDWriteTextFormat format)
   {
      if(string.IsNullOrEmpty(text))
      {
         return 0f;
      }

      using IDWriteTextLayout layout = _dwriteFactory.CreateTextLayout(text, format, TextMeasureMaxWidth, TextMeasureMaxHeight);
      return layout.Metrics.WidthIncludingTrailingWhitespace;
   }

   /// <summary>
   /// Creates a single-line non-wrapping DirectWrite text format for the specified family, point size, and weight.
   /// </summary>
   private IDWriteTextFormat CreateTextFormat(string fontFamilyName, float size, DWriteFontWeight weight)
   {
      IDWriteTextFormat format = _dwriteFactory.CreateTextFormat(
         fontFamilyName,
         null,
         weight,
         DWriteFontStyle.Normal,
         DWriteFontStretch.Normal,
         size,
         "en-us");
      format.WordWrapping = WordWrapping.NoWrap;
      return format;
   }

   /// <summary>
   /// Resolves a semantic hero tone identifier to its corresponding HUD RGBA color.
   /// </summary>
   private static RgbaColor ResolveToneColor(string tone, MetropolisThemeColors theme)
   {
      return tone switch
      {
         "crimson" => theme.HudCrimson,
         "secondary" => theme.HudSecondary,
         "amber" => theme.HudAmber,
         "standby" => s_toneStandbyColor,
         "offline" => s_toneOfflineColor,
         _ => theme.HudAccent,
      };
   }

   /// <summary>
   /// Computes the attenuated world-space tint color for a named volumetric mist plume layer.
   /// </summary>
   private static Vector3 ResolveMistTint(string tint, MetropolisThemeColors theme)
   {
      return tint switch
      {
         "crimson" => theme.Crimson * s_mistCrimsonScale,
         "bright" => theme.Bright * s_mistBrightScale,
         "primary" => theme.Primary * s_mistPrimaryScale,
         "secondary" => theme.Secondary * s_mistSecondaryScale,
         _ => theme.SkyHorizon * s_mistHorizonScale,
      };
   }

   /// <summary>
   /// Converts an sRGB <see cref="RgbaColor"/> to a Direct2D <see cref="Color4"/> for rasterization into the sRGB HUD cache texture.
   /// </summary>
   private static Color4 ToColor4(RgbaColor c, float alphaOverride)
   {
      return new Color4(c.R, c.G, c.B, Math.Clamp(alphaOverride, 0f, 1f));
   }

   /// <summary>
   /// Generates a seamless 256x256 RGBA8 tileable noise texture uploaded once at startup to eliminate per-pixel procedural FBM loops.
   /// Channels: R = 5-octave FBM clouds, G = 4-octave fine FBM clouds, B = macro puddle/structural noise, A = micro ripple/wisp noise.
   /// </summary>
   private void CreateProceduralNoiseTexture()
   {
      byte[] pixels = new byte[NoiseTextureSize * NoiseTextureSize * RgbaChannelCount];
      float invSize = 1.0f / NoiseTextureSize;
      for(int y = 0; y < NoiseTextureSize; y++)
      {
         float v = y * invSize;
         for(int x = 0; x < NoiseTextureSize; x++)
         {
            float u = x * invSize;
            float r = EvaluateTileableFbm(u, v, NoiseCloudBasePeriod, NoiseCloudOctaves, NoiseSeedCloud);
            float g = EvaluateTileableFbm(u, v, NoiseCloudFinePeriod, NoiseFineOctaves, NoiseSeedFine);
            float b = EvaluateTileableValueNoise(u * NoisePuddleMacroPeriod, v * NoisePuddleMacroPeriod, NoisePuddleMacroPeriod, NoiseSeedMacro);
            float a = EvaluateTileableValueNoise(u * NoiseRippleMicroPeriod, v * NoiseRippleMicroPeriod, NoiseRippleMicroPeriod, NoiseSeedMicro);

            int idx = ((y * NoiseTextureSize) + x) * RgbaChannelCount;
            pixels[idx] = (byte)Math.Clamp((int)MathF.Round(r * MaxByteChannelFloat), 0, OpaqueByteAlpha);
            pixels[idx + 1] = (byte)Math.Clamp((int)MathF.Round(g * MaxByteChannelFloat), 0, OpaqueByteAlpha);
            pixels[idx + 2] = (byte)Math.Clamp((int)MathF.Round(b * MaxByteChannelFloat), 0, OpaqueByteAlpha);
            pixels[idx + 3] = (byte)Math.Clamp((int)MathF.Round(a * MaxByteChannelFloat), 0, OpaqueByteAlpha);
         }
      }

      var desc = new Texture2DDescription
      {
         Width = NoiseTextureSize,
         Height = NoiseTextureSize,
         MipLevels = SingleMipLevel,
         ArraySize = SingleArraySlice,
         Format = Format.R8G8B8A8_UNorm,
         SampleDescription = new SampleDescription(SingleSampleCount, DefaultSampleQuality),
         Usage = ResourceUsage.Immutable,
         BindFlags = BindFlags.ShaderResource,
      };

      unsafe
      {
         fixed(byte* ptr = pixels)
         {
            var initData = new SubresourceData(ptr, NoiseTextureSize * RgbaChannelCount);
            _noiseTex = _device.CreateTexture2D(desc, [initData]);
         }
      }

      _noiseSrv = _device.CreateShaderResourceView(_noiseTex);
   }

   /// <summary>
   /// Evaluates seamless periodic fractal Brownian motion over [0, 1)^2 with integer base frequency <paramref name="basePeriod"/>.
   /// </summary>
   private static float EvaluateTileableFbm(float u, float v, int basePeriod, int octaves, uint seed)
   {
      float sum = 0f;
      float amp = HalfFactor;
      float norm = 0f;
      int period = basePeriod;
      for(int o = 0; o < octaves; o++)
      {
         sum += amp * EvaluateTileableValueNoise(u * period, v * period, period, seed + (uint)(o * 97));
         norm += amp;
         period *= 2;
         amp *= HalfFactor;
      }

      return norm > 0f ? sum / norm : 0f;
   }

   /// <summary>
   /// Evaluates smooth Hermite-interpolated periodic 2D value noise that wraps seamlessly at <paramref name="period"/>.
   /// </summary>
   private static float EvaluateTileableValueNoise(float x, float y, int period, uint seed)
   {
      int x0 = ((int)MathF.Floor(x)) % period;
      if(x0 < 0)
      {
         x0 += period;
      }

      int y0 = ((int)MathF.Floor(y)) % period;
      if(y0 < 0)
      {
         y0 += period;
      }

      int x1 = (x0 + 1) % period;
      int y1 = (y0 + 1) % period;
      float fx = x - MathF.Floor(x);
      float fy = y - MathF.Floor(y);
      fx = fx * fx * (SmoothstepCubicA - (SmoothstepCubicB * fx));
      fy = fy * fy * (SmoothstepCubicA - (SmoothstepCubicB * fy));

      float v00 = HashTileCoord(x0, y0, seed);
      float v10 = HashTileCoord(x1, y0, seed);
      float v01 = HashTileCoord(x0, y1, seed);
      float v11 = HashTileCoord(x1, y1, seed);
      float row0 = v00 + ((v10 - v00) * fx);
      float row1 = v01 + ((v11 - v01) * fx);
      return row0 + ((row1 - row0) * fy);
   }

   /// <summary>
   /// Computes an integer avalanche hash in [0, 1) for periodic noise texture lattice points.
   /// </summary>
   private static float HashTileCoord(int x, int y, uint seed)
   {
      uint h = ((uint)x * NoiseHashMulX) ^ ((uint)y * NoiseHashMulY) ^ (seed * NoiseHashMulSeed);
      h = (h ^ NoiseHashXor1) ^ (h >> 16);
      h *= NoiseHashMul2;
      h ^= h >> 4;
      h *= NoiseHashMul3;
      h ^= h >> 15;
      return (h & NoiseHashMask) * NoiseHashInvScale;
   }

   /// <summary>
   /// Pre-bakes the four-sided feathered dark scrim once into a 256x256 Direct2D bitmap to avoid per-frame gradient COM allocations.
   /// </summary>
   private void CreatePrebakedScrimBitmap()
   {
      byte[] pixels = new byte[ScrimBitmapSize * ScrimBitmapSize * RgbaChannelCount];
      float invMax = 1.0f / (ScrimBitmapSize - 1);
      for(int y = 0; y < ScrimBitmapSize; y++)
      {
         float v = y * invMax;
         float vertMask = EvaluateSmoothRamp(v, 0f, ScrimVertFeatherFrac) * EvaluateSmoothRamp(1.0f - v, 0f, ScrimVertFeatherFrac);
         for(int x = 0; x < ScrimBitmapSize; x++)
         {
            float u = x * invMax;
            float horizAlpha = EvaluateScrimHorizontalAlpha(u);
            float alpha = Math.Clamp(horizAlpha * vertMask, 0f, 1f);

            int idx = ((y * ScrimBitmapSize) + x) * RgbaChannelCount;
            pixels[idx] = (byte)Math.Clamp((int)MathF.Round(ScrimSdrBaseB * alpha * MaxByteChannelFloat), 0, OpaqueByteAlpha);
            pixels[idx + 1] = (byte)Math.Clamp((int)MathF.Round(ScrimSdrBaseG * alpha * MaxByteChannelFloat), 0, OpaqueByteAlpha);
            pixels[idx + 2] = (byte)Math.Clamp((int)MathF.Round(ScrimSdrBaseR * alpha * MaxByteChannelFloat), 0, OpaqueByteAlpha);
            pixels[idx + 3] = (byte)Math.Clamp((int)MathF.Round(alpha * MaxByteChannelFloat), 0, OpaqueByteAlpha);
         }
      }

      var props = new BitmapProperties1(
         new D2D1PixelFormat(Format.B8G8R8A8_UNorm, D2D1AlphaMode.Premultiplied),
         StandardDpi,
         StandardDpi,
         BitmapOptions.None);
      unsafe
      {
         fixed(byte* ptr = pixels)
         {
            _scrimBitmap = _d2dContext.CreateBitmap(
               new SizeI(ScrimBitmapSize, ScrimBitmapSize),
               (nint)ptr,
               ScrimBitmapSize * RgbaChannelCount,
               props);
         }
      }
   }

   /// <summary>
   /// Evaluates the five-stop horizontal alpha profile for the pre-baked feathered scrim bitmap.
   /// </summary>
   private static float EvaluateScrimHorizontalAlpha(float u)
   {
      if(u <= ScrimStop1Position)
      {
         return (u / ScrimStop1Position) * ScrimStop1Alpha;
      }

      if(u <= ScrimStop2Position)
      {
         float t = (u - ScrimStop1Position) / (ScrimStop2Position - ScrimStop1Position);
         return ScrimStop1Alpha + ((ScrimStop2Alpha - ScrimStop1Alpha) * t);
      }

      if(u <= ScrimStop3Position)
      {
         float t = (u - ScrimStop2Position) / (ScrimStop3Position - ScrimStop2Position);
         return ScrimStop2Alpha + ((ScrimStop3Alpha - ScrimStop2Alpha) * t);
      }

      float tailT = (u - ScrimStop3Position) / (1.0f - ScrimStop3Position);
      return ScrimStop3Alpha * (1.0f - tailT);
   }

   /// <summary>
   /// Evaluates a cubic smoothstep ramp between <paramref name="edge0"/> and <paramref name="edge1"/>.
   /// </summary>
   private static float EvaluateSmoothRamp(float x, float edge0, float edge1)
   {
      float t = Math.Clamp((x - edge0) / MathF.Max(1e-5f, edge1 - edge0), 0f, 1f);
      return t * t * (SmoothstepCubicA - (SmoothstepCubicB * t));
   }

   /// <summary>
   /// Safely reads the normalized compute load factor for a hero tower slot index.
   /// </summary>
   private static float GetLoad(IReadOnlyList<MetropolisHeroBinding> bindings, int idx)
   {
      return idx < bindings.Count ? bindings[idx].LoadFactor : 0f;
   }

   /// <summary>
   /// Safely reads whether the specified hero tower slot is currently bottlenecked as a shader-friendly float flag.
   /// </summary>
   private static float GetHot(IReadOnlyList<MetropolisHeroBinding> bindings, int idx)
   {
      return idx < bindings.Count && bindings[idx].IsBottlenecked ? 1f : 0f;
   }

   /// <summary>
   /// Queries D3D11 hardware support for 4x MSAA on FP16 color and 24-bit depth-stencil formats.
   /// </summary>
   private static uint ProbeMsaaSampleCount(ID3D11Device device)
   {
      uint colorQuality = device.CheckMultisampleQualityLevels(Format.R16G16B16A16_Float, PreferredMsaaSampleCount);
      uint depthQuality = device.CheckMultisampleQualityLevels(Format.D24_UNorm_S8_UInt, PreferredMsaaSampleCount);
      return colorQuality > 0 && depthQuality > 0 ? PreferredMsaaSampleCount : SingleSampleCount;
   }

   /// <summary>
   /// Creates the back-buffer RTV, 2x MSAA HDR buffer, 1/4-res planar reflection buffer, and bloom pyramids.
   /// </summary>
   private void CreateSizeDependentResources()
   {
      using ID3D11Texture2D backBuffer = _swapChain.GetBuffer<ID3D11Texture2D>(SwapChainBackBufferIndex);
      _backBufferRtv = _device.CreateRenderTargetView(backBuffer);

      int longestEdge = Math.Max(_width, _height);
      float renderScale = longestEdge > MaxOffscreen3DEdge ? (float)MaxOffscreen3DEdge / longestEdge : 1.0f;
      int internalW = Math.Max(MinViewportDimension, (int)MathF.Round(_width * renderScale));
      int internalH = Math.Max(MinViewportDimension, (int)MathF.Round(_height * renderScale));

      _hudHasContent = false;
      _overlayHasContent = false;
      _lastHudRefreshTime = UnsetHudRefreshTime;
      _hasValidReflection = false;

      _hdrTarget = CreateRenderTarget(internalW, internalH, withDepth: true, sampleCount: _hdrMsaaSampleCount);
      _reflTarget = CreateRenderTarget(Math.Max(MinViewportDimension, internalW / ReflectionTargetDivisor), Math.Max(MinViewportDimension, internalH / ReflectionTargetDivisor), withDepth: true, sampleCount: SingleSampleCount);
      _bloomTightA = CreateRenderTarget(Math.Max(MinViewportDimension, internalW / BloomTightTargetDivisor), Math.Max(MinViewportDimension, internalH / BloomTightTargetDivisor), withDepth: false, sampleCount: SingleSampleCount);
      _bloomTightB = CreateRenderTarget(Math.Max(MinViewportDimension, internalW / BloomTightTargetDivisor), Math.Max(MinViewportDimension, internalH / BloomTightTargetDivisor), withDepth: false, sampleCount: SingleSampleCount);
      _bloomWideA = CreateRenderTarget(Math.Max(MinViewportDimension, internalW / BloomWideTargetDivisor), Math.Max(MinViewportDimension, internalH / BloomWideTargetDivisor), withDepth: false, sampleCount: SingleSampleCount);
      _bloomWideB = CreateRenderTarget(Math.Max(MinViewportDimension, internalW / BloomWideTargetDivisor), Math.Max(MinViewportDimension, internalH / BloomWideTargetDivisor), withDepth: false, sampleCount: SingleSampleCount);
   }

   /// <summary>
   /// Releases all swap-chain-dependent views, cached Direct2D overlay textures, and offscreen HDR/bloom render targets.
   /// </summary>
   private void DisposeSizeDependentResources()
   {
      _d2dContext.Target = null;
      DisposeOverlayCacheResources();
      _hudHasContent = false;

      _backBufferRtv?.Dispose();
      _backBufferRtv = null;

      _hdrTarget?.Dispose();
      _hdrTarget = null;
      _reflTarget?.Dispose();
      _reflTarget = null;
      _bloomTightA?.Dispose();
      _bloomTightA = null;
      _bloomTightB?.Dispose();
      _bloomTightB = null;
      _bloomWideA?.Dispose();
      _bloomWideA = null;
      _bloomWideB?.Dispose();
      _bloomWideB = null;
   }

   /// <summary>
   /// Allocates an FP16 render target bundle with optional MSAA resolve texture and depth-stencil buffer.
   /// </summary>
   private RenderTargetBundle CreateRenderTarget(int width, int height, bool withDepth, uint sampleCount)
   {
      bool isMsaa = sampleCount > SingleSampleCount;
      BindFlags colorBind = isMsaa ? BindFlags.RenderTarget : (BindFlags.RenderTarget | BindFlags.ShaderResource);
      ID3D11Texture2D colorTex = _device.CreateTexture2D(CreateTexture2DDesc(width, height, Format.R16G16B16A16_Float, sampleCount, colorBind));
      ID3D11RenderTargetView rtv = _device.CreateRenderTargetView(colorTex);

      ID3D11Texture2D? resolveTex = null;
      ID3D11ShaderResourceView srv;
      if(isMsaa)
      {
         resolveTex = _device.CreateTexture2D(CreateTexture2DDesc(width, height, Format.R16G16B16A16_Float, SingleSampleCount, BindFlags.ShaderResource));
         srv = _device.CreateShaderResourceView(resolveTex);
      }
      else
      {
         srv = _device.CreateShaderResourceView(colorTex);
      }

      ID3D11Texture2D? depthTex = null;
      ID3D11DepthStencilView? dsv = null;
      if(withDepth)
      {
         depthTex = _device.CreateTexture2D(CreateTexture2DDesc(width, height, Format.D24_UNorm_S8_UInt, sampleCount, BindFlags.DepthStencil));
         dsv = _device.CreateDepthStencilView(depthTex);
      }

      return new RenderTargetBundle(width, height, colorTex, resolveTex, rtv, srv, depthTex, dsv);
   }

   /// <summary>
   /// Builds a single-mip, single-slice default-usage <see cref="Texture2DDescription"/> for offscreen targets.
   /// </summary>
   private static Texture2DDescription CreateTexture2DDesc(int width, int height, Format format, uint sampleCount, BindFlags bindFlags)
   {
      return new Texture2DDescription
      {
         Width = (uint)width,
         Height = (uint)height,
         MipLevels = SingleMipLevel,
         ArraySize = SingleArraySlice,
         Format = format,
         SampleDescription = new SampleDescription(sampleCount, DefaultSampleQuality),
         Usage = ResourceUsage.Default,
         BindFlags = bindFlags,
      };
   }

   /// <summary>
   /// Creates a 16-byte-aligned GPU constant buffer sized for unmanaged struct <typeparamref name="T"/>.
   /// </summary>
   private ID3D11Buffer CreateConstantBuffer<T>()
      where T : unmanaged
   {
      int rawSize = Marshal.SizeOf<T>();
      int alignedSize = (rawSize + ConstantBufferAlignMask) & ~ConstantBufferAlignMask;
      return _device.CreateBuffer(new BufferDescription((uint)alignedSize, BindFlags.ConstantBuffer, ResourceUsage.Default));
   }

   /// <summary>
   /// Initializes a hardware Direct3D 11 device with BGRA support, falling back to WARP software rasterization if needed.
   /// </summary>
   private static (ID3D11Device Device, ID3D11DeviceContext Context) CreateD3D11Device()
   {
      D3D11FeatureLevel[] levels = [D3D11FeatureLevel.Level_11_1, D3D11FeatureLevel.Level_11_0];
      const DeviceCreationFlags Flags = DeviceCreationFlags.BgraSupport;

      Result hw = D3D11.D3D11CreateDevice(null, DriverType.Hardware, Flags, levels, out ID3D11Device? hwDevice, out _, out ID3D11DeviceContext? hwContext);
      if(hw.Success && hwDevice is not null && hwContext is not null)
      {
         return (hwDevice, hwContext);
      }

      hwDevice?.Dispose();
      hwContext?.Dispose();

      Result warp = D3D11.D3D11CreateDevice(null, DriverType.Warp, Flags, levels, out ID3D11Device? warpDevice, out _, out ID3D11DeviceContext? warpContext);
      if(warp.Success && warpDevice is not null && warpContext is not null)
      {
         return (warpDevice, warpContext);
      }

      warpDevice?.Dispose();
      warpContext?.Dispose();
      throw new InvalidOperationException($"Failed to initialize D3D11 hardware or WARP device (HW={hw}, WARP={warp}).");
   }

   /// <summary>
   /// Enumerates DXGI adapter outputs to detect whether any connected monitor is currently running in HDR10 mode.
   /// </summary>
   private static bool DetectHdrDisplay(IDXGIAdapter adapter)
   {
      uint outputIndex = 0;
      while(adapter.EnumOutputs(outputIndex, out IDXGIOutput? output).Success && output is not null)
      {
         using(output)
         {
            using IDXGIOutput6? output6 = output.QueryInterfaceOrNull<IDXGIOutput6>();
            if(output6 is not null && output6.Description1.ColorSpace == ColorSpaceType.RgbFullG2084NoneP2020)
            {
               return true;
            }
         }

         outputIndex++;
      }

      return false;
   }

   /// <summary>
   /// Attempts to configure an FP16 swap chain for linear scRGB HDR presentation.
   /// </summary>
   private static bool TryApplyScRgbColorSpace(IDXGISwapChain1 swapChain)
   {
      using IDXGISwapChain3? sc3 = swapChain.QueryInterfaceOrNull<IDXGISwapChain3>();
      if(sc3 is null)
      {
         return false;
      }

      SwapChainColorSpaceSupportFlags support = sc3.CheckColorSpaceSupport(ColorSpaceType.RgbFullG10NoneP709);
      if((support & SwapChainColorSpaceSupportFlags.Present) == SwapChainColorSpaceSupportFlags.None)
      {
         return false;
      }

      try
      {
         sc3.SetColorSpace1(ColorSpaceType.RgbFullG10NoneP709);
         return true;
      }
      catch(SharpGenException)
      {
         return false;
      }
   }

   /// <summary>
   /// Attempts to create an FP16 scRGB flip-model swap chain for HDR displays, returning <see langword="null"/> on failure.
   /// </summary>
   private static IDXGISwapChain1? TryCreateHdrSwapChain(
      IDXGIFactory2 factory,
      ID3D11Device device,
      nint hwnd,
      int width,
      int height)
   {
      var hdrDesc = new SwapChainDescription1
      {
         Width = (uint)width,
         Height = (uint)height,
         Format = Format.R16G16B16A16_Float,
         Stereo = false,
         SampleDescription = new SampleDescription(SingleSampleCount, DefaultSampleQuality),
         BufferUsage = Usage.RenderTargetOutput,
         BufferCount = FlipSwapChainBufferCount,
         Scaling = Scaling.Stretch,
         SwapEffect = SwapEffect.FlipDiscard,
         AlphaMode = Vortice.DXGI.AlphaMode.Ignore,
         Flags = SwapChainFlags.None,
      };

      try
      {
         IDXGISwapChain1 hdrSwapChain = factory.CreateSwapChainForHwnd(device, hwnd, hdrDesc);
         if(TryApplyScRgbColorSpace(hdrSwapChain))
         {
            return hdrSwapChain;
         }

         hdrSwapChain.Dispose();
      }
      catch(SharpGenException)
      {
         // Fall through cleanly to SDR swap chain
      }

      return null;
   }

   /// <summary>
   /// Creates an HDR FP16 swap chain when preferred and supported, otherwise falls back to an 8-bit BGRA SDR swap chain.
   /// </summary>
   private static (IDXGISwapChain1 SwapChain, Format Format, bool IsHdr) CreateSwapChain(
      IDXGIFactory2 factory,
      ID3D11Device device,
      nint hwnd,
      int width,
      int height,
      bool preferHdr)
   {
      if(preferHdr)
      {
         IDXGISwapChain1? hdr = TryCreateHdrSwapChain(factory, device, hwnd, width, height);
         if(hdr is not null)
         {
            return (hdr, Format.R16G16B16A16_Float, true);
         }
      }

      var desc = new SwapChainDescription1
      {
         Width = (uint)width,
         Height = (uint)height,
         Format = Format.B8G8R8A8_UNorm,
         Stereo = false,
         SampleDescription = new SampleDescription(SingleSampleCount, DefaultSampleQuality),
         BufferUsage = Usage.RenderTargetOutput,
         BufferCount = FlipSwapChainBufferCount,
         Scaling = Scaling.Stretch,
         SwapEffect = SwapEffect.FlipDiscard,
         AlphaMode = Vortice.DXGI.AlphaMode.Ignore,
         Flags = SwapChainFlags.None,
      };

      try
      {
         return (factory.CreateSwapChainForHwnd(device, hwnd, desc), Format.B8G8R8A8_UNorm, false);
      }
      catch(SharpGenException)
      {
         desc.SwapEffect = SwapEffect.Discard;
         desc.BufferCount = FallbackSwapChainBufferCount;
         return (factory.CreateSwapChainForHwnd(device, hwnd, desc), Format.B8G8R8A8_UNorm, false);
      }
   }

   /// <summary>
   /// Releases all Direct3D 11, DXGI, Direct2D, and DirectWrite resources owned by this renderer.
   /// </summary>
   public void Dispose()
   {
      if(_disposed)
      {
         return;
      }

      _disposed = true;
      DisposeSizeDependentResources();
      DisposeBuffersAndStates();
      DisposeShadersAndDirect2D();

      _swapChain.Dispose();
      _context.Dispose();
      _device.Dispose();
   }

   /// <summary>
   /// Disposes geometry buffers, constant buffers, and rasterizer/depth/blend/sampler pipeline states.
   /// </summary>
   private void DisposeBuffersAndStates()
   {
      _heroTowersVb?.Dispose();
      _heroTowersIb?.Dispose();
      _ribbonVb?.Dispose();
      _ribbonIb?.Dispose();
      _floorVb.Dispose();
      _floorIb.Dispose();
      _fxQuadVb.Dispose();
      _packetQuadVb.Dispose();
      _packetInstanceVb.Dispose();
      _hudSpriteVb.Dispose();

      _skyCb.Dispose();
      _buildingCb.Dispose();
      _floorCb.Dispose();
      _highwayCb.Dispose();
      _packetCb.Dispose();
      _fxCb.Dispose();
      _blurCb.Dispose();
      _compositeCb.Dispose();
      _hudSpriteCb.Dispose();

      _rasterCullBack.Dispose();
      _rasterCullFront.Dispose();
      _rasterCullNone.Dispose();
      _depthDisabled.Dispose();
      _depthReadWrite.Dispose();
      _depthReadOnly.Dispose();
      _blendOpaque.Dispose();
      _blendAdditive.Dispose();
      _blendPremulAlpha.Dispose();
      _linearClampSampler.Dispose();
      _linearWrapSampler.Dispose();
      _noiseSrv.Dispose();
      _noiseTex.Dispose();
   }

   /// <summary>
   /// Disposes compiled shader objects, input layouts, and Direct2D/DirectWrite factories and brushes.
   /// </summary>
   private void DisposeShadersAndDirect2D()
   {
      _fullscreenVs.Dispose();
      _skyPs.Dispose();
      _buildingVs.Dispose();
      _buildingPs.Dispose();
      _buildingLayout.Dispose();
      _floorVs.Dispose();
      _floorPs.Dispose();
      _floorLayout.Dispose();
      _highwayVs.Dispose();
      _highwayPs.Dispose();
      _highwayLayout.Dispose();
      _packetVs.Dispose();
      _packetPs.Dispose();
      _packetLayout.Dispose();
      _fxVs.Dispose();
      _fxPs.Dispose();
      _fxLayout.Dispose();
      _brightPassPs.Dispose();
      _blurPs.Dispose();
      _compositePs.Dispose();
      _hudSpriteVs.Dispose();
      _hudSpritePs.Dispose();
      _hudSpriteLayout.Dispose();

      _calloutAtlasD2dBitmap?.Dispose();
      _calloutAtlasD2dBitmap = null;
      _calloutAtlasSrv?.Dispose();
      _calloutAtlasSrv = null;
      _calloutAtlasTex?.Dispose();
      _calloutAtlasTex = null;

      _scrimBitmap?.Dispose();
      _scrimBitmap = null;
      _brush.Dispose();
      DisposeScaledFonts();
      _dwriteFactory.Dispose();
      _d2dContext.Dispose();
      _d2dDevice.Dispose();
      _d2dFactory.Dispose();
   }

   /// <summary>
   /// Encapsulates an offscreen FP16 render target with optional MSAA resolve texture and depth-stencil attachment.
   /// </summary>
   private sealed class RenderTargetBundle(
      int width,
      int height,
      ID3D11Texture2D colorTexture,
      ID3D11Texture2D? resolveTexture,
      ID3D11RenderTargetView rtv,
      ID3D11ShaderResourceView srv,
      ID3D11Texture2D? depthTexture,
      ID3D11DepthStencilView? dsv) : IDisposable
   {
      /// <summary>
      /// Gets the pixel width of the render target.
      /// </summary>
      public int Width { get; } = width;

      /// <summary>
      /// Gets the pixel height of the render target.
      /// </summary>
      public int Height { get; } = height;

      /// <summary>
      /// Gets the color render target view.
      /// </summary>
      public ID3D11RenderTargetView Rtv { get; } = rtv;

      /// <summary>
      /// Gets the shader resource view bound by downstream sampling passes.
      /// </summary>
      public ID3D11ShaderResourceView Srv { get; } = srv;

      /// <summary>
      /// Gets the optional depth-stencil view associated with this target.
      /// </summary>
      public ID3D11DepthStencilView? Dsv { get; } = dsv;

      /// <summary>
      /// Resolves the multisampled color texture into the single-sample shader resource texture when MSAA is enabled.
      /// </summary>
      public void ResolveIfNeeded(ID3D11DeviceContext context)
      {
         if(resolveTexture is not null)
         {
            context.ResolveSubresource(resolveTexture, 0, colorTexture, 0, Format.R16G16B16A16_Float);
         }
      }

      /// <summary>
      /// Releases all underlying GPU textures and views held by this bundle.
      /// </summary>
      public void Dispose()
      {
         Dsv?.Dispose();
         depthTexture?.Dispose();
         Srv.Dispose();
         resolveTexture?.Dispose();
         Rtv.Dispose();
         colorTexture.Dispose();
      }
   }

   /// <summary>
   /// Vertex payload for unit holographic FX billboards and horizontal ring quads.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private readonly record struct FxQuadVertex(Vector3 Position, Vector2 Uv);

   /// <summary>
   /// GPU constant buffer payload for the procedural sky dome pixel shader.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct SkyConstants
   {
      public Matrix4x4 InvVP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 SkyZenith;
      public Vector4 SkyHorizon;
      public Vector4 Primary;
      public Vector4 Crimson;
      public Vector4 Secondary;
   }

   /// <summary>
   /// Blittable 8-entry constant-buffer block carrying per-host live hardware telemetry vectors for fleet slots 0..7.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct HeroTelemetryBlock
   {
      public Vector4 S0;
      public Vector4 S1;
      public Vector4 S2;
      public Vector4 S3;
      public Vector4 S4;
      public Vector4 S5;
      public Vector4 S6;
      public Vector4 S7;

      /// <summary>
      /// Copies up to 8 vectors starting at <paramref name="offset"/> into a sequential constant-buffer block.
      /// </summary>
      public static HeroTelemetryBlock FromSpan(ReadOnlySpan<Vector4> source, int offset = 0) => new()
      {
         S0 = source.Length > offset + 0 ? source[offset + 0] : Vector4.Zero,
         S1 = source.Length > offset + 1 ? source[offset + 1] : Vector4.Zero,
         S2 = source.Length > offset + 2 ? source[offset + 2] : Vector4.Zero,
         S3 = source.Length > offset + 3 ? source[offset + 3] : Vector4.Zero,
         S4 = source.Length > offset + 4 ? source[offset + 4] : Vector4.Zero,
         S5 = source.Length > offset + 5 ? source[offset + 5] : Vector4.Zero,
         S6 = source.Length > offset + 6 ? source[offset + 6] : Vector4.Zero,
         S7 = source.Length > offset + 7 ? source[offset + 7] : Vector4.Zero,
      };
   }

   /// <summary>
   /// Blittable 16-entry constant-buffer block carrying per-host live hardware telemetry vectors for fleet slots 0..15.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct HeroTelemetryBlock16
   {
      public HeroTelemetryBlock Lo;
      public HeroTelemetryBlock Hi;

      /// <summary>
      /// Copies up to 16 telemetry vectors from <paramref name="source"/> into a sequential constant-buffer block.
      /// </summary>
      public static HeroTelemetryBlock16 FromSpan(ReadOnlySpan<Vector4> source) => new()
      {
         Lo = HeroTelemetryBlock.FromSpan(source, 0),
         Hi = HeroTelemetryBlock.FromSpan(source, 8),
      };
   }

   /// <summary>
   /// GPU constant buffer payload for the PBR and interior-mapped building shaders.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct BuildingConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 SkyZenith;
      public Vector4 SkyHorizon;
      public Vector4 FogColor;
      public Vector4 MetalBase;
      public Vector4 Primary;
      public Vector4 Bright;
      public Vector4 Secondary;
      public Vector4 Amber;
      public Vector4 Crimson;
      public Vector4 HeroLoads0;
      public Vector4 HeroLoads1;
      public Vector4 HeroBottleneckB;
      public Vector4 OceanClocks;
      public Vector4 AccentLightPrimary;
      public Vector4 AccentLightAlert;
      public Vector4 AccentLightSecondary;
      public HeroTelemetryBlock16 TelemetryA;
      public HeroTelemetryBlock16 TelemetryB;
      public HeroTelemetryBlock16 TelemetryC;
      public HeroTelemetryBlock SatLifecycleA;
      public HeroTelemetryBlock SatLifecycleB;
      public HeroTelemetryBlock SatAnchor;
   }

   /// <summary>
   /// Blittable 16-entry footprint half-block used to compose the 32-primitive <see cref="BuildingFootprintBlock"/>.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct FootprintHalfBlock
   {
      public Vector4 F0;
      public Vector4 F1;
      public Vector4 F2;
      public Vector4 F3;
      public Vector4 F4;
      public Vector4 F5;
      public Vector4 F6;
      public Vector4 F7;
      public Vector4 F8;
      public Vector4 F9;
      public Vector4 F10;
      public Vector4 F11;
      public Vector4 F12;
      public Vector4 F13;
      public Vector4 F14;
      public Vector4 F15;

      /// <summary>
      /// Copies up to 16 footprint vectors starting at <paramref name="offset"/> into a sequential constant-buffer half-block.
      /// </summary>
      public static FootprintHalfBlock FromSpan(ReadOnlySpan<Vector4> source, int offset) => new()
      {
         F0 = source.Length > offset + 0 ? source[offset + 0] : Vector4.Zero,
         F1 = source.Length > offset + 1 ? source[offset + 1] : Vector4.Zero,
         F2 = source.Length > offset + 2 ? source[offset + 2] : Vector4.Zero,
         F3 = source.Length > offset + 3 ? source[offset + 3] : Vector4.Zero,
         F4 = source.Length > offset + 4 ? source[offset + 4] : Vector4.Zero,
         F5 = source.Length > offset + 5 ? source[offset + 5] : Vector4.Zero,
         F6 = source.Length > offset + 6 ? source[offset + 6] : Vector4.Zero,
         F7 = source.Length > offset + 7 ? source[offset + 7] : Vector4.Zero,
         F8 = source.Length > offset + 8 ? source[offset + 8] : Vector4.Zero,
         F9 = source.Length > offset + 9 ? source[offset + 9] : Vector4.Zero,
         F10 = source.Length > offset + 10 ? source[offset + 10] : Vector4.Zero,
         F11 = source.Length > offset + 11 ? source[offset + 11] : Vector4.Zero,
         F12 = source.Length > offset + 12 ? source[offset + 12] : Vector4.Zero,
         F13 = source.Length > offset + 13 ? source[offset + 13] : Vector4.Zero,
         F14 = source.Length > offset + 14 ? source[offset + 14] : Vector4.Zero,
         F15 = source.Length > offset + 15 ? source[offset + 15] : Vector4.Zero,
      };
   }

   /// <summary>
   /// Blittable 64-entry constant-buffer block carrying exact world-space tower, wing, and silo footprints.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct BuildingFootprintBlock
   {
      public FootprintHalfBlock B0;
      public FootprintHalfBlock B1;
      public FootprintHalfBlock B2;
      public FootprintHalfBlock B3;

      /// <summary>
      /// Copies up to 64 footprint vectors from <paramref name="source"/> into a sequential constant-buffer block.
      /// </summary>
      public static BuildingFootprintBlock FromSpan(ReadOnlySpan<Vector4> source) => new()
      {
         B0 = FootprintHalfBlock.FromSpan(source, 0),
         B1 = FootprintHalfBlock.FromSpan(source, 16),
         B2 = FootprintHalfBlock.FromSpan(source, 32),
         B3 = FootprintHalfBlock.FromSpan(source, 48),
      };
   }

   /// <summary>
   /// GPU constant buffer payload for the load-reactive Gerstner ocean and ground-fog floor shaders.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct FloorConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 FloorBase;
      public Vector4 SkyHorizon;
      public Vector4 FogColor;
      public Vector4 Primary;
      public Vector4 Bright;
      public Vector4 Secondary;
      public Vector4 Amber;
      public Vector4 Crimson;
      public Vector4 OceanClocks;
      public Vector4 AccentLightPrimary;
      public Vector4 AccentLightAlert;
      public Vector4 AccentLightSecondary;
      public BuildingFootprintBlock Footprints;
   }

   /// <summary>
   /// GPU constant buffer payload for the translucent gossamer optical ribbon shaders.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct HighwayConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosTime;
      public Vector4 Params;
      public Vector4 Primary;
      public Vector4 Bright;
      public Vector4 Secondary;
      public Vector4 Amber;
      public Vector4 Crimson;
      public Vector4 FogColor;
      public Vector4 SatLinkOpacity0;
      public Vector4 SatLinkOpacity1;
   }

   /// <summary>
   /// GPU constant buffer payload for the instanced data packet vertex shader.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct PacketConstants
   {
      public Matrix4x4 VP;
      public Vector4 CamPosMirror;
   }

   /// <summary>
   /// GPU constant buffer payload for holographic rings, god-rays, mist plumes, and beacons.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct FxConstants
   {
      public Matrix4x4 VP;
      public Matrix4x4 Model;
      public Vector4 Params;
      public Vector4 ColorAAndType;
      public Vector4 ColorB;
      public Vector4 CamPos;
   }

   /// <summary>
   /// GPU constant buffer payload specifying the directional texel step for separable bloom blur.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct BlurConstants
   {
      public Vector4 Dir;
   }

   /// <summary>
   /// GPU constant buffer payload for final HDR/SDR tone mapping, vignette, and chromatic aberration composite.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct CompositeConstants
   {
      public Vector4 Params;
      public Vector4 Resolution;
      public Vector4 VirtualUvRect;
      public Vector4 HudParams;
   }

   /// <summary>
   /// GPU constant buffer payload for screen-space smooth HUD sprite projection and HDR/SDR linear scaling.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private struct HudSpriteConstants
   {
      public Vector4 Viewport;
   }

   /// <summary>
   /// Vertex payload for per-frame sub-pixel HUD sprite quads and anti-aliased leader lines.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   private readonly record struct HudSpriteVertex(Vector2 PositionPx, Vector2 Uv, Vector4 Color);

   /// <summary>
   /// Cached callout text strip metadata stored in the persistent HUD sprite atlas for per-frame 3D projection.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct CachedCalloutSprite(
      int SlotIndex,
      float FullWidth,
      float SpriteWidth,
      float SpriteHeight,
      float PadLeft,
      float PadTop,
      Vector4 UvRect,
      RgbaColor ToneColor,
      RgbaColor LineColor);

   /// <summary>
   /// Cached corner chrome sprite metadata (FPS counter, dev hotkeys, or warning banner) stored in the HUD sprite atlas.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct CachedChromeSprite(
      bool IsValid,
      float ContentWidth,
      float SpriteWidth,
      float SpriteHeight,
      Vector4 UvRect);
}
