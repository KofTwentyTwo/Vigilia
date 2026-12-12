using System.Globalization;
using System.Numerics;
using System.Runtime.InteropServices;
using System.Text;

namespace Vigilia.Core;

/// <summary>
/// Builds procedural 3D Metropolis architecture, optical connection routes, packet instances, and atmospheric transforms from live telemetry.
/// </summary>
public static class MetropolisSceneBuilder
{
   /// <summary>
   /// Maximum number of concurrent animated telemetry packets simulated across all routes.
   /// </summary>
   public const int PacketCount = 260;

   /// <summary>
   /// CPU or GPU utilization percentage threshold at or above which a host is flagged as bottlenecked.
   /// </summary>
   public const float BottleneckThresholdPercent = 85.0f;

   private const float PartTypeGlassFacade = 0f;
   private const float PartTypeStructuralTrim = 1f;
   private const float PartTypeSpireAntenna = 2f;
   private const float PartTypeAccentCove = 3f;
   private const float PartTypeSteelLattice = 4f;
   private const float PartTypeMechanicalCore = 5f;
   private const float PartTypeNetworkArray = 6f;
   private const float PartTypeMemoryWing = 7f;
   private const float PartTypeSsdVault = 8f;
   private const float PartTypeHddSilo = 9f;

   private const float RoofTypeStructural = 1f;
   private const float RoofTypeSpireTip = 2f;
   private const float RoofTypeSteelLattice = 4f;

   private const int LaneTypePrimary = 0;
   private const int LaneTypeSecondary = 1;
   private const int LaneTypeAlert = 2;

   private const int PacketColorPrimary = 0;
   private const int PacketColorSecondary = 1;
   private const int PacketColorAmber = 2;
   private const int PacketColorBright = 3;
   private const int PacketColorCrimson = 4;

   private const int SlotIndexWorkstation = 0;
   private const int SlotIndexComputeMonolith = 1;
   private const int SlotIndexCrystallineSpire = 2;
   private const int SlotIndexGatewayFortress = 3;

   private const float RoleSatellite = 0.0f;
   private const float RolePrimaryHost = 1.0f;
   private const float RoleComputeHost = 2.0f;
   private const float RoleSecondaryHost = 3.0f;
   private const float RoleGatewayHost = 4.0f;
   private const float RoleStandbyHost = 5.0f;

   private const int InitialBindingCapacity = 12;
   private const int TopologyKeyCharsPerBinding = 28;
   private const float TenthsRoundingScale = 10f;
   private const int MaxOfflineMaskBits = 31;

   private const float UnknownSpecHeightScale = 0.62f;
   private const float UnknownSpecFootprintScale = 0.78f;
   private const float MinValidRamGb = 1.0f;
   private const float MinValidGpuVramGb = 0.5f;
   private const float DefaultRamGb = 32.0f;
   private const float MinRamGb = 4.0f;
   private const float MaxRamGb = 1024.0f;
   private const float BaselineRamGb = 64.0f;
   private const float RamLogDivisor = 2.0f;
   private const int MinCpuCores = 2;
   private const int MaxCpuCores = 256;
   private const float BaselineCpuCores = 16.0f;
   private const float CpuLogDivisor = 2.0f;
   private const float CpuFallbackRamWeight = 0.6f;
   private const float MinGpuVramGb = 2.0f;
   private const float MaxGpuVramGb = 256.0f;
   private const float BaselineGpuVramGb = 16.0f;
   private const float GpuLogDivisor = 2.5f;
   private const float GpuVramPresentBonus = 0.12f;
   private const float GpuTelemetryOnlyBonus = 0.10f;
   private const float GpuAbsentPenalty = -0.35f;
   private const float CapacityRamWeight = 0.44f;
   private const float CapacityCpuWeight = 0.34f;
   private const float CapacityGpuWeight = 0.22f;
   private const float HeightScaleSlope = 0.52f;
   private const float MinHeightScale = 0.52f;
   private const float MaxHeightScale = 1.55f;
   private const float FootprintRamWeight = 0.20f;
   private const float FootprintCpuWeight = 0.12f;
   private const float FootprintGpuWeight = 0.08f;
   private const float MinFootprintScale = 0.68f;
   private const float MaxFootprintScale = 1.38f;

   private const float ReferenceTowerHeight = 62.0f;
   private const float ReferenceTowerRadius = 9.5f;
   private const float MinSpireDelta = 8.0f;
   private const float ReferenceSpireDelta = 13.5f;
   private const float MaxPercent = 100f;
   private const float ForcedBottleneckMinCpuPercent = 86f;
   private const float ForcedBottleneckDefaultGpuPercent = 88f;
   private const float ForcedBottleneckMinGpuPercent = 94f;

   private const int MaxSubagentBoostCount = 4;
   private const float SubagentHeightBoost = 3.2f;
   private const float SatelliteBaseHeight = 22.0f;
   private const int SatelliteHeightParity = 2;
   private const float SatelliteParityHeightStep = 2.5f;
   /// <summary>Base architectural slot index for fixed satellite water parcels (<c>100..106</c>).</summary>
   public const int WorkloadSlotIdBase = 100;

   /// <summary>Canonical GPU shader building ID base for fixed satellite water parcels (<c>50..56</c>).</summary>
   public const int SatelliteGpuBuildingIdBase = 50;

   /// <summary>Multiplier encoding satellite parcel index (<c>1..7</c>) into ribbon <c>LaneType</c> without altering vertex stride.</summary>
   public const int SatelliteRouteLaneStride = 10;

   private const float WorkloadSpireDelta = 7.5f;
   private const float WorkloadSlotRadius = 5.5f;
   private const float WorkloadDefaultLoadFactor = 0.55f;
   private const int LlmServiceSlotId = 120;
   private const float LlmServiceHeight = 26.0f;
   private const float LlmServiceSpireTop = 33.5f;
   private const float LlmServiceRadius = 5.8f;
   private const float LlmServiceLoadFactor = 0.45f;

   private const float MinWidthScale = 0.65f;
   private const float MaxWidthScale = 1.45f;

   private const float WorkloadLowerHeightRatio = 0.56f;
   private const float WorkloadMechBandHeight = 1.6f;
   private const float WorkloadMinUpperHeight = 4.0f;
   private const float WorkloadLowerFootprint = 8.6f;
   private const float WorkloadMechFootprint = 8.0f;
   private const float WorkloadUpperFootprint = 7.0f;
   private const float WorkloadLowerPilasterHalf = 4.3f;
   private const float WorkloadLowerPilasterSize = 0.56f;
   private const float WorkloadUpperPilasterHalf = 3.5f;
   private const float WorkloadUpperPilasterSize = 0.44f;
   private const float WorkloadRoofCoreFootprint = 3.6f;
   private const float WorkloadRoofCoreHeight = 2.2f;
   private const float WorkloadMainSpireWidth = 0.16f;
   private const float WorkloadMainSpireHeight = 5.2f;
   private const int WorkloadMaxAntennaPods = 3;
   private const float WorkloadAntennaRingRadius = 2.2f;
   private const float WorkloadAntennaWidth = 0.14f;
   private const float WorkloadAntennaBaseHeight = 3.8f;
   private const float WorkloadAntennaStepHeight = 0.7f;

   private const float WorkstationReferenceHeight = 82.5f;
   private const float WorkstationCoveOffset = 2.5f;
   private const float WorkstationCoveFaceBase = 6.4f;
   private const float WorkstationCoveFaceOutset = 0.16f;
   private const float WorkstationCoveBaseY = 15.2f;
   private const float WorkstationCoveHeight = 30.4f;
   private const float WorkstationCoveWidth = 0.20f;
   private const float WorkstationCoveDepth = 0.22f;
   private const float WorkstationRoofCoreFootprint = 2.2f;
   private const float WorkstationRoofCoreHeight = 2.6f;

   private const float ComputeMonolithReferenceHeight = 68.0f;
   private const float CrystallineSpireReferenceHeight = 64.5f;
   private const float GatewayFortressReferenceHeight = 62.2f;
   private const float OuterRimReferenceHeight = 64.0f;
   private const float LatticeReferenceHeight = 64.0f;
   private const float LatticeBaseFootprint = 12.0f;
   private const float LatticeBaseHeight = 2.5f;
   private const float LatticeMinLegRadius = 0.16f;
   private const float LatticeBaseLegRadius = 0.36f;
   private const float LatticeLegRadiusTaper = 0.025f;
   private const float LatticeMinBraceRadius = 0.10f;
   private const float LatticeBaseBraceRadius = 0.21f;
   private const float LatticeBraceRadiusTaper = 0.012f;
   private const float LatticeDiagonalBraceScale = 0.85f;
   private const int LatticeCornerCount = 4;
   private const float LatticePlatformLowerY = 53.0f;
   private const float LatticePlatformLowerWidth = 5.2f;
   private const float LatticePlatformLowerHeight = 0.65f;
   private const float LatticeCrossbarFirstY = 59.4f;
   private const float LatticeCrossbarSecondY = 60.1f;
   private const float LatticeCrossbarLength = 7.2f;
   private const float LatticeCrossbarWidth = 1.5f;
   private const float LatticeCrossbarHeight = 0.55f;
   private const float LatticeMastWidth = 0.34f;
   private const float LatticeMastHeight = 3.2f;

   private const float PilasterMinHeight = 0.1f;
   private const float PilasterWallOutset = 0.04f;
   private const float HalfFactor = 0.5f;
   private const float FullCircleRadians = MathF.PI * 2f;
   private const float QuarterTurnRadians = MathF.PI * 0.5f;
   private const float GodRayForwardLeanZ = 0.08f;

   private const int RouteListCapacityMultiplier = 2;
   private const float SatelliteRouteMaxStartHeightRatio = 0.48f;
   private const float SatelliteRouteBaseStartY = 15.0f;
   private const int SatelliteRouteAltitudeTiers = 3;
   private const float SatelliteRouteAltitudeStepY = 3.0f;
   private const float SatelliteRouteEndHeightRatio = 0.68f;
   private const float SatelliteRouteArchHeight = 5.5f;
   private const float SatelliteRouteWidth = 2.65f;

   private const float PeerPrimaryRouteStartRatio = 0.58f;
   private const float PeerPrimaryRouteEndRatio = 0.62f;
   private const float PeerPrimaryRouteArchHeight = 11.5f;
   private const float PeerStandbyRouteWidth = 2.45f;
   private const float PeerActiveRouteWidth = 3.45f;
   private const float PeerSecondaryRouteStartRatio = 0.36f;
   private const float PeerSecondaryRouteEndRatio = 0.38f;
   private const float PeerSecondaryRouteArchHeight = 6.0f;
   private const float PeerSecondaryRouteWidth = 2.95f;
   private const float PeerMeshRouteHeightRatio = 0.50f;
   private const float PeerMeshRouteArchHeight = 10.0f;
   private const float PeerMeshRouteWidth = 2.75f;

   private const float RouteDockRadiusRatio = 0.85f;
   private const float RouteControlSpanRatio = 0.28f;
   private const int RouteSampleSegments = 64;
   private const int RibbonVerticesPerRouteHint = 260;
   private const int RibbonIndicesPerRouteHint = 780;
   private const float CrossRibbonWidthRatio = 0.82f;
   private const float RibbonTaperBase = 0.45f;
   private const float RibbonTaperSpan = 0.55f;
   private const float RibbonTaperLeadInEnd = 0.14f;
   private const float RibbonTaperLeadOutStart = 0.86f;
   private const uint RibbonVerticesPerSegment = 2u;
   private const uint RibbonQuadTopRightOffset = 3u;
   private const uint RibbonQuadBottomRightOffset = 2u;

   private const uint PacketFleetSeed = 990042u;
   private const int PacketsPerRouteBudget = 28;
   private const float CongestedForwardProbability = 0.82f;
   private const int ReverseTrafficCadence = 3;
   private const float PacketLateralSpreadRatio = 0.45f;
   private const float PacketVerticalDriftRange = 0.35f;
   private const float PacketBaseSpeed = 0.042f;
   private const float PacketSpeedJitter = 0.045f;
   private const float PacketReferenceRouteLength = 95f;
   private const float PacketMinRouteLength = 35f;
   private const float PacketBaseLength = 5.4f;
   private const float PacketLengthJitter = 4.6f;
   private const float PacketBaseWidth = 0.42f;
   private const float PacketWidthJitter = 0.24f;
   private const float PacketBaseBrightness = 0.48f;
   private const float PacketBrightnessJitter = 0.32f;

   private const float PacketBaseSpeedMul = 0.88f;
   private const float PacketSpikeSpeedBoost = 0.45f;
   private const float PacketNightSpeedDampening = 0.25f;
   private const float CongestionZoneStartU = 0.48f;
   private const float CongestionZoneSpanU = 0.52f;
   private const float CongestionBaseExponent = 1.75f;
   private const float CongestionSpikeExponentWeight = 0.6f;
   private const float CongestionRampExponent = 0.85f;
   private const float CongestionSpikeAmpBoost = 0.40f;
   private const float CongestionMinLengthScale = 0.48f;
   private const float CongestionLengthCompression = 0.42f;
   private const float PacketTravelStartU = 0.04f;
   private const float PacketTravelSpanU = 0.92f;
   private const float PacketTaperInEndU = 0.16f;
   private const float PacketTaperOutStartU = 0.96f;
   private const float PacketTaperOutEndU = 0.84f;
   private const float CongestionColorThreshold = 0.01f;
   private const float CongestionCrimsonScaleR = 1.25f;
   private const float CongestionCrimsonScaleG = 0.85f;
   private const float CongestionCrimsonScaleB = 0.48f;
   private const float PacketBaseBoost = 0.85f;
   private const float PacketSpikeBoostWeight = 0.25f;
   private const float PacketCongestionBoostWeight = 0.45f;
   private const float PacketNightBoostDampening = 0.22f;
   private const float PacketCongestionWidthExpansion = 0.18f;
   private const float DefaultCongestionSpikeThreshold = 0.25f;

   private const uint MistPlumeSeed = 44112u;
   private const int TotalMistPlumeCount = 28;
   private const int PerimeterMistPlumeCount = 18;
   private const float MistPlumeMinRadius = 18f;
   private const float MistPlumeRadiusSpan = 112f;
   private const float MistPlumeMinHeight = 5.2f;
   private const float MistPlumeHeightSpan = 7.6f;
   private const float MistPlumeCenterOffsetZ = 22f;
   private const float MistPlumeMinScale = 52f;
   private const float MistPlumeScaleSpan = 36f;
   private const float MistPlumeSeedBase = 20f;
   private const float MistPlumeSeedStep = 2.13f;

   private const float WaterLevelBaseY = 2.2f;
   private const float IdleFleetSeaLoad = 0.08f;
   private const float SpikeMinFleetSeaLoad = 0.94f;
   private const float SpikeTriggerThreshold = 0.5f;
   private const float FleetAvgLoadWeight = 0.72f;
   private const float FleetPeakLoadWeight = 0.28f;
   private const float SatelliteFootprintHalf = 4.35f;
   private const float LatticeFootprintHalf = 6.0f;
   private const float WorkstationFootprintHalf = 8.05f;
   private const float MonolithFootprintHalf = 7.85f;
   private const float SpireFootprintHalf = 7.25f;
   private const float GatewayFootprintHalfW = 8.20f;
   private const float GatewayFootprintHalfD = 6.10f;
   private const float OuterRimFootprintHalf = 7.10f;
   private const float CircleFootprintSentinel = -1.0f;

   private const float MinNetArrayLinkGbps = 0.5f;
   private const float RamActivityLogDivisor = 9.5f;
   private const float NetActivityLogDivisor = 9.0f;
   private const float SsdActivityLogDivisor = 10.5f;
   private const float HddActivityLogDivisor = 8.0f;
   private const float SpecQuantizeRamStepGb = 16.0f;
   private const float SpecQuantizeStorageStepGb = 256.0f;
   private const float SpecQuantizeNetScale = 2.0f;

   private const float WingWallOverlap = 0.65f;
   private const float NetArrayOffsetZ = 2.20f;
   private const float NetArrayLinkLogMin = 0.0f;
   private const float NetArrayLinkLogSpan = 4.6f;
   private const float NetArrayMinHeight = 6.5f;
   private const float NetArrayHeightSpan = 6.8f;
   private const float NetArrayMinTiers = 2.0f;
   private const float NetArrayTierSpan = 3.0f;
   private const float MemoryWingMinRamLog = 3.0f;
   private const float MemoryWingRamLogSpan = 6.0f;
   private const float MemoryWingMinRamGb = 8.0f;
   private const float MemoryWingMinHeightRatio = 0.38f;
   private const float MemoryWingHeightRatioSpan = 0.28f;
   private const float MemoryWingBaseWidth = 3.1f;
   private const float MemoryWingWidthSpan = 1.2f;
   private const float MemoryWingDepth = 6.6f;
   private const float MemoryWingBladeCountBase = 3.0f;
   private const float MemoryWingBladeCountSpan = 3.0f;
   private const float MemoryWingBladeWidth = 0.42f;
   private const float MemoryWingBladeOutset = 0.22f;
   private const float MemoryWingCapHeight = 1.15f;

