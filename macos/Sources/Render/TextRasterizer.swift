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
      displaySpan: DisplaySpanViewport? = nil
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
   }
}

/// CoreText -> BGRA8 premultiplied `CGContext` -> `.shared` `MTLTexture` rasterizer for the Vigilia Metropolis HUD.
/// Dynamically scales all typography and layout spacing by `uiScale = clamp(height / 1080.0, 0.72, 2.4)` so the
/// glassless lower-left floating telemetry stream spans ~58% width x ~62% height across Retina MacBooks, 5K Studio Displays, and ultrawides.
@MainActor
public final class TextRasterizer {
   private enum Constants {
      static let maxTextureWidth = 1_600
      static let maxTextureHeight = 1_600
      static let fontRegularName = "JetBrainsMono-Regular"
      static let fontMediumName = "JetBrainsMono-Medium"
      static let fontBoldName = "JetBrainsMono-Bold"
      static let baseScreenMargin: CGFloat = 24.0
      static let minUiScale: CGFloat = 0.72
      static let maxUiScale: CGFloat = 2.40
      static let maxActiveThreadsShown = 4
      static let maxOpsRowsShown = 20
      static let minOpsRowsShown = 6
      static let maxFleetNodesShown = 5
   }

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

   private struct DisplayThreadRow {
      let badge: String
      let title: String
      let provider: String
      let isCompleted: Bool
   }

   private struct DisplayFleetNode {
      let label: String
      let status: NodeStatus
      let cpuPercent: Double
      let ramPercent: Double
      let gpuPercent: Double?
      let activeAgents: Int
      let isBottlenecked: Bool

      var peakLoadFraction: CGFloat {
         guard status == .online else { return 0.0 }
         let peak = max(cpuPercent, max(gpuPercent ?? 0.0, ramPercent))
         return CGFloat(min(1.0, max(0.0, peak / 100.0)))
      }
   }

