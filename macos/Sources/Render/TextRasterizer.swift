import AppKit
import CoreGraphics
import CoreText
import Foundation
import Metal
import os
import simd
import VigiliaCore

/// Inputs required to rasterize one crisp CoreText HUD overlay frame.
public struct HUDFrameInput: Sendable {
   /// Current view-projection matrix used to project 3D hero spires and sky code columns.
   public let viewProjection: simd_float4x4
   /// Current logical viewport size in points.
   public let viewportPoints: CGSize
   /// Display backing scale factor (e.g. `2.0` on Retina).
   public let backingScale: CGFloat
   /// Active hardware palette (already Night Watch scaled if applicable).
   public let palette: MetropolisPalette
   /// Live or synthetic snapshot, if available.
   public let snapshot: VigiliaSnapshot?
   /// Dynamically bound hero citadel anchors.
   public let heroBindings: [HeroCitadelBinding]
   /// Active daemon telemetry transport status.
   public let connectionState: TelemetryConnectionState
   /// Elapsed animation time in seconds.
   public let elapsedTime: Float
   /// Whether Night Watch mode is active.
   public let isNightWatch: Bool
   /// Whether Public/Redacted Mode is active.
   public let isRedacted: Bool
   /// Whether Demo Mode is active.
   public let isDemoMode: Bool
   /// Whether a manual bottleneck spike is active.
   public let isSpikeActive: Bool
   /// True only inside `VigiliaPreview` to display the subtle bottom-right keyboard hotkey hint.
   public let isPreviewApp: Bool
   /// Unified panoramic display span mapping this display inside the multi-monitor desktop wall.
   public let displaySpan: DisplaySpanViewport?
   /// Exponentially smoothed live frame rate in frames per second for the top-right FPS readout.
   public let measuredFps: Double
   /// True when Extended Dynamic Range (EDR/HDR) output is active on this display.
   public let isEdrActive: Bool
   /// Internal 3D render target pixel width for diagnostic resolution display.
   public let renderPixelWidth: Int
   /// Internal 3D render target pixel height for diagnostic resolution display.
   public let renderPixelHeight: Int

   /// Creates a `HUDFrameInput`.
   public init(
      viewProjection: simd_float4x4,
      viewportPoints: CGSize,
      backingScale: CGFloat,
      palette: MetropolisPalette,
      snapshot: VigiliaSnapshot?,
      heroBindings: [HeroCitadelBinding],
      connectionState: TelemetryConnectionState,
      elapsedTime: Float,
      isNightWatch: Bool,
      isRedacted: Bool,
      isDemoMode: Bool,
      isSpikeActive: Bool,
      isPreviewApp: Bool = false,
      displaySpan: DisplaySpanViewport? = nil,
      measuredFps: Double = 0.0,
      isEdrActive: Bool = false,
      renderPixelWidth: Int = 0,
      renderPixelHeight: Int = 0
   ) {
      self.viewProjection = viewProjection
      self.viewportPoints = viewportPoints
      self.backingScale = backingScale
      self.palette = palette
      self.snapshot = snapshot
      self.heroBindings = heroBindings
      self.connectionState = connectionState
      self.elapsedTime = elapsedTime
      self.isNightWatch = isNightWatch
      self.isRedacted = isRedacted
      self.isDemoMode = isDemoMode
      self.isSpikeActive = isSpikeActive
      self.isPreviewApp = isPreviewApp
      self.displaySpan = displaySpan
      self.measuredFps = measuredFps
      self.isEdrActive = isEdrActive
      self.renderPixelWidth = renderPixelWidth
      self.renderPixelHeight = renderPixelHeight
   }
}

/// Cached hero citadel callout pill metadata stored in the persistent CoreText HUD sprite atlas.
public struct CachedSpireCalloutSprite: Sendable {
   /// Hero slot index matching `HeroCitadelBinding.slotIndex`.
   public let slotIndex: Int
   /// Measured typographic line width in logical points.
   public let lineWidth: CGFloat
   /// Total logical sprite quad width in points (including shadow and gutter pad).
   public let spriteWidth: CGFloat
   /// Total logical sprite quad height in points.
   public let spriteHeight: CGFloat
   /// Vertical offset from the sprite top edge to the CoreText baseline in logical points.
   public let baselineOffsetY: CGFloat
   /// Horizontal padding from the sprite left edge to the text origin in logical points.
   public let padX: CGFloat
   /// Normalized atlas UV bounds `(u0, v0, u1, v1)`.
   public let uvRect: SIMD4<Float>
   /// Semantic accent color for the diamond marker.
   public let toneColor: PaletteRGBA
   /// Semantic color for the anti-aliased leader line.
   public let leaderColor: PaletteRGBA
}

/// Cached upper-sky ethereal code column block stored in the HUD sprite atlas for smooth 3D projection.
public struct CachedSkyColumnSprite: Sendable {
   /// Anchor index in `0..<3` used for gentle sinusoidal drift phase.
   public let anchorIndex: Int
   /// World-space 3D anchor coordinates for per-frame projection.
   public let anchorWorld: SIMD3<Float>
   /// Total logical sprite quad width in points.
   public let spriteWidth: CGFloat
   /// Total logical sprite quad height in points.
   public let spriteHeight: CGFloat
   /// Vertical offset from the sprite top edge to the first line baseline in logical points.
   public let baselineOffsetY: CGFloat
   /// Horizontal padding from the sprite left edge to the text origin in logical points.
   public let padX: CGFloat
   /// Normalized atlas UV bounds `(u0, v0, u1, v1)`.
   public let uvRect: SIMD4<Float>
   /// Night Watch luminance fade multiplier.
   public let nightFade: Float
}

/// Cached corner chrome sprite metadata (FPS badge, preview hotkey hint, or standby notice).
public struct CachedChromeSprite: Sendable {
   /// Measured typographic width of the string in logical points.
   public let contentWidth: CGFloat
   /// Total logical sprite quad width in points.
   public let spriteWidth: CGFloat
   /// Total logical sprite quad height in points.
   public let spriteHeight: CGFloat
   /// Vertical offset from the sprite top edge to the CoreText baseline in logical points.
   public let baselineOffsetY: CGFloat
   /// Horizontal padding from the sprite left edge to the text origin in logical points.
   public let padX: CGFloat
   /// Normalized atlas UV bounds `(u0, v0, u1, v1)`.
   public let uvRect: SIMD4<Float>
}

/// Complete double-buffered HUD sprite package handoff from `TextRasterizer` to `MetropolisRenderer` for 120 Hz GPU positioning.
public struct HUDAtlasFrame: @unchecked Sendable {
   /// Premultiplied BGRA8 texture caching the roaming 60% telemetry overlay + feathered scrim at local origin.
   public let overlayTexture: MTLTexture?
   /// Full logical point size of `overlayTexture` including feathered scrim margins.
   public let overlayLogicalSize: CGSize
   /// Logical point size of the core overlay content used for continuous roaming origin calculation.
   public let overlayContentSize: CGSize
   /// Logical point offset from the overlay texture top-left corner to the overlay content origin.
   public let overlayOriginOffset: CGPoint
   /// Premultiplied BGRA8 sprite atlas holding diamond glyph, sky code columns, spire callout strips, and corner chrome.
   public let spriteAtlasTexture: MTLTexture?
   /// Normalized atlas UV bounds `(u0, v0, u1, v1)` for the pre-rasterized white 45-degree diamond glyph.
   public let diamondUvRect: SIMD4<Float>
   /// Scale ratio mapping logical diamond radius to its bilinear-padded atlas quad half-extent.
   public let diamondQuadScaleRatio: CGFloat
   /// Cached hero spire callout strips ready for per-frame 3D projection.
   public let calloutSprites: [CachedSpireCalloutSprite]
   /// Cached upper-sky ethereal code columns ready for per-frame 3D projection.
   public let skyColumnSprites: [CachedSkyColumnSprite]
   /// Cached top-right FPS badge sprite, if visible.
   public let fpsSprite: CachedChromeSprite?
   /// Cached bottom-right `VigiliaPreview` hotkey hint sprite, if enabled.
   public let hotkeySprite: CachedChromeSprite?
   /// Cached top-left daemon standby alert sprite, if disconnected outside demo mode.
   public let standbySprite: CachedChromeSprite?
   /// Resolution-independent UI scale factor used to rasterize this frame.
   public let uiScale: CGFloat
   /// Screen margin in logical points (`24pt * uiScale`).
   public let margin: CGFloat
   /// Whether Night Watch mode was active when rasterized.
   public let isNightWatch: Bool
   /// Whether Demo Mode was active when rasterized.
   public let isDemoMode: Bool
   /// Whether running inside `VigiliaPreview`.
   public let isPreviewApp: Bool
   /// Daemon telemetry connection state when rasterized.
   public let connectionState: TelemetryConnectionState
}

/// CoreText -> BGRA8 premultiplied `CGContext` -> double-buffered `.shared` `MTLTexture` rasterizer for the Vigilia HUD.
/// Designed to execute off the main thread on a dedicated serial background queue so HUD updates never stall Metal frame pacing.
public final class TextRasterizer: @unchecked Sendable {
   /// Layout geometry, font metrics, color alpha, scrim gradient, and callout collision constants for HUD rasterization.
   private enum Constants {
      static let maxOverlayTextureEdge = 2_048
      static let atlasLogicalWidth: CGFloat = 1_600.0
      static let atlasLogicalHeight: CGFloat = 1_200.0
      static let atlasMaxPixelEdge = 2_048
      static let atlasGutter: CGFloat = 6.0
      static let atlasTextPadX: CGFloat = 4.0
      static let atlasTextPadY: CGFloat = 4.0
      static let diamondAtlasCellSize: CGFloat = 32.0
      static let diamondAtlasRadius: CGFloat = 11.0
      static let skyColumnMinWidth: CGFloat = 48.0
      static let doublePadFactor: CGFloat = 2.0
      static let bytesPerPixel = 4
      static let bitsPerComponent = 8
      static let percentToFractionDivisor: Double = 100.0
      static let referenceViewportHeight: CGFloat = 1_080.0
      static let fontScaleBucketPrecision: CGFloat = 100.0

      static let fontRegularName = "JetBrainsMono-Regular"
      static let fontMediumName = "JetBrainsMono-Medium"
      static let fontBoldName = "JetBrainsMono-Bold"
      static let skyCodeFontSize: CGFloat = 10.5
      static let spireBoldFontSize: CGFloat = 12.0
      static let spireMediumFontSize: CGFloat = 11.5
      static let missionHeadlineFontSize: CGFloat = 16.5
      static let missionTagFontSize: CGFloat = 12.0
      static let sectionHeaderFontSize: CGFloat = 11.5
      static let fleetLabelFontSize: CGFloat = 11.5
      static let fleetMetricFontSize: CGFloat = 10.5
      static let threadBoldFontSize: CGFloat = 12.5
      static let threadRegularFontSize: CGFloat = 12.5
      static let opsBoldFontSize: CGFloat = 12.0
      static let opsRegularFontSize: CGFloat = 12.0
      static let hintFontSize: CGFloat = 11.0
      static let standbyFontSize: CGFloat = 13.5

      static let baseScreenMargin: CGFloat = 24.0
      static let minUiScale: CGFloat = 0.72
      static let maxUiScale: CGFloat = 2.40
      static let maxActiveThreadsShown = 4
      static let maxOpsRowsShown = 20
      static let minOpsRowsShown = 6
      static let maxFleetNodesShown = 5
      static let standbyReservedWidth: CGFloat = 420.0
      static let standbyReservedHeight: CGFloat = 56.0
      static let cornerReservedWidth: CGFloat = 260.0
      static let cornerReservedHeight: CGFloat = 42.0