   private const float SsdVaultMinLog = 8.0f;
   private const float SsdVaultLogSpan = 6.0f;
   private const float SsdVaultMinGb = 256.0f;
   private const float SsdVaultMinHeightRatio = 0.30f;
   private const float SsdVaultHeightRatioSpan = 0.26f;
   private const float SsdVaultBaseWidth = 3.2f;
   private const float SsdVaultWidthSpan = 1.1f;
   private const float SsdVaultPodDepth = 3.1f;
   private const float SsdVaultPodOffsetZ = 2.15f;
   private const float SsdVaultSecondaryHeightRatio = 0.78f;
   private const float SsdVaultCollarHeight = 0.55f;
   private const float SsdVaultCollarOutset = 0.28f;
   private const float SsdVaultCollarMidRatio = 0.52f;

   private const float HddSiloMinGb = 1024.0f;
   private const float HddSiloMinLog = 10.0f;
   private const float HddSiloLogSpan = 6.0f;
   private const float HddSiloTwinThresholdGb = 8192.0f;
   private const float HddSiloMinHeightRatio = 0.32f;
   private const float HddSiloHeightRatioSpan = 0.30f;
   private const float HddSiloBaseRadius = 2.35f;
   private const float HddSiloRadiusSpan = 0.75f;
   private const float HddSiloTwinOffsetX = 2.75f;
   private const float HddSiloTwinSecondScale = 0.84f;
   private const float HddSiloBandHeight = 0.58f;
   private const float HddSiloBandOutset = 0.24f;
   private const int HddSiloSides = 8;

   private static readonly float[] s_hddSiloBandFractions = [0.28f, 0.58f, 0.86f];

   private const float CubicBezierWeight = 3f;
   private const float CubicBezierTangentMidWeight = 6f;
   private const float SmoothstepLinearCoeff = 3f;
   private const float SmoothstepQuadraticCoeff = 2f;
   private const float MinEpsilon = 1e-5f;

   private static readonly MetropolisHeroSlot[] s_fleetSlots =
   [
      new(SlotIndexWorkstation, RolePrimaryHost, new Vector3(0f, 0f, 0f), 82f, 98f, 11.5f, "accent", "NODE-ALPHA"),
      new(SlotIndexComputeMonolith, RoleComputeHost, new Vector3(-66f, 0f, -18f), 68f, 84f, 11.0f, "crimson", "NODE-DELTA"),
      new(SlotIndexCrystallineSpire, RoleSecondaryHost, new Vector3(64f, 0f, -16f), 64f, 80f, 9.0f, "secondary", "NODE-GAMMA"),
      new(SlotIndexGatewayFortress, RoleGatewayHost, new Vector3(16f, 0f, -72f), 62f, 75f, 10.5f, "amber", "NODE-BETA"),
      new(4, RoleStandbyHost, new Vector3(-48f, 0f, -68f), 58f, 70f, 8.5f, "offline", "NODE-OMEGA"),
      new(5, RoleSecondaryHost, new Vector3(90f, 0f, -58f), 54f, 66f, 8.0f, "secondary", "NODE-EPSILON"),
      new(6, RoleGatewayHost, new Vector3(-92f, 0f, -54f), 54f, 66f, 8.0f, "amber", "NODE-ZETA"),
      new(7, RoleSecondaryHost, new Vector3(-16f, 0f, -104f), 52f, 64f, 8.0f, "accent", "NODE-ETA"),
      new(8, RoleGatewayHost, new Vector3(54f, 0f, -96f), 52f, 64f, 8.0f, "secondary", "NODE-THETA"),
   ];

   private static readonly Vector3[] s_satelliteAnchors =
   [
      new(-30f, 0f, 16f),
      new(30f, 0f, 16f),
      new(-28f, 0f, -34f),
      new(28f, 0f, -34f),
      new(0f, 0f, -40f),
      new(38f, 0f, -8f),
      new(-38f, 0f, -6f),
   ];

   private static readonly GodRaySpec[] s_godRays =
   [
      new(new Vector3(-16f, 12f, -26f), 14f, 150f, -0.18f, 0.44f),
      new(new Vector3(-2f, 10f, -24f), 18f, 165f, 0.04f, 0.56f),
      new(new Vector3(14f, 14f, -22f), 15f, 170f, 0.24f, 0.50f),
      new(new Vector3(26f, 12f, -30f), 13f, 180f, 0.46f, 0.58f),
   ];

   private static readonly MistPlumeSpec[] s_heroMistPlumes =
   [
      new(new Vector3(-66f, 8.2f, -18f), 68f, "crimson", 0.0f),
      new(new Vector3(-58f, 6.2f, -4f), 62f, "fog", 2.15f),
      new(new Vector3(0f, 7.6f, -2f), 66f, "bright", 4.11f),
      new(new Vector3(4f, 6.4f, 14f), 60f, "fog", 6.28f),
      new(new Vector3(64f, 8.0f, -16f), 66f, "secondary", 8.22f),
      new(new Vector3(54f, 6.0f, -2f), 60f, "fog", 9.65f),
      new(new Vector3(16f, 8.8f, -72f), 72f, "fog", 10.96f),
      new(new Vector3(-34f, 6.6f, 10f), 64f, "fog", 13.47f),
      new(new Vector3(34f, 6.8f, 12f), 64f, "fog", 16.83f),
      new(new Vector3(-22f, 7.2f, -34f), 68f, "fog", 18.41f),
   ];

   private static readonly TowerSectionSpec[] s_workstationSections =
   [
      new(0f, 0f, 16.0f, 16.0f, 16.0f, 16.0f, 14.0f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 14.0f, 16.6f, 16.6f, 16.6f, 16.6f, 0.8f, PartTypeStructuralTrim, RoofTypeStructural),
      new(0f, 14.8f, 12.8f, 12.8f, 12.8f, 12.8f, 31.2f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 46.0f, 12.0f, 12.0f, 12.0f, 12.0f, 2.4f, PartTypeMechanicalCore, RoofTypeStructural),
      new(0f, 48.4f, 12.6f, 12.6f, 12.6f, 12.6f, 0.7f, PartTypeStructuralTrim, RoofTypeStructural),
      new(0f, 49.1f, 10.2f, 10.2f, 10.2f, 10.2f, 17.4f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 66.5f, 9.4f, 9.4f, 9.4f, 9.4f, 2.0f, PartTypeMechanicalCore, RoofTypeStructural),
      new(0f, 68.5f, 8.0f, 8.0f, 8.0f, 8.0f, 9.5f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 78.0f, 5.8f, 5.8f, 5.8f, 5.8f, 4.5f, PartTypeStructuralTrim, RoofTypeStructural),
   ];

   private static readonly PilasterTierSpec[] s_workstationPilasters =
   [
      new(8.0f, 8.0f, 0f, 14.0f, 1.15f),
      new(6.4f, 6.4f, 14.8f, 31.2f, 0.98f),
      new(5.1f, 5.1f, 49.1f, 17.4f, 0.78f),
   ];

   private static readonly SpireMastSpec[] s_workstationSpires =
   [
      new(-1.6f, 0.5f, 0.22f, 13.5f),
      new(1.7f, -0.5f, 0.18f, 10.2f),
   ];

   private static readonly TowerSectionSpec[] s_computeMonolithSections =
   [
      new(0f, 0f, 16.0f, 16.0f, 13.6f, 13.6f, 18.0f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 18.0f, 14.0f, 14.0f, 14.0f, 14.0f, 1.2f, PartTypeStructuralTrim, RoofTypeStructural),
      new(0f, 19.2f, 13.4f, 13.4f, 11.4f, 11.4f, 33.3f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 52.5f, 11.0f, 11.0f, 11.0f, 11.0f, 2.2f, PartTypeMechanicalCore, RoofTypeStructural),
      new(0f, 54.7f, 12.0f, 12.0f, 12.0f, 12.0f, 0.8f, PartTypeStructuralTrim, RoofTypeStructural),
      new(0f, 55.5f, 11.2f, 11.2f, 11.2f, 11.2f, 8.0f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 63.5f, 8.6f, 8.6f, 8.6f, 8.6f, 4.5f, PartTypeStructuralTrim, RoofTypeStructural),
   ];

   private static readonly PilasterTierSpec[] s_computeMonolithPilasters =
   [
      new(5.6f, 5.6f, 55.5f, 8.0f, 0.78f),
   ];

   private static readonly SpireMastSpec[] s_computeMonolithSpires =
   [
      new(-1.8f, 0.7f, 0.22f, 13.5f),
      new(2.0f, -0.9f, 0.18f, 9.6f),
   ];

   private static readonly TowerSectionSpec[] s_crystallineSpireSections =
   [
      new(0f, 0f, 14.8f, 14.8f, 12.0f, 12.0f, 22.0f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 22.0f, 12.4f, 12.4f, 12.4f, 12.4f, 0.8f, PartTypeStructuralTrim, RoofTypeStructural),
      new(0f, 22.8f, 11.6f, 11.6f, 11.6f, 11.6f, 28.7f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 51.5f, 10.6f, 10.6f, 10.6f, 10.6f, 1.9f, PartTypeMechanicalCore, RoofTypeStructural),
      new(0f, 53.4f, 9.4f, 9.4f, 9.4f, 9.4f, 8.1f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 61.5f, 6.4f, 6.4f, 6.4f, 6.4f, 3.0f, PartTypeStructuralTrim, RoofTypeStructural),
   ];

   private static readonly PilasterTierSpec[] s_crystallineSpirePilasters =
   [
      new(5.8f, 5.8f, 22.8f, 28.7f, 0.88f),
   ];

   private static readonly SpireMastSpec[] s_crystallineSpireSpires =
   [
      new(0f, 0f, 0.22f, 13.5f),
   ];

   private static readonly TowerSectionSpec[] s_gatewayFortressSections =
   [
      new(0f, 0f, 16.4f, 12.2f, 16.4f, 12.2f, 16.0f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 16.0f, 16.8f, 12.6f, 16.8f, 12.6f, 0.7f, PartTypeStructuralTrim, RoofTypeStructural),
      new(-5.0f, 16.7f, 5.4f, 9.8f, 5.4f, 9.8f, 41.3f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 16.7f, 4.4f, 8.2f, 4.4f, 8.2f, 41.3f, PartTypeGlassFacade, RoofTypeStructural),
      new(5.0f, 16.7f, 5.4f, 9.8f, 5.4f, 9.8f, 41.3f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 58.0f, 12.8f, 8.4f, 12.8f, 8.4f, 4.2f, PartTypeStructuralTrim, RoofTypeStructural),
   ];

   private static readonly SpireMastSpec[] s_gatewayFortressSpires =
   [
      new(-1.3f, 0f, 0.22f, 12.8f),
      new(1.7f, 0f, 0.18f, 9.0f),
   ];

   private static readonly TowerSectionSpec[] s_outerRimSections =
   [
      new(0f, 0f, 14.4f, 14.4f, 11.4f, 11.4f, 26.0f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 26.0f, 11.8f, 11.8f, 11.8f, 11.8f, 0.7f, PartTypeStructuralTrim, RoofTypeStructural),
      new(0f, 26.7f, 10.6f, 10.6f, 10.6f, 10.6f, 28.6f, PartTypeGlassFacade, RoofTypeStructural),
      new(0f, 55.3f, 7.4f, 7.4f, 7.4f, 7.4f, 8.7f, PartTypeStructuralTrim, RoofTypeStructural),
   ];

   private static readonly SpireMastSpec[] s_outerRimSpires =
   [
      new(0f, 0f, 0.20f, 11.0f),
   ];

   private static readonly (float BaseY, float Radius)[] s_latticeLevels =
   [
      (2.5f, 5.5f),
      (12.5f, 4.3f),
      (23.0f, 3.2f),
      (33.5f, 2.4f),
      (44.0f, 1.75f),
      (53.0f, 1.3f),
      (60.0f, 0.95f),
      (64.0f, 0.65f),
   ];

   /// <summary>
   /// Gets the mean ocean water elevation in world units so all tower bases sit submerged below deep wave troughs.
   /// </summary>
   public static float OceanWaterLevelY => WaterLevelBaseY;

   /// <summary>
   /// Computes the aggregate fleet compute load in [0, 1] across ALL unique online machines in the full telemetry snapshot
   /// (local host plus every remote peer, independent of visible tower slot caps) to drive global ocean sea state.
   /// </summary>
   /// <param name="snapshot">Full fleet telemetry snapshot, or <see langword="null"/> when disconnected.</param>
   /// <param name="spikeAmp">Active manual bottleneck spike amplitude in [0, 1].</param>
   /// <returns>Normalized aggregate sea-roughness target in [0, 1].</returns>
   public static float ComputeAggregateFleetLoad(VigiliaSnapshot? snapshot, float spikeAmp)
   {
      if(snapshot is null)
      {
         return spikeAmp > SpikeTriggerThreshold ? SpikeMinFleetSeaLoad : IdleFleetSeaLoad;
      }

      var seenIds = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
      float sum = 0f;
      float peak = 0f;
      int activeCount = 0;

      AccumulateNodeSeaLoad(snapshot.LocalNode, seenIds, ref sum, ref peak, ref activeCount);
      IReadOnlyList<NodeTelemetry> peers = snapshot.Peers;
      for(int i = 0; i < peers.Count; i++)
      {
         AccumulateNodeSeaLoad(peers[i], seenIds, ref sum, ref peak, ref activeCount);
      }

      float raw = activeCount > 0
         ? Math.Clamp(((sum / activeCount) * FleetAvgLoadWeight) + (peak * FleetPeakLoadWeight), 0f, 1f)
         : IdleFleetSeaLoad;
      return spikeAmp > SpikeTriggerThreshold ? MathF.Max(raw, SpikeMinFleetSeaLoad) : raw;
   }

   /// <summary>
   /// Accumulates one unique online machine's peak compute load into the fleet sea-state average and peak accumulators.
   /// </summary>
   private static void AccumulateNodeSeaLoad(
      NodeTelemetry? node,
      HashSet<string> seenIds,
      ref float sum,
      ref float peak,
      ref int activeCount)
   {
      if(node is null
         || string.Equals(node.Status, "offline", StringComparison.OrdinalIgnoreCase)
         || string.Equals(node.Status, "t3_linked_no_telemetry", StringComparison.OrdinalIgnoreCase))
      {
         return;
      }

      string key = string.IsNullOrWhiteSpace(node.Id) ? node.Label : node.Id;
      if(!string.IsNullOrWhiteSpace(key) && !seenIds.Add(key))
      {
         return;
      }

      float cpu = Math.Clamp(node.CpuPercent, 0f, MaxPercent);
      float gpu = node.GpuPercent is float g ? Math.Clamp(g, 0f, MaxPercent) : cpu;
      float load = MathF.Max(cpu, gpu) / MaxPercent;
      sum += load;
      peak = MathF.Max(peak, load);
      activeCount++;
   }

   /// <summary>
   /// Computes the aggregate fleet compute load in [0, 1] across all online, non-standby bound machines to drive ocean sea state.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <param name="spikeAmp">Active manual bottleneck spike amplitude in [0, 1].</param>
   /// <returns>Normalized aggregate sea-roughness target in [0, 1].</returns>
   public static float ComputeAggregateFleetLoad(IReadOnlyList<MetropolisHeroBinding> bindings, float spikeAmp)
   {
      float sum = 0f;
      float peak = 0f;
      int activeCount = 0;

      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         if(b.IsSatellite || b.IsOffline || b.IsStandby || string.Equals(b.Tone, "standby", StringComparison.Ordinal))
         {
            continue;
         }

         float load = Math.Clamp(b.LoadFactor, 0f, 1f);
         sum += load;
         peak = MathF.Max(peak, load);
         activeCount++;
      }