   private let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "TextRasterizer")
   private let device: MTLDevice
   private let colorSpace: CGColorSpace

   private var texture: MTLTexture?
   private var texturePixelSize: (width: Int, height: Int) = (0, 0)
   private var bitmapContext: CGContext?
   private var cachedFonts: ScaledFonts?
   private var cachedFontScaleBucket: Int = -1

   /// Initializes the rasterizer and registers bundled JetBrains Mono fonts for this process.
   public init(device: MTLDevice) {
      self.device = device
      self.colorSpace = CGColorSpaceCreateDeviceRGB()
      Self.registerBundledFonts(logger: logger)
   }

   /// Computes the canonical resolution-independent UI scale factor for `viewportHeight`.
   public static func computeUiScale(viewportHeight: CGFloat) -> CGFloat {
      min(Constants.maxUiScale, max(Constants.minUiScale, viewportHeight / 1_080.0))
   }

   /// Releases the CPU `CGContext` and GPU `MTLTexture` backing store when the screen saver stops.
   public func releaseBackingStore() {
      bitmapContext = nil
      texture = nil
      texturePixelSize = (0, 0)
   }

   /// Rasterizes the full atmospheric Metropolis HUD into a premultiplied BGRA8 `MTLTexture`.
   public func rasterizeHUD(_ input: HUDFrameInput) -> MTLTexture? {
      let widthPoints = max(1.0, input.viewportPoints.width)
      let heightPoints = max(1.0, input.viewportPoints.height)
      let span = input.displaySpan ?? DisplaySpanViewport.singleScreen(width: Float(widthPoints), height: Float(heightPoints))
      let uiScale = Self.computeUiScale(viewportHeight: CGFloat(span.referenceHeight))
      let fonts = resolveScaledFonts(for: uiScale)
      let margin = Constants.baseScreenMargin * uiScale

      let rawPixelWidth = Int((widthPoints * input.backingScale).rounded(.up))
      let rawPixelHeight = Int((heightPoints * input.backingScale).rounded(.up))

      let clampScale = min(
         1.0,
         min(
            Double(Constants.maxTextureWidth) / Double(max(1, rawPixelWidth)),
            Double(Constants.maxTextureHeight) / Double(max(1, rawPixelHeight))
         )
      )
      let pixelWidth = max(1, Int((Double(rawPixelWidth) * clampScale).rounded(.up)))
      let pixelHeight = max(1, Int((Double(rawPixelHeight) * clampScale).rounded(.up)))

      ensureBackingStore(pixelWidth: pixelWidth, pixelHeight: pixelHeight)
      guard let context = bitmapContext, let texture, let data = context.data else {
         return nil
      }

      let effectiveScaleX = CGFloat(pixelWidth) / widthPoints
      let effectiveScaleY = CGFloat(pixelHeight) / heightPoints

      context.saveGState()
      context.clear(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

      // Flip into top-left origin in logical points so all 3D projections match top-down coordinates.
      context.translateBy(x: 0.0, y: CGFloat(pixelHeight))
      context.scaleBy(x: effectiveScaleX, y: -effectiveScaleY)
      context.setShouldAntialias(true)
      context.setAllowsAntialiasing(true)
      context.setShouldSmoothFonts(true)

      let viewportVec = SIMD2<Float>(Float(widthPoints), Float(heightPoints))

      // 1. Subtle high-altitude sky code columns
      drawSkyOpsColumns(in: context, input: input, viewport: viewportVec, uiScale: uiScale, fonts: fonts)

      // 2. Lower-left glassless ~58% x ~62% floating Mission + Fleet Load Strip + Active Agents + 16-20-row Ops Stream
      let lowerLeftReserved = drawFloatingTelemetryOverlay(in: context, input: input, uiScale: uiScale, margin: margin, fonts: fonts)

      // 3. Bottom-right subtle preview hotkey hint (VigiliaPreview only)
      let bottomRightReserved = drawPreviewHotkeyHint(in: context, input: input, uiScale: uiScale, margin: margin, fonts: fonts)

      // 4. Top-left daemon standby notice (if disconnected outside demo mode)
      let topLeftReserved: CGRect
      if input.connectionState == .disconnected && !input.isDemoMode {
         drawStandbyNotice(in: context, input: input, uiScale: uiScale, margin: margin, fonts: fonts)
         topLeftReserved = CGRect(x: 0.0, y: 0.0, width: min(widthPoints, 420.0 * uiScale), height: 56.0 * uiScale)
      } else {
         topLeftReserved = CGRect(x: 0.0, y: 0.0, width: min(widthPoints, 260.0 * uiScale), height: 42.0 * uiScale)
      }
      let topRightReserved = CGRect(
         x: max(0.0, widthPoints - 260.0 * uiScale),
         y: 0.0,
         width: min(widthPoints, 260.0 * uiScale),
         height: 42.0 * uiScale
      )

      // 5. 3D-projected hero spire callouts strictly clamped away from overlay footprint & 24pt*uiScale edges
      drawHeroSpireCallouts(
         in: context,
         input: input,
         viewport: viewportVec,
         uiScale: uiScale,
         margin: margin,
         fonts: fonts,
         reservedRects: [topLeftReserved, topRightReserved, lowerLeftReserved, bottomRightReserved]
      )

      context.restoreGState()

      texture.replace(
         region: MTLRegionMake2D(0, 0, pixelWidth, pixelHeight),
         mipmapLevel: 0,
         withBytes: data,
         bytesPerRow: pixelWidth * 4
      )
      return texture
   }

   // MARK: - Lower-Left ~60% Screen-Scale Glassless Floating Telemetry Overlay

   /// Draws the glassless lower-left floating telemetry overlay (~58% width x ~62% height) with a soft
   /// left-feathered dark gradient scrim (no card box or border):
   ///   - Prominent Mission Digest Headline
   ///   - Fleet Load Strip (CPU / RAM / GPU / Agent readouts & thin utilization bars for all fleet nodes)
   ///   - Active T3 Agents / Threads (up to 4 rows) or Night Watch LAST COMPLETED recap
   ///   - Deep Live Scrolling Code, Log & Ops Stream (16-20 color-coded rows)
   /// Returns its full occupied bounding rect so 3D spire callouts never collide with it.
   private func drawFloatingTelemetryOverlay(
      in ctx: CGContext,
      input: HUDFrameInput,
      uiScale: CGFloat,
      margin: CGFloat,
      fonts: ScaledFonts
   ) -> CGRect {
      let width = input.viewportPoints.width
      let height = input.viewportPoints.height
      let span = input.displaySpan ?? DisplaySpanViewport.singleScreen(width: Float(width), height: Float(height))
      let refWidth = CGFloat(span.referenceWidth)
      let refHeight = CGFloat(span.referenceHeight)
      let roamWidth = CGFloat(span.roamWidth)
      let roamHeight = CGFloat(span.roamHeight)
      let nightFade: Double = input.isNightWatch ? 0.72 : 1.0

      // Size ONE unified roaming overlay consistently from the primary display, constrained within the safe roaming band
      let maxOverlayW = max(320.0 * uiScale, roamWidth - margin * 2.0)
      let overlayWidth = max(320.0 * uiScale, min(refWidth * 0.56, maxOverlayW))
      let fleetNodes = resolveFleetNodes(input: input)
      let threadRows = resolveAgentThreadRows(input: input)
      let activeAgentCount = resolveActiveAgentCount(input: input)
      let opsRows = resolveOpsStreamRows(input: input)

      // Vertical rhythm scaled cleanly by uiScale
      let missionHeight: CGFloat = 26.0 * uiScale
      let fleetHeaderGap: CGFloat = 17.0 * uiScale
      let fleetColumnsPerRow = (overlayWidth >= 640.0 * uiScale || fleetNodes.count <= 3)
         ? max(1, min(fleetNodes.count, Constants.maxFleetNodesShown))
         : max(1, (fleetNodes.count + 1) / 2)
      let fleetRowCount = max(1, (fleetNodes.count + fleetColumnsPerRow - 1) / fleetColumnsPerRow)
      let fleetRowHeight: CGFloat = 38.0 * uiScale
      let fleetBlockHeight = fleetHeaderGap + CGFloat(fleetRowCount) * fleetRowHeight

      let sectionGap: CGFloat = 13.0 * uiScale
      let headerGap: CGFloat = 18.0 * uiScale
      let threadRowHeight: CGFloat = 19.5 * uiScale
      let threadsBlockHeight = headerGap + CGFloat(max(1, threadRows.count)) * threadRowHeight
      let opsRowHeight: CGFloat = 20.0 * uiScale

      // Reserve up to ~62% of primary reference height so the upper skyline and 3D citadels remain sweeping & prominent
      let targetMaxHeight = max(240.0 * uiScale, min(refHeight * 0.62 - margin, roamHeight - margin * 2.0))
      let fixedAboveOps = missionHeight + sectionGap + fleetBlockHeight + sectionGap + threadsBlockHeight + sectionGap + headerGap
      let remainingForOps = max(opsRowHeight * CGFloat(Constants.minOpsRowsShown), targetMaxHeight - fixedAboveOps)
      let fittingOpsCount = Int((remainingForOps / opsRowHeight).rounded(.down))
      let desiredOpsCount = min(Constants.maxOpsRowsShown, max(Constants.minOpsRowsShown, fittingOpsCount))
      let visibleOpsCount = min(desiredOpsCount, opsRows.count)
      let opsBlockHeight = headerGap + CGFloat(max(1, visibleOpsCount)) * opsRowHeight

      let totalContentHeight = missionHeight + sectionGap + fleetBlockHeight + sectionGap + threadsBlockHeight + sectionGap + opsBlockHeight
      let virtualOrigin = MetropolisSceneMath.roamingOverlayOrigin(
         in: span,
         overlaySize: SIMD2<Float>(Float(overlayWidth), Float(totalContentHeight)),
         margin: Float(margin),
         elapsedSeconds: Double(input.elapsedTime)
      )
      let originX = CGFloat(virtualOrigin.x - span.screenX)
      let topY = CGFloat(virtualOrigin.y - span.screenY)

      // Soft 4-sided feathered dark floating veil centered behind the roaming overlay (zero hard edges anywhere)
      let padX: CGFloat = 58.0 * uiScale
      let padY: CGFloat = 40.0 * uiScale
      let rawScrimRect = CGRect(
         x: originX - padX,
         y: topY - padY,
         width: overlayWidth + padX * 2.2,
         height: totalContentHeight + padY * 2.0
      )
      let localBounds = CGRect(x: 0.0, y: 0.0, width: width, height: height)
      guard rawScrimRect.intersects(localBounds) else {
         return .null
      }
      drawGlasslessScrim(in: ctx, rect: rawScrimRect, nightWatch: input.isNightWatch)

      var cursorY = topY + 14.0 * uiScale

      // 1. Prominent Mission Digest Headline
      drawMissionHeadline(
         in: ctx,
         input: input,
         at: CGPoint(x: originX, y: cursorY),
         maxWidth: overlayWidth,
         fonts: fonts
      )
      cursorY += missionHeight + sectionGap * 0.65

      // 2. Fleet Load Strip (CPU / RAM / GPU / Agent readouts & thin bars for all fleet nodes)
      let onlineCount = fleetNodes.filter { $0.status == .online }.count
      drawAccentHeader(
         "FLEET LOAD STRIP [\(onlineCount)/\(fleetNodes.count) ONLINE] · LIVE TELEMETRY",
         accent: input.palette.hudAccent,
         at: CGPoint(x: originX, y: cursorY),
         maxWidth: overlayWidth,
         nightFade: nightFade * 0.90,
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
      cursorY += CGFloat(fleetRowCount) * fleetRowHeight + sectionGap * 0.85

      // 3. Active T3 Agents / Threads (up to 4 rows) OR Night Watch Last Completed Recap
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
      cursorY += CGFloat(max(1, threadRows.count)) * threadRowHeight + sectionGap * 0.85

      // 4. Deep Live Scrolling Code, Log & Ops Stream (16-20 crisp timestamped rows)
      drawAccentHeader(
         "LIVE OPS // CODE, LOG & AGENT STREAM [\(visibleOpsCount) ROWS]",
         accent: input.palette.hudPrimary,
         at: CGPoint(x: originX, y: cursorY),
         maxWidth: overlayWidth,
         nightFade: nightFade * 0.88,
         fonts: fonts,
         in: ctx
      )
      cursorY += headerGap

      let displayedOps = Array(opsRows.prefix(visibleOpsCount))
      for (idx, event) in displayedOps.enumerated() {
         let y = cursorY + CGFloat(idx) * opsRowHeight
         guard y <= topY + totalContentHeight + 8.0 * uiScale else {
            break
         }
         // Newest rows stay razor-bright (0.96), older rows gently fade toward 0.48
         let ageT = displayedOps.count > 1 ? Double(idx) / Double(displayedOps.count - 1) : 0.0
         let rowAlpha = (0.96 - ageT * 0.46) * nightFade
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

      // Return exact roaming footprint clipped to local screen so 3D spire callouts dynamically dodge it
      let rawFootprint = CGRect(
         x: originX - 28.0 * uiScale,
         y: topY - 26.0 * uiScale,
         width: overlayWidth + 60.0 * uiScale,
         height: totalContentHeight + 52.0 * uiScale
      )
      return rawFootprint.intersection(localBounds)
   }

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
      let colGap: CGFloat = 14.0 * uiScale
      let colWidth = max(110.0 * uiScale, (totalWidth - colGap * CGFloat(max(0, columnsPerRow - 1))) / CGFloat(max(1, columnsPerRow)))
      let barHeight: CGFloat = 4.5 * uiScale
      let barCorner: CGFloat = 2.0 * uiScale
      let pulse = 0.65 + 0.35 * Double(sin(elapsedTime * 4.2))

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
            } else if node.peakLoadFraction >= 0.72 {
               accentRGBA = palette.hudAmber
            } else {
               accentRGBA = idx == 0 ? palette.hudAccent : palette.hudSecondary
            }
         }

         let dotAlpha = (node.isBottlenecked ? 0.98 * pulse : (node.status == .offline ? 0.75 * pulse : 0.94)) * nightFade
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
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudPrimary, alphaOverride: (node.status == .offline ? 0.58 : 0.95) * nightFade)
               ]
            )
         )
         headerAttr.append(
            NSAttributedString(
               string: "  " + statusBadge,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.fleetMetric,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(accentRGBA, alphaOverride: 0.85 * nightFade)
               ]
            )
         )
         drawTruncatedAttributedLine(headerAttr, maxWidth: colWidth, at: CGPoint(x: x, y: y), fallbackFont: fonts.fleetMetric, in: ctx, shadow: true)

         // Thin utilization bar
         let barY = y + 5.5 * uiScale
         let barRect = CGRect(x: x, y: barY, width: colWidth, height: barHeight)
         ctx.saveGState()
         let trackPath = CGPath(roundedRect: barRect, cornerWidth: barCorner, cornerHeight: barCorner, transform: nil)
         ctx.addPath(trackPath)
         ctx.setFillColor(CGColor(red: 0.14, green: 0.22, blue: 0.30, alpha: CGFloat(0.32 * nightFade)))
         ctx.fillPath()

         let fillFraction = node.peakLoadFraction
         if fillFraction > 0.01 {
            let fillWidth = max(barHeight, colWidth * fillFraction)
            let fillRect = CGRect(x: x, y: barY, width: fillWidth, height: barHeight)
            let fillPath = CGPath(roundedRect: fillRect, cornerWidth: barCorner, cornerHeight: barCorner, transform: nil)
            ctx.addPath(fillPath)
            ctx.setFillColor(cgColor(accentRGBA, alphaOverride: 0.88 * nightFade))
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
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudPrimary, alphaOverride: (node.status == .offline ? 0.45 : 0.76) * nightFade)
            ]
         )
         drawTruncatedAttributedLine(metricsAttr, maxWidth: colWidth, at: CGPoint(x: x, y: y + 22.0 * uiScale), fallbackFont: fonts.fleetMetric, in: ctx, shadow: true)
      }
   }

   private func drawGlasslessScrim(in ctx: CGContext, rect: CGRect, nightWatch: Bool) {
      let baseAlpha: CGFloat = nightWatch ? 0.56 : 0.72
      let midAlpha: CGFloat = nightWatch ? 0.40 : 0.52
      let locations: [CGFloat] = [0.0, 0.52, 0.82, 1.0]

      // Smooth elliptical 4-sided feathered veil so the roaming status block glides anywhere with zero hard edges
      let radialColors = [
         CGColor(red: 0.004, green: 0.009, blue: 0.019, alpha: baseAlpha),
         CGColor(red: 0.004, green: 0.009, blue: 0.019, alpha: midAlpha),
         CGColor(red: 0.004, green: 0.009, blue: 0.019, alpha: midAlpha * 0.32),
         CGColor(red: 0.004, green: 0.009, blue: 0.019, alpha: 0.0)
      ] as CFArray

      guard let radialGrad = CGGradient(colorsSpace: colorSpace, colors: radialColors, locations: locations),
         rect.width > 8.0,
         rect.height > 8.0
      else {
         return
      }

      ctx.saveGState()
      ctx.translateBy(x: rect.midX, y: rect.midY)
      ctx.scaleBy(x: rect.width * 0.54, y: rect.height * 0.56)
      ctx.drawRadialGradient(
         radialGrad,
         startCenter: .zero,
         startRadius: 0.0,
         endCenter: .zero,
         endRadius: 1.0,
         options: []
      )
      ctx.restoreGState()
   }

   private func drawAccentHeader(
      _ text: String,
      accent: PaletteRGBA,
      at point: CGPoint,
      maxWidth: CGFloat,
      nightFade: Double,
      fonts: ScaledFonts,
      in ctx: CGContext
   ) {
      let dotColor = cgColor(accent, alphaOverride: 0.94 * nightFade)
      let textColor = cgColor(accent, alphaOverride: 0.90 * nightFade)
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
      let pulse = 0.62 + 0.38 * Double(sin(elapsedTime * 3.8))
      let marker = row.isCompleted ? "✓ " : "● "
      let markerRGBA = row.isCompleted ? palette.hudSecondary : palette.hudAccent
      let markerAlpha = (row.isCompleted ? 0.88 : 0.94 * pulse) * nightFade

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
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudSecondary, alphaOverride: 0.90 * nightFade)
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: row.title,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.threadRegular,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudPrimary, alphaOverride: 0.93 * nightFade)
            ]
         )
      )
      if !row.provider.isEmpty {
         attributed.append(
            NSAttributedString(
               string: " · " + row.provider,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.threadRegular,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudAccent, alphaOverride: 0.72 * nightFade)
               ]
            )
         )
      }

      drawTruncatedAttributedLine(attributed, maxWidth: maxWidth, at: point, fallbackFont: fonts.threadRegular, in: ctx, shadow: true)
   }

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
      let pulse = 0.55 + 0.45 * Double(sin(elapsedTime * 5.2))
      let statusGlyph: String
      let statusRGBA: PaletteRGBA
      let statusAlpha: Double
      switch event.status {
      case .running:
         statusGlyph = "● "
         statusRGBA = palette.hudSecondary
         statusAlpha = min(1.0, rowAlpha * 1.15 * pulse)
      case .failed:
         statusGlyph = "! "
         statusRGBA = palette.hudCrimson
         statusAlpha = min(1.0, rowAlpha * 1.15)
      case .ok:
         statusGlyph = "· "
         statusRGBA = palette.hudPrimary
         statusAlpha = rowAlpha * 0.68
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
      let projectTag = "[\(event.project.prefix(14).uppercased())]"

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
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudPrimary, alphaOverride: rowAlpha * 0.58)
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: verbLabel + " ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsBold,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(verbRGBA, alphaOverride: min(1.0, rowAlpha * 1.05))
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: projectTag + " ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsRegular,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudAccent, alphaOverride: rowAlpha * 0.76)
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: event.summary,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.opsRegular,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(palette.hudPrimary, alphaOverride: rowAlpha * 0.94)
            ]
         )
      )

      drawTruncatedAttributedLine(attributed, maxWidth: maxWidth, at: point, fallbackFont: fonts.opsRegular, in: ctx, shadow: true)
   }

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

      let nightFade: Double = input.isNightWatch ? 0.72 : 1.0
      let attributed = NSMutableAttributedString()
      attributed.append(
         NSAttributedString(
            string: "// MISSION: ",
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.missionHeadline,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(input.palette.hudAccent, alphaOverride: 0.96 * nightFade)
            ]
         )
      )
      attributed.append(
         NSAttributedString(
            string: rawHeadline,
            attributes: [
               NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.missionHeadline,
               NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(input.palette.hudPrimary, alphaOverride: 0.96 * nightFade)
            ]
         )
      )
      if !modeSuffix.isEmpty {
         attributed.append(
            NSAttributedString(
               string: modeSuffix,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.missionTag,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): cgColor(input.palette.hudSecondary, alphaOverride: 0.80 * nightFade)
               ]
            )
         )
      }

      drawTruncatedAttributedLine(attributed, maxWidth: maxWidth, at: point, fallbackFont: fonts.missionTag, in: ctx, shadow: true)
   }

   private func drawPreviewHotkeyHint(
      in ctx: CGContext,
      input: HUDFrameInput,
      uiScale: CGFloat,
      margin: CGFloat,
      fonts: ScaledFonts
   ) -> CGRect {
      guard input.isPreviewApp else {
         return CGRect(
            x: max(0.0, input.viewportPoints.width - 220.0 * uiScale),
            y: max(0.0, input.viewportPoints.height - 44.0 * uiScale),
            width: 220.0 * uiScale,
            height: 44.0 * uiScale
         )
      }
      let hint = "1/2/3 CAM · T THEME · S SPIKE · N NIGHT · R REDACT · D DEMO"
      let alpha = input.isNightWatch ? 0.38 : 0.54
      let color = cgColor(input.palette.hudPrimary, alphaOverride: alpha)
      let attributes: [NSAttributedString.Key: Any] = [
         NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.hint,
         NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): color
      ]
      let line = CTLineCreateWithAttributedString(NSAttributedString(string: hint, attributes: attributes))
      let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
      let x = max(margin, input.viewportPoints.width - margin - lineWidth)
      let y = input.viewportPoints.height - margin + 2.0 * uiScale
      drawCTLine(line, at: CGPoint(x: x, y: y), in: ctx, shadow: true)

      return CGRect(
         x: max(0.0, x - 18.0 * uiScale),
         y: max(0.0, y - 26.0 * uiScale),
         width: lineWidth + margin + 18.0 * uiScale,
         height: 44.0 * uiScale
      )
   }

   // MARK: - Upper-Sky Ethereal Code Columns & Collision-Free Spire Callouts

   private func drawSkyOpsColumns(
      in ctx: CGContext,
      input: HUDFrameInput,
      viewport: SIMD2<Float>,
      uiScale: CGFloat,
      fonts: ScaledFonts
   ) {
      let anchors: [SIMD3<Float>] = [
         SIMD3<Float>(-138.0, 96.0, -16.0),
         SIMD3<Float>(34.0, 118.0, -46.0),
         SIMD3<Float>(148.0, 90.0, -42.0)
      ]

      let columns = buildSkyCodeLines(snapshot: input.snapshot, isRedacted: input.isRedacted)
      let nightFade: Double = input.isNightWatch ? 0.65 : 1.0
      let lineStep: CGFloat = 14.0 * uiScale

      for idx in 0..<min(anchors.count, columns.count) {
         let anchor = anchors[idx]
         let driftY = sin(input.elapsedTime * 0.22 + Float(idx) * 1.9) * 1.8
         let worldPos = SIMD3<Float>(anchor.x, anchor.y + driftY, anchor.z)
         guard let projected = MetropolisSceneMath.projectWorldToScreen(
            viewProjection: input.viewProjection,
            worldPoint: worldPos,
            viewportSize: viewport
         ) else {
            continue
         }
         guard projected.x > -140.0 * Float(uiScale),
            projected.x < viewport.x + 20.0 * Float(uiScale),
            projected.y > 32.0 * Float(uiScale),
            projected.y < viewport.y * 0.34
         else {
            continue
         }

         let lines = columns[idx]
         let distFade = Double(min(1.0, max(0.24, 210.0 / max(80.0, projected.depth))))
         for (lineIdx, lineText) in lines.enumerated() {
            let edgeFade: Double = (lineIdx == 0 || lineIdx == lines.count - 1) ? 0.50 : 1.0
            let alpha = input.palette.hudCode.alpha * 1.50 * distFade * edgeFade * nightFade
            let color = cgColor(input.palette.hudCode, alphaOverride: min(0.34, alpha))
            drawTextLine(
               lineText,
               font: fonts.skyCode,
               color: color,
               at: CGPoint(x: CGFloat(projected.x.rounded()), y: CGFloat(projected.y.rounded()) + CGFloat(lineIdx) * lineStep),
               in: ctx,
               shadow: false
            )
         }
      }
   }

   private func drawHeroSpireCallouts(
      in ctx: CGContext,
      input: HUDFrameInput,
      viewport: SIMD2<Float>,
      uiScale: CGFloat,
      margin: CGFloat,
      fonts: ScaledFonts,
      reservedRects: [CGRect]
   ) {
      let calloutHeight: CGFloat = 21.0 * uiScale
      let calloutGap: CGFloat = 7.0 * uiScale
      let minY = margin + 14.0 * uiScale
      let maxY = max(minY, input.viewportPoints.height - margin - 34.0 * uiScale)
      var placedRects: [CGRect] = reservedRects
      let overlayRect = reservedRects.count > 2 ? reservedRects[2] : .zero

      for node in input.heroBindings {
         let tipWorld = SIMD3<Float>(node.position.x, node.spireTop + 1.5, node.position.z)
         let labelWorld = SIMD3<Float>(node.position.x, node.spireTop + 9.0, node.position.z)
         guard let pTip = MetropolisSceneMath.projectWorldToScreen(
            viewProjection: input.viewProjection,
            worldPoint: tipWorld,
            viewportSize: viewport
         ),
            let pLbl = MetropolisSceneMath.projectWorldToScreen(
               viewProjection: input.viewProjection,
               worldPoint: labelWorld,
               viewportSize: viewport
            )
         else {
            continue
         }

         guard pLbl.x > Float(margin),
            pLbl.x < viewport.x - Float(margin),
            pTip.y > -20.0 * Float(uiScale),
            pLbl.y < viewport.y - Float(margin) - 24.0 * Float(uiScale)
         else {
            continue
         }

         let toneRGBA: PaletteRGBA
         switch node.tone {
         case .crimson:
            toneRGBA = input.palette.hudCrimson
         case .secondary:
            toneRGBA = input.palette.hudSecondary
         case .amber:
            toneRGBA = input.palette.hudAmber
         case .offline:
            toneRGBA = input.palette.hudOffline
         case .accent:
            toneRGBA = input.palette.hudAccent
         }

         let nameText = node.displayName
         let metricSuffix = " · " + node.metricsSummary
         let nameColor = (node.isBottlenecked && input.isSpikeActive)
            ? cgColor(PaletteRGBA(red: 1.0, green: 0.49, blue: 0.32, alpha: 1.0))
            : cgColor(input.palette.hudPrimary)
         let metricColor = cgColor(toneRGBA)

         let attributed = NSMutableAttributedString()
         attributed.append(
            NSAttributedString(
               string: nameText,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.spireBold,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): nameColor
               ]
            )
         )
         attributed.append(
            NSAttributedString(
               string: metricSuffix,
               attributes: [
                  NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fonts.spireMedium,
                  NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): metricColor
               ]
            )
         )

         let ctLine = CTLineCreateWithAttributedString(attributed)
         let lineWidth = CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil))

         // Clamp strictly inside 24pt*uiScale screen margins on all sides
         let lx = max(margin + 6.0 * uiScale, min(input.viewportPoints.width - margin - 6.0 * uiScale, CGFloat(pLbl.x.rounded())))
         var startX = max(margin, min(max(margin, input.viewportPoints.width - lineWidth - margin), lx - lineWidth * 0.5))
         var ly = max(minY, min(maxY, CGFloat(pLbl.y.rounded())))

         func calloutBounds(x: CGFloat, yPos: CGFloat) -> CGRect {
            CGRect(
               x: x - 6.0 * uiScale,
               y: yPos - calloutHeight,
               width: lineWidth + 12.0 * uiScale,
               height: calloutHeight + 10.0 * uiScale
            )
         }

         var resolvedRect = calloutBounds(x: startX, yPos: ly)

         // Immediately hoist callouts above the ~62% lower-left overlay footprint if they land inside it
         if !overlayRect.isEmpty && resolvedRect.intersects(overlayRect) {
            let aboveOverlayY = overlayRect.minY - calloutGap - 8.0 * uiScale
            if aboveOverlayY >= minY {
               ly = aboveOverlayY
               resolvedRect = calloutBounds(x: startX, yPos: ly)
            } else {
               let rightOfOverlayX = overlayRect.maxX + 12.0 * uiScale
               if rightOfOverlayX + lineWidth <= input.viewportPoints.width - margin {
                  startX = rightOfOverlayX
                  resolvedRect = calloutBounds(x: startX, yPos: ly)
               }
            }
         }

         // Resolve any remaining collisions against corner notices, overlay footprint, and sibling spire callouts
         var attempts = 0
         while attempts < 12 && placedRects.contains(where: { $0.intersects(resolvedRect) }) {
            let upwardCandidate = ly - (calloutHeight + calloutGap)
            let downwardCandidate = ly + (calloutHeight + calloutGap)
            if upwardCandidate >= minY && !placedRects.contains(where: { $0.intersects(calloutBounds(x: startX, yPos: upwardCandidate)) }) {
               ly = upwardCandidate
               resolvedRect = calloutBounds(x: startX, yPos: ly)
               break
            } else if downwardCandidate <= maxY && !placedRects.contains(where: { $0.intersects(calloutBounds(x: startX, yPos: downwardCandidate)) }) {
               ly = downwardCandidate
               resolvedRect = calloutBounds(x: startX, yPos: ly)
               break
            }
            if upwardCandidate >= minY {
               ly = upwardCandidate
            } else if downwardCandidate <= maxY {
               ly = downwardCandidate
            } else {
               break
            }
            resolvedRect = calloutBounds(x: startX, yPos: ly)
            attempts += 1
         }

         if placedRects.contains(where: { $0.intersects(resolvedRect) }) {
            continue
         }
         placedRects.append(resolvedRect)

         let anchorX = max(startX, min(startX + lineWidth, lx))
         let tx = max(margin, min(input.viewportPoints.width - margin, CGFloat(pTip.x.rounded())))
         let ty = max(ly + 6.0 * uiScale, min(input.viewportPoints.height - margin, CGFloat(pTip.y.rounded())))

         let leaderRGBA: PaletteRGBA
         if node.isBottlenecked || node.tone == .crimson {
            leaderRGBA = PaletteRGBA(red: 1.0, green: 0.30, blue: 0.21, alpha: 0.60)
         } else if node.isOffline {
            leaderRGBA = PaletteRGBA(red: 1.0, green: 0.32, blue: 0.27, alpha: 0.44)
         } else {
            leaderRGBA = input.palette.hudLine
         }

         let leaderEndY = min(ty, ly + 48.0 * uiScale)
         let diamondR: CGFloat = 3.5 * uiScale

         ctx.saveGState()
         ctx.setStrokeColor(cgColor(leaderRGBA))
         ctx.setLineWidth(max(1.0, 1.1 * uiScale))
         ctx.move(to: CGPoint(x: tx, y: leaderEndY))
         ctx.addLine(to: CGPoint(x: anchorX, y: ly + 5.0 * uiScale))
         ctx.strokePath()

         // Crisp scaled diamond node marker
         ctx.setFillColor(cgColor(toneRGBA))
         ctx.beginPath()
         ctx.move(to: CGPoint(x: anchorX, y: ly + 5.0 * uiScale - diamondR))
         ctx.addLine(to: CGPoint(x: anchorX + diamondR, y: ly + 5.0 * uiScale))
         ctx.addLine(to: CGPoint(x: anchorX, y: ly + 5.0 * uiScale + diamondR))
         ctx.addLine(to: CGPoint(x: anchorX - diamondR, y: ly + 5.0 * uiScale))
         ctx.closePath()
         ctx.fillPath()
         ctx.restoreGState()

         drawCTLine(ctLine, at: CGPoint(x: startX, y: ly - 4.0 * uiScale), in: ctx, shadow: true)
      }
   }

   private func drawStandbyNotice(
      in ctx: CGContext,
      input: HUDFrameInput,
      uiScale: CGFloat,
      margin: CGFloat,
      fonts: ScaledFonts
   ) {
      let pulse = 0.65 + 0.35 * Double(sin(input.elapsedTime * 3.0))
      let color = cgColor(input.palette.hudCrimson, alphaOverride: 0.90 * pulse)
      let label = "● DAEMON LINK LOST — RECONNECTING"
      drawTextLine(
         label,
         font: fonts.standby,
         color: color,
         at: CGPoint(x: margin, y: margin + 8.0 * uiScale),
         in: ctx,
         shadow: true
      )
   }

   // MARK: - Telemetry Stream Data Builders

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
         let load = Double(binding.normalizedLoad) * 100.0
         return DisplayFleetNode(
            label: binding.displayName,
            status: status,
            cpuPercent: load,
            ramPercent: load * 0.85,
            gpuPercent: nil,
            activeAgents: status == .online ? 1 : 0,
            isBottlenecked: binding.isBottlenecked
         )
      }
   }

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

   private func resolveOpsStreamRows(input: HUDFrameInput) -> [OpsEvent] {
      if let ops = input.snapshot?.opsStream, !ops.isEmpty {
         return ops.prefix(Constants.maxOpsRowsShown).enumerated().map { idx, event in
            input.isRedacted ? event.redacted(index: idx) : event
         }
      }

      let fallbackStamp = "00:00:00"
      if input.isRedacted {
         return (1...18).map { idx in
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

   private func extractClockTime(from timestamp: String) -> String {
      if let tIndex = timestamp.firstIndex(of: "T") {
         let afterT = timestamp.index(after: tIndex)
         let slice = timestamp[afterT...]
         if slice.count >= 8 {
            return String(slice.prefix(8))
         }
      }
      if timestamp.count == 8, timestamp.contains(":") {
         return timestamp
      }
      return "--:--:--"
   }

   // MARK: - Dynamic Resolution-Scaled Font Cache

   private func resolveScaledFonts(for uiScale: CGFloat) -> ScaledFonts {
      let bucket = Int((uiScale * 100.0).rounded())
      if let cachedFonts, cachedFontScaleBucket == bucket {
         return cachedFonts
      }

      let fonts = ScaledFonts(
         skyCode: Self.resolveFont(preferredName: Constants.fontRegularName, size: 10.5 * uiScale, weight: .regular),
         spireBold: Self.resolveFont(preferredName: Constants.fontBoldName, size: 12.0 * uiScale, weight: .bold),
         spireMedium: Self.resolveFont(preferredName: Constants.fontMediumName, size: 11.5 * uiScale, weight: .medium),
         missionHeadline: Self.resolveFont(preferredName: Constants.fontBoldName, size: 16.5 * uiScale, weight: .bold),
         missionTag: Self.resolveFont(preferredName: Constants.fontMediumName, size: 12.0 * uiScale, weight: .medium),
         sectionHeader: Self.resolveFont(preferredName: Constants.fontBoldName, size: 11.5 * uiScale, weight: .bold),
         fleetLabel: Self.resolveFont(preferredName: Constants.fontBoldName, size: 11.5 * uiScale, weight: .bold),
         fleetMetric: Self.resolveFont(preferredName: Constants.fontRegularName, size: 10.5 * uiScale, weight: .regular),
         threadBold: Self.resolveFont(preferredName: Constants.fontBoldName, size: 12.5 * uiScale, weight: .semibold),
         threadRegular: Self.resolveFont(preferredName: Constants.fontRegularName, size: 12.5 * uiScale, weight: .regular),
         opsBold: Self.resolveFont(preferredName: Constants.fontBoldName, size: 12.0 * uiScale, weight: .semibold),
         opsRegular: Self.resolveFont(preferredName: Constants.fontRegularName, size: 12.0 * uiScale, weight: .regular),
         hint: Self.resolveFont(preferredName: Constants.fontMediumName, size: 11.0 * uiScale, weight: .medium),
         standby: Self.resolveFont(preferredName: Constants.fontBoldName, size: 13.5 * uiScale, weight: .bold)
      )
      cachedFonts = fonts
      cachedFontScaleBucket = bucket
      return fonts
   }

   // MARK: - CoreText Drawing Utilities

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
      let line = CTLineCreateWithAttributedString(attributed)
      drawCTLine(line, at: point, in: ctx, shadow: shadow)
   }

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
      let finalLine: CTLine
      if rawWidth > maxWidth, maxWidth > 24.0 {
         let ellipsisAttrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): fallbackFont,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): CGColor(red: 0.75, green: 0.85, blue: 0.95, alpha: 0.72)
         ]
         let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: ellipsisAttrs))
         finalLine = CTLineCreateTruncatedLine(rawLine, Double(maxWidth), .end, token) ?? rawLine
      } else {
         finalLine = rawLine
      }
      drawCTLine(finalLine, at: point, in: ctx, shadow: shadow)
   }

   private func drawCTLine(_ line: CTLine, at topDownPoint: CGPoint, in ctx: CGContext, shadow: Bool) {
      ctx.saveGState()
      // CoreText renders glyphs right-side up in a Y-up text matrix; invert text matrix inside our Y-down context.
      ctx.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
      if shadow {
         ctx.setShadow(
            offset: CGSize(width: 0.0, height: 1.0),
            blur: 5.0,
            color: CGColor(red: 0.004, green: 0.010, blue: 0.022, alpha: 0.95)
         )
      }
      ctx.textPosition = topDownPoint
      CTLineDraw(line, ctx)
      ctx.restoreGState()
   }

   private func buildSkyCodeLines(snapshot: VigiliaSnapshot?, isRedacted: Bool) -> [[String]] {
      if let ops = snapshot?.opsStream, !ops.isEmpty {
         let formatted = ops.prefix(12).map { event -> String in
            let safeEvent = isRedacted ? event.redacted(index: 0) : event
            let clipped = String(safeEvent.summary.prefix(38))
            return "\(safeEvent.verb.rawValue) \(clipped)"
         }
         let chunkSize = max(1, (formatted.count + 2) / 3)
         var cols: [[String]] = []
         var cursor = 0
         while cursor < formatted.count && cols.count < 3 {
            let end = min(formatted.count, cursor + chunkSize)
            cols.append(Array(formatted[cursor..<end]))
            cursor = end
         }
         while cols.count < 3 {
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

   private func ensureBackingStore(pixelWidth: Int, pixelHeight: Int) {
      if texture != nil && bitmapContext != nil
         && texturePixelSize.width == pixelWidth
         && texturePixelSize.height == pixelHeight
      {
         return
      }

      let bytesPerRow = pixelWidth * 4
      let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
      guard let context = CGContext(
         data: nil,
         width: pixelWidth,
         height: pixelHeight,
         bitsPerComponent: 8,
         bytesPerRow: bytesPerRow,
         space: colorSpace,
         bitmapInfo: bitmapInfo
      ) else {
         logger.error("Failed to create CGContext for HUD overlay (\(pixelWidth)x\(pixelHeight))")
         return
      }

      let desc = MTLTextureDescriptor.texture2DDescriptor(
         pixelFormat: .bgra8Unorm,
         width: pixelWidth,
         height: pixelHeight,
         mipmapped: false
      )
      desc.usage = [.shaderRead]
      desc.storageMode = .shared

      guard let newTexture = device.makeTexture(descriptor: desc) else {
         logger.error("Failed to allocate HUD MTLTexture (\(pixelWidth)x\(pixelHeight))")
         return
      }

      self.bitmapContext = context
      self.texture = newTexture
      self.texturePixelSize = (pixelWidth, pixelHeight)
   }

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

   private static func registerBundledFonts(logger: Logger) {
      let bundle = Bundle(for: TextRasterizer.self)
      let fontFiles = [
         "JetBrainsMono-Regular",
         "JetBrainsMono-Medium",
         "JetBrainsMono-Bold"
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

   private static func resolveFont(preferredName: String, size: CGFloat, weight: NSFont.Weight) -> CTFont {
      if let nsFont = NSFont(name: preferredName, size: size) {
         return nsFont as CTFont
      }
      return NSFont.monospacedSystemFont(ofSize: size, weight: weight) as CTFont
   }
}