      static let nightWatchOverlayFade: Double = 0.72
      static let minOverlayWidth: CGFloat = 320.0
      static let overlayWidthFraction: CGFloat = 0.56
      static let fleetWideThreshold: CGFloat = 640.0
      static let fleetSingleRowMaxNodes = 3
      static let fleetCompactColumnDivisor = 2
      static let missionHeight: CGFloat = 26.0
      static let fleetHeaderGap: CGFloat = 17.0
      static let fleetRowHeight: CGFloat = 38.0
      static let sectionGap: CGFloat = 13.0
      static let headerGap: CGFloat = 18.0
      static let threadRowHeight: CGFloat = 19.5
      static let opsRowHeight: CGFloat = 20.0
      static let minOverlayTargetHeight: CGFloat = 240.0
      static let overlayMaxHeightFraction: CGFloat = 0.62
      static let scrimPadX: CGFloat = 58.0
      static let scrimPadY: CGFloat = 40.0
      static let scrimWidthPadMultiplier: CGFloat = 2.2
      static let scrimHeightPadMultiplier: CGFloat = 2.0
      static let contentTopInset: CGFloat = 14.0
      static let missionGapFactor: CGFloat = 0.65
      static let fleetHeaderAlphaScale: Double = 0.90
      static let sectionGapTightFactor: CGFloat = 0.85
      static let opsHeaderAlphaScale: Double = 0.88
      static let opsBottomOverflowAllowance: CGFloat = 8.0
      static let opsNewestRowAlpha: Double = 0.96
      static let opsAgeAlphaDecay: Double = 0.46
      static let footprintPadLeft: CGFloat = 28.0
      static let footprintPadTop: CGFloat = 26.0
      static let footprintPadWidth: CGFloat = 60.0
      static let footprintPadHeight: CGFloat = 52.0

      static let fleetColGap: CGFloat = 14.0
      static let fleetMinColWidth: CGFloat = 110.0
      static let fleetBarHeight: CGFloat = 4.5
      static let fleetBarCornerRadius: CGFloat = 2.0
      static let fleetPulseBase: Double = 0.65
      static let fleetPulseAmplitude: Double = 0.35
      static let fleetPulseFrequency: Float = 4.2
      static let fleetAmberLoadThreshold: CGFloat = 0.72
      static let fleetBottleneckDotAlpha: Double = 0.98
      static let fleetOfflineDotAlpha: Double = 0.75
      static let fleetOnlineDotAlpha: Double = 0.94
      static let fleetOfflineLabelAlpha: Double = 0.58
      static let fleetOnlineLabelAlpha: Double = 0.95
      static let fleetBadgeAlpha: Double = 0.85
      static let fleetBarYOffset: CGFloat = 5.5
      static let fleetTrackRed: CGFloat = 0.14
      static let fleetTrackGreen: CGFloat = 0.22
      static let fleetTrackBlue: CGFloat = 0.30
      static let fleetTrackAlpha: Double = 0.32
      static let fleetMinFillFraction: CGFloat = 0.01
      static let fleetFillAlpha: Double = 0.88
      static let fleetOfflineMetricAlpha: Double = 0.45
      static let fleetOnlineMetricAlpha: Double = 0.76
      static let fleetMetricYOffset: CGFloat = 22.0

      static let scrimNightBaseAlpha: CGFloat = 0.56
      static let scrimDayBaseAlpha: CGFloat = 0.72
      static let scrimNightMidAlpha: CGFloat = 0.40
      static let scrimDayMidAlpha: CGFloat = 0.52
      static let scrimGradientLocations: [CGFloat] = [0.0, 0.52, 0.82, 1.0]
      static let scrimColorRed: CGFloat = 0.004
      static let scrimColorGreen: CGFloat = 0.009
      static let scrimColorBlue: CGFloat = 0.019
      static let scrimOuterAlphaFactor: CGFloat = 0.32
      static let scrimMinDimension: CGFloat = 8.0
      static let scrimEllipseScaleX: CGFloat = 0.54
      static let scrimEllipseScaleY: CGFloat = 0.56
      static let scrimPrebakeSize = 128

      static let accentDotAlpha: Double = 0.94
      static let accentTextAlpha: Double = 0.90

      static let threadPulseBase: Double = 0.62
      static let threadPulseAmplitude: Double = 0.38
      static let threadPulseFrequency: Float = 3.8
      static let threadCompletedMarkerAlpha: Double = 0.88
      static let threadActiveMarkerAlpha: Double = 0.94
      static let threadBadgeAlpha: Double = 0.90
      static let threadTitleAlpha: Double = 0.93
      static let threadProviderAlpha: Double = 0.72

      static let opsPulseBase: Double = 0.55
      static let opsPulseAmplitude: Double = 0.45
      static let opsPulseFrequency: Float = 5.2
      static let opsHighlightAlphaBoost: Double = 1.15
      static let opsOkStatusAlphaScale: Double = 0.68
      static let opsProjectPrefixLength = 14
      static let opsClockAlphaScale: Double = 0.58
      static let opsVerbAlphaBoost: Double = 1.05
      static let opsProjectAlphaScale: Double = 0.76
      static let opsSummaryAlphaScale: Double = 0.94

      static let missionPrefixAlpha: Double = 0.96
      static let missionHeadlineAlpha: Double = 0.96
      static let missionSuffixAlpha: Double = 0.80

      static let hintFallbackWidth: CGFloat = 220.0
      static let hintReservedHeight: CGFloat = 44.0
      static let hintNightAlpha: Double = 0.38
      static let hintDayAlpha: Double = 0.54
      static let hintYOffset: CGFloat = 2.0
      static let hintPadX: CGFloat = 18.0
      static let hintPadTop: CGFloat = 26.0

      static let skyColumnAnchors: [SIMD3<Float>] = [
         SIMD3<Float>(-138.0, 96.0, -16.0),
         SIMD3<Float>(34.0, 118.0, -46.0),
         SIMD3<Float>(148.0, 90.0, -42.0)
      ]
      static let skyNightFade: Double = 0.65
      static let skyLineStep: CGFloat = 14.0
      static let skyDriftSpeed: Float = 0.22
      static let skyDriftPhaseStep: Float = 1.9
      static let skyDriftAmplitude: Float = 1.8
      static let skyMinScreenX: Float = -140.0
      static let skyMaxScreenXPad: Float = 20.0
      static let skyMinScreenY: Float = 32.0
      static let skyMaxScreenYFraction: Float = 0.34
      static let skyMinDistFade: Float = 0.24
      static let skyDistFadeNumerator: Float = 210.0
      static let skyDistFadeMinDepth: Float = 80.0
      static let skyEdgeLineFade: Double = 0.50
      static let skyCodeAlphaBoost: Double = 1.50
      static let skyCodeMaxAlpha: Double = 0.34
      static let skyMaxOpsEvents = 12
      static let skySummaryMaxChars = 38
      static let skyColumnCount = 3

      static let calloutHeight: CGFloat = 21.0
      static let calloutGap: CGFloat = 7.0
      static let calloutMinYOffset: CGFloat = 14.0
      static let calloutMaxYOffset: CGFloat = 34.0
      static let overlayReservedIndex = 2
      static let spireTipOffsetY: Float = 1.5
      static let spireLabelOffsetY: Float = 9.0
      static let spireTipMinScreenY: Float = -20.0
      static let spireLabelBottomPad: Float = 24.0
      static let spikeBottleneckNameColor = PaletteRGBA(red: 1.0, green: 0.49, blue: 0.32, alpha: 1.0)
      static let calloutEdgeInset: CGFloat = 6.0
      static let calloutBoundsPadX: CGFloat = 6.0
      static let calloutBoundsPadWidth: CGFloat = 12.0
      static let calloutBoundsPadHeight: CGFloat = 10.0
      static let calloutOverlayHoistPad: CGFloat = 8.0
      static let calloutOverlayRightPad: CGFloat = 12.0
      static let calloutMaxResolveAttempts = 12
      static let leaderMinYOffset: CGFloat = 6.0
      static let leaderCrimsonColor = PaletteRGBA(red: 1.0, green: 0.30, blue: 0.21, alpha: 0.60)
      static let leaderOfflineColor = PaletteRGBA(red: 1.0, green: 0.32, blue: 0.27, alpha: 0.44)
      static let leaderMaxLengthY: CGFloat = 48.0
      static let diamondMarkerRadius: CGFloat = 3.5
      static let leaderLineWidthScale: CGFloat = 1.1
      static let leaderAnchorYOffset: CGFloat = 5.0
      static let calloutTextYOffset: CGFloat = 4.0

      static let standbyPulseBase: Double = 0.65
      static let standbyPulseAmplitude: Double = 0.35
      static let standbyPulseFrequency: Float = 3.0
      static let standbyAlpha: Double = 0.90
      static let standbyYOffset: CGFloat = 8.0

      static let fallbackRamLoadRatio: Double = 0.85
      static let redactedFallbackOpsCount = 18
      static let clockTimeLength = 8

      static let minTruncatableWidth: CGFloat = 24.0
      static let halfFactor: CGFloat = 0.5
      static let ellipsisColorRed: CGFloat = 0.75
      static let ellipsisColorGreen: CGFloat = 0.85
      static let ellipsisColorBlue: CGFloat = 0.95
      static let ellipsisColorAlpha: CGFloat = 0.72
      static let shadowOffsetX: CGFloat = 1.2
      static let shadowOffsetY: CGFloat = 1.2
      static let shadowColorRed: CGFloat = 0.004
      static let shadowColorGreen: CGFloat = 0.010
      static let shadowColorBlue: CGFloat = 0.022
      static let shadowColorAlpha: CGFloat = 0.90

      static let fpsBufferCount = 2
      static let fpsMinVisible: Double = 0.5
      static let fpsSwaySpeedX: Float = 0.042
      static let fpsSwayAmpX: CGFloat = 24.0
      static let fpsSwaySpeedY: Float = 0.031
      static let fpsSwayAmpY: CGFloat = 5.0
      static let fpsNightAlpha: Double = 0.52
      static let fpsDayAlpha: Double = 0.76
      static let fpsYOffset: CGFloat = 12.0
      static let fpsPadX: CGFloat = 18.0
      static let fpsReservedHeight: CGFloat = 44.0
   }

   /// Cached resolution-scaled `CTFont` set for a single quantized UI scale bucket.
   private struct ScaledFonts {
      let skyCode: CTFont
      let spireBold: CTFont
      let spireMedium: CTFont
      let missionHeadline: CTFont
      let missionTag: CTFont
      let sectionHeader: CTFont
      let fleetLabel: CTFont
      let fleetMetric: CTFont
      let threadBold: CTFont
      let threadRegular: CTFont
      let opsBold: CTFont
      let opsRegular: CTFont
      let hint: CTFont
      let standby: CTFont
   }

   /// Flattened display model for one active agent thread or Night Watch completed recap row.
   private struct DisplayThreadRow {
      let badge: String
      let title: String
      let provider: String
      let isCompleted: Bool
   }

   /// Flattened display model for one node tile inside the floating Fleet Load Strip.
   private struct DisplayFleetNode {
      let label: String
      let status: NodeStatus
      let cpuPercent: Double
      let ramPercent: Double
      let gpuPercent: Double?
      let activeAgents: Int
      let isBottlenecked: Bool

      /// Highest normalized utilization across CPU, GPU, and RAM in `[0, 1]`, or `0` when not online.
      var peakLoadFraction: CGFloat {
         guard status == .online else { return 0.0 }
         let peak = max(cpuPercent, max(gpuPercent ?? 0.0, ramPercent))
         return CGFloat(min(1.0, max(0.0, peak / Constants.percentToFractionDivisor)))
      }
   }