      float raw = activeCount > 0
         ? Math.Clamp(((sum / activeCount) * FleetAvgLoadWeight) + (peak * FleetPeakLoadWeight), 0f, 1f)
         : IdleFleetSeaLoad;
      return spikeAmp > SpikeTriggerThreshold ? MathF.Max(raw, SpikeMinFleetSeaLoad) : raw;
   }

   /// <summary>
   /// Packs exact world-space base footprint primitives for every bound tower, pavilion, and attached hardware wing
   /// so the ocean shader computes authentic directional wave impact and crashing surf around the true silhouette.
   /// Boxes use <c>(cx, cz, halfW, halfD)</c> with <c>halfD &gt; 0</c>; circular HDD silos use <c>(cx, cz, radius, -1)</c>.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <param name="destination">Output span receiving packed footprint vectors.</param>
   /// <returns>The number of populated footprint primitives written into <paramref name="destination"/>.</returns>
   public static int PackBuildingFootprints(IReadOnlyList<MetropolisHeroBinding> bindings, Span<Vector4> destination)
   {
      destination.Clear();
      int cursor = 0;
      for(int i = 0; i < bindings.Count && cursor < destination.Length; i++)
      {
         PackEntityFootprints(bindings[i], destination, ref cursor);
      }

      return cursor;
   }

   /// <summary>
   /// Appends exact core and hardware-wing ocean footprint primitives for a single bound Metropolis entity.
   /// </summary>
   private static void PackEntityFootprints(MetropolisHeroBinding b, Span<Vector4> destination, ref int cursor)
   {
      MetropolisHeroSlot slot = b.Slot;
      if(b.IsSatellite)
      {
         if(b.LifecycleElevation <= 0.02f)
         {
            return;
         }

         float emergeFrac = Math.Clamp(b.LifecycleElevation / 0.28f, 0f, 1f);
         float smoothEmerge = emergeFrac * emergeFrac * (3f - (2f * emergeFrac));
         float extent = (SatelliteFootprintHalf * smoothEmerge) + (0.85f * b.SurgeWake);
         TryWriteFootprint(destination, ref cursor, new Vector4(slot.Position.X, slot.Position.Z, extent, extent));
         return;
      }

      float ws = Math.Clamp(slot.Radius / ReferenceTowerRadius, MinWidthScale, MaxWidthScale);
      (float baseHalfW, float baseHalfD) = ResolveTowerFootprintHalfExtents(slot.SlotIndex, b.IsOffline, ws);
      TryWriteFootprint(destination, ref cursor, new Vector4(slot.Position.X, slot.Position.Z, baseHalfW, baseHalfD));

      if(b.IsOffline || b.IsStandby || string.Equals(b.Tone, "standby", StringComparison.Ordinal))
      {
         return;
      }

      if(HasMemoryWing(b))
      {
         MemoryWingGeom mem = ComputeMemoryWingGeometry(slot, baseHalfW, b.RamTotalGb, ws);
         TryWriteFootprint(destination, ref cursor, new Vector4(mem.CenterX, mem.CenterZ, mem.Width * HalfFactor, mem.Depth * HalfFactor));
      }

      if(b.SsdTotalGb > 0f)
      {
         SsdVaultGeom ssd = ComputeSsdVaultGeometry(slot, baseHalfW, b.SsdTotalGb, ws);
         float spanHalfD = ssd.ZOffset + (ssd.PodDepth * HalfFactor);
         TryWriteFootprint(destination, ref cursor, new Vector4(ssd.CenterX, slot.Position.Z, ssd.PodWidth * HalfFactor, spanHalfD));
      }

      if(b.HddTotalGb > 0f)
      {
         HddSiloGeom hdd = ComputeHddSiloGeometry(slot, baseHalfD, b.HddTotalGb, ws);
         if(hdd.IsTwin)
         {
            TryWriteFootprint(destination, ref cursor, new Vector4(slot.Position.X - hdd.TwinOffsetX, hdd.CenterZ, hdd.Radius, CircleFootprintSentinel));
            TryWriteFootprint(destination, ref cursor, new Vector4(slot.Position.X + hdd.TwinOffsetX, hdd.CenterZ, hdd.Radius * HddSiloTwinSecondScale, CircleFootprintSentinel));
         }
         else
         {
            TryWriteFootprint(destination, ref cursor, new Vector4(slot.Position.X, hdd.CenterZ, hdd.Radius, CircleFootprintSentinel));
         }
      }
   }

   /// <summary>
   /// Writes a single footprint primitive into <paramref name="destination"/> if capacity remains.
   /// </summary>
   private static void TryWriteFootprint(Span<Vector4> destination, ref int cursor, Vector4 footprint)
   {
      if(cursor < destination.Length)
      {
         destination[cursor++] = footprint;
      }
   }

   /// <summary>
   /// Resolves the waterline horizontal half-extents for a fleet citadel slot scaled by <paramref name="widthScale"/>.
   /// </summary>
   private static (float HalfWidth, float HalfDepth) ResolveTowerFootprintHalfExtents(int slotIndex, bool isOffline, float widthScale)
   {
      if(isOffline)
      {
         return (LatticeFootprintHalf * widthScale, LatticeFootprintHalf * widthScale);
      }

      return slotIndex switch
      {
         SlotIndexWorkstation => (WorkstationFootprintHalf * widthScale, WorkstationFootprintHalf * widthScale),
         SlotIndexComputeMonolith => (MonolithFootprintHalf * widthScale, MonolithFootprintHalf * widthScale),
         SlotIndexCrystallineSpire => (SpireFootprintHalf * widthScale, SpireFootprintHalf * widthScale),
         SlotIndexGatewayFortress => (GatewayFootprintHalfW * widthScale, GatewayFootprintHalfD * widthScale),
         _ => (OuterRimFootprintHalf * widthScale, OuterRimFootprintHalf * widthScale),
      };
   }

   /// <summary>
   /// Gets the ordered anchor slot templates reserved for fleet host towers.
   /// </summary>
   public static IReadOnlyList<MetropolisHeroSlot> HeroSlots => s_fleetSlots;

   /// <summary>
   /// Gets the 7 fixed world-space water parcel anchor positions reserved for satellite workload and service pavilions.
   /// </summary>
   public static IReadOnlyList<Vector3> SatelliteAnchors => s_satelliteAnchors;

   /// <summary>
   /// Builds the static baseline Metropolis scene containing hero slot definitions, god rays, and mist plumes.
   /// </summary>
   /// <returns>A static <see cref="MetropolisSceneData"/> container.</returns>
   public static MetropolisSceneData BuildScene()
   {
      var emptyMesh = new MetropolisMeshData(ReadOnlyMemory<MetropolisVertex>.Empty, ReadOnlyMemory<uint>.Empty);
      var emptyHighways = new HighwayMeshData(emptyMesh, ReadOnlyMemory<HighwayRibbonVertex>.Empty, ReadOnlyMemory<uint>.Empty);
      IReadOnlyList<MistPlumeSpec> mistPlumes = BuildMistPlumes();

      // Zero visual-filler background buildings and zero fake highways: every 3D entity comes from live VigiliaSnapshot.
      return new MetropolisSceneData(
         emptyMesh,
         emptyHighways,
         s_fleetSlots,
         [],
         [],
         s_godRays,
         mistPlumes,
         BackgroundBuildingCount: 0);
   }

   /// <summary>
   /// Maps a live telemetry snapshot into concrete Metropolis building bindings for local host, peers, and active workloads.
   /// </summary>
   /// <param name="snapshot">Latest telemetry snapshot, or <see langword="null"/> when disconnected.</param>
   /// <param name="redacted">Whether host and workload display names should be redacted.</param>
   /// <param name="forceBottleneckSpike">Whether to force a visual bottleneck spike on the first peer for previewing.</param>
   /// <param name="lifecycleManager">Optional organic satellite lifecycle manager supplying active and decaying water parcels.</param>
   /// <returns>The ordered list of hero and satellite entity bindings.</returns>
   public static IReadOnlyList<MetropolisHeroBinding> BindHeroNodes(
      VigiliaSnapshot? snapshot,
      bool redacted,
      bool forceBottleneckSpike,
      SatelliteLifecycleManager? lifecycleManager = null)
   {
      var bindings = new List<MetropolisHeroBinding>(InitialBindingCapacity);

      // 1. Real local host machine (always slot 0)
      NodeTelemetry? localNode = snapshot?.LocalNode;
      bindings.Add(BindLocalSlot(s_fleetSlots[SlotIndexWorkstation], localNode, redacted));

      // 2. Strictly real connected peers from snapshot.Peers (zero phantom/placeholder towers)
      IReadOnlyList<NodeTelemetry> peers = snapshot?.Peers ?? [];
      int maxPeers = Math.Min(peers.Count, s_fleetSlots.Length - 1);
      for(int i = 0; i < maxPeers; i++)
      {
         MetropolisHeroSlot slot = s_fleetSlots[i + 1];
         bindings.Add(BindPeerSlot(slot, peers[i], redacted, forceBottleneckSpike && i == 0));
      }

      // 3. Real active & organically decaying T3 Code workstreams / connected services
      if(lifecycleManager is not null)
      {
         lifecycleManager.AppendParcelBindings(bindings, redacted);
      }
      else if(snapshot is not null)
      {
         AppendRealSatelliteEntities(bindings, snapshot, redacted);
      }

      return bindings;
   }

   /// <summary>
   /// Computes a deterministic structural topology fingerprint used to detect when 3D world geometry must be rebuilt.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <returns>A compact topology signature string.</returns>
   public static string ComputeTopologyKey(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      var sb = new StringBuilder(bindings.Count * TopologyKeyCharsPerBinding);
      for(int i = 0; i < bindings.Count; i++)
      {
         MetropolisHeroBinding b = bindings[i];
         bool isActive = !b.IsOffline && !b.IsStandby && !string.Equals(b.Tone, "standby", StringComparison.Ordinal);
         int netTiers = isActive && HasNetworkArray(b) ? ComputeNetworkArrayTiers(b.NetLinkGbps) : 0;
         int ramBlades = isActive && HasMemoryWing(b) ? ComputeMemoryBladeCount(b.RamTotalGb) : 0;
         int hasSsd = isActive && b.SsdTotalGb > 0f ? 1 : 0;
         int hddSilos = isActive && b.HddTotalGb > 0f ? (b.HddTotalGb >= HddSiloTwinThresholdGb ? 2 : 1) : 0;
         sb.Append(b.Slot.SlotIndex)
            .Append(':')
            .Append(b.EntityKind)
            .Append(':')
            .Append(b.IsOffline ? '0' : (b.IsStandby || string.Equals(b.Tone, "standby", StringComparison.Ordinal) ? 'S' : '1'))
            .Append(':')
            .Append((int)MathF.Round(b.Slot.Height * TenthsRoundingScale))
            .Append(':')
            .Append((int)MathF.Round(b.Slot.Radius * TenthsRoundingScale))
            .Append(':')
            .Append(b.IsSatellite ? 0 : b.ActiveAgents)
            .Append(':')
            .Append(netTiers)
            .Append(':')
            .Append(ramBlades)
            .Append(':')
            .Append((int)MathF.Round(b.RamTotalGb / SpecQuantizeRamStepGb))
            .Append(':')
            .Append((int)MathF.Round(b.NetLinkGbps * SpecQuantizeNetScale))
            .Append(':')
            .Append(hasSsd)
            .Append(':')
            .Append((int)MathF.Round(b.SsdTotalGb / SpecQuantizeStorageStepGb))
            .Append(':')
            .Append(hddSilos)
            .Append(':')
            .Append((int)MathF.Round(b.HddTotalGb / SpecQuantizeStorageStepGb))
            .Append(';');
      }

      return sb.ToString();
   }

   /// <summary>
   /// Computes logarithmic tower height and footprint scale factors from a host's RAM, CPU core count, and GPU VRAM.
   /// </summary>
   /// <param name="node">Host telemetry record containing hardware specifications.</param>
   /// <returns>Clamped <c>(HeightScale, FootprintScale)</c> multipliers.</returns>
   public static (float HeightScale, float FootprintScale) ComputeHardwareScale(NodeTelemetry? node)
   {
      if(node is null)
      {
         return (UnknownSpecHeightScale, UnknownSpecFootprintScale);
      }

      bool hasSpecs = node.RamTotalGb > MinValidRamGb || node.CpuCores is > 0 || node.GpuVramGb is > MinValidGpuVramGb;
      if(!hasSpecs)
      {
         return (UnknownSpecHeightScale, UnknownSpecFootprintScale);
      }

      float ramGb = Math.Clamp(node.RamTotalGb > MinValidRamGb ? node.RamTotalGb : DefaultRamGb, MinRamGb, MaxRamGb);
      float ramNorm = (MathF.Log2(ramGb) - MathF.Log2(BaselineRamGb)) / RamLogDivisor;

      float cpuNorm = node.CpuCores is int cores && cores > 0
         ? (MathF.Log2(Math.Clamp(cores, MinCpuCores, MaxCpuCores)) - MathF.Log2(BaselineCpuCores)) / CpuLogDivisor
         : ramNorm * CpuFallbackRamWeight;

      float gpuNorm = node.GpuVramGb is float vram && vram > MinValidGpuVramGb
         ? ((MathF.Log2(Math.Clamp(vram, MinGpuVramGb, MaxGpuVramGb)) - MathF.Log2(BaselineGpuVramGb)) / GpuLogDivisor) + GpuVramPresentBonus
         : (node.GpuPercent.HasValue ? GpuTelemetryOnlyBonus : GpuAbsentPenalty);

      float capacityScore = (ramNorm * CapacityRamWeight) + (cpuNorm * CapacityCpuWeight) + (gpuNorm * CapacityGpuWeight);
      float heightScale = Math.Clamp(1.0f + (capacityScore * HeightScaleSlope), MinHeightScale, MaxHeightScale);
      float footprintScale = Math.Clamp(
         1.0f + (ramNorm * FootprintRamWeight) + (cpuNorm * FootprintCpuWeight) + (gpuNorm * FootprintGpuWeight),
         MinFootprintScale,
         MaxFootprintScale);
      return (heightScale, footprintScale);
   }

   /// <summary>
   /// Encodes the offline state of up to 31 bound entities into a compact integer bitmask.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <returns>Bitmask where bit <c>i</c> is set when binding <c>i</c> is offline.</returns>
   public static int ComputeOfflineMask(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      int mask = 0;
      for(int i = 0; i < bindings.Count && i < MaxOfflineMaskBits; i++)
      {
         if(bindings[i].IsOffline)
         {
            mask |= 1 << i;
         }
      }

      return mask;
   }

   /// <summary>
   /// Generates the combined architectural triangle mesh for all bound host towers and workload pavilions.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <returns>An indexed <see cref="MetropolisMeshData"/> buffer.</returns>
   public static MetropolisMeshData BuildHeroTowersMesh(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      var mb = new MeshAccumulator();
      for(int i = 0; i < bindings.Count; i++)
      {
         AddEntityBuilding(mb, bindings[i], i);
      }

      return mb.ToMeshData();
   }

   /// <summary>
   /// Builds all dynamic world geometry, optical connection ribbons, and telemetry packet seeds for the current topology.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <returns>A complete <see cref="MetropolisDynamicWorld"/> bundle.</returns>
   public static MetropolisDynamicWorld BuildDynamicWorld(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      string key = ComputeTopologyKey(bindings);
      MetropolisMeshData buildingsMesh = BuildHeroTowersMesh(bindings);
      IReadOnlyList<MetropolisRoute> routes = BuildRealConnectionRoutes(bindings);
      HighwayMeshData connectionsMesh = BuildTransparentConnectionMeshes(routes);
      IReadOnlyList<PacketSeed> packets = BuildPacketFleet(routes);
      return new MetropolisDynamicWorld(key, buildingsMesh, connectionsMesh, routes, packets);
   }

   /// <summary>
   /// Updates per-frame GPU instance data for all active telemetry packets traversing Metropolis connection routes.
   /// </summary>
   /// <param name="destination">Output span receiving updated per-packet instance payloads.</param>
   /// <param name="fleet">Deterministic packet seed list.</param>
   /// <param name="routes">Pre-sampled connection routes.</param>
   /// <param name="heroBindings">Current hero and satellite bindings used to evaluate congestion.</param>
   /// <param name="elapsedSeconds">Elapsed animation time in seconds.</param>
   /// <param name="colors">Active linear Metropolis theme palette.</param>
   /// <param name="spikeAmp">Current bottleneck spike intensity in [0, 1].</param>
   /// <param name="nightFactor">Current night-watch dimming factor in [0, 1].</param>
   public static void UpdatePacketInstances(
      Span<PacketInstanceData> destination,
      IReadOnlyList<PacketSeed> fleet,
      IReadOnlyList<MetropolisRoute> routes,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float elapsedSeconds,
      MetropolisThemeColors colors,
      float spikeAmp,
      float nightFactor)
   {
      if(fleet.Count == 0 || routes.Count == 0)
      {
         return;
      }

      float speedMul = (PacketBaseSpeedMul + (spikeAmp * PacketSpikeSpeedBoost)) * (1.0f - (nightFactor * PacketNightSpeedDampening));
      int count = Math.Min(destination.Length, fleet.Count);

      for(int i = 0; i < count; i++)
      {
         destination[i] = BuildPacketInstance(fleet[i], routes, heroBindings, elapsedSeconds, colors, spikeAmp, nightFactor, speedMul);
      }
   }

   /// <summary>
   /// Constructs a world transform matrix for a tilted horizontal orbital ring centered at the specified coordinates.
   /// </summary>
   /// <param name="cx">Center X coordinate in world units.</param>
   /// <param name="cy">Center Y coordinate in world units.</param>
   /// <param name="cz">Center Z coordinate in world units.</param>
   /// <param name="radius">Ring radius in world units.</param>
   /// <param name="tiltX">Tilt angle around the X axis in radians.</param>
   /// <param name="tiltZ">Tilt angle around the Z axis in radians.</param>
   /// <returns>The ring's world transform matrix.</returns>
   public static Matrix4x4 CreateHorizontalRingMatrix(float cx, float cy, float cz, float radius, float tiltX, float tiltZ)
   {
      float cosX = MathF.Cos(tiltX);
      float sinX = MathF.Sin(tiltX);
      float cosZ = MathF.Cos(tiltZ);
      float sinZ = MathF.Sin(tiltZ);

      Vector3 axisX = new Vector3(cosZ, sinZ, 0f) * radius;
      Vector3 axisY = new Vector3(-sinZ * sinX, cosZ * sinX, cosX) * radius;
      var axisZ = new Vector3(sinZ * cosX, -cosZ * cosX, sinX);

      return new Matrix4x4(
         axisX.X, axisX.Y, axisX.Z, 0f,
         axisY.X, axisY.Y, axisY.Z, 0f,
         axisZ.X, axisZ.Y, axisZ.Z, 0f,
         cx, cy, cz, 1f);
   }

   /// <summary>
   /// Constructs a camera-facing spherical billboard world transform matrix.
   /// </summary>
   /// <param name="pos">Billboard center position in world space.</param>
   /// <param name="camPos">Current camera world position.</param>
   /// <param name="width">Billboard half-width scale in world units.</param>
   /// <param name="height">Billboard half-height scale in world units.</param>
   /// <returns>The billboard's world transform matrix.</returns>
   public static Matrix4x4 CreateBillboardMatrix(Vector3 pos, Vector3 camPos, float width, float height)
   {
      Vector3 toCam = NormalizeSafe(camPos - pos, Vector3.UnitZ);
      Vector3 right = NormalizeSafe(Vector3.Cross(Vector3.UnitY, toCam), Vector3.UnitX);
      var up = Vector3.Cross(toCam, right);

      Vector3 rx = right * width;
      Vector3 uy = up * height;

      return new Matrix4x4(
         rx.X, rx.Y, rx.Z, 0f,
         uy.X, uy.Y, uy.Z, 0f,
         toCam.X, toCam.Y, toCam.Z, 0f,
         pos.X, pos.Y, pos.Z, 1f);
   }

   /// <summary>
   /// Constructs an axially aligned volumetric god-ray billboard matrix rotated around its shaft axis toward the camera.
   /// </summary>
   /// <param name="ray">God-ray placement and dimension specification.</param>
   /// <param name="camPos">Current camera world position.</param>
   /// <returns>The god-ray quad's world transform matrix.</returns>
   public static Matrix4x4 CreateGodRayMatrix(GodRaySpec ray, Vector3 camPos)
   {
      Vector3 axis = NormalizeSafe(new Vector3(ray.LeanX, 1.0f, GodRayForwardLeanZ), Vector3.UnitY);
      Vector3 toCam = NormalizeSafe(camPos - ray.BasePosition, Vector3.UnitZ);
      Vector3 right = NormalizeSafe(Vector3.Cross(axis, toCam), Vector3.UnitX);
      Vector3 fwd = NormalizeSafe(Vector3.Cross(right, axis), Vector3.UnitZ);
      Vector3 center = ray.BasePosition + (axis * (ray.Height * HalfFactor));

      Vector3 rx = right * ray.Width;
      Vector3 ay = axis * (ray.Height * HalfFactor);

      return new Matrix4x4(
         rx.X, rx.Y, rx.Z, 0f,
         ay.X, ay.Y, ay.Z, 0f,
         fwd.X, fwd.Y, fwd.Z, 0f,
         center.X, center.Y, center.Z, 1f);
   }

   /// <summary>
   /// Scales a base hero slot's height, spire height, and footprint radius according to hardware capacity.
   /// </summary>
   /// <param name="baseSlot">Base anchor slot template.</param>
   /// <param name="node">Telemetry record supplying hardware specs.</param>
   /// <returns>A hardware-scaled <see cref="MetropolisHeroSlot"/>.</returns>
   private static MetropolisHeroSlot ScaleSlotForHardware(MetropolisHeroSlot baseSlot, NodeTelemetry? node)
   {
      (float heightScale, float footprintScale) = ComputeHardwareScale(node);
      float scaledHeight = MathF.Round(ReferenceTowerHeight * heightScale * TenthsRoundingScale) / TenthsRoundingScale;
      float scaledRadius = MathF.Round(ReferenceTowerRadius * footprintScale * TenthsRoundingScale) / TenthsRoundingScale;
      float spireDelta = MathF.Max(MinSpireDelta, ReferenceSpireDelta * heightScale);
      return baseSlot with
      {
         Height = scaledHeight,
         SpireTop = scaledHeight + spireDelta,
         Radius = scaledRadius,
      };
   }

   /// <summary>
   /// Binds the local host telemetry record to slot 0, or produces a standby binding when unavailable.
   /// </summary>
   /// <param name="baseSlot">Slot 0 anchor template.</param>
   /// <param name="node">Local host telemetry, or <see langword="null"/> if absent.</param>
   /// <param name="redacted">Whether to redact the host display name.</param>
   /// <returns>The local host <see cref="MetropolisHeroBinding"/>.</returns>
   private static MetropolisHeroBinding BindLocalSlot(MetropolisHeroSlot baseSlot, NodeTelemetry? node, bool redacted)
   {
      MetropolisHeroSlot slot = ScaleSlotForHardware(baseSlot, node);
      if(node is null)
      {
         return new MetropolisHeroBinding(slot, redacted ? slot.RedactedName : "LOCAL HOST", "STANDBY", "standby", 0f, false, false, 0, "local", IsStandby: true);
      }

      string rawName = string.IsNullOrWhiteSpace(node.Label) ? slot.RedactedName : node.Label.ToUpperInvariant();
      string displayName = redacted ? slot.RedactedName : rawName;
      float cpu = Math.Clamp(node.CpuPercent, 0f, MaxPercent);
      float? gpu = node.GpuPercent is float g ? Math.Clamp(g, 0f, MaxPercent) : null;
      bool isBottlenecked = cpu >= BottleneckThresholdPercent || (gpu ?? 0f) >= BottleneckThresholdPercent;
      float loadFactor = MathF.Max(cpu, gpu ?? cpu) / MaxPercent;
      string metricsLine = FormatNodeMetrics(cpu, gpu, node.ActiveAgents, isBottlenecked);
      string tone = isBottlenecked ? "crimson" : slot.DefaultTone;
      return CreateOnlineNodeBinding(slot, displayName, metricsLine, tone, loadFactor, isBottlenecked, node, cpu, gpu, entityKind: "local");
   }

   /// <summary>
   /// Binds a remote peer telemetry record to its assigned Metropolis hero slot.
   /// </summary>
   /// <param name="baseSlot">Peer anchor slot template.</param>
   /// <param name="node">Remote peer telemetry record.</param>
   /// <param name="redacted">Whether to redact the peer display name.</param>
   /// <param name="forceBottleneck">Whether to force bottlenecked utilization thresholds on this peer.</param>
   /// <returns>The remote peer <see cref="MetropolisHeroBinding"/>.</returns>
   private static MetropolisHeroBinding BindPeerSlot(
      MetropolisHeroSlot baseSlot,
      NodeTelemetry node,
      bool redacted,
      bool forceBottleneck)
   {
      MetropolisHeroSlot slot = ScaleSlotForHardware(baseSlot, node);
      string rawName = string.IsNullOrWhiteSpace(node.Label) ? slot.RedactedName : node.Label.ToUpperInvariant();
      string displayName = redacted ? slot.RedactedName : rawName;

      if(string.Equals(node.Status, "offline", StringComparison.OrdinalIgnoreCase))
      {
         return new MetropolisHeroBinding(slot, displayName, "OFFLINE", "offline", 0f, false, true, 0, "peer");
      }

      if(string.Equals(node.Status, "t3_linked_no_telemetry", StringComparison.OrdinalIgnoreCase))
      {
         return new MetropolisHeroBinding(slot, displayName, "NO TELEMETRY", "standby", 0f, false, false, 0, "peer", IsStandby: true);
      }

      float cpu = Math.Clamp(node.CpuPercent, 0f, MaxPercent);
      float? gpu = node.GpuPercent is float g ? Math.Clamp(g, 0f, MaxPercent) : null;
      if(forceBottleneck)
      {
         cpu = MathF.Max(cpu, ForcedBottleneckMinCpuPercent);
         gpu = MathF.Max(gpu ?? ForcedBottleneckDefaultGpuPercent, ForcedBottleneckMinGpuPercent);
      }

      bool isBottlenecked = cpu >= BottleneckThresholdPercent || (gpu ?? 0f) >= BottleneckThresholdPercent;
      float loadFactor = MathF.Max(cpu, gpu ?? cpu) / MaxPercent;
      string metricsLine = FormatNodeMetrics(cpu, gpu, node.ActiveAgents, isBottlenecked);
      string tone = isBottlenecked ? "crimson" : slot.DefaultTone;
      return CreateOnlineNodeBinding(slot, displayName, metricsLine, tone, loadFactor, isBottlenecked, node, cpu, gpu, entityKind: "peer");
   }

   /// <summary>
   /// Constructs an online host <see cref="MetropolisHeroBinding"/> populated with honest normalized CPU, GPU, memory, network, SSD, and HDD telemetry.
   /// </summary>
   private static MetropolisHeroBinding CreateOnlineNodeBinding(
      MetropolisHeroSlot slot,
      string displayName,
      string metricsLine,
      string tone,
      float loadFactor,
      bool isBottlenecked,
      NodeTelemetry node,
      float cpu,
      float? gpu,
      string entityKind)
   {
      float cpuLoad = Math.Clamp(cpu / MaxPercent, 0f, 1f);
      bool hasGpu = gpu.HasValue;
      float gpuLoad = Math.Clamp((gpu ?? cpu) / MaxPercent, 0f, 1f);
      float ramLoad = Math.Clamp(node.RamPercent / MaxPercent, 0f, 1f);
      float ramTotalGb = MathF.Max(0f, node.RamTotalGb);
      float ramActivity = Math.Clamp(MathF.Log2(1f + MathF.Max(0f, node.RamActivityMbps ?? 0f)) / RamActivityLogDivisor, 0f, 1f);
      float netLinkGbps = MathF.Max(0f, node.NetLinkGbps ?? 0f);
      float netRxActivity = Math.Clamp(MathF.Log2(1f + MathF.Max(0f, node.NetRxMbps ?? 0f)) / NetActivityLogDivisor, 0f, 1f);
      float netTxActivity = Math.Clamp(MathF.Log2(1f + MathF.Max(0f, node.NetTxMbps ?? 0f)) / NetActivityLogDivisor, 0f, 1f);
      float netActivity = MathF.Max(netRxActivity, netTxActivity);
      float ssdTotalGb = MathF.Max(0f, node.SsdTotalGb ?? 0f);
      float ssdUsedLoad = ssdTotalGb > 0f ? Math.Clamp((node.SsdUsedPercent ?? 0f) / MaxPercent, 0f, 1f) : 0f;
      float ssdActivity = ssdTotalGb > 0f ? Math.Clamp(MathF.Log2(1f + MathF.Max(0f, node.SsdIoMbps ?? 0f)) / SsdActivityLogDivisor, 0f, 1f) : 0f;
      float hddTotalGb = MathF.Max(0f, node.HddTotalGb ?? 0f);
      float hddUsedLoad = hddTotalGb > 0f ? Math.Clamp((node.HddUsedPercent ?? 0f) / MaxPercent, 0f, 1f) : 0f;
      float hddActivity = hddTotalGb > 0f ? Math.Clamp(MathF.Log2(1f + MathF.Max(0f, node.HddIoMbps ?? 0f)) / HddActivityLogDivisor, 0f, 1f) : 0f;

      return new MetropolisHeroBinding(
         slot,
         displayName,
         metricsLine,
         tone,
         loadFactor,
         isBottlenecked,
         IsOffline: false,
         node.ActiveAgents,
         entityKind,
         cpuLoad,
         gpuLoad,
         hasGpu,
         ramLoad,
         ramTotalGb,
         netLinkGbps,
         netActivity,
         ssdTotalGb,
         ssdUsedLoad,
         ssdActivity,
         hddTotalGb,
         hddUsedLoad,
         hddActivity,
         ramActivity,
         netRxActivity,
         netTxActivity,
         IsStandby: false);
   }

   /// <summary>
   /// Appends satellite pavilion bindings for active agent threads and connected local LLM digest services.
   /// </summary>
   /// <param name="bindings">Target binding list to append to.</param>
   /// <param name="snapshot">Live telemetry snapshot.</param>
   /// <param name="redacted">Whether satellite project labels should be redacted.</param>
   private static void AppendRealSatelliteEntities(
      List<MetropolisHeroBinding> bindings,
      VigiliaSnapshot snapshot,
      bool redacted)
   {
      int satIdx = 0;
      IReadOnlyList<ThreadSummary> threads = snapshot.Mission.ActiveThreads;
      int maxThreads = Math.Min(threads.Count, s_satelliteAnchors.Length - 1);

      for(int i = 0; i < maxThreads; i++)
      {
         ThreadSummary thread = threads[i];
         Vector3 pos = s_satelliteAnchors[satIdx];
         float subBoost = Math.Clamp(thread.ActiveSubagents, 0, MaxSubagentBoostCount) * SubagentHeightBoost;
         float height = SatelliteBaseHeight + subBoost + ((i % SatelliteHeightParity) * SatelliteParityHeightStep);
         int slotId = WorkloadSlotIdBase + satIdx;
         var slot = new MetropolisHeroSlot(
            slotId,
            RoleSatellite,
            pos,
            height,
            height + WorkloadSpireDelta,
            WorkloadSlotRadius,
            "accent",
            string.Format(CultureInfo.InvariantCulture, "WORK-{0:D2}", satIdx + 1));

         string proj = string.IsNullOrWhiteSpace(thread.Project) ? "TASK" : thread.Project.ToUpperInvariant();
         string label = redacted
            ? slot.RedactedName
            : (maxThreads > 1 ? string.Format(CultureInfo.InvariantCulture, "{0} #{1}", proj, i + 1) : proj);
         string status = string.Equals(thread.Status, "running", StringComparison.OrdinalIgnoreCase) ? "ACTIVE" : "QUEUED";
         string metrics = thread.ActiveSubagents > 0
            ? string.Format(CultureInfo.InvariantCulture, "{0} SUB · {1}", thread.ActiveSubagents, status)
            : status;

         bindings.Add(new MetropolisHeroBinding(slot, label, metrics, "accent", WorkloadDefaultLoadFactor, false, false, thread.ActiveSubagents, "workload"));
         satIdx++;
      }

      if(string.Equals(snapshot.Mission.HeadlineSource, "llm", StringComparison.OrdinalIgnoreCase)
         && satIdx < s_satelliteAnchors.Length)
      {
         Vector3 llmPos = s_satelliteAnchors[satIdx];
         var llmSlot = new MetropolisHeroSlot(LlmServiceSlotId, RoleSatellite, llmPos, LlmServiceHeight, LlmServiceSpireTop, LlmServiceRadius, "amber", "LLM-SVC");
         string llmLabel = redacted ? "SVC-LLM" : "LOCAL LLM";
         bindings.Add(new MetropolisHeroBinding(llmSlot, llmLabel, "DIGEST ENGINE", "amber", LlmServiceLoadFactor, false, false, 0, "service"));
      }
   }

   /// <summary>
   /// Formats a concise HUD callout metrics line summarizing CPU, GPU, bottleneck, and agent counts.
   /// </summary>
   /// <param name="cpu">Clamped CPU utilization percentage.</param>
   /// <param name="gpu">Optional clamped GPU utilization percentage.</param>
   /// <param name="activeAgents">Count of active agents running on the host.</param>
   /// <param name="isBottlenecked">Whether the host is currently bottlenecked.</param>
   /// <returns>The formatted metrics summary string.</returns>
   private static string FormatNodeMetrics(float cpu, float? gpu, int activeAgents, bool isBottlenecked)
   {
      int cpuInt = (int)MathF.Round(cpu);
      string core = gpu is float gpuVal
         ? string.Format(CultureInfo.InvariantCulture, "{0}% CPU · {1}% GPU", cpuInt, (int)MathF.Round(gpuVal))
         : string.Format(CultureInfo.InvariantCulture, "{0}% CPU", cpuInt);

      if(isBottlenecked)
      {
         return string.Concat(core, " · BOTTLENECK");
      }

      if(activeAgents > 0)
      {
         return string.Format(CultureInfo.InvariantCulture, "{0} · {1} AGT", core, activeAgents);
      }

      return core;
   }

   /// <summary>
   /// Dispatches mesh generation for a single bound host citadel, offline lattice tower, or satellite pavilion.
   /// </summary>
   /// <param name="mb">Target mesh accumulator.</param>
   /// <param name="binding">Entity binding to build.</param>
   /// <param name="entityOrder">Zero-based order index used to assign unique satellite building IDs.</param>
   private static void AddEntityBuilding(MeshAccumulator mb, MetropolisHeroBinding binding, int entityOrder)
   {
      MetropolisHeroSlot slot = binding.Slot;
      if(binding.IsSatellite)
      {
         int parcelIdx = binding.SatelliteParcelIndex >= 0
            ? binding.SatelliteParcelIndex
            : Math.Clamp(slot.SlotIndex >= WorkloadSlotIdBase ? slot.SlotIndex - WorkloadSlotIdBase : entityOrder, 0, SatelliteLifecycleManager.ParcelCount - 1);
         AddWorkloadPavilion(mb, slot, subagents: 2, SatelliteGpuBuildingIdBase + parcelIdx);
         return;
      }

      float ws = Math.Clamp(slot.Radius / ReferenceTowerRadius, MinWidthScale, MaxWidthScale);
      if(binding.IsOffline)
      {
         AddSteelLatticeTower(mb, slot.SlotIndex + 1, slot.RoleId, slot.Position.X, slot.Position.Z, slot.Height, ws);
         return;
      }

      AddActiveFleetCitadel(mb, binding, ws);
   }

   /// <summary>
   /// Selects and builds the distinct architectural citadel silhouette and hardware subsystem wings assigned to an online fleet slot.
   /// </summary>
   /// <param name="mb">Target mesh accumulator.</param>
   /// <param name="binding">Bound host telemetry and hardware specifications.</param>
   /// <param name="ws">Footprint width scale factor.</param>
   private static void AddActiveFleetCitadel(MeshAccumulator mb, MetropolisHeroBinding binding, float ws)
   {
      MetropolisHeroSlot slot = binding.Slot;
      float cx = slot.Position.X;
      float cz = slot.Position.Z;
      float id = slot.SlotIndex + 1;
      float role = slot.RoleId;
      float h0 = slot.Height;

      if(slot.SlotIndex == SlotIndexWorkstation)
      {
         AddWorkstationCitadel(mb, id, role, cx, cz, h0, ws);
      }
      else if(slot.SlotIndex == SlotIndexComputeMonolith)
      {
         AddComputeMonolith(mb, id, role, cx, cz, h0, ws);
      }
      else if(slot.SlotIndex == SlotIndexCrystallineSpire)
      {
         AddCrystallineSpire(mb, id, role, cx, cz, h0, ws);
      }
      else if(slot.SlotIndex == SlotIndexGatewayFortress)
      {
         AddGatewayFortress(mb, id, role, cx, cz, h0, ws);
      }
      else
      {
         AddOuterRimTower(mb, id, role, cx, cz, h0, ws);
      }

      if(!binding.IsStandby && !string.Equals(binding.Tone, "standby", StringComparison.Ordinal))
      {
         AddHardwareSubsystemWings(mb, binding, id, role, ws);
      }
   }

   /// <summary>
   /// Returns whether the host reports real network link capacity or live RX/TX traffic warranting a rooftop comms array.
   /// </summary>
   private static bool HasNetworkArray(MetropolisHeroBinding binding) =>
      binding.NetLinkGbps > 0f || binding.NetRxActivity > 0f || binding.NetTxActivity > 0f;

   /// <summary>
   /// Returns whether the host reports real installed RAM capacity warranting a +X Memory Bank Wing.
   /// </summary>
   private static bool HasMemoryWing(MetropolisHeroBinding binding) => binding.RamTotalGb > 0f;

   /// <summary>
   /// Computes the discrete tier count of the rooftop network comms array from link speed in Gbps.
   /// </summary>
   private static int ComputeNetworkArrayTiers(float netLinkGbps)
   {
      float linkNorm = Math.Clamp((MathF.Log2(MathF.Max(MinNetArrayLinkGbps, netLinkGbps)) - NetArrayLinkLogMin) / NetArrayLinkLogSpan, 0f, 1f);
      return (int)MathF.Round(NetArrayMinTiers + (linkNorm * NetArrayTierSpan));
   }

   /// <summary>
   /// Computes the discrete DIMM-blade fin count on the +X Memory Bank Wing from total RAM in GB.
   /// </summary>
   private static int ComputeMemoryBladeCount(float ramTotalGb)
   {
      float ramScale = Math.Clamp((MathF.Log2(MathF.Max(MemoryWingMinRamGb, ramTotalGb)) - MemoryWingMinRamLog) / MemoryWingRamLogSpan, 0f, 1f);
      return (int)MathF.Round(MemoryWingBladeCountBase + (ramScale * MemoryWingBladeCountSpan));
   }

   /// <summary>
   /// Computes shared world-space geometry parameters for the +X Memory Bank Wing used by both mesh building and ocean footprints.
   /// </summary>
   private static MemoryWingGeom ComputeMemoryWingGeometry(MetropolisHeroSlot slot, float baseHalfW, float ramTotalGb, float ws)
   {
      float ramScale = Math.Clamp((MathF.Log2(MathF.Max(MemoryWingMinRamGb, ramTotalGb)) - MemoryWingMinRamLog) / MemoryWingRamLogSpan, 0f, 1f);
      float wingH = slot.Height * (MemoryWingMinHeightRatio + (ramScale * MemoryWingHeightRatioSpan));
      float wingW = (MemoryWingBaseWidth + (ramScale * MemoryWingWidthSpan)) * ws;
      float wingD = MemoryWingDepth * ws;
      float cx = slot.Position.X + baseHalfW + (wingW * HalfFactor) - WingWallOverlap;
      int blades = ComputeMemoryBladeCount(ramTotalGb);
      return new MemoryWingGeom(cx, slot.Position.Z, wingW, wingH, wingD, blades);
   }

   /// <summary>
   /// Computes shared world-space geometry parameters for the -X SSD Vault Pods used by both mesh building and ocean footprints.
   /// </summary>
   private static SsdVaultGeom ComputeSsdVaultGeometry(MetropolisHeroSlot slot, float baseHalfW, float ssdTotalGb, float ws)
   {
      float ssdScale = Math.Clamp((MathF.Log2(MathF.Max(SsdVaultMinGb, ssdTotalGb)) - SsdVaultMinLog) / SsdVaultLogSpan, 0f, 1f);
      float primaryH = slot.Height * (SsdVaultMinHeightRatio + (ssdScale * SsdVaultHeightRatioSpan));
      float secondaryH = primaryH * SsdVaultSecondaryHeightRatio;
      float podW = (SsdVaultBaseWidth + (ssdScale * SsdVaultWidthSpan)) * ws;
      float podD = SsdVaultPodDepth * ws;
      float cx = slot.Position.X - baseHalfW - (podW * HalfFactor) + WingWallOverlap;
      float zOff = SsdVaultPodOffsetZ * ws;
      return new SsdVaultGeom(cx, podW, podD, zOff, primaryH, secondaryH);
   }

   /// <summary>
   /// Computes shared world-space geometry parameters for rear -Z HDD Archive Silos used by both mesh building and ocean footprints.
   /// </summary>
   private static HddSiloGeom ComputeHddSiloGeometry(MetropolisHeroSlot slot, float baseHalfD, float hddTotalGb, float ws)
   {
      float hddScale = Math.Clamp((MathF.Log2(MathF.Max(HddSiloMinGb, hddTotalGb)) - HddSiloMinLog) / HddSiloLogSpan, 0f, 1f);
      float siloH = slot.Height * (HddSiloMinHeightRatio + (hddScale * HddSiloHeightRatioSpan));
      float siloR = (HddSiloBaseRadius + (hddScale * HddSiloRadiusSpan)) * ws;
      float cz = slot.Position.Z - baseHalfD - siloR + WingWallOverlap;
      bool isTwin = hddTotalGb >= HddSiloTwinThresholdGb;
      return new HddSiloGeom(isTwin, cz, siloR, siloH, HddSiloTwinOffsetX * ws);
   }

   /// <summary>
   /// Attaches architectural Network Comms Array, Memory Bank Wing, SSD Vault Pods, and optional HDD Archive Silos scaled to reported host capabilities.
   /// </summary>
   private static void AddHardwareSubsystemWings(MeshAccumulator mb, MetropolisHeroBinding binding, float id, float role, float ws)
   {
      MetropolisHeroSlot slot = binding.Slot;
      (float baseHalfW, float baseHalfD) = ResolveTowerFootprintHalfExtents(slot.SlotIndex, isOffline: false, ws);
      if(HasNetworkArray(binding))
      {
         AddNetworkCommsArray(mb, slot, binding.NetLinkGbps, id, role, ws);
      }

      if(HasMemoryWing(binding))
      {
         AddMemoryBankWing(mb, slot, baseHalfW, binding.RamTotalGb, id, role, ws);
      }

      if(binding.SsdTotalGb > 0f)
      {
         AddSsdVaultPods(mb, slot, baseHalfW, binding.SsdTotalGb, id, role, ws);
      }

      if(binding.HddTotalGb > 0f)
      {
         AddHddArchiveSilos(mb, slot, baseHalfD, binding.HddTotalGb, id, role, ws);
      }
   }

   /// <summary>
   /// Builds a realistic architectural rooftop telecom equipment penthouse, slender structural broadcast mast,
   /// and discrete matte microwave radome drums &amp; cellular panels scaled by reported link capability in Gbps.
   /// </summary>
   private static void AddNetworkCommsArray(MeshAccumulator mb, MetropolisHeroSlot slot, float netLinkGbps, float id, float role, float ws)
   {
      float linkNorm = Math.Clamp((MathF.Log2(MathF.Max(MinNetArrayLinkGbps, netLinkGbps)) - NetArrayLinkLogMin) / NetArrayLinkLogSpan, 0f, 1f);
      float clampedWs = Math.Clamp(ws, MinWidthScale, MaxWidthScale);
      float arrayH = (NetArrayMinHeight + (linkNorm * NetArrayHeightSpan)) * clampedWs;
      float cx = slot.Position.X;
      float cz = slot.Position.Z + (NetArrayOffsetZ * ws);
      float baseY = slot.Height;

      // Dark architectural rooftop telecom penthouse enclosure + parapet cap
      float pentW = (2.6f + (linkNorm * 0.8f)) * ws;
      float pentD = 2.3f * ws;
      float pentH = 2.1f * clampedWs;
      mb.AddBox(cx, baseY, cz, pentW, pentH, pentD, id, role, slot.Height, PartTypeMechanicalCore, RoofTypeStructural);
      mb.AddBox(cx, baseY + pentH, cz, pentW + (0.24f * ws), 0.32f, pentD + (0.24f * ws), id, role, slot.Height, PartTypeStructuralTrim, RoofTypeStructural);

      // Slender dark-steel structural broadcast mast rising cleanly from penthouse roof
      float mastBaseY = baseY + pentH + 0.32f;
      float mastW = 0.28f * clampedWs;
      mb.AddBox(cx, mastBaseY, cz, mastW, arrayH, mastW, id, role, slot.Height, PartTypeStructuralTrim, RoofTypeStructural);
      mb.AddNormalizedBox(cx, mastBaseY + (arrayH * 0.88f), cz, mastW * 0.72f, arrayH * 0.14f, mastW * 0.72f, id, role, slot.Height, PartTypeNetworkArray, PartTypeNetworkArray, 0.88f, 1.0f);

      // Compact matte architectural cellular panels & microwave drum radomes mounted on dark-steel brackets
      int tiers = ComputeNetworkArrayTiers(netLinkGbps);
      for(int t = 0; t < tiers; t++)
      {
         float vFrac = (t + 0.85f) / (tiers + 0.65f);
         float mountY = mastBaseY + (vFrac * arrayH * 0.76f);
         float collarSpan = MathF.Max(0.95f, 1.55f - (t * 0.14f)) * ws;
         mb.AddBox(cx, mountY, cz, collarSpan, 0.22f, collarSpan, id, role, slot.Height, PartTypeStructuralTrim, RoofTypeStructural);

         float panelOffset = (collarSpan * HalfFactor) + (0.14f * ws);
         float panelW = 0.24f * clampedWs;
         float panelH = MathF.Max(1.05f, 1.55f - (t * 0.12f)) * clampedWs;
         float panelD = 0.42f * clampedWs;
         float vTop = MathF.Min(0.86f, vFrac + 0.08f);
         mb.AddNormalizedBox(cx + panelOffset, mountY - (panelH * 0.30f), cz, panelW, panelH, panelD, id, role, slot.Height, PartTypeNetworkArray, RoofTypeStructural, vFrac, vTop);
         mb.AddNormalizedBox(cx - panelOffset, mountY - (panelH * 0.30f), cz, panelW, panelH, panelD, id, role, slot.Height, PartTypeNetworkArray, RoofTypeStructural, vFrac, vTop);

         if(t % 2 == 0)
         {
            // Compact cylindrical-style octagonal microwave drum radome protruding from mast face
            float drumR = MathF.Max(0.38f, 0.56f - (t * 0.05f)) * clampedWs;
            mb.AddNormalizedBox(cx, mountY - (drumR * 0.5f), cz + panelOffset + (drumR * 0.35f), drumR * 1.5f, drumR * 1.5f, drumR * 0.85f, id, role, slot.Height, PartTypeNetworkArray, RoofTypeStructural, vFrac, vTop);
         }
      }
   }

   /// <summary>
   /// Builds the +X side stepped architectural Memory Bank Annex with smoked-glass curtain walls,
   /// mid-height mechanical floor, vertical brise-soleil piers, and rooftop mechanical penthouse.
   /// </summary>
   private static void AddMemoryBankWing(MeshAccumulator mb, MetropolisHeroSlot slot, float baseHalfW, float ramTotalGb, float id, float role, float ws)
   {
      MemoryWingGeom geom = ComputeMemoryWingGeometry(slot, baseHalfW, ramTotalGb, ws);
      float mechY = geom.Height * 0.54f;
      float mechH = MathF.Min(1.45f, geom.Height * 0.08f);

      mb.AddNormalizedBox(geom.CenterX, 0f, geom.CenterZ, geom.Width, geom.Height, geom.Depth, id, role, slot.Height, PartTypeMemoryWing, RoofTypeStructural, 0f, 1f);
      mb.AddBox(geom.CenterX, mechY, geom.CenterZ, geom.Width + (0.14f * ws), mechH, geom.Depth + (0.14f * ws), id, role, slot.Height, PartTypeMechanicalCore, RoofTypeStructural);

      // Architectural parapet rim and recessed rooftop chiller penthouse
      mb.AddBox(geom.CenterX, geom.Height, geom.CenterZ, geom.Width + (0.18f * ws), 0.42f, geom.Depth + (0.18f * ws), id, role, slot.Height, PartTypeStructuralTrim, RoofTypeStructural);
      mb.AddBox(geom.CenterX, geom.Height + 0.42f, geom.CenterZ, geom.Width * 0.72f, MemoryWingCapHeight * 1.35f, geom.Depth * 0.76f, id, role, slot.Height, PartTypeMechanicalCore, RoofTypeStructural);

      // Slim vertical architectural structural fins / piers along the +X facade
      float bladeX = geom.CenterX + (geom.Width * HalfFactor) + (MemoryWingBladeOutset * 0.38f);
      float bladeW = MathF.Max(0.24f, MemoryWingBladeWidth * 0.72f * ws);
      for(int b = 0; b < geom.BladeCount; b++)
      {
         float t = geom.BladeCount > 1 ? ((float)b / (geom.BladeCount - 1)) - HalfFactor : 0f;
         float bz = geom.CenterZ + (t * (geom.Depth - bladeW));
         mb.AddBox(bladeX, 0f, bz, (MemoryWingBladeOutset * 0.85f) + bladeW, geom.Height, bladeW, id, role, slot.Height, PartTypeStructuralTrim, RoofTypeStructural);
      }
   }

   /// <summary>
   /// Builds the -X side twin staggered architectural SSD/NVMe Data-Vault Annexes with smoked-glass facades,
   /// structural corner pilasters, mid-level mechanical floors, and rooftop chiller penthouses.
   /// </summary>
   private static void AddSsdVaultPods(MeshAccumulator mb, MetropolisHeroSlot slot, float baseHalfW, float ssdTotalGb, float id, float role, float ws)
   {
      SsdVaultGeom geom = ComputeSsdVaultGeometry(slot, baseHalfW, ssdTotalGb, ws);
      float primaryZ = slot.Position.Z + geom.ZOffset;
      float secondaryZ = slot.Position.Z - geom.ZOffset;
      float secW = geom.PodWidth * 0.92f;

      mb.AddNormalizedBox(geom.CenterX, 0f, primaryZ, geom.PodWidth, geom.PrimaryHeight, geom.PodDepth, id, role, slot.Height, PartTypeSsdVault, RoofTypeStructural, 0f, 1f);
      mb.AddNormalizedBox(geom.CenterX, 0f, secondaryZ, secW, geom.SecondaryHeight, geom.PodDepth, id, role, slot.Height, PartTypeSsdVault, RoofTypeStructural, 0f, 1f);

      float collarW = geom.PodWidth + (SsdVaultCollarOutset * ws);
      float collarD = geom.PodDepth + (SsdVaultCollarOutset * ws);
      mb.AddBox(geom.CenterX, geom.PrimaryHeight * SsdVaultCollarMidRatio, primaryZ, collarW, SsdVaultCollarHeight * 1.45f, collarD, id, role, slot.Height, PartTypeMechanicalCore, RoofTypeStructural);
      mb.AddBox(geom.CenterX, geom.PrimaryHeight, primaryZ, collarW, SsdVaultCollarHeight, collarD, id, role, slot.Height, PartTypeStructuralTrim, RoofTypeStructural);
      mb.AddBox(geom.CenterX, geom.PrimaryHeight + SsdVaultCollarHeight, primaryZ, geom.PodWidth * 0.68f, 1.35f, geom.PodDepth * 0.68f, id, role, slot.Height, PartTypeMechanicalCore, RoofTypeStructural);

      mb.AddBox(geom.CenterX, geom.SecondaryHeight, secondaryZ, collarW * 0.92f, SsdVaultCollarHeight, collarD, id, role, slot.Height, PartTypeStructuralTrim, RoofTypeStructural);
      mb.AddBox(geom.CenterX, geom.SecondaryHeight + SsdVaultCollarHeight, secondaryZ, secW * 0.66f, 1.10f, geom.PodDepth * 0.66f, id, role, slot.Height, PartTypeMechanicalCore, RoofTypeStructural);

      AddProudCornerPilasters(mb, geom.CenterX, primaryZ, geom.PodWidth * HalfFactor, geom.PodDepth * HalfFactor, 0f, geom.PrimaryHeight, 0.34f * ws, id, role, slot.Height);
      AddProudCornerPilasters(mb, geom.CenterX, secondaryZ, secW * HalfFactor, geom.PodDepth * HalfFactor, 0f, geom.SecondaryHeight, 0.30f * ws, id, role, slot.Height);
   }

   /// <summary>
   /// Builds one or twin rear (-Z) octagonal HDD Archive Rotunda Towers banded with architectural floor-slab rings.
   /// </summary>
   private static void AddHddArchiveSilos(MeshAccumulator mb, MetropolisHeroSlot slot, float baseHalfD, float hddTotalGb, float id, float role, float ws)
   {
      HddSiloGeom geom = ComputeHddSiloGeometry(slot, baseHalfD, hddTotalGb, ws);
      if(geom.IsTwin)
      {
         AddSingleHddSilo(mb, slot.Position.X - geom.TwinOffsetX, geom.CenterZ, geom.Radius, geom.Height, id, role, slot.Height);
         AddSingleHddSilo(mb, slot.Position.X + geom.TwinOffsetX, geom.CenterZ, geom.Radius * HddSiloTwinSecondScale, geom.Height * HddSiloTwinSecondScale, id, role, slot.Height);
      }
      else
      {
         AddSingleHddSilo(mb, slot.Position.X, geom.CenterZ, geom.Radius, geom.Height, id, role, slot.Height);
      }
   }

   /// <summary>
   /// Emits a single octagonal architectural HDD Archive Rotunda with non-coplanar floor-slab rings and recessed rooftop mechanical crown.
   /// </summary>
   private static void AddSingleHddSilo(MeshAccumulator mb, float cx, float cz, float radius, float height, float id, float role, float towerH)
   {
      mb.AddOctagonalSilo(cx, 0f, cz, radius, height, HddSiloSides, id, role, towerH, PartTypeHddSilo, RoofTypeStructural);
      for(int b = 0; b < s_hddSiloBandFractions.Length; b++)
      {
         float by = MathF.Min(height - HddSiloBandHeight - 0.12f, height * s_hddSiloBandFractions[b]);
         if(by > 0f)
         {
            mb.AddOctagonalSilo(cx, by, cz, radius + HddSiloBandOutset, HddSiloBandHeight, HddSiloSides, id, role, towerH, PartTypeStructuralTrim, RoofTypeStructural);
         }
      }

      // Recessed rooftop mechanical penthouse crown sitting cleanly on the rotunda roof
      mb.AddOctagonalSilo(cx, height, cz, radius * 0.60f, MathF.Min(1.65f, height * 0.08f), HddSiloSides, id, role, towerH, PartTypeMechanicalCore, RoofTypeStructural);
   }

   /// <summary>
   /// Appends a two-tier smoked-glass pavilion with rooftop antennas scaled by active subagent count.
   /// </summary>
   /// <param name="mb">Target mesh accumulator.</param>
   /// <param name="slot">Satellite slot bounds and world placement.</param>
   /// <param name="subagents">Number of active subagents represented as rooftop antenna pods.</param>
   /// <param name="bldId">Unique shader building identifier.</param>
   private static void AddWorkloadPavilion(MeshAccumulator mb, MetropolisHeroSlot slot, int subagents, int bldId)
   {
      // Sleek architectural smoked-glass compute pavilion representing a real active T3 thread or connected service
      float cx = slot.Position.X;
      float cz = slot.Position.Z;
      float h = slot.Height;
      float lowerH = h * WorkloadLowerHeightRatio;
      float upperY = lowerH + WorkloadMechBandHeight;
      float upperH = MathF.Max(WorkloadMinUpperHeight, h - upperY);

      mb.AddBox(cx, 0f, cz, WorkloadLowerFootprint, lowerH, WorkloadLowerFootprint, bldId, RoleSatellite, h, PartTypeGlassFacade, RoofTypeStructural);
      mb.AddBox(cx, lowerH, cz, WorkloadMechFootprint, WorkloadMechBandHeight, WorkloadMechFootprint, bldId, RoleSatellite, h, PartTypeMechanicalCore, RoofTypeStructural);
      mb.AddBox(cx, upperY, cz, WorkloadUpperFootprint, upperH, WorkloadUpperFootprint, bldId, RoleSatellite, h, PartTypeGlassFacade, RoofTypeStructural);
      AddProudCornerPilasters(mb, cx, cz, WorkloadLowerPilasterHalf, WorkloadLowerPilasterHalf, 0f, lowerH, WorkloadLowerPilasterSize, bldId, RoleSatellite, h);
      AddProudCornerPilasters(mb, cx, cz, WorkloadUpperPilasterHalf, WorkloadUpperPilasterHalf, upperY, upperH, WorkloadUpperPilasterSize, bldId, RoleSatellite, h);

      // Rooftop mechanical core + spire scaled by real active subagents
      mb.AddBox(cx, h, cz, WorkloadRoofCoreFootprint, WorkloadRoofCoreHeight, WorkloadRoofCoreFootprint, bldId, RoleSatellite, h, PartTypeMechanicalCore, RoofTypeStructural);
      mb.AddBox(cx, h + WorkloadRoofCoreHeight, cz, WorkloadMainSpireWidth, WorkloadMainSpireHeight, WorkloadMainSpireWidth, bldId, RoleSatellite, h, PartTypeSpireAntenna, RoofTypeSpireTip);

      int antennaPods = Math.Min(subagents, WorkloadMaxAntennaPods);
      for(int a = 0; a < antennaPods; a++)
      {
         float ang = (a / (float)Math.Max(1, antennaPods)) * FullCircleRadians;
         mb.AddBox(
            cx + (MathF.Cos(ang) * WorkloadAntennaRingRadius),
            h,
            cz + (MathF.Sin(ang) * WorkloadAntennaRingRadius),
            WorkloadAntennaWidth,
            WorkloadAntennaBaseHeight + (a * WorkloadAntennaStepHeight),
            WorkloadAntennaWidth,
            bldId,
            RoleSatellite,
            h,
            PartTypeSpireAntenna,
            RoofTypeSpireTip);
      }
   }

   /// <summary>
   /// Builds the tiered central workstation citadel with proud pilasters, vertical accent coves, and dual spires.
   /// </summary>
   private static void AddWorkstationCitadel(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / WorkstationReferenceHeight;
      AddTowerSections(mb, s_workstationSections, id, role, cx, cz, h0, hs, ws);
      AddTowerPilasters(mb, s_workstationPilasters, id, role, cx, cz, h0, hs, ws);

      float coveOffset = WorkstationCoveOffset * ws;
      float coveFace = (WorkstationCoveFaceBase * ws) + WorkstationCoveFaceOutset;
      AddWorkstationCoveFacePair(mb, cx, cz, -coveOffset, coveFace, hs, id, role, h0);
      AddWorkstationCoveFacePair(mb, cx, cz, coveOffset, coveFace, hs, id, role, h0);

      mb.AddBox(cx, h0, cz, WorkstationRoofCoreFootprint * ws, WorkstationRoofCoreHeight * hs, WorkstationRoofCoreFootprint * ws, id, role, h0, PartTypeMechanicalCore, RoofTypeStructural);
      AddTowerSpires(mb, s_workstationSpires, id, role, cx, cz, h0, hs, ws);
   }

   /// <summary>
   /// Appends vertical illuminated accent cove fins on all four cardinal faces at a given lateral offset.
   /// </summary>
   private static void AddWorkstationCoveFacePair(
      MeshAccumulator mb,
      float cx,
      float cz,
      float lateralOffset,
      float faceDistance,
      float hs,
      float id,
      float role,
      float h0)
   {
      float baseY = WorkstationCoveBaseY * hs;
      float height = WorkstationCoveHeight * hs;
      mb.AddBox(cx + lateralOffset, baseY, cz + faceDistance, WorkstationCoveWidth, height, WorkstationCoveDepth, id, role, h0, PartTypeAccentCove, RoofTypeStructural);
      mb.AddBox(cx + lateralOffset, baseY, cz - faceDistance, WorkstationCoveWidth, height, WorkstationCoveDepth, id, role, h0, PartTypeAccentCove, RoofTypeStructural);
      mb.AddBox(cx + faceDistance, baseY, cz + lateralOffset, WorkstationCoveDepth, height, WorkstationCoveWidth, id, role, h0, PartTypeAccentCove, RoofTypeStructural);
      mb.AddBox(cx - faceDistance, baseY, cz + lateralOffset, WorkstationCoveDepth, height, WorkstationCoveWidth, id, role, h0, PartTypeAccentCove, RoofTypeStructural);
   }

   /// <summary>
   /// Builds the tapered heavy compute monolith citadel assigned to slot 1.
   /// </summary>
   private static void AddComputeMonolith(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / ComputeMonolithReferenceHeight;
      AddTowerSections(mb, s_computeMonolithSections, id, role, cx, cz, h0, hs, ws);
      AddTowerPilasters(mb, s_computeMonolithPilasters, id, role, cx, cz, h0, hs, ws);
      AddTowerSpires(mb, s_computeMonolithSpires, id, role, cx, cz, h0, hs, ws);
   }

   /// <summary>
   /// Builds the slender crystalline spire citadel assigned to slot 2.
   /// </summary>
   private static void AddCrystallineSpire(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / CrystallineSpireReferenceHeight;
      AddTowerSections(mb, s_crystallineSpireSections, id, role, cx, cz, h0, hs, ws);
      AddTowerPilasters(mb, s_crystallineSpirePilasters, id, role, cx, cz, h0, hs, ws);
      AddTowerSpires(mb, s_crystallineSpireSpires, id, role, cx, cz, h0, hs, ws);
   }

   /// <summary>
   /// Builds the triple-wing gateway fortress citadel assigned to slot 3.
   /// </summary>
   private static void AddGatewayFortress(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / GatewayFortressReferenceHeight;
      AddTowerSections(mb, s_gatewayFortressSections, id, role, cx, cz, h0, hs, ws);
      AddTowerSpires(mb, s_gatewayFortressSpires, id, role, cx, cz, h0, hs, ws);
   }

   /// <summary>
   /// Builds the tapered outer-rim fleet tower silhouette for slots 4 and above.
   /// </summary>
   private static void AddOuterRimTower(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / OuterRimReferenceHeight;
      AddTowerSections(mb, s_outerRimSections, id, role, cx, cz, h0, hs, ws);
      AddTowerSpires(mb, s_outerRimSpires, id, role, cx, cz, h0, hs, ws);
   }

   /// <summary>
   /// Emits all scaled tapered or rectangular body tiers defined in a tower blueprint table.
   /// </summary>
   private static void AddTowerSections(
      MeshAccumulator mb,
      ReadOnlySpan<TowerSectionSpec> sections,
      float id,
      float role,
      float cx,
      float cz,
      float h0,
      float hs,
      float ws)
   {
      foreach(TowerSectionSpec section in sections)
      {
         mb.AddTaperedBox(
            cx + (section.OffsetX * ws),
            section.BaseY * hs,
            cz,
            section.BottomWidth * ws,
            section.BottomDepth * ws,
            section.TopWidth * ws,
            section.TopDepth * ws,
            section.Height * hs,
            id,
            role,
            h0,
            section.PartType,
            section.RoofType);
      }
   }

   /// <summary>
   /// Emits scaled proud corner pilaster tiers defined in a tower blueprint table.
   /// </summary>
   private static void AddTowerPilasters(
      MeshAccumulator mb,
      ReadOnlySpan<PilasterTierSpec> tiers,
      float id,
      float role,
      float cx,
      float cz,
      float h0,
      float hs,
      float ws)
   {
      foreach(PilasterTierSpec tier in tiers)
      {
         AddProudCornerPilasters(
            mb,
            cx,
            cz,
            tier.WallHalfWidth * ws,
            tier.WallHalfDepth * ws,
            tier.BaseY * hs,
            tier.Height * hs,
            tier.Size * ws,
            id,
            role,
            h0);
      }
   }

   /// <summary>
   /// Emits rooftop antenna spires defined in a tower blueprint table.
   /// </summary>
   private static void AddTowerSpires(
      MeshAccumulator mb,
      ReadOnlySpan<SpireMastSpec> masts,
      float id,
      float role,
      float cx,
      float cz,
      float h0,
      float hs,
      float ws)
   {
      foreach(SpireMastSpec mast in masts)
      {
         mb.AddBox(
            cx + (mast.OffsetX * ws),
            h0,
            cz + (mast.OffsetZ * ws),
            mast.Width,
            mast.Height * hs,
            mast.Width,
            id,
            role,
            h0,
            PartTypeSpireAntenna,
            RoofTypeSpireTip);
      }
   }

   /// <summary>
   /// Builds an open steel-lattice radio tower silhouette representing an offline peer node.
   /// </summary>
   private static void AddSteelLatticeTower(MeshAccumulator mb, float id, float role, float cx, float cz, float h0, float ws)
   {
      float hs = h0 / LatticeReferenceHeight;
      mb.AddBox(cx, 0f, cz, LatticeBaseFootprint * ws, LatticeBaseHeight * hs, LatticeBaseFootprint * ws, id, role, h0, PartTypeSteelLattice, RoofTypeSteelLattice);

      for(int i = 0; i < s_latticeLevels.Length - 1; i++)
      {
         Vector3[] a = GetLatticeCorners(cx, cz, s_latticeLevels[i].BaseY * hs, s_latticeLevels[i].Radius * ws);
         Vector3[] b = GetLatticeCorners(cx, cz, s_latticeLevels[i + 1].BaseY * hs, s_latticeLevels[i + 1].Radius * ws);
         float legR = MathF.Max(LatticeMinLegRadius, (LatticeBaseLegRadius - (i * LatticeLegRadiusTaper)) * ws);
         float braceR = MathF.Max(LatticeMinBraceRadius, (LatticeBaseBraceRadius - (i * LatticeBraceRadiusTaper)) * ws);

         for(int c = 0; c < LatticeCornerCount; c++)
         {
            int nc = (c + 1) % LatticeCornerCount;
            mb.AddBeam(a[c], b[c], legR, id, role, h0, PartTypeSteelLattice);
            mb.AddBeam(b[c], b[nc], braceR, id, role, h0, PartTypeSteelLattice);
            mb.AddBeam(a[c], b[nc], braceR * LatticeDiagonalBraceScale, id, role, h0, PartTypeSteelLattice);
            mb.AddBeam(a[nc], b[c], braceR * LatticeDiagonalBraceScale, id, role, h0, PartTypeSteelLattice);
         }
      }

      mb.AddBox(cx, LatticePlatformLowerY * hs, cz, LatticePlatformLowerWidth * ws, LatticePlatformLowerHeight * hs, LatticePlatformLowerWidth * ws, id, role, h0, PartTypeSteelLattice, RoofTypeSteelLattice);
      mb.AddBox(cx, LatticeCrossbarFirstY * hs, cz, LatticeCrossbarLength * ws, LatticeCrossbarHeight * hs, LatticeCrossbarWidth * ws, id, role, h0, PartTypeSteelLattice, RoofTypeSteelLattice);
      mb.AddBox(cx, LatticeCrossbarSecondY * hs, cz, LatticeCrossbarWidth * ws, LatticeCrossbarHeight * hs, LatticeCrossbarLength * ws, id, role, h0, PartTypeSteelLattice, RoofTypeSteelLattice);
      mb.AddBox(cx, h0, cz, LatticeMastWidth, LatticeMastHeight * hs, LatticeMastWidth, id, role, h0, PartTypeSteelLattice, RoofTypeSteelLattice);
   }

   /// <summary>
   /// Computes the four horizontal corner points of a square steel-lattice tier.
   /// </summary>
   /// <param name="cx">Tower center X coordinate.</param>
   /// <param name="cz">Tower center Z coordinate.</param>
   /// <param name="y">Tier elevation in world units.</param>
   /// <param name="r">Half-width radius of the tier.</param>
   /// <returns>Four corner positions ordered clockwise around the Y axis.</returns>
   private static Vector3[] GetLatticeCorners(float cx, float cz, float y, float r) =>
   [
      new(cx - r, y, cz - r),
      new(cx + r, y, cz - r),
      new(cx + r, y, cz + r),
      new(cx - r, y, cz + r),
   ];

   /// <summary>
   /// Adds four proud structural corner pilasters outside a building tier's facade perimeter.
   /// </summary>
   private static void AddProudCornerPilasters(
      MeshAccumulator mb,
      float cx,
      float cz,
      float wallHalfW,
      float wallHalfD,
      float y0,
      float height,
      float size,
      float bldId,
      float role,
      float towerH)
   {
      if(height <= PilasterMinHeight)
      {
         return;
      }

      float px = wallHalfW + (size * HalfFactor) + PilasterWallOutset;
      float pz = wallHalfD + (size * HalfFactor) + PilasterWallOutset;
      mb.AddBox(cx - px, y0, cz - pz, size, height, size, bldId, role, towerH, PartTypeStructuralTrim, RoofTypeStructural);
      mb.AddBox(cx + px, y0, cz - pz, size, height, size, bldId, role, towerH, PartTypeStructuralTrim, RoofTypeStructural);
      mb.AddBox(cx - px, y0, cz + pz, size, height, size, bldId, role, towerH, PartTypeStructuralTrim, RoofTypeStructural);
      mb.AddBox(cx + px, y0, cz + pz, size, height, size, bldId, role, towerH, PartTypeStructuralTrim, RoofTypeStructural);
   }

   /// <summary>
   /// Builds arched optical conduit routes linking the local host to online peers, satellites, and peer mesh neighbors.
   /// </summary>
   /// <param name="bindings">Current bound Metropolis entities.</param>
   /// <returns>The list of sampled 3D <see cref="MetropolisRoute"/> arcs.</returns>
   private static List<MetropolisRoute> BuildRealConnectionRoutes(IReadOnlyList<MetropolisHeroBinding> bindings)
   {
      var routes = new List<MetropolisRoute>(bindings.Count * RouteListCapacityMultiplier);
      if(bindings.Count <= 1)
      {
         return routes;
      }

      MetropolisHeroBinding local = bindings[SlotIndexWorkstation];
      var activePeers = new List<(int Index, MetropolisHeroBinding Binding)>();

      for(int i = 1; i < bindings.Count; i++)
      {
         MetropolisHeroBinding target = bindings[i];
         if(target.IsOffline)
         {
            continue;
         }

         if(target.IsSatellite)
         {
            float startY = MathF.Min(
               local.Slot.Height * SatelliteRouteMaxStartHeightRatio,
               SatelliteRouteBaseStartY + ((i % SatelliteRouteAltitudeTiers) * SatelliteRouteAltitudeStepY));
            int parcelIdx = target.SatelliteParcelIndex >= 0
               ? target.SatelliteParcelIndex
               : Math.Clamp(target.Slot.SlotIndex - WorkloadSlotIdBase, 0, SatelliteLifecycleManager.ParcelCount - 1);
            int encodedLaneType = ResolveConnectionLaneType(target) + (SatelliteRouteLaneStride * (parcelIdx + 1));
            routes.Add(SampleConnectionArc(
               string.Format(CultureInfo.InvariantCulture, "link-sat-{0}", target.Slot.SlotIndex),
               local.Slot,
               target.Slot,
               startY: startY,
               endY: target.Slot.Height * SatelliteRouteEndHeightRatio,
               archHeight: SatelliteRouteArchHeight,
               width: SatelliteRouteWidth,
               laneType: encodedLaneType,
               targetSlotIndex: i,
               defaultCongested: false,
               isConduit: false));
         }
         else
         {
            activePeers.Add((i, target));
            AppendPeerConnectionRoutes(routes, local, target, i);
         }
      }

      AppendPeerMeshRoutes(routes, activePeers);
      return routes;
   }

   /// <summary>
   /// Appends primary and secondary optical conduit arcs between the local host and an online remote peer.
   /// </summary>
   private static void AppendPeerConnectionRoutes(
      List<MetropolisRoute> routes,
      MetropolisHeroBinding local,
      MetropolisHeroBinding target,
      int bindingIndex)
   {
      bool isStandby = string.Equals(target.Tone, "standby", StringComparison.Ordinal);
      int laneType = ResolveConnectionLaneType(target);
      bool congested = target.IsBottlenecked || target.Slot.SlotIndex == SlotIndexComputeMonolith;

      routes.Add(SampleConnectionArc(
         string.Format(CultureInfo.InvariantCulture, "link-peer-{0}-a", target.Slot.SlotIndex),
         local.Slot,
         target.Slot,
         startY: local.Slot.Height * PeerPrimaryRouteStartRatio,
         endY: target.Slot.Height * PeerPrimaryRouteEndRatio,
         archHeight: PeerPrimaryRouteArchHeight,
         width: isStandby ? PeerStandbyRouteWidth : PeerActiveRouteWidth,
         laneType: laneType,
         targetSlotIndex: bindingIndex,
         defaultCongested: congested,
         isConduit: true));

      if(!isStandby)
      {
         routes.Add(SampleConnectionArc(
            string.Format(CultureInfo.InvariantCulture, "link-peer-{0}-b", target.Slot.SlotIndex),
            local.Slot,
            target.Slot,
            startY: local.Slot.Height * PeerSecondaryRouteStartRatio,
            endY: target.Slot.Height * PeerSecondaryRouteEndRatio,
            archHeight: PeerSecondaryRouteArchHeight,
            width: PeerSecondaryRouteWidth,
            laneType: laneType,
            targetSlotIndex: bindingIndex,
            defaultCongested: congested,
            isConduit: false));
      }
   }

   /// <summary>
   /// Appends peer-to-peer mesh conduit arcs connecting consecutive active non-standby peer hosts.
   /// </summary>
   private static void AppendPeerMeshRoutes(
      List<MetropolisRoute> routes,
      List<(int Index, MetropolisHeroBinding Binding)> activePeers)
   {
      for(int p = 0; p + 1 < activePeers.Count; p++)
      {
         (int _, MetropolisHeroBinding a) = activePeers[p];
         (int bIdx, MetropolisHeroBinding b) = activePeers[p + 1];
         if(string.Equals(a.Tone, "standby", StringComparison.Ordinal) || string.Equals(b.Tone, "standby", StringComparison.Ordinal))
         {
            continue;
         }

         routes.Add(SampleConnectionArc(
            string.Format(CultureInfo.InvariantCulture, "link-mesh-{0}-{1}", a.Slot.SlotIndex, b.Slot.SlotIndex),
            a.Slot,
            b.Slot,
            startY: a.Slot.Height * PeerMeshRouteHeightRatio,
            endY: b.Slot.Height * PeerMeshRouteHeightRatio,
            archHeight: PeerMeshRouteArchHeight,
            width: PeerMeshRouteWidth,
            laneType: ResolveConnectionLaneType(b),
            targetSlotIndex: bIdx,
            defaultCongested: a.IsBottlenecked || b.IsBottlenecked,
            isConduit: true));
      }
   }

   /// <summary>
   /// Maps a target binding's status and tone to the numeric shader lane type constant.
   /// </summary>
   /// <param name="target">Destination entity binding.</param>
   /// <returns>The lane type index (<c>0</c>, <c>1</c>, or <c>2</c>).</returns>
   private static int ResolveConnectionLaneType(MetropolisHeroBinding target)
   {
      if(target.IsBottlenecked || string.Equals(target.Tone, "crimson", StringComparison.Ordinal) || string.Equals(target.Tone, "amber", StringComparison.Ordinal))
      {
         return LaneTypeAlert;
      }

      if(string.Equals(target.Tone, "secondary", StringComparison.Ordinal))
      {
         return LaneTypeSecondary;
      }

      return LaneTypePrimary;
   }

   /// <summary>
   /// Samples an arched cubic Bezier optical link between two entity docking elevations.
   /// </summary>
   private static MetropolisRoute SampleConnectionArc(
      string name,
      MetropolisHeroSlot fromSlot,
      MetropolisHeroSlot toSlot,
      float startY,
      float endY,
      float archHeight,
      float width,
      int laneType,
      int targetSlotIndex,
      bool defaultCongested,
      bool isConduit)
   {
      Vector3 delta = new(toSlot.Position.X - fromSlot.Position.X, 0f, toSlot.Position.Z - fromSlot.Position.Z);
      Vector3 dir = NormalizeSafe(delta, Vector3.UnitX);
      Vector3 p0 = new(
         fromSlot.Position.X + (dir.X * (fromSlot.Radius * RouteDockRadiusRatio)),
         startY,
         fromSlot.Position.Z + (dir.Z * (fromSlot.Radius * RouteDockRadiusRatio)));
      Vector3 p3 = new(
         toSlot.Position.X - (dir.X * (toSlot.Radius * RouteDockRadiusRatio)),
         endY,
         toSlot.Position.Z - (dir.Z * (toSlot.Radius * RouteDockRadiusRatio)));
      float span = Vector3.Distance(p0, p3);
      Vector3 lift = new(0f, archHeight, 0f);
      Vector3 p1 = p0 + (dir * (span * RouteControlSpanRatio)) + lift;
      Vector3 p2 = p3 - (dir * (span * RouteControlSpanRatio)) + lift;

      var positions = new Vector3[RouteSampleSegments + 1];
      var tangents = new Vector3[RouteSampleSegments + 1];
      var rights = new Vector3[RouteSampleSegments + 1];
      float totalLen = 0f;

      for(int i = 0; i <= RouteSampleSegments; i++)
      {
         float u = (float)i / RouteSampleSegments;
         Vector3 p = EvaluateCubicBezier(p0, p1, p2, p3, u);
         Vector3 t = NormalizeSafe(EvaluateCubicBezierTangent(p0, p1, p2, p3, u), dir);
         Vector3 r = NormalizeSafe(Vector3.Cross(t, Vector3.UnitY), Vector3.UnitX);

         positions[i] = p;
         tangents[i] = t;
         rights[i] = r;
         if(i > 0)
         {
            totalLen += Vector3.Distance(p, positions[i - 1]);
         }
      }

      return new MetropolisRoute(name, isConduit, width, laneType, targetSlotIndex, defaultCongested, positions, tangents, rights, totalLen);
   }

   /// <summary>
   /// Builds crossed translucent gossamer ribbon meshes for all active connection routes.
   /// </summary>
   /// <param name="routes">Pre-sampled connection routes.</param>
   /// <returns>A <see cref="HighwayMeshData"/> bundle containing only translucent ribbon geometry.</returns>
   private static HighwayMeshData BuildTransparentConnectionMeshes(IReadOnlyList<MetropolisRoute> routes)
   {
      // ZERO solid/opaque highway decks or structural chassis! Pure gossamer crossed translucent ribbons only.
      var emptyStruct = new MetropolisMeshData(ReadOnlyMemory<MetropolisVertex>.Empty, ReadOnlyMemory<uint>.Empty);
      var ribVerts = new List<HighwayRibbonVertex>(routes.Count * RibbonVerticesPerRouteHint);
      var ribIdx = new List<uint>(routes.Count * RibbonIndicesPerRouteHint);

      foreach(MetropolisRoute route in routes)
      {
         float halfW = route.Width * HalfFactor;
         AddGossamerRibbonPlane(ribVerts, ribIdx, route, halfW, angle: 0f);
         AddGossamerRibbonPlane(ribVerts, ribIdx, route, halfW * CrossRibbonWidthRatio, angle: QuarterTurnRadians);
      }

      return new HighwayMeshData(emptyStruct, ribVerts.ToArray(), ribIdx.ToArray());
   }

   /// <summary>
   /// Extrudes a single tapered ribbon strip along a route rotated by the specified roll angle.
   /// </summary>
   private static void AddGossamerRibbonPlane(
      List<HighwayRibbonVertex> ribVerts,
      List<uint> ribIdx,
      MetropolisRoute route,
      float halfWidth,
      float angle)
   {
      int segs = route.Positions.Count - 1;
      float congestedFlag = route.DefaultCongested ? 1.0f : 0.0f;
      float isConduitFlag = route.IsConduit ? 1.0f : 0.0f;
      float ca = MathF.Cos(angle);
      float sa = MathF.Sin(angle);
      uint baseV = (uint)ribVerts.Count;
      float accDist = 0f;

      for(int i = 0; i <= segs; i++)
      {
         if(i > 0)
         {
            accDist += Vector3.Distance(route.Positions[i], route.Positions[i - 1]);
         }

         float u = (float)i / segs;
         Vector3 p = route.Positions[i];
         Vector3 t = route.Tangents[i];
         Vector3 r = route.Rights[i];
         Vector3 up = NormalizeSafe(Vector3.Cross(r, t), Vector3.UnitY);

         float taper = RibbonTaperBase + (RibbonTaperSpan * Smoothstep(0f, RibbonTaperLeadInEnd, u) * Smoothstep(1f, RibbonTaperLeadOutStart, u));
         Vector3 axis = ((r * ca) + (up * sa)) * (halfWidth * taper);

         ribVerts.Add(new HighwayRibbonVertex(p - axis, new Vector2(0f, accDist), u, route.LaneType, congestedFlag, isConduitFlag));
         ribVerts.Add(new HighwayRibbonVertex(p + axis, new Vector2(1f, accDist), u, route.LaneType, congestedFlag, isConduitFlag));
      }

      for(uint i = 0; i < (uint)segs; i++)
      {
         uint a = baseV + (i * RibbonVerticesPerSegment);
         ribIdx.Add(a);
         ribIdx.Add(a + 1u);
         ribIdx.Add(a + RibbonQuadTopRightOffset);
         ribIdx.Add(a);
         ribIdx.Add(a + RibbonQuadTopRightOffset);
         ribIdx.Add(a + RibbonQuadBottomRightOffset);
      }
   }

   /// <summary>
   /// Deterministically seeds the animated telemetry packet fleet distributed across the active routes.
   /// </summary>
   /// <param name="routes">Pre-sampled connection routes.</param>
   /// <returns>The seeded list of <see cref="PacketSeed"/> entries.</returns>
   private static List<PacketSeed> BuildPacketFleet(IReadOnlyList<MetropolisRoute> routes)
   {
      if(routes.Count == 0)
      {
         return [];
      }

      var rand = new Mulberry32(PacketFleetSeed);
      int desiredCount = Math.Min(PacketCount, routes.Count * PacketsPerRouteBudget);
      var fleet = new List<PacketSeed>(desiredCount);

      for(int i = 0; i < desiredCount; i++)
      {
         int rIdx = i % routes.Count;
         MetropolisRoute rt = routes[rIdx];
         int dir = rt.DefaultCongested
            ? (rand.NextFloat() < CongestedForwardProbability ? 1 : -1)
            : ((i % ReverseTrafficCadence) == 0 ? -1 : 1);
         float lateralSpread = (rand.NextFloat() - HalfFactor) * rt.Width * PacketLateralSpreadRatio;
         float yDrift = (rand.NextFloat() - HalfFactor) * PacketVerticalDriftRange;
         int colorType = rt.LaneType == LaneTypeAlert
            ? (dir > 0 ? PacketColorAmber : PacketColorCrimson)
            : (rt.LaneType == LaneTypeSecondary ? PacketColorSecondary : PacketColorPrimary);

         fleet.Add(new PacketSeed(
            rIdx,
            lateralSpread,
            dir,
            rand.NextFloat(),
            (PacketBaseSpeed + (rand.NextFloat() * PacketSpeedJitter)) * (PacketReferenceRouteLength / MathF.Max(PacketMinRouteLength, rt.TotalLength)),
            PacketBaseLength + (rand.NextFloat() * PacketLengthJitter),
            PacketBaseWidth + (rand.NextFloat() * PacketWidthJitter),
            colorType,
            yDrift,
            PacketBaseBrightness + (rand.NextFloat() * PacketBrightnessJitter)));
      }

      return fleet;
   }

   /// <summary>
   /// Evaluates a single telemetry packet's world transform, congestion compression, and color boost at the current time.
   /// </summary>
   private static PacketInstanceData BuildPacketInstance(
      PacketSeed pk,
      IReadOnlyList<MetropolisRoute> routes,
      IReadOnlyList<MetropolisHeroBinding> heroBindings,
      float elapsedSeconds,
      MetropolisThemeColors colors,
      float spikeAmp,
      float nightFactor,
      float speedMul)
   {
      MetropolisRoute route = routes[pk.RouteIndex];
      bool targetBottlenecked = IsRouteCongested(route, heroBindings, spikeAmp);

      float rawU = (pk.Phase + (elapsedSeconds * pk.Speed * pk.Direction * speedMul)) % 1.0f;
      if(rawU < 0f)
      {
         rawU += 1.0f;
      }

      float u = rawU;
      float congestion = 0.0f;
      float lenScale = 1.0f;
      if(targetBottlenecked && pk.Direction > 0 && rawU > CongestionZoneStartU)
      {
         float k = (rawU - CongestionZoneStartU) / CongestionZoneSpanU;
         float exponent = CongestionBaseExponent + (spikeAmp * CongestionSpikeExponentWeight);
         u = CongestionZoneStartU + (CongestionZoneSpanU * (1.0f - MathF.Pow(1.0f - k, exponent)));
         congestion = MathF.Min(1.0f, MathF.Pow(k, CongestionRampExponent) * (1.0f + (spikeAmp * CongestionSpikeAmpBoost)));
         lenScale = MathF.Max(CongestionMinLengthScale, 1.0f - (congestion * CongestionLengthCompression));
      }

      float travelU = PacketTravelStartU + (u * PacketTravelSpanU);
      (Vector3 p, Vector3 tan, Vector3 right) = route.Sample(travelU);
      float taper = Smoothstep(PacketTravelStartU, PacketTaperInEndU, travelU) * Smoothstep(PacketTaperOutStartU, PacketTaperOutEndU, travelU);
      var worldPos = new Vector3(
         p.X + (right.X * pk.LaneOffset * taper),
         p.Y + (pk.YLift * taper),
         p.Z + (right.Z * pk.LaneOffset * taper));

      Vector3 baseColor = ResolvePacketColor(pk.ColorType, colors);
      if(congestion > CongestionColorThreshold)
      {
         var crimsonTarget = new Vector3(
            colors.Crimson.X * CongestionCrimsonScaleR,
            colors.Crimson.Y * CongestionCrimsonScaleG,
            colors.Crimson.Z * CongestionCrimsonScaleB);
         baseColor = Vector3.Lerp(baseColor, crimsonTarget, congestion);
      }

      float boost = pk.Brightness
         * taper
         * (PacketBaseBoost + (spikeAmp * PacketSpikeBoostWeight) + (congestion * PacketCongestionBoostWeight))
         * (1.0f - (nightFactor * PacketNightBoostDampening));
      return new PacketInstanceData(
         worldPos,
         tan * pk.Direction,
         new Vector2(pk.Length * lenScale, pk.Width * (1.0f + (congestion * PacketCongestionWidthExpansion))),
         new Vector4(baseColor, boost));
   }

   /// <summary>
   /// Determines whether a connection route is currently experiencing congestion or bottleneck backpressure.
   /// </summary>
   private static bool IsRouteCongested(MetropolisRoute route, IReadOnlyList<MetropolisHeroBinding> bindings, float spikeAmp)
   {
      if(route.TargetSlotIndex >= 0 && route.TargetSlotIndex < bindings.Count && bindings[route.TargetSlotIndex].IsBottlenecked)
      {
         return true;
      }

      return route.DefaultCongested && spikeAmp > DefaultCongestionSpikeThreshold;
   }

   /// <summary>
   /// Resolves a packet color type index to its linear RGB color from the active theme.
   /// </summary>
   private static Vector3 ResolvePacketColor(int colorType, MetropolisThemeColors colors) => colorType switch
   {
      PacketColorPrimary => colors.Primary,
      PacketColorSecondary => colors.Secondary,
      PacketColorAmber => colors.Amber,
      PacketColorBright => colors.Bright,
      _ => colors.Crimson,
   };

   /// <summary>
   /// Generates deterministic hero-base and perimeter atmospheric mist plume billboards.
   /// </summary>
   /// <returns>The list of <see cref="MistPlumeSpec"/> billboards.</returns>
   private static List<MistPlumeSpec> BuildMistPlumes()
   {
      var rand = new Mulberry32(MistPlumeSeed);
      var list = new List<MistPlumeSpec>(TotalMistPlumeCount);
      list.AddRange(s_heroMistPlumes);

      for(int i = 0; i < PerimeterMistPlumeCount; i++)
      {
         float angle = rand.NextFloat() * FullCircleRadians;
         float dist = MistPlumeMinRadius + (rand.NextFloat() * MistPlumeRadiusSpan);
         list.Add(new MistPlumeSpec(
            new Vector3(
               MathF.Cos(angle) * dist,
               MistPlumeMinHeight + (rand.NextFloat() * MistPlumeHeightSpan),
               (MathF.Sin(angle) * dist) - MistPlumeCenterOffsetZ),
            MistPlumeMinScale + (rand.NextFloat() * MistPlumeScaleSpan),
            "fog",
            MistPlumeSeedBase + (i * MistPlumeSeedStep)));
      }

      return list;
   }

   /// <summary>
   /// Evaluates a 3D cubic Bezier curve at parameter <paramref name="u"/>.
   /// </summary>
   private static Vector3 EvaluateCubicBezier(Vector3 p0, Vector3 p1, Vector3 p2, Vector3 p3, float u)
   {
      float inv = 1f - u;
      float inv2 = inv * inv;
      float u2 = u * u;
      return (inv2 * inv * p0) + (CubicBezierWeight * inv2 * u * p1) + (CubicBezierWeight * inv * u2 * p2) + (u2 * u * p3);
   }

   /// <summary>
   /// Evaluates the unnormalized first derivative tangent of a 3D cubic Bezier curve at parameter <paramref name="u"/>.
   /// </summary>
   private static Vector3 EvaluateCubicBezierTangent(Vector3 p0, Vector3 p1, Vector3 p2, Vector3 p3, float u)
   {
      float inv = 1f - u;
      return (CubicBezierWeight * inv * inv * (p1 - p0))
         + (CubicBezierTangentMidWeight * inv * u * (p2 - p1))
         + (CubicBezierWeight * u * u * (p3 - p2));
   }

   /// <summary>
   /// Performs Hermite smoothstep interpolation between <paramref name="edge0"/> and <paramref name="edge1"/>.
   /// </summary>
   private static float Smoothstep(float edge0, float edge1, float x)
   {
      float t = Math.Clamp((x - edge0) / MathF.Max(MinEpsilon, edge1 - edge0), 0f, 1f);
      return t * t * (SmoothstepLinearCoeff - (SmoothstepQuadraticCoeff * t));
   }

   /// <summary>
   /// Normalizes a vector safely, returning <paramref name="fallback"/> when its length is below epsilon.
   /// </summary>
   private static Vector3 NormalizeSafe(Vector3 value, Vector3 fallback)
   {
      float len = value.Length();
      return len > MinEpsilon ? value / len : fallback;
   }

   /// <summary>
   /// Blueprint descriptor for a single rectangular or tapered architectural tower tier.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct TowerSectionSpec(
      float OffsetX,
      float BaseY,
      float BottomWidth,
      float BottomDepth,
      float TopWidth,
      float TopDepth,
      float Height,
      float PartType,
      float RoofType);

   /// <summary>
   /// Blueprint descriptor for a set of four proud corner pilasters flanking a tower tier.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct PilasterTierSpec(
      float WallHalfWidth,
      float WallHalfDepth,
      float BaseY,
      float Height,
      float Size);

   /// <summary>
   /// Shared geometry descriptor for a host's +X Memory Bank Wing.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct MemoryWingGeom(
      float CenterX,
      float CenterZ,
      float Width,
      float Height,
      float Depth,
      int BladeCount);

   /// <summary>
   /// Shared geometry descriptor for a host's -X SSD/NVMe Vault Pods.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct SsdVaultGeom(
      float CenterX,
      float PodWidth,
      float PodDepth,
      float ZOffset,
      float PrimaryHeight,
      float SecondaryHeight);

   /// <summary>
   /// Shared geometry descriptor for a host's rear -Z HDD Archive Silo array.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct HddSiloGeom(
      bool IsTwin,
      float CenterZ,
      float Radius,
      float Height,
      float TwinOffsetX);

   /// <summary>
   /// Blueprint descriptor for a rooftop spire antenna mast.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private readonly record struct SpireMastSpec(
      float OffsetX,
      float OffsetZ,
      float Width,
      float Height);

   /// <summary>
   /// Deterministic 32-bit Mulberry32 pseudo-random number generator used for packet and mist placement.
   /// </summary>
   [StructLayout(LayoutKind.Auto)]
   private struct Mulberry32
   {
      private const uint StateIncrement = 0x6D2B79F5u;
      private const int FirstShift = 15;
      private const int SecondShift = 7;
      private const uint SecondMixMask = 61u;
      private const int FinalShift = 14;
      private const float Uint32NormalizationDivisor = 4294967296.0f;

      private uint _state;

      /// <summary>
      /// Initializes the generator state with the given 32-bit seed.
      /// </summary>
      /// <param name="seed">Initial unsigned 32-bit seed.</param>
      public Mulberry32(uint seed)
      {
         _state = seed;
      }

      /// <summary>
      /// Advances the PRNG state and returns a uniform float in the [0, 1) interval.
      /// </summary>
      /// <returns>A pseudo-random float value in [0, 1).</returns>
      public float NextFloat()
      {
         unchecked
         {
            _state += StateIncrement;
            uint t = (_state ^ (_state >> FirstShift)) * (1u | _state);
            t = (t + ((t ^ (t >> SecondShift)) * (SecondMixMask | t))) ^ t;
            return (t ^ (t >> FinalShift)) / Uint32NormalizationDivisor;
         }
      }
   }

   /// <summary>
   /// Accumulates indexed architectural vertices and triangles into a <see cref="MetropolisMeshData"/> buffer.
   /// </summary>
   private sealed class MeshAccumulator
   {
      private const int InitialVertexCapacity = 4096;
      private const int InitialIndexCapacity = 8192;
      private const uint QuadIndex1 = 1u;
      private const uint QuadIndex2 = 2u;
      private const uint QuadIndex3 = 3u;
      private const float MinBeamLength = 1e-4f;
      private const float VerticalBeamAlignmentThreshold = 0.92f;
      private const int BeamFaceCount = 4;
      private const float BeamDiameterMultiplier = 2f;

      private readonly List<MetropolisVertex> _vertices = new(InitialVertexCapacity);
      private readonly List<uint> _indices = new(InitialIndexCapacity);

      /// <summary>
      /// Appends a single planar quad as two triangles with uniform normal and shader metadata.
      /// </summary>
      public void AddQuad(
         Vector3 p0,
         Vector3 p1,
         Vector3 p2,
         Vector3 p3,
         Vector3 normal,
         float u0,
         float v0,
         float u1,
         float v1,
         float bldId,
         float role,
         float towerH,
         float partType)
      {
         uint baseIndex = (uint)_vertices.Count;
         var meta = new Vector4(bldId, role, towerH, partType);
         _vertices.Add(new MetropolisVertex(p0, normal, new Vector2(u0, v0), meta));
         _vertices.Add(new MetropolisVertex(p1, normal, new Vector2(u1, v0), meta));
         _vertices.Add(new MetropolisVertex(p2, normal, new Vector2(u1, v1), meta));
         _vertices.Add(new MetropolisVertex(p3, normal, new Vector2(u0, v1), meta));

         _indices.Add(baseIndex);
         _indices.Add(baseIndex + QuadIndex1);
         _indices.Add(baseIndex + QuadIndex2);
         _indices.Add(baseIndex);
         _indices.Add(baseIndex + QuadIndex2);
         _indices.Add(baseIndex + QuadIndex3);
      }

      /// <summary>
      /// Appends an axis-aligned rectangular box with four vertical side faces and a roof cap.
      /// </summary>
      public void AddBox(
         float cx,
         float y0,
         float cz,
         float w,
         float h,
         float d,
         float bldId,
         float role,
         float towerH,
         float partType,
         float roofType)
      {
         AddTaperedBox(cx, y0, cz, w, d, w, d, h, bldId, role, towerH, partType, roofType);
      }

      /// <summary>
      /// Appends a tapered frustum box with independently sized base and top footprints plus a roof cap.
      /// </summary>
      public void AddTaperedBox(
         float cx,
         float y0,
         float cz,
         float w0,
         float d0,
         float w1,
         float d1,
         float h,
         float bldId,
         float role,
         float towerH,
         float partType,
         float roofType)
      {
         float hw0 = w0 * HalfFactor;
         float hd0 = d0 * HalfFactor;
         float hw1 = w1 * HalfFactor;
         float hd1 = d1 * HalfFactor;
         float y1 = y0 + h;

         Vector3 nF = NormalizeSafe(new Vector3(0f, hd0 - hd1, h), Vector3.UnitZ);
         Vector3 nB = NormalizeSafe(new Vector3(0f, hd0 - hd1, -h), -Vector3.UnitZ);
         Vector3 nR = NormalizeSafe(new Vector3(h, hw0 - hw1, 0f), Vector3.UnitX);
         Vector3 nL = NormalizeSafe(new Vector3(-h, hw0 - hw1, 0f), -Vector3.UnitX);

         AddQuad(new(cx - hw0, y0, cz + hd0), new(cx + hw0, y0, cz + hd0), new(cx + hw1, y1, cz + hd1), new(cx - hw1, y1, cz + hd1), nF, 0f, y0, w0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx + hw0, y0, cz - hd0), new(cx - hw0, y0, cz - hd0), new(cx - hw1, y1, cz - hd1), new(cx + hw1, y1, cz - hd1), nB, 0f, y0, w0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx + hw0, y0, cz + hd0), new(cx + hw0, y0, cz - hd0), new(cx + hw1, y1, cz - hd1), new(cx + hw1, y1, cz + hd1), nR, 0f, y0, d0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx - hw0, y0, cz - hd0), new(cx - hw0, y0, cz + hd0), new(cx - hw1, y1, cz + hd1), new(cx - hw1, y1, cz - hd1), nL, 0f, y0, d0, y1, bldId, role, towerH, partType);
         AddQuad(new(cx - hw1, y1, cz + hd1), new(cx + hw1, y1, cz + hd1), new(cx + hw1, y1, cz - hd1), new(cx - hw1, y1, cz - hd1), Vector3.UnitY, 0f, 0f, w1, d1, bldId, role, towerH, roofType);
      }

      /// <summary>
      /// Appends a box whose vertical UV coordinate runs strictly from <paramref name="vMin"/> at the base to <paramref name="vMax"/> at the top
      /// so hardware-subsystem shaders can evaluate exact bottom-to-top fill gauges and signal waves.
      /// </summary>
      public void AddNormalizedBox(
         float cx,
         float y0,
         float cz,
         float w,
         float h,
         float d,
         float bldId,
         float role,
         float towerH,
         float partType,
         float roofType,
         float vMin,
         float vMax)
      {
         float hw = w * HalfFactor;
         float hd = d * HalfFactor;
         float y1 = y0 + h;

         AddQuad(new(cx - hw, y0, cz + hd), new(cx + hw, y0, cz + hd), new(cx + hw, y1, cz + hd), new(cx - hw, y1, cz + hd), Vector3.UnitZ, 0f, vMin, 1f, vMax, bldId, role, towerH, partType);
         AddQuad(new(cx + hw, y0, cz - hd), new(cx - hw, y0, cz - hd), new(cx - hw, y1, cz - hd), new(cx + hw, y1, cz - hd), -Vector3.UnitZ, 0f, vMin, 1f, vMax, bldId, role, towerH, partType);
         AddQuad(new(cx + hw, y0, cz + hd), new(cx + hw, y0, cz - hd), new(cx + hw, y1, cz - hd), new(cx + hw, y1, cz + hd), Vector3.UnitX, 0f, vMin, 1f, vMax, bldId, role, towerH, partType);
         AddQuad(new(cx - hw, y0, cz - hd), new(cx - hw, y0, cz + hd), new(cx - hw, y1, cz + hd), new(cx - hw, y1, cz - hd), -Vector3.UnitX, 0f, vMin, 1f, vMax, bldId, role, towerH, partType);
         AddQuad(new(cx - hw, y1, cz + hd), new(cx + hw, y1, cz + hd), new(cx + hw, y1, cz - hd), new(cx - hw, y1, cz - hd), Vector3.UnitY, 0f, vMax, 1f, vMax, bldId, role, towerH, roofType);
      }

      /// <summary>
      /// Appends an N-sided cylindrical archive silo with azimuth-wrapped <c>uv.x</c> and bottom-to-top normalized <c>uv.y</c> in [0, 1].
      /// </summary>
      public void AddOctagonalSilo(
         float cx,
         float y0,
         float cz,
         float radius,
         float height,
         int sides,
         float bldId,
         float role,
         float towerH,
         float partType,
         float roofType)
      {
         float y1 = y0 + height;
         var topCenter = new Vector3(cx, y1, cz);
         var roofMeta = new Vector4(bldId, role, towerH, roofType);

         for(int i = 0; i < sides; i++)
         {
            float u0 = (float)i / sides;
            float u1 = (float)(i + 1) / sides;
            float a0 = u0 * FullCircleRadians;
            float a1 = u1 * FullCircleRadians;
            float midA = (a0 + a1) * HalfFactor;

            var p0 = new Vector3(cx + (MathF.Cos(a0) * radius), y0, cz + (MathF.Sin(a0) * radius));
            var p1 = new Vector3(cx + (MathF.Cos(a1) * radius), y0, cz + (MathF.Sin(a1) * radius));
            var p2 = new Vector3(p1.X, y1, p1.Z);
            var p3 = new Vector3(p0.X, y1, p0.Z);
            var n = new Vector3(MathF.Cos(midA), 0f, MathF.Sin(midA));
            AddQuad(p1, p0, p3, p2, n, u1, 0f, u0, 1f, bldId, role, towerH, partType);

            uint capBase = (uint)_vertices.Count;
            _vertices.Add(new MetropolisVertex(topCenter, Vector3.UnitY, new Vector2(HalfFactor, 1f), roofMeta));
            _vertices.Add(new MetropolisVertex(p2, Vector3.UnitY, new Vector2(u1, 1f), roofMeta));
            _vertices.Add(new MetropolisVertex(p3, Vector3.UnitY, new Vector2(u0, 1f), roofMeta));
            _indices.Add(capBase);
            _indices.Add(capBase + QuadIndex1);
            _indices.Add(capBase + QuadIndex2);
         }
      }

      /// <summary>
      /// Appends a four-sided rectangular structural beam connecting endpoints <paramref name="a"/> and <paramref name="b"/>.
      /// </summary>
      public void AddBeam(Vector3 a, Vector3 b, float r, float bldId, float role, float towerH, float partType)
      {
         Vector3 dir = b - a;
         float len = dir.Length();
         if(len < MinBeamLength)
         {
            return;
         }

         Vector3 t = dir / len;
         Vector3 up = MathF.Abs(t.Y) > VerticalBeamAlignmentThreshold ? Vector3.UnitX : Vector3.UnitY;
         Vector3 u = NormalizeSafe(Vector3.Cross(up, t), Vector3.UnitX) * r;
         Vector3 v = NormalizeSafe(Vector3.Cross(t, u), Vector3.UnitZ) * r;

         Vector3[] ca = [a + u + v, a - u + v, a - u - v, a + u - v];
         Vector3[] cb = [b + u + v, b - u + v, b - u - v, b + u - v];
         Vector3[] ns =
         [
            NormalizeSafe(v, Vector3.UnitZ),
            NormalizeSafe(-u, -Vector3.UnitX),
            NormalizeSafe(-v, -Vector3.UnitZ),
            NormalizeSafe(u, Vector3.UnitX),
         ];

         for(int i = 0; i < BeamFaceCount; i++)
         {
            int j = (i + 1) % BeamFaceCount;
            AddQuad(ca[i], ca[j], cb[j], cb[i], ns[i], 0f, 0f, r * BeamDiameterMultiplier, len, bldId, role, towerH, partType);
         }
      }

      /// <summary>
      /// Copies the accumulated vertices and indices into an immutable <see cref="MetropolisMeshData"/> record.
      /// </summary>
      /// <returns>The finalized mesh data.</returns>
      public MetropolisMeshData ToMeshData() => new(_vertices.ToArray(), _indices.ToArray());
   }
}