   private let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "TextRasterizer")
   private let device: MTLDevice
   private let colorSpace: CGColorSpace

   private var overlayTextures: [MTLTexture?] = [nil, nil]
   private var overlayActiveIndex: Int = 0
   private var overlayPixelSize: (width: Int, height: Int) = (0, 0)
   private var overlayContext: CGContext?
   private var atlasTextures: [MTLTexture?] = [nil, nil]
   private var atlasActiveIndex: Int = 0
   private var atlasPixelSize: (width: Int, height: Int) = (0, 0)
   private var atlasContext: CGContext?
   private var cachedFonts: ScaledFonts?
   private var cachedFontScaleBucket: Int = -1
   private lazy var dayScrimImage: CGImage? = Self.makePrebakedScrimImage(colorSpace: colorSpace, nightWatch: false)
   private lazy var nightScrimImage: CGImage? = Self.makePrebakedScrimImage(colorSpace: colorSpace, nightWatch: true)

   /// Initializes the rasterizer and registers bundled JetBrains Mono fonts for this process.
   public init(device: MTLDevice) {
      self.device = device
      self.colorSpace = CGColorSpaceCreateDeviceRGB()
      Self.registerBundledFonts(logger: logger)
   }

   /// Computes the canonical resolution-independent UI scale factor for `viewportHeight`.
   public static func computeUiScale(viewportHeight: CGFloat) -> CGFloat {
      min(Constants.maxUiScale, max(Constants.minUiScale, viewportHeight / Constants.referenceViewportHeight))
   }

   /// Releases the CPU `CGContext`s and double-buffered GPU `MTLTexture` backing stores when the screen saver stops.
   public func releaseBackingStore() {
      overlayContext = nil
      overlayTextures = [nil, nil]
      overlayActiveIndex = 0
      overlayPixelSize = (0, 0)
      atlasContext = nil
      atlasTextures = [nil, nil]
      atlasActiveIndex = 0
      atlasPixelSize = (0, 0)
   }

   /// Rasterizes the cached roaming telemetry overlay texture and the callout/sky/chrome sprite atlas for per-frame 120 Hz GPU positioning.
   public func rasterizeHUDAtlas(_ input: HUDFrameInput) -> HUDAtlasFrame? {
      let widthPoints = max(1.0, input.viewportPoints.width)
      let heightPoints = max(1.0, input.viewportPoints.height)
      let span = input.displaySpan ?? DisplaySpanViewport.singleScreen(width: Float(widthPoints), height: Float(heightPoints))
      let uiScale = Self.computeUiScale(viewportHeight: CGFloat(span.referenceHeight))
      let fonts = resolveScaledFonts(for: uiScale)
      let margin = Constants.baseScreenMargin * uiScale

      let overlayResult = rasterizeOverlayTexture(input: input, span: span, uiScale: uiScale, margin: margin, fonts: fonts)
      let atlasResult = rasterizeSpriteAtlas(input: input, uiScale: uiScale, fonts: fonts)

      guard overlayResult.texture != nil || atlasResult.texture != nil else {
         return nil
      }

      return HUDAtlasFrame(
         overlayTexture: overlayResult.texture,
         overlayLogicalSize: overlayResult.logicalSize,
         overlayContentSize: overlayResult.contentSize,
         overlayOriginOffset: overlayResult.originOffset,
         spriteAtlasTexture: atlasResult.texture,
         diamondUvRect: atlasResult.diamondUvRect,
         diamondQuadScaleRatio: (Constants.diamondAtlasCellSize * Constants.halfFactor) / Constants.diamondAtlasRadius,
         calloutSprites: atlasResult.callouts,
         skyColumnSprites: atlasResult.skyColumns,
         fpsSprite: atlasResult.fpsSprite,
         hotkeySprite: atlasResult.hotkeySprite,
         standbySprite: atlasResult.standbySprite,
         uiScale: uiScale,
         margin: margin,
         isNightWatch: input.isNightWatch,
         isDemoMode: input.isDemoMode,
         isPreviewApp: input.isPreviewApp,
         connectionState: input.connectionState
      )
   }

   // MARK: - Layer A1: Local-Origin Roaming Telemetry Overlay Cache

   /// Rasterizes the glassless ~60% floating telemetry overlay + feathered scrim at local texture origin `(padX, padY)`.
   private func rasterizeOverlayTexture(
      input: HUDFrameInput,
      span: DisplaySpanViewport,
      uiScale: CGFloat,
      margin: CGFloat,
      fonts: ScaledFonts
   ) -> (texture: MTLTexture?, logicalSize: CGSize, contentSize: CGSize, originOffset: CGPoint) {
      let refWidth = CGFloat(span.referenceWidth)
      let refHeight = CGFloat(span.referenceHeight)
      let roamWidth = CGFloat(span.roamWidth)
      let roamHeight = CGFloat(span.roamHeight)
      let nightFade: Double = input.isNightWatch ? Constants.nightWatchOverlayFade : 1.0

      let maxOverlayW = max(Constants.minOverlayWidth * uiScale, roamWidth - margin * Constants.scrimHeightPadMultiplier)
      let overlayWidth = max(Constants.minOverlayWidth * uiScale, min(refWidth * Constants.overlayWidthFraction, maxOverlayW))
      let fleetNodes = resolveFleetNodes(input: input)
      let threadRows = resolveAgentThreadRows(input: input)
      let activeAgentCount = resolveActiveAgentCount(input: input)
      let opsRows = resolveOpsStreamRows(input: input)

      let missionHeight: CGFloat = Constants.missionHeight * uiScale
      let fleetHeaderGap: CGFloat = Constants.fleetHeaderGap * uiScale
      let fleetColumnsPerRow = (overlayWidth >= Constants.fleetWideThreshold * uiScale || fleetNodes.count <= Constants.fleetSingleRowMaxNodes)
         ? max(1, min(fleetNodes.count, Constants.maxFleetNodesShown))
         : max(1, (fleetNodes.count + 1) / Constants.fleetCompactColumnDivisor)
      let fleetRowCount = max(1, (fleetNodes.count + fleetColumnsPerRow - 1) / fleetColumnsPerRow)
      let fleetRowHeight: CGFloat = Constants.fleetRowHeight * uiScale
      let fleetBlockHeight = fleetHeaderGap + CGFloat(fleetRowCount) * fleetRowHeight

      let sectionGap: CGFloat = Constants.sectionGap * uiScale
      let headerGap: CGFloat = Constants.headerGap * uiScale
      let threadRowHeight: CGFloat = Constants.threadRowHeight * uiScale
      let threadsBlockHeight = headerGap + CGFloat(max(1, threadRows.count)) * threadRowHeight
      let opsRowHeight: CGFloat = Constants.opsRowHeight * uiScale

      let targetMaxHeight = max(
         Constants.minOverlayTargetHeight * uiScale,
         min(refHeight * Constants.overlayMaxHeightFraction - margin, roamHeight - margin * Constants.scrimHeightPadMultiplier)
      )
      let fixedAboveOps = missionHeight + sectionGap + fleetBlockHeight + sectionGap + threadsBlockHeight + sectionGap + headerGap
      let remainingForOps = max(opsRowHeight * CGFloat(Constants.minOpsRowsShown), targetMaxHeight - fixedAboveOps)
      let fittingOpsCount = Int((remainingForOps / opsRowHeight).rounded(.down))
      let desiredOpsCount = min(Constants.maxOpsRowsShown, max(Constants.minOpsRowsShown, fittingOpsCount))
      let visibleOpsCount = min(desiredOpsCount, opsRows.count)
      let opsBlockHeight = headerGap + CGFloat(max(1, visibleOpsCount)) * opsRowHeight

      let totalContentHeight = missionHeight + sectionGap + fleetBlockHeight + sectionGap + threadsBlockHeight + sectionGap + opsBlockHeight
      let padX: CGFloat = Constants.scrimPadX * uiScale
      let padY: CGFloat = Constants.scrimPadY * uiScale
      let logicalWidth = overlayWidth + padX * Constants.scrimWidthPadMultiplier
      let logicalHeight = totalContentHeight + padY * Constants.scrimHeightPadMultiplier

      let rawPixelWidth = Int((logicalWidth * input.backingScale).rounded(.up))
      let rawPixelHeight = Int((logicalHeight * input.backingScale).rounded(.up))
      let clampScale = min(
         1.0,
         min(
            Double(Constants.maxOverlayTextureEdge) / Double(max(1, rawPixelWidth)),
            Double(Constants.maxOverlayTextureEdge) / Double(max(1, rawPixelHeight))
         )
      )
      let pixelWidth = max(1, Int((Double(rawPixelWidth) * clampScale).rounded(.up)))
      let pixelHeight = max(1, Int((Double(rawPixelHeight) * clampScale).rounded(.up)))

      ensureOverlayBackingStore(pixelWidth: pixelWidth, pixelHeight: pixelHeight)
      let writeIndex = (overlayActiveIndex + 1) % Constants.fpsBufferCount
      guard let ctx = overlayContext,
         let targetTexture = overlayTextures[writeIndex],
         let data = ctx.data
      else {
         return (nil, CGSize(width: logicalWidth, height: logicalHeight), CGSize(width: overlayWidth, height: totalContentHeight), CGPoint(x: padX, y: padY))
      }

      let scaleX = CGFloat(pixelWidth) / logicalWidth
      let scaleY = CGFloat(pixelHeight) / logicalHeight
      ctx.saveGState()
      ctx.clear(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
      ctx.translateBy(x: 0.0, y: CGFloat(pixelHeight))
      ctx.scaleBy(x: scaleX, y: -scaleY)
      ctx.setShouldAntialias(true)
      ctx.setAllowsAntialiasing(true)
      ctx.setShouldSmoothFonts(true)

      let originX = padX
      let topY = padY
      drawGlasslessScrim(
         in: ctx,
         rect: CGRect(x: 0.0, y: 0.0, width: logicalWidth, height: logicalHeight),
         nightWatch: input.isNightWatch
      )

      var cursorY = topY + Constants.contentTopInset * uiScale

      drawMissionHeadline(in: ctx, input: input, at: CGPoint(x: originX, y: cursorY), maxWidth: overlayWidth, fonts: fonts)
      cursorY += missionHeight + sectionGap * Constants.missionGapFactor

      let onlineCount = fleetNodes.filter { $0.status == .online }.count
      drawAccentHeader(
         "FLEET LOAD STRIP [\(onlineCount)/\(fleetNodes.count) ONLINE] · LIVE TELEMETRY",
         accent: input.palette.hudAccent,
         at: CGPoint(x: originX, y: cursorY),
         maxWidth: overlayWidth,
         nightFade: nightFade * Constants.fleetHeaderAlphaScale,
         fonts: fonts,
         in: ctx
      )
      cursorY += fleetHeaderGap

      drawFleetLoadStrip(
         nodes: fleetNodes,
         columnsPerRow: fleetColumnsPerRow,
         origin: CGPoint(x: originX, y: cursorY),
         totalWidth: overlayWidth,
         rowHeight: fleetRowHeight,
         uiScale: uiScale,
         palette: input.palette,
         nightFade: nightFade,
         elapsedTime: input.elapsedTime,
         fonts: fonts,
         in: ctx
      )
      cursorY += CGFloat(fleetRowCount) * fleetRowHeight + sectionGap * Constants.sectionGapTightFactor

      let showingRecap = input.isNightWatch && (input.snapshot?.mission.activeThreads.isEmpty ?? true)
      let agentHeaderText = showingRecap
         ? "LAST COMPLETED · NIGHT WATCH RECAP"
         : "ACTIVE AGENTS [\(activeAgentCount)] · LIVE T3 WORK"

      drawAccentHeader(
         agentHeaderText,
         accent: showingRecap ? input.palette.hudSecondary : input.palette.hudAccent,
         at: CGPoint(x: originX, y: cursorY),
         maxWidth: overlayWidth,
         nightFade: nightFade,
         fonts: fonts,
         in: ctx
      )
      cursorY += headerGap

      for (idx, row) in threadRows.enumerated() {
         let y = cursorY + CGFloat(idx) * threadRowHeight
         drawThreadRow(
            row,
            at: CGPoint(x: originX, y: y),
            maxWidth: overlayWidth,
            palette: input.palette,
            nightFade: nightFade,
            elapsedTime: input.elapsedTime,
            fonts: fonts,
            in: ctx
         )
      }
      cursorY += CGFloat(max(1, threadRows.count)) * threadRowHeight + sectionGap * Constants.sectionGapTightFactor

      drawAccentHeader(
         "LIVE OPS // CODE, LOG & AGENT STREAM [\(visibleOpsCount) ROWS]",
         accent: input.palette.hudPrimary,
         at: CGPoint(x: originX, y: cursorY),
         maxWidth: overlayWidth,
         nightFade: nightFade * Constants.opsHeaderAlphaScale,
         fonts: fonts,
         in: ctx
      )
      cursorY += headerGap

      let displayedOps = Array(opsRows.prefix(visibleOpsCount))
      for (idx, event) in displayedOps.enumerated() {
         let y = cursorY + CGFloat(idx) * opsRowHeight
         guard y <= topY + totalContentHeight + Constants.opsBottomOverflowAllowance * uiScale else {
            break
         }
         let ageT = displayedOps.count > 1 ? Double(idx) / Double(displayedOps.count - 1) : 0.0
         let rowAlpha = (Constants.opsNewestRowAlpha - ageT * Constants.opsAgeAlphaDecay) * nightFade
         drawOpsStreamRow(
            event,
            at: CGPoint(x: originX, y: y),
            maxWidth: overlayWidth,
            palette: input.palette,
            rowAlpha: rowAlpha,
            elapsedTime: input.elapsedTime,
            fonts: fonts,
            in: ctx
         )
      }

      ctx.restoreGState()
      targetTexture.replace(
         region: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight),
         mipmapLevel: 0,
         withBytes: data,
         bytesPerRow: pixelWidth * Constants.bytesPerPixel
      )
      overlayActiveIndex = writeIndex
      return (
         targetTexture,
         CGSize(width: logicalWidth, height: logicalHeight),
         CGSize(width: overlayWidth, height: totalContentHeight),
         CGPoint(x: padX, y: padY)
      )
   }

   /// Draws the multi-column Fleet Load Strip with pulsing status dots, thin utilization bars, and CPU/GPU/RAM readouts.
   private func drawFleetLoadStrip(
      nodes: [DisplayFleetNode],
      columnsPerRow: Int,
      origin: CGPoint,
      totalWidth: CGFloat,
      rowHeight: CGFloat,
      uiScale: CGFloat,
      palette: MetropolisPalette,
      nightFade: Double,
      elapsedTime: Float,
      fonts: ScaledFonts,
      in ctx: CGContext
   ) {
      let colGap: CGFloat = Constants.fleetColGap * uiScale
      let colWidth = max(
         Constants.fleetMinColWidth * uiScale,
         (totalWidth - colGap * CGFloat(max(0, columnsPerRow - 1))) / CGFloat(max(1, columnsPerRow))
      )
      let barHeight: CGFloat = Constants.fleetBarHeight * uiScale
      let barCorner: CGFloat = Constants.fleetBarCornerRadius * uiScale
      let pulse = Constants.fleetPulseBase + Constants.fleetPulseAmplitude * Double(sin(elapsedTime * Constants.fleetPulseFrequency))

      for (idx, node) in nodes.enumerated() {
         let row = idx / columnsPerRow
         let col = idx % columnsPerRow
         let x = origin.x + CGFloat(col) * (colWidth + colGap)
         let y = origin.y + CGFloat(row) * rowHeight

         let accentRGBA: PaletteRGBA
         switch node.status {
         case .offline:
            accentRGBA = palette.hudOffline
         case .t3LinkedNoTelemetry:
            accentRGBA = palette.hudAccent
         case .online:
            if node.isBottlenecked {
               accentRGBA = palette.hudCrimson
            } else if node.peakLoadFraction >= Constants.fleetAmberLoadThreshold {
               accentRGBA = palette.hudAmber
            } else {
               accentRGBA = idx == 0 ? palette.hudAccent : palette.hudSecondary
            }
         }

         let dotAlpha = (
            node.isBottlenecked
               ? Constants.fleetBottleneckDotAlpha * pulse
               : (node.status == .offline ? Constants.fleetOfflineDotAlpha * pulse : Constants.fleetOnlineDotAlpha)
         ) * nightFade
         let statusBadge: String
         if node.status == .offline {
            statusBadge = "OFFLINE"
         } else if node.status == .t3LinkedNoTelemetry {
            statusBadge = "STANDBY"
         } else if node.activeAgents > 0 {
            statusBadge = "\(node.activeAgents)A"
         } else {
            statusBadge = "IDLE"
         }

         // Line 1: Node name + compact agent/status badge
         let headerAttr = NSMutableAttributedString()
         headerAttr.append(
            NSAttributedString(
               string: node.status == .offline ? "○ " : "● ",
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.fleetLabel,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(accentRGBA, alphaOverride: dotAlpha)
               ]
            )
         )
         headerAttr.append(
            NSAttributedString(
               string: node.label,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.fleetLabel,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                     palette.hudPrimary,
                     alphaOverride: (node.status == .offline ? Constants.fleetOfflineLabelAlpha : Constants.fleetOnlineLabelAlpha) * nightFade
                  )
               ]
            )
         )
         headerAttr.append(
            NSAttributedString(
               string: "  " + statusBadge,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.fleetMetric,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                     accentRGBA,
                     alphaOverride: Constants.fleetBadgeAlpha * nightFade
                  )
               ]
            )
         )
         drawTruncatedAttributedLine(headerAttr, maxWidth: colWidth, at: CGPoint(x: x, y: y), fallbackFont: fonts.fleetMetric, in: ctx, shadow: true)

         // Thin utilization bar
         let barY = y + Constants.fleetBarYOffset * uiScale
         let barRect = CGRect(x: x, y: barY, width: colWidth, height: barHeight)
         ctx.saveGState()
         let trackPath = CGPath(roundedRect: barRect, cornerWidth: barCorner, cornerHeight: barCorner, transform: nil)
         ctx.addPath(trackPath)
         ctx.setFillColor(
            CGColor(
               red: Constants.fleetTrackRed,
               green: Constants.fleetTrackGreen,
               blue: Constants.fleetTrackBlue,
               alpha: CGFloat(Constants.fleetTrackAlpha * nightFade)
            )
         )
         ctx.fillPath()

         let fillFraction = node.peakLoadFraction
         if fillFraction > Constants.fleetMinFillFraction {
            let fillWidth = max(barHeight, colWidth * fillFraction)
            let fillRect = CGRect(x: x, y: barY, width: fillWidth, height: barHeight)
            let fillPath = CGPath(roundedRect: fillRect, cornerWidth: barCorner, cornerHeight: barCorner, transform: nil)
            ctx.addPath(fillPath)
            ctx.setFillColor(cgColor(accentRGBA, alphaOverride: Constants.fleetFillAlpha * nightFade))
            ctx.fillPath()
         }
         ctx.restoreGState()

         // Line 2: CPU / RAM / GPU compact readout
         let metricsText: String
         if node.status == .offline {
            metricsText = "LINK DOWN · GHOST LATTICE"
         } else if node.status == .t3LinkedNoTelemetry {
            metricsText = "T3 LINKED · NO TELEMETRY"
         } else {
            let cpu = Int(node.cpuPercent.rounded())
            let ram = Int(node.ramPercent.rounded())
            if let gpu = node.gpuPercent {
               metricsText = "CPU \(cpu)% · GPU \(Int(gpu.rounded()))% · RAM \(ram)%"
            } else {
               metricsText = "CPU \(cpu)% · RAM \(ram)%"
            }
         }
         let metricsAttr = NSAttributedString(
            string: metricsText,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.fleetMetric,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  palette.hudPrimary,
                  alphaOverride: (node.status == .offline ? Constants.fleetOfflineMetricAlpha : Constants.fleetOnlineMetricAlpha) * nightFade
               )
            ]
         )
         drawTruncatedAttributedLine(
            metricsAttr,
            maxWidth: colWidth,
            at: CGPoint(x: x, y: y + Constants.fleetMetricYOffset * uiScale),
            fallbackFont: fonts.fleetMetric,
            in: ctx,
            shadow: true
         )
      }
   }

   /// Paints a soft elliptical radial gradient veil behind the floating telemetry overlay by blitting a pre-baked 128x128 CGImage.
   private func drawGlasslessScrim(in ctx: CGContext, rect: CGRect, nightWatch: Bool) {
      guard rect.width > Constants.scrimMinDimension,
         rect.height > Constants.scrimMinDimension,
         let scrimImage = nightWatch ? nightScrimImage : dayScrimImage
      else {
         return
      }

      ctx.draw(scrimImage, in: rect)
   }

   /// Pre-bakes the elliptical four-sided feathered radial gradient veil once into a 128x128 `CGImage` to avoid per-refresh radial rasterization.
   private static func makePrebakedScrimImage(colorSpace: CGColorSpace, nightWatch: Bool) -> CGImage? {
      let size = Constants.scrimPrebakeSize
      let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
      guard let offscreen = CGContext(
         data: nil,
         width: size,
         height: size,
         bitsPerComponent: Constants.bitsPerComponent,
         bytesPerRow: size * Constants.bytesPerPixel,
         space: colorSpace,
         bitmapInfo: bitmapInfo
      ) else {
         return nil
      }

      let baseAlpha: CGFloat = nightWatch ? Constants.scrimNightBaseAlpha : Constants.scrimDayBaseAlpha
      let midAlpha: CGFloat = nightWatch ? Constants.scrimNightMidAlpha : Constants.scrimDayMidAlpha
      let radialColors = [
         CGColor(red: Constants.scrimColorRed, green: Constants.scrimColorGreen, blue: Constants.scrimColorBlue, alpha: baseAlpha),
         CGColor(red: Constants.scrimColorRed, green: Constants.scrimColorGreen, blue: Constants.scrimColorBlue, alpha: midAlpha),
         CGColor(
            red: Constants.scrimColorRed,
            green: Constants.scrimColorGreen,
            blue: Constants.scrimColorBlue,
            alpha: midAlpha * Constants.scrimOuterAlphaFactor
         ),
         CGColor(red: Constants.scrimColorRed, green: Constants.scrimColorGreen, blue: Constants.scrimColorBlue, alpha: 0.0)
      ] as CFArray

      guard let radialGrad = CGGradient(colorsSpace: colorSpace, colors: radialColors, locations: Constants.scrimGradientLocations) else {
         return nil
      }

      let dim = CGFloat(size)
      offscreen.clear(CGRect(x: 0.0, y: 0.0, width: dim, height: dim))
      offscreen.translateBy(x: dim * Constants.halfFactor, y: dim * Constants.halfFactor)
      offscreen.scaleBy(x: dim * Constants.scrimEllipseScaleX, y: dim * Constants.scrimEllipseScaleY)
      offscreen.drawRadialGradient(
         radialGrad,
         startCenter: .zero,
         startRadius: 0.0,
         endCenter: .zero,
         endRadius: 1.0,
         options: []
      )
      return offscreen.makeImage()
   }

   /// Draws a section header prefixed with a chevron glyph in the specified HUD accent color.
   private func drawAccentHeader(
      _ text: String,
      accent: PaletteRGBA,
      at point: CGPoint,
      maxWidth: CGFloat,
      nightFade: Double,
      fonts: ScaledFonts,
      in ctx: CGContext
   ) {
      let dotColor = cgColor(accent, alphaOverride: Constants.accentDotAlpha * nightFade)
      let textColor = cgColor(accent, alphaOverride: Constants.accentTextAlpha * nightFade)
      let attributed = NSMutableAttributedString()
      attributed.append(
         NSAttributedString(
            string: "▸ ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.sectionHeader,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): dotColor
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: text,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.sectionHeader,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): textColor
            ]
         )
      )
      drawTruncatedAttributedLine(attributed, maxWidth: maxWidth, at: point, fallbackFont: fonts.sectionHeader, in: ctx, shadow: true)
   }

   /// Draws one active agent thread row or Night Watch completed milestone row with status indicator and provider tag.
   private func drawThreadRow(
      _ row: DisplayThreadRow,
      at point: CGPoint,
      maxWidth: CGFloat,
      palette: MetropolisPalette,
      nightFade: Double,
      elapsedTime: Float,
      fonts: ScaledFonts,
      in ctx: CGContext
   ) {
      let pulse = Constants.threadPulseBase + Constants.threadPulseAmplitude * Double(sin(elapsedTime * Constants.threadPulseFrequency))
      let marker = row.isCompleted ? "✓ " : "● "
      let markerRGBA = row.isCompleted ? palette.hudSecondary : palette.hudAccent
      let markerAlpha = (row.isCompleted ? Constants.threadCompletedMarkerAlpha : Constants.threadActiveMarkerAlpha * pulse) * nightFade

      let attributed = NSMutableAttributedString()
      attributed.append(
         NSAttributedString(
            string: marker,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.threadBold,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(markerRGBA, alphaOverride: markerAlpha)
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: row.badge + "  ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.threadBold,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  palette.hudSecondary,
                  alphaOverride: Constants.threadBadgeAlpha * nightFade
               )
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: row.title,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.threadRegular,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  palette.hudPrimary,
                  alphaOverride: Constants.threadTitleAlpha * nightFade
               )
            ]
         )
      )
      if !row.provider.isEmpty {
         attributed.append(
            NSAttributedString(
               string: " · " + row.provider,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.threadRegular,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                     palette.hudAccent,
                     alphaOverride: Constants.threadProviderAlpha * nightFade
                  )
               ]
            )
         )
      }

      drawTruncatedAttributedLine(attributed, maxWidth: maxWidth, at: point, fallbackFont: fonts.threadRegular, in: ctx, shadow: true)
   }

   /// Draws one color-coded, timestamped live operations stream row truncated cleanly to `maxWidth`.
   private func drawOpsStreamRow(
      _ event: OpsEvent,
      at point: CGPoint,
      maxWidth: CGFloat,
      palette: MetropolisPalette,
      rowAlpha: Double,
      elapsedTime: Float,
      fonts: ScaledFonts,
      in ctx: CGContext
   ) {
      let pulse = Constants.opsPulseBase + Constants.opsPulseAmplitude * Double(sin(elapsedTime * Constants.opsPulseFrequency))
      let statusGlyph: String
      let statusRGBA: PaletteRGBA
      let statusAlpha: Double
      switch event.status {
      case .running:
         statusGlyph = "● "
         statusRGBA = palette.hudSecondary
         statusAlpha = min(1.0, rowAlpha * Constants.opsHighlightAlphaBoost * pulse)
      case .failed:
         statusGlyph = "! "
         statusRGBA = palette.hudCrimson
         statusAlpha = min(1.0, rowAlpha * Constants.opsHighlightAlphaBoost)
      case .ok:
         statusGlyph = "· "
         statusRGBA = palette.hudPrimary
         statusAlpha = rowAlpha * Constants.opsOkStatusAlphaScale
      }

      let verbLabel: String
      let verbRGBA: PaletteRGBA
      switch event.verb {
      case .exec:
         verbLabel = "EXEC "
         verbRGBA = palette.hudAccent
      case .edit:
         verbLabel = "EDIT "
         verbRGBA = palette.hudPrimary
      case .agent:
         verbLabel = "AGENT"
         verbRGBA = palette.hudSecondary
      case .tool:
         verbLabel = "TOOL "
         verbRGBA = palette.hudAmber
      case .checkpoint:
         verbLabel = "CHKPT"
         verbRGBA = palette.hudSecondary
      case .err:
         verbLabel = "ERR  "
         verbRGBA = palette.hudCrimson
      }

      let clock = extractClockTime(from: event.timestamp)
      let projectTag = "[\(event.project.prefix(Constants.opsProjectPrefixLength).uppercased())]"

      let attributed = NSMutableAttributedString()
      attributed.append(
         NSAttributedString(
            string: statusGlyph,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsBold,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(statusRGBA, alphaOverride: statusAlpha)
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: clock + " ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsRegular,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  palette.hudPrimary,
                  alphaOverride: rowAlpha * Constants.opsClockAlphaScale
               )
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: verbLabel + " ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsBold,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  verbRGBA,
                  alphaOverride: min(1.0, rowAlpha * Constants.opsVerbAlphaBoost)
               )
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: projectTag + " ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsRegular,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  palette.hudAccent,
                  alphaOverride: rowAlpha * Constants.opsProjectAlphaScale
               )
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: event.summary,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsRegular,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  palette.hudPrimary,
                  alphaOverride: rowAlpha * Constants.opsSummaryAlphaScale
               )
            ]
         )
      )

      drawTruncatedAttributedLine(attributed, maxWidth: maxWidth, at: point, fallbackFont: fonts.opsRegular, in: ctx, shadow: true)
   }

   /// Draws the prominent mission headline with `// MISSION:` prefix and optional Demo, Snapshot, or Night Watch suffix tags.
   private func drawMissionHeadline(
      in ctx: CGContext,
      input: HUDFrameInput,
      at point: CGPoint,
      maxWidth: CGFloat,
      fonts: ScaledFonts
   ) {
      let rawHeadline: String
      if input.isRedacted {
         rawHeadline = "LIVE 3D MAINFRAME METROPOLIS TELEMETRY"
      } else if let headline = input.snapshot?.mission.headline, !headline.isEmpty {
         rawHeadline = headline.uppercased()
      } else {
         rawHeadline = "GRAND MAINFRAME METROPOLIS STANDBY"
      }

      var modeSuffix = ""
      if input.isDemoMode {
         modeSuffix += " [DEMO]"
      } else if input.connectionState == .snapshotFileFallback {
         modeSuffix += " [SNAPSHOT]"
      }
      if input.isNightWatch {
         modeSuffix += " · NIGHT WATCH"
      }

      let nightFade: Double = input.isNightWatch ? Constants.nightWatchOverlayFade : 1.0
      let attributed = NSMutableAttributedString()
      attributed.append(
         NSAttributedString(
            string: "// MISSION: ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.missionHeadline,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  input.palette.hudAccent,
                  alphaOverride: Constants.missionPrefixAlpha * nightFade
               )
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: rawHeadline,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.missionHeadline,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                  input.palette.hudPrimary,
                  alphaOverride: Constants.missionHeadlineAlpha * nightFade
               )
            ]
         )
      )
      if !modeSuffix.isEmpty {
         attributed.append(
            NSAttributedString(
               string: modeSuffix,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.missionTag,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(
                     input.palette.hudSecondary,
                     alphaOverride: Constants.missionSuffixAlpha * nightFade
                  )
               ]
            )
         )
      }

      drawTruncatedAttributedLine(attributed, maxWidth: maxWidth, at: point, fallbackFont: fonts.missionTag, in: ctx, shadow: true)
   }

   // MARK: - Layer A2: Sprite Atlas (Diamond, Sky Columns, Hero Spire Callouts & Corner Chrome)

   /// Rasterizes the diamond glyph, upper-sky code blocks, hero spire callouts, FPS readout, hotkey hint,
   /// and daemon standby alert into a compact double-buffered premultiplied BGRA8 sprite atlas.
   private func rasterizeSpriteAtlas(
      input: HUDFrameInput,
      uiScale: CGFloat,
      fonts: ScaledFonts
   ) -> (
      texture: MTLTexture?,
      diamondUvRect: SIMD4<Float>,
      callouts: [CachedSpireCalloutSprite],
      skyColumns: [CachedSkyColumnSprite],
      fpsSprite: CachedChromeSprite?,
      hotkeySprite: CachedChromeSprite?,
      standbySprite: CachedChromeSprite?
   ) {
      let logicalW = Constants.atlasLogicalWidth
      let logicalH = Constants.atlasLogicalHeight
      let rawPixW = Int((logicalW * input.backingScale).rounded(.up))
      let rawPixH = Int((logicalH * input.backingScale).rounded(.up))
      let clampScale = min(
         1.0,
         min(
            Double(Constants.atlasMaxPixelEdge) / Double(max(1, rawPixW)),
            Double(Constants.atlasMaxPixelEdge) / Double(max(1, rawPixH))
         )
      )
      let pixelW = max(1, Int((Double(rawPixW) * clampScale).rounded(.up)))
      let pixelH = max(1, Int((Double(rawPixH) * clampScale).rounded(.up)))

      ensureAtlasBackingStore(pixelWidth: pixelW, pixelHeight: pixelH)
      let writeIndex = (atlasActiveIndex + 1) % Constants.fpsBufferCount
      guard let ctx = atlasContext,
         let targetTexture = atlasTextures[writeIndex],
         let data = ctx.data
      else {
         return (nil, .zero, [], [], nil, nil, nil)
      }

      let scaleX = CGFloat(pixelW) / logicalW
      let scaleY = CGFloat(pixelH) / logicalH
      ctx.saveGState()
      ctx.clear(CGRect(x: 0, y: 0, width: pixelW, height: pixelH))
      ctx.translateBy(x: 0.0, y: CGFloat(pixelH))
      ctx.scaleBy(x: scaleX, y: -scaleY)
      ctx.setShouldAntialias(true)
      ctx.setAllowsAntialiasing(true)
      ctx.setShouldSmoothFonts(true)

      let invW = Float(1.0 / logicalW)
      let invH = Float(1.0 / logicalH)

      /// Computes normalized atlas UV bounds for a logical rectangle in the sprite atlas.
      func makeUvRect(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> SIMD4<Float> {
         SIMD4<Float>(
            Float(x) * invW,
            Float(y) * invH,
            Float(x + width) * invW,
            Float(y + height) * invH
         )
      }

      // 1. Pre-rasterized white 45-degree diamond glyph for smooth sub-pixel bilinear tinting.
      let dCellX = Constants.atlasGutter
      let dCellY = Constants.atlasGutter
      let dCx = dCellX + Constants.diamondAtlasCellSize * Constants.halfFactor
      let dCy = dCellY + Constants.diamondAtlasCellSize * Constants.halfFactor
      let dR = Constants.diamondAtlasRadius
      ctx.saveGState()
      ctx.setFillColor(CGColor.white)
      ctx.beginPath()
      ctx.move(to: CGPoint(x: dCx, y: dCy - dR))
      ctx.addLine(to: CGPoint(x: dCx + dR, y: dCy))
      ctx.addLine(to: CGPoint(x: dCx, y: dCy + dR))
      ctx.addLine(to: CGPoint(x: dCx - dR, y: dCy))
      ctx.closePath()
      ctx.fillPath()
      ctx.restoreGState()
      let diamondUvRect = makeUvRect(x: dCellX, y: dCellY, width: Constants.diamondAtlasCellSize, height: Constants.diamondAtlasCellSize)

      var cursorY = dCellY + Constants.diamondAtlasCellSize + Constants.atlasGutter
      let maxStripW = logicalW - Constants.atlasGutter * Constants.doublePadFactor
      let padX = Constants.atlasTextPadX
      let padY = Constants.atlasTextPadY

      // 2. Rasterize every hero spire callout pill (bold hostname + colored metrics suffix + shadow).
      var callouts: [CachedSpireCalloutSprite] = []
      callouts.reserveCapacity(input.heroBindings.count)
      for node in input.heroBindings {
         let toneRGBA = resolveToneRGBA(node.tone, palette: input.palette)
         let leaderRGBA: PaletteRGBA
         if node.isBottlenecked || node.tone == .crimson {
            leaderRGBA = Constants.leaderCrimsonColor
         } else if node.isOffline {
            leaderRGBA = Constants.leaderOfflineColor
         } else {
            leaderRGBA = input.palette.hudLine
         }

         let nameColor = (node.isBottlenecked && input.isSpikeActive)
            ? cgColor(Constants.spikeBottleneckNameColor)
            : cgColor(input.palette.hudPrimary)
         let attributed = NSMutableAttributedString()
         attributed.append(
            NSAttributedString(
               string: node.displayName,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.spireBold,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): nameColor
               ]
            )
         )
         attributed.append(
            NSAttributedString(
               string: " · " + node.metricsSummary,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.spireMedium,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(toneRGBA)
               ]
            )
         )

         if let packed = packAttributedLine(
            attributed,
            shadow: true,
            cursorY: &cursorY,
            maxStripW: maxStripW,
            maxAtlasH: logicalH,
            padX: padX,
            padY: padY,
            makeUvRect: makeUvRect,
            in: ctx
         ) {
            callouts.append(
               CachedSpireCalloutSprite(
                  slotIndex: node.slotIndex,
                  lineWidth: packed.contentWidth,
                  spriteWidth: packed.spriteWidth,
                  spriteHeight: packed.spriteHeight,
                  baselineOffsetY: packed.baselineOffsetY,
                  padX: padX,
                  uvRect: packed.uvRect,
                  toneColor: toneRGBA,
                  leaderColor: leaderRGBA
               )
            )
         }
      }

      // 3. Rasterize top-right FPS readout strip.
      var fpsSprite: CachedChromeSprite?
      if input.measuredFps >= Constants.fpsMinVisible {
         let roundedFps = Int(input.measuredFps.rounded())
         let rangeTag = input.isEdrActive ? "EDR" : "SDR"
         let resSuffix = (input.renderPixelWidth > 0 && input.renderPixelHeight > 0)
            ? " · \(input.renderPixelWidth)×\(input.renderPixelHeight)"
            : ""
         let fpsText = "\(roundedFps) FPS · \(rangeTag)\(resSuffix)"
         let alpha = input.isNightWatch ? Constants.fpsNightAlpha : Constants.fpsDayAlpha
         let attr = NSAttributedString(
            string: fpsText,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.hint,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(input.palette.hudAccent, alphaOverride: alpha)
            ]
         )
         fpsSprite = packAttributedLine(
            attr,
            shadow: true,
            cursorY: &cursorY,
            maxStripW: maxStripW,
            maxAtlasH: logicalH,
            padX: padX,
            padY: padY,
            makeUvRect: makeUvRect,
            in: ctx
         )
      }

      // 4. Rasterize bottom-right VigiliaPreview hotkey hint strip.
      var hotkeySprite: CachedChromeSprite?
      if input.isPreviewApp {
         let hint = "1/2/3 CAM · T THEME · S SPIKE · N NIGHT · R REDACT · D DEMO"
         let alpha = input.isNightWatch ? Constants.hintNightAlpha : Constants.hintDayAlpha
         let attr = NSAttributedString(
            string: hint,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.hint,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(input.palette.hudPrimary, alphaOverride: alpha)
            ]
         )
         hotkeySprite = packAttributedLine(
            attr,
            shadow: true,
            cursorY: &cursorY,
            maxStripW: maxStripW,
            maxAtlasH: logicalH,
            padX: padX,
            padY: padY,
            makeUvRect: makeUvRect,
            in: ctx
         )
      }

      // 5. Rasterize top-left daemon standby alert strip when disconnected outside Demo Mode.
      var standbySprite: CachedChromeSprite?
      if input.connectionState == .disconnected && !input.isDemoMode {
         let pulse = Constants.standbyPulseBase + Constants.standbyPulseAmplitude * Double(sin(input.elapsedTime * Constants.standbyPulseFrequency))
         let attr = NSAttributedString(
            string: "● DAEMON LINK LOST — RECONNECTING",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.standby,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(input.palette.hudCrimson, alphaOverride: Constants.standbyAlpha * pulse)
            ]
         )
         standbySprite = packAttributedLine(
            attr,
            shadow: true,
            cursorY: &cursorY,
            maxStripW: maxStripW,
            maxAtlasH: logicalH,
            padX: padX,
            padY: padY,
            makeUvRect: makeUvRect,
            in: ctx
         )
      }

      // 6. Rasterize the three upper-sky ethereal code columns into compact blocks for smooth per-frame 3D projection.
      let skyColumns = packSkyColumnSprites(
         input: input,
         uiScale: uiScale,
         fonts: fonts,
         cursorY: &cursorY,
         maxStripW: maxStripW,
         maxAtlasH: logicalH,
         padX: padX,
         padY: padY,
         makeUvRect: makeUvRect,
         in: ctx
      )

      ctx.restoreGState()
      targetTexture.replace(
         region: MTLRegionMake2D(0, 0, pixelW, pixelH),
         mipmapLevel: 0,
         withBytes: data,
         bytesPerRow: pixelW * Constants.bytesPerPixel
      )
      atlasActiveIndex = writeIndex
      return (targetTexture, diamondUvRect, callouts, skyColumns, fpsSprite, hotkeySprite, standbySprite)
   }

   /// Resolves the palette RGBA accent corresponding to a hero citadel's semantic tone.
   private func resolveToneRGBA(_ tone: HeroCitadelTone, palette: MetropolisPalette) -> PaletteRGBA {
      switch tone {
      case .crimson:
         return palette.hudCrimson
      case .secondary:
         return palette.hudSecondary
      case .amber:
         return palette.hudAmber
      case .offline:
         return palette.hudOffline
      case .accent:
         return palette.hudAccent
      }
   }

   /// Measures and draws one single-line attributed string into the sprite atlas, advancing `cursorY`.
   private func packAttributedLine(
      _ attributed: NSAttributedString,
      shadow: Bool,
      cursorY: inout CGFloat,
      maxStripW: CGFloat,
      maxAtlasH: CGFloat,
      padX: CGFloat,
      padY: CGFloat,
      makeUvRect: (CGFloat, CGFloat, CGFloat, CGFloat) -> SIMD4<Float>,
      in ctx: CGContext
   ) -> CachedChromeSprite? {
      let line = CTLineCreateWithAttributedString(attributed)
      var ascent: CGFloat = 0.0
      var descent: CGFloat = 0.0
      var leading: CGFloat = 0.0
      let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
      let baselineOffsetY = ceil(ascent) + padY
      let stripW = min(maxStripW, ceil(lineWidth) + padX * Constants.doublePadFactor + (shadow ? Constants.shadowOffsetX : 0.0))
      let stripH = ceil(ascent + descent) + padY * Constants.doublePadFactor + (shadow ? Constants.shadowOffsetY : 0.0)
      guard cursorY + stripH + Constants.atlasGutter <= maxAtlasH else {
         return nil
      }

      let x = Constants.atlasGutter
      drawAttributedLine(attributed, at: CGPoint(x: x + padX, y: cursorY + baselineOffsetY), in: ctx, shadow: shadow)
      let uvRect = makeUvRect(x, cursorY, stripW, stripH)
      cursorY += stripH + Constants.atlasGutter
      return CachedChromeSprite(
         contentWidth: lineWidth,
         spriteWidth: stripW,
         spriteHeight: stripH,
         baselineOffsetY: baselineOffsetY,
         padX: padX,
         uvRect: uvRect
      )
   }

   /// Rasterizes up to three multi-line upper-sky code column blocks into the sprite atlas for smooth 120 Hz 3D tracking.
   private func packSkyColumnSprites(
      input: HUDFrameInput,
      uiScale: CGFloat,
      fonts: ScaledFonts,
      cursorY: inout CGFloat,
      maxStripW: CGFloat,
      maxAtlasH: CGFloat,
      padX: CGFloat,
      padY: CGFloat,
      makeUvRect: (CGFloat, CGFloat, CGFloat, CGFloat) -> SIMD4<Float>,
      in ctx: CGContext
   ) -> [CachedSkyColumnSprite] {
      let columns = buildSkyCodeLines(snapshot: input.snapshot, isRedacted: input.isRedacted)
      let nightFade: Float = input.isNightWatch ? Float(Constants.skyNightFade) : 1.0
      let lineStep = Constants.skyLineStep * uiScale
      let baseAlpha = min(Constants.skyCodeMaxAlpha, input.palette.hudCode.alpha * Constants.skyCodeAlphaBoost)
      var sprites: [CachedSkyColumnSprite] = []

      for idx in 0..<min(Constants.skyColumnAnchors.count, columns.count) {
         let lines = columns[idx]
         guard !lines.isEmpty else {
            continue
         }

         var maxLineW = Constants.skyColumnMinWidth
         var firstAscent: CGFloat = 0.0
         var lastDescent: CGFloat = 0.0
         var ctLines: [(CTLine, CGColor)] = []
         ctLines.reserveCapacity(lines.count)

         for (lineIdx, text) in lines.enumerated() {
            let edgeFade: Double = (lineIdx == 0 || lineIdx == lines.count - 1) ? Constants.skyEdgeLineFade : 1.0
            let color = cgColor(input.palette.hudCode, alphaOverride: baseAlpha * edgeFade)
            let attr = NSAttributedString(
               string: text,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.skyCode,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): color
               ]
            )
            let ctLine = CTLineCreateWithAttributedString(attr)
            var asc: CGFloat = 0.0
            var desc: CGFloat = 0.0
            let w = CGFloat(CTLineGetTypographicBounds(ctLine, &asc, &desc, nil))
            maxLineW = max(maxLineW, w)
            if lineIdx == 0 {
               firstAscent = asc
            }
            if lineIdx == lines.count - 1 {
               lastDescent = desc
            }
            ctLines.append((ctLine, color))
         }

         let baselineOffsetY = ceil(firstAscent) + padY
         let blockW = min(maxStripW, ceil(maxLineW) + padX * Constants.doublePadFactor)
         let blockH = baselineOffsetY + CGFloat(max(0, lines.count - 1)) * lineStep + ceil(lastDescent) + padY
         guard cursorY + blockH + Constants.atlasGutter <= maxAtlasH else {
            break
         }

         let x = Constants.atlasGutter
         for (lineIdx, pair) in ctLines.enumerated() {
            drawCTLineRaw(pair.0, at: CGPoint(x: x + padX, y: cursorY + baselineOffsetY + CGFloat(lineIdx) * lineStep), in: ctx)
         }

         sprites.append(
            CachedSkyColumnSprite(
               anchorIndex: idx,
               anchorWorld: Constants.skyColumnAnchors[idx],
               spriteWidth: blockW,
               spriteHeight: blockH,
               baselineOffsetY: baselineOffsetY,
               padX: padX,
               uvRect: makeUvRect(x, cursorY, blockW, blockH),
               nightFade: nightFade
            )
         )
         cursorY += blockH + Constants.atlasGutter
      }

      return sprites
   }

   // MARK: - Telemetry Stream Data Builders

   /// Builds up to `Constants.maxFleetNodesShown` flattened fleet tiles from live telemetry or fallback hero bindings.
   private func resolveFleetNodes(input: HUDFrameInput) -> [DisplayFleetNode] {
      if let snap = input.snapshot {
         var all: [NodeTelemetry] = [snap.localNode]
         all.append(contentsOf: snap.peers)
         return all.prefix(Constants.maxFleetNodesShown).map { node in
            DisplayFleetNode(
               label: node.label.uppercased(),
               status: node.status,
               cpuPercent: node.cpuPercent,
               ramPercent: node.ramPercent,
               gpuPercent: node.gpuPercent,
               activeAgents: node.activeAgents,
               isBottlenecked: node.isBottlenecked || (input.isSpikeActive && node.id.lowercased().contains("dark"))
            )
         }
      }

      return input.heroBindings.prefix(Constants.maxFleetNodesShown).map { binding in
         let status: NodeStatus = binding.isOffline ? .offline : (binding.isStandby ? .t3LinkedNoTelemetry : .online)
         let load = Double(binding.normalizedLoad) * Constants.percentToFractionDivisor
         return DisplayFleetNode(
            label: binding.displayName,
            status: status,
            cpuPercent: load,
            ramPercent: load * Constants.fallbackRamLoadRatio,
            gpuPercent: nil,
            activeAgents: status == .online ? 1 : 0,
            isBottlenecked: binding.isBottlenecked
         )
      }
   }

   /// Computes total active T3 Code agents across local and remote fleet nodes, falling back to active thread count.
   private func resolveActiveAgentCount(input: HUDFrameInput) -> Int {
      guard let snap = input.snapshot else {
         return 0
      }
      let peerSum = snap.peers.reduce(0) { $0 + $1.activeAgents }
      let nodeAgents = snap.localNode.activeAgents + peerSum
      if nodeAgents > 0 {
         return nodeAgents
      }
      return snap.mission.activeThreads.count
   }

   /// Resolves up to `Constants.maxActiveThreadsShown` display rows for active threads or Night Watch completed tasks.
   private func resolveAgentThreadRows(input: HUDFrameInput) -> [DisplayThreadRow] {
      if let snap = input.snapshot {
         if input.isNightWatch && snap.mission.activeThreads.isEmpty && !snap.mission.recentCompleted.isEmpty {
            return snap.mission.recentCompleted.prefix(Constants.maxActiveThreadsShown).enumerated().map { idx, item in
               let safeItem = input.isRedacted ? item.redacted(index: idx) : item
               return DisplayThreadRow(
                  badge: "[\(safeItem.project.uppercased())]",
                  title: safeItem.title,
                  provider: "",
                  isCompleted: true
               )
            }
         }
         if !snap.mission.activeThreads.isEmpty {
            return snap.mission.activeThreads.prefix(Constants.maxActiveThreadsShown).enumerated().map { idx, thread in
               let safe = input.isRedacted ? thread.redacted(index: idx) : thread
               let badge: String
               if let branch = safe.branch, !branch.isEmpty {
                  badge = "[\(safe.project.uppercased()) (\(branch))]"
               } else {
                  badge = "[\(safe.project.uppercased())]"
               }
               let providerText = safe.model ?? safe.provider
               return DisplayThreadRow(
                  badge: badge,
                  title: safe.title,
                  provider: providerText,
                  isCompleted: false
               )
            }
         }
         if !snap.mission.recentCompleted.isEmpty {
            return snap.mission.recentCompleted.prefix(Constants.maxActiveThreadsShown).enumerated().map { idx, item in
               let safeItem = input.isRedacted ? item.redacted(index: idx) : item
               return DisplayThreadRow(
                  badge: "[\(safeItem.project.uppercased())]",
                  title: safeItem.title,
                  provider: "",
                  isCompleted: true
               )
            }
         }
      }

      if input.isRedacted {
         return [
            DisplayThreadRow(badge: "[WORKSPACE]", title: "ACTIVE ENGINEERING SESSION 1", provider: "agent", isCompleted: false),
            DisplayThreadRow(badge: "[WORKSPACE]", title: "ACTIVE ENGINEERING SESSION 2", provider: "agent", isCompleted: false)
         ]
      }
      return [
         DisplayThreadRow(badge: "[VIGILIA (main)]", title: "Awaiting live T3 Code agent sessions", provider: "daemon", isCompleted: false)
      ]
   }

   /// Resolves up to `Constants.maxOpsRowsShown` operations stream events, synthesizing redacted or standby fallback rows when offline.
   private func resolveOpsStreamRows(input: HUDFrameInput) -> [OpsEvent] {
      if let ops = input.snapshot?.opsStream, !ops.isEmpty {
         return ops.prefix(Constants.maxOpsRowsShown).enumerated().map { idx, event in
            input.isRedacted ? event.redacted(index: idx) : event
         }
      }

      let fallbackStamp = "00:00:00"
      if input.isRedacted {
         return (1...Constants.redactedFallbackOpsCount).map { idx in
            let verbs: [OpsVerb] = [.agent, .edit, .exec, .tool, .checkpoint, .edit]
            let verb = verbs[(idx - 1) % verbs.count]
            let status: OpsStatus = idx == 1 ? .running : .ok
            return OpsEvent(
               id: "fb-red-\(idx)",
               timestamp: fallbackStamp,
               verb: verb,
               status: status,
               project: "WORKSPACE",
               summary: ""
            ).redacted(index: idx - 1)
         }
      }

      return [
         OpsEvent(id: "fb-1", timestamp: fallbackStamp, verb: .agent, status: .running, project: "VIGILIA", summary: "monitoring T3 Code live telemetry stream"),
         OpsEvent(id: "fb-2", timestamp: fallbackStamp, verb: .edit, status: .ok, project: "VIGILIA", summary: "MetropolisShaders.metal :: 4x MSAA + fwidth-filtered 3D interior mapping"),
         OpsEvent(id: "fb-3", timestamp: fallbackStamp, verb: .edit, status: .ok, project: "VIGILIA", summary: "MetropolisSceneMath.swift :: 3D optical docking ports + 64-step tubular conduits"),
         OpsEvent(id: "fb-4", timestamp: fallbackStamp, verb: .exec, status: .ok, project: "VIGILIA", summary: "swift test --package-path macos"),
         OpsEvent(id: "fb-5", timestamp: fallbackStamp, verb: .tool, status: .ok, project: "VIGILIA", summary: "t3_environment_links :: syncing peer heartbeats"),
         OpsEvent(id: "fb-6", timestamp: fallbackStamp, verb: .checkpoint, status: .ok, project: "VIGILIA", summary: "metal3 HDR pipeline ready [4x MSAA · 60fps]"),
         OpsEvent(id: "fb-7", timestamp: fallbackStamp, verb: .edit, status: .ok, project: "VIGILIA", summary: "TextRasterizer.swift :: resolution-independent 60% live HUD overlay"),
         OpsEvent(id: "fb-8", timestamp: fallbackStamp, verb: .agent, status: .ok, project: "VIGILIA", summary: "camera-auditor :: sweeping flythrough, aerial & canyon clearances nominal"),
         OpsEvent(id: "fb-9", timestamp: fallbackStamp, verb: .exec, status: .ok, project: "VIGILIA", summary: "cargo test --workspace --release (142 passed)"),
         OpsEvent(id: "fb-10", timestamp: fallbackStamp, verb: .tool, status: .ok, project: "VIGILIA", summary: "planar-reflection :: half-res obsidian wet mirror pass active"),
         OpsEvent(id: "fb-11", timestamp: fallbackStamp, verb: .edit, status: .ok, project: "VIGILIA", summary: "MetropolisRenderer.swift :: nearZ=2.5 depth precision + MSAA resolve"),
         OpsEvent(id: "fb-12", timestamp: fallbackStamp, verb: .checkpoint, status: .ok, project: "VIGILIA", summary: "dual-native macOS Metal 3 & Windows Direct3D 11 parity verified"),
         OpsEvent(id: "fb-13", timestamp: fallbackStamp, verb: .tool, status: .ok, project: "VIGILIA", summary: "bloom-pass :: dual-stage tight + wide Gaussian halation online"),
         OpsEvent(id: "fb-14", timestamp: fallbackStamp, verb: .agent, status: .ok, project: "VIGILIA", summary: "oled-guard :: +/-6px sinusoidal pixel-drift active"),
         OpsEvent(id: "fb-15", timestamp: fallbackStamp, verb: .exec, status: .ok, project: "VIGILIA", summary: "vigilia-daemon --sse-cadence 500ms --snapshot-fallback"),
         OpsEvent(id: "fb-16", timestamp: fallbackStamp, verb: .checkpoint, status: .ok, project: "VIGILIA", summary: "awaiting live SSE snapshot frames from localhost daemon")
      ]
   }

   /// Extracts an `HH:MM:SS` wall-clock substring from an ISO-8601 timestamp, returning `"--:--:--"` if malformed.
   private func extractClockTime(from timestamp: String) -> String {
      if let tIndex = timestamp.firstIndex(of: "T") {
         let afterT = timestamp.index(after: tIndex)
         let slice = timestamp[afterT...]
         if slice.count >= Constants.clockTimeLength {
            return String(slice.prefix(Constants.clockTimeLength))
         }
      }
      if timestamp.count == Constants.clockTimeLength, timestamp.contains(":") {
         return timestamp
      }
      return "--:--:--"
   }

   // MARK: - Dynamic Resolution-Scaled Font Cache

   /// Returns a cached set of `CTFont` instances quantized to `uiScale`, rebuilding only when the scale bucket changes.
   private func resolveScaledFonts(for uiScale: CGFloat) -> ScaledFonts {
      let bucket = Int((uiScale * Constants.fontScaleBucketPrecision).rounded())
      if let cachedFonts, cachedFontScaleBucket == bucket {
         return cachedFonts
      }

      let fonts = ScaledFonts(
         skyCode: Self.resolveFont(preferredName: Constants.fontRegularName, size: Constants.skyCodeFontSize * uiScale, weight: .regular),
         spireBold: Self.resolveFont(preferredName: Constants.fontBoldName, size: Constants.spireBoldFontSize * uiScale, weight: .bold),
         spireMedium: Self.resolveFont(preferredName: Constants.fontMediumName, size: Constants.spireMediumFontSize * uiScale, weight: .medium),
         missionHeadline: Self.resolveFont(preferredName: Constants.fontBoldName, size: Constants.missionHeadlineFontSize * uiScale, weight: .bold),
         missionTag: Self.resolveFont(preferredName: Constants.fontMediumName, size: Constants.missionTagFontSize * uiScale, weight: .medium),
         sectionHeader: Self.resolveFont(preferredName: Constants.fontBoldName, size: Constants.sectionHeaderFontSize * uiScale, weight: .bold),
         fleetLabel: Self.resolveFont(preferredName: Constants.fontBoldName, size: Constants.fleetLabelFontSize * uiScale, weight: .bold),
         fleetMetric: Self.resolveFont(preferredName: Constants.fontRegularName, size: Constants.fleetMetricFontSize * uiScale, weight: .regular),
         threadBold: Self.resolveFont(preferredName: Constants.fontBoldName, size: Constants.threadBoldFontSize * uiScale, weight: .semibold),
         threadRegular: Self.resolveFont(preferredName: Constants.fontRegularName, size: Constants.threadRegularFontSize * uiScale, weight: .regular),
         opsBold: Self.resolveFont(preferredName: Constants.fontBoldName, size: Constants.opsBoldFontSize * uiScale, weight: .semibold),
         opsRegular: Self.resolveFont(preferredName: Constants.fontRegularName, size: Constants.opsRegularFontSize * uiScale, weight: .regular),
         hint: Self.resolveFont(preferredName: Constants.fontMediumName, size: Constants.hintFontSize * uiScale, weight: .medium),
         standby: Self.resolveFont(preferredName: Constants.fontBoldName, size: Constants.standbyFontSize * uiScale, weight: .bold)
      )
      cachedFonts = fonts
      cachedFontScaleBucket = bucket
      return fonts
   }

   // MARK: - CoreText Drawing Utilities

   /// Draws a single plain string with the given `CTFont` and color at top-down `point`.
   private func drawTextLine(
      _ text: String,
      font: CTFont,
      color: CGColor,
      at point: CGPoint,
      in ctx: CGContext,
      shadow: Bool
   ) {
      let attributes: [NSAttributedString.Key: Any] = [
         NSAttributedString.Key(rawValue: kCTFontAttributeName as String): font,
         NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): color
      ]
      let attributed = NSAttributedString(string: text, attributes: attributes)
      drawAttributedLine(attributed, at: point, in: ctx, shadow: shadow)
   }

   /// Draws an attributed string truncated with a trailing ellipsis when its typographic width exceeds `maxWidth`.
   private func drawTruncatedAttributedLine(
      _ attributed: NSAttributedString,
      maxWidth: CGFloat,
      at point: CGPoint,
      fallbackFont: CTFont,
      in ctx: CGContext,
      shadow: Bool
   ) {
      let rawLine = CTLineCreateWithAttributedString(attributed)
      let rawWidth = CGFloat(CTLineGetTypographicBounds(rawLine, nil, nil, nil))
      if rawWidth > maxWidth, maxWidth > Constants.minTruncatableWidth {
         let ellipsisAttrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fallbackFont,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): CGColor(
               red: Constants.ellipsisColorRed,
               green: Constants.ellipsisColorGreen,
               blue: Constants.ellipsisColorBlue,
               alpha: Constants.ellipsisColorAlpha
            )
         ]
         let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: ellipsisAttrs))
         if shadow {
            let shadowAttr = makeShadowAttributedString(from: attributed)
            let shadowRaw = CTLineCreateWithAttributedString(shadowAttr)
            let shadowToken = CTLineCreateWithAttributedString(
               NSAttributedString(string: "…", attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fallbackFont,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): shadowCGColor()
               ])
            )
            let shadowFinal = CTLineCreateTruncatedLine(shadowRaw, Double(maxWidth), .end, shadowToken) ?? shadowRaw
            drawCTLineRaw(shadowFinal, at: CGPoint(x: point.x + Constants.shadowOffsetX, y: point.y + Constants.shadowOffsetY), in: ctx)
         }
         let finalLine = CTLineCreateTruncatedLine(rawLine, Double(maxWidth), .end, token) ?? rawLine
         drawCTLineRaw(finalLine, at: point, in: ctx)
      } else {
         drawAttributedLine(attributed, at: point, in: ctx, shadow: shadow)
      }
   }

   /// Draws an attributed string with a fast, crisp 1.2px offset dark shadow (eliminating slow CPU Gaussian shadow blur).
   private func drawAttributedLine(_ attributed: NSAttributedString, at topDownPoint: CGPoint, in ctx: CGContext, shadow: Bool) {
      if shadow {
         let shadowLine = CTLineCreateWithAttributedString(makeShadowAttributedString(from: attributed))
         drawCTLineRaw(
            shadowLine,
            at: CGPoint(x: topDownPoint.x + Constants.shadowOffsetX, y: topDownPoint.y + Constants.shadowOffsetY),
            in: ctx
         )
      }
      let line = CTLineCreateWithAttributedString(attributed)
      drawCTLineRaw(line, at: topDownPoint, in: ctx)
   }

   /// Renders a prebuilt `CTLine` upright inside the Y-flipped `CGContext` with an optional fast offset shadow.
   private func drawCTLine(_ line: CTLine, at topDownPoint: CGPoint, in ctx: CGContext, shadow: Bool) {
      if shadow {
         ctx.saveGState()
         ctx.setShadow(
            offset: CGSize(width: Constants.shadowOffsetX, height: Constants.shadowOffsetY),
            blur: 0.0,
            color: shadowCGColor()
         )
         ctx.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
         ctx.textPosition = topDownPoint
         CTLineDraw(line, ctx)
         ctx.restoreGState()
         return
      }
      drawCTLineRaw(line, at: topDownPoint, in: ctx)
   }

   /// Renders a `CTLine` directly at `topDownPoint` without allocating a CoreGraphics shadow layer.
   private func drawCTLineRaw(_ line: CTLine, at topDownPoint: CGPoint, in ctx: CGContext) {
      ctx.saveGState()
      ctx.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
      ctx.textPosition = topDownPoint
      CTLineDraw(line, ctx)
      ctx.restoreGState()
   }

   /// Clones an attributed string replacing its foreground color runs with the opaque obsidian shadow tint.
   private func makeShadowAttributedString(from source: NSAttributedString) -> NSAttributedString {
      let mutable = NSMutableAttributedString(attributedString: source)
      let fullRange = NSRange(location: 0, length: mutable.length)
      mutable.addAttribute(
         NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String),
         value: shadowCGColor(),
         range: fullRange
      )
      return mutable
   }

   /// Returns the obsidian shadow `CGColor` matching Windows Direct2D drop-shadow legibility.
   private func shadowCGColor() -> CGColor {
      CGColor(
         colorSpace: colorSpace,
         components: [
            Constants.shadowColorRed,
            Constants.shadowColorGreen,
            Constants.shadowColorBlue,
            Constants.shadowColorAlpha
         ]
      ) ?? CGColor.black
   }

   /// Partitions recent operations stream summaries (or standby placeholders) into three upper-sky floating text columns.
   private func buildSkyCodeLines(snapshot: VigiliaSnapshot?, isRedacted: Bool) -> [[String]] {
      if let ops = snapshot?.opsStream, !ops.isEmpty {
         let formatted = ops.prefix(Constants.skyMaxOpsEvents).map { event -> String in
            let safeEvent = isRedacted ? event.redacted(index: 0) : event
            let clipped = String(safeEvent.summary.prefix(Constants.skySummaryMaxChars))
            return "\(safeEvent.verb.rawValue) \(clipped)"
         }
         let chunkSize = max(1, (formatted.count + Constants.skyColumnCount - 1) / Constants.skyColumnCount)
         var cols: [[String]] = []
         var cursor = 0
         while cursor < formatted.count && cols.count < Constants.skyColumnCount {
            let end = min(formatted.count, cursor + chunkSize)
            cols.append(Array(formatted[cursor..<end]))
            cursor = end
         }
         while cols.count < Constants.skyColumnCount {
            cols.append([])
         }
         return cols
      }

      if isRedacted {
         return [
            [
               "EXEC build-suite --workspace",
               "EDIT WorldRenderer.swift",
               "  + interior_raycast_pbr()"
            ],
            [
               "AGENT shader-verifier",
               "  MSL 3.0 :: ggx_curtain_wall OK",
               "TOOL environment_links"
            ],
            [
               "WATCH node-omega.heartbeat",
               "  hdr: rgba16Float | 4x MSAA"
            ]
         ]
      }

      return [
         [
            "EXEC cargo test --workspace",
            "EDIT MetropolisShaders.metal",
            "  + evalInteriorRoom(fwidth-AA)"
         ],
         [
            "AGENT metal-shader-verifier",
            "  MSL 3.0 :: tubular_conduit OK",
            "TOOL t3_environment_links"
         ],
         [
            "WATCH darth.heartbeat",
            "  hdr: rgba16Float | 4x MSAA"
         ]
      ]
   }

   /// Lazily allocates or resizes the double-buffered premultiplied BGRA8 backing store for the roaming overlay cache.
   private func ensureOverlayBackingStore(pixelWidth: Int, pixelHeight: Int) {
      if overlayTextures[0] != nil && overlayTextures[1] != nil && overlayContext != nil
         && overlayPixelSize.width == pixelWidth
         && overlayPixelSize.height == pixelHeight
      {
         return
      }

      guard let (context, texA, texB) = createBackingStorePair(pixelWidth: pixelWidth, pixelHeight: pixelHeight, label: "overlay") else {
         return
      }
      self.overlayContext = context
      self.overlayTextures = [texA, texB]
      self.overlayActiveIndex = 0
      self.overlayPixelSize = (pixelWidth, pixelHeight)
   }

   /// Lazily allocates or resizes the double-buffered premultiplied BGRA8 backing store for the HUD sprite atlas.
   private func ensureAtlasBackingStore(pixelWidth: Int, pixelHeight: Int) {
      if atlasTextures[0] != nil && atlasTextures[1] != nil && atlasContext != nil
         && atlasPixelSize.width == pixelWidth
         && atlasPixelSize.height == pixelHeight
      {
         return
      }

      guard let (context, texA, texB) = createBackingStorePair(pixelWidth: pixelWidth, pixelHeight: pixelHeight, label: "sprite atlas") else {
         return
      }
      self.atlasContext = context
      self.atlasTextures = [texA, texB]
      self.atlasActiveIndex = 0
      self.atlasPixelSize = (pixelWidth, pixelHeight)
   }

   /// Allocates one CPU `CGContext` and a pair of `.shared` premultiplied BGRA8 `MTLTexture`s for lock-free double buffering.
   private func createBackingStorePair(pixelWidth: Int, pixelHeight: Int, label: String) -> (CGContext, MTLTexture, MTLTexture)? {
      let bytesPerRow = pixelWidth * Constants.bytesPerPixel
      let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
      guard let context = CGContext(
         data: nil,
         width: pixelWidth,
         height: pixelHeight,
         bitsPerComponent: Constants.bitsPerComponent,
         bytesPerRow: bytesPerRow,
         space: colorSpace,
         bitmapInfo: bitmapInfo
      ) else {
         logger.error("Failed to create CGContext for HUD \(label, privacy: .public) (\(pixelWidth)x\(pixelHeight))")
         return nil
      }

      let desc = MTLTextureDescriptor.texture2DDescriptor(
         pixelFormat: .bgra8Unorm,
         width: pixelWidth,
         height: pixelHeight,
         mipmapped: false
      )
      desc.usage = [.shaderRead]
      desc.storageMode = .shared

      guard let texA = device.makeTexture(descriptor: desc),
         let texB = device.makeTexture(descriptor: desc)
      else {
         logger.error("Failed to allocate double-buffered HUD \(label, privacy: .public) MTLTextures (\(pixelWidth)x\(pixelHeight))")
         return nil
      }

      return (context, texA, texB)
   }

   /// Converts a `PaletteRGBA` color to a `CGColor` in `colorSpace`, optionally overriding its alpha channel.
   private func cgColor(_ rgba: PaletteRGBA, alphaOverride: Double? = nil) -> CGColor {
      CGColor(
         colorSpace: colorSpace,
         components: [
            CGFloat(rgba.red),
            CGFloat(rgba.green),
            CGFloat(rgba.blue),
            CGFloat(alphaOverride ?? rgba.alpha)
         ]
      ) ?? CGColor.white
   }

   // MARK: - Bundled Font Registration

   /// Registers bundled JetBrains Mono TTF fonts from the module bundle for process-wide CoreText discovery.
   private static func registerBundledFonts(logger: Logger) {
      let bundle = Bundle(for: TextRasterizer.self)
      let fontFiles = [
         Constants.fontRegularName,
         Constants.fontMediumName,
         Constants.fontBoldName
      ]
      for name in fontFiles {
         let url = bundle.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts")
            ?? bundle.url(forResource: name, withExtension: "ttf")
         if let url {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
         } else {
            logger.debug("Bundled font \(name, privacy: .public).ttf not found in bundle; falling back to system monospace")
         }
      }
   }

   /// Resolves the named JetBrains Mono font at `size` using thread-safe CoreText APIs, falling back to system monospace.
   private static func resolveFont(preferredName: String, size: CGFloat, weight: NSFont.Weight) -> CTFont {
      let descriptor = CTFontDescriptorCreateWithNameAndSize(preferredName as CFString, size)
      let candidate = CTFontCreateWithFontDescriptor(descriptor, size, nil)
      let postScriptName = CTFontCopyPostScriptName(candidate) as String
      if postScriptName.caseInsensitiveCompare(preferredName) == .orderedSame {
         return candidate
      }
      let fallbackName = weight >= .semibold ? "Menlo-Bold" : "Menlo-Regular"
      return CTFontCreateWithName(fallbackName as CFString, size, nil)
   }
}
