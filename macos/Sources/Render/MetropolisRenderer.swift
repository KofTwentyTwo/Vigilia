import AppKit
import Foundation
import Metal
import MetalKit
import os
import simd
import VigiliaCore

/// Native Metal 3 `MTKViewDelegate` rendering the approved v2 Grand Mainframe Metropolis
/// with half-res planar reflections, dual-stage separable Gaussian HDR bloom, ACES Filmic tone mapping,
/// and crisp CoreText world-space telemetry callouts.
@MainActor
public final class MetropolisRenderer: NSObject, MTKViewDelegate {
   private enum Constants {
      static let tripleBufferCount = 3
      static let nearPlane: Float = MetropolisSceneMath.defaultNearPlane
      static let farPlane: Float = MetropolisSceneMath.defaultFarPlane
      static let floorHalfExtent: Float = 680.0
      static let maxOffscreenEdge = 2_048
      static let hudRefreshInterval: CFAbsoluteTime = 0.25
   }

   /// Process-wide animation epoch so all monitors inside `legacyScreenSaver` lock to the exact same camera & roaming phase.
   public static let sharedClockEpoch: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

   private struct WorldPipelines {
      let sky: MTLRenderPipelineState
      let building: MTLRenderPipelineState
      let floor: MTLRenderPipelineState?
      let highway: MTLRenderPipelineState
      let packet: MTLRenderPipelineState
      let ring: MTLRenderPipelineState
   }

   private static let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "MetropolisRenderer")
   private let device: MTLDevice
   private let commandQueue: MTLCommandQueue
   private let textRasterizer: TextRasterizer
   private let msaaSampleCount: Int

   // Pipelines (1x for half-res reflection pass; 4x MSAA with 1x fallback for main HDR world pass)
   private let reflPipelines: WorldPipelines
   private let mainPipelines: WorldPipelines
   private let bloomExtractPipeline: MTLRenderPipelineState
   private let bloomBlurPipeline: MTLRenderPipelineState
   private let compositePipeline: MTLRenderPipelineState
   private let overlayPipeline: MTLRenderPipelineState

   // Depth & Sampler States
   private let opaqueDepthState: MTLDepthStencilState
   private let transparentDepthState: MTLDepthStencilState
   private let noDepthState: MTLDepthStencilState
   private let linearClampSampler: MTLSamplerState

   // Dynamic Real-Entity GPU Geometry Buffers (rebuilt ONLY when real fleet/workload topology changes)
   private var geometryPack: MetropolisGeometryPack
   private var currentTopologySignature: String = ""
   private var cityVertexBuffer: MTLBuffer?
   private var cityIndexBuffer: MTLBuffer?
   private var ribbonVertexBuffer: MTLBuffer?
   private var ribbonIndexBuffer: MTLBuffer?
   private let floorVertexBuffer: MTLBuffer
   private let packetQuadBuffer: MTLBuffer
   private let fxQuadBuffer: MTLBuffer

   // Dynamic Triple-Buffered Translucent Data Motes
   private var packetFleet: [PacketAgentSpec]
   private var packetScratch: [PacketInstance]
   private let packetInstanceBuffers: [MTLBuffer]
   private var currentBufferIndex = 0
   private let mistPlumes: [MistPlumeSpec]

   // Resize-Aware Offscreen HDR (+ 4x MSAA Resolve) + Reflection + Bloom Render Targets
   private var drawablePixelSize: (width: Int, height: Int) = (0, 0)
   private var hdrMsaaColorTex: MTLTexture?
   private var hdrMsaaDepthTex: MTLTexture?
   private var hdrColorTex: MTLTexture?
   private var hdrDepthTex: MTLTexture?
   private var reflColorTex: MTLTexture?
   private var reflDepthTex: MTLTexture?
   private var bloomTightA: MTLTexture?
   private var bloomTightB: MTLTexture?
   private var bloomWideA: MTLTexture?
   private var bloomWideB: MTLTexture?
   private var latestHudTexture: MTLTexture?
   private var lastHudRasterTime: CFAbsoluteTime = 0

   // Runtime Simulation & Telemetry State
   private let startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
   private var lastFrameTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
   private var simulationTime: Float = 0.0
   private var smoothedBottleneck: Float = 0.0
   private var hasInitializedThermalEnvelope: Bool = false

   /// Active user settings controlling palette, redaction, FPS, and demo mode.
   public var settings: VigiliaSettings
   /// Active camera preset (Flythrough, Aerial Orbit, or Canyon Dive).
   public var cameraMode: MetropolisCameraMode = .flythrough
   /// Interactive spike override (primarily for Preview App testing).
   public var spikeOverride: Bool = false
   /// Interactive Night Watch override (primarily for Preview App testing).
   public var nightWatchOverride: Bool = false
   /// True when hosted inside the standalone `VigiliaPreview` app (enables subtle bottom-right hotkey hint).
   public var isPreviewApp: Bool = false
   /// When true, locks simulation time to `sharedClockEpoch` so multiple screens animate in exact unison.
   public var useSharedClock: Bool = false
   /// Multi-monitor panoramic span descriptor for this view (`nil` falls back to single-screen viewport).
   public var displaySpan: DisplaySpanViewport?
   /// Latest telemetry update supplied by `TelemetryClient`.
   public var telemetryUpdate: TelemetryUpdate

   /// Creates a `MetropolisRenderer` bound to `view` using the shader library inside this bundle.
   public init?(view: MTKView, settings: VigiliaSettings = VigiliaSettings()) {
      guard let device = view.device,
         let queue = device.makeCommandQueue()
      else {
         return nil
      }

      let bundle = Bundle(for: MetropolisRenderer.self)
      let library: MTLLibrary
      do {
         library = try device.makeDefaultLibrary(bundle: bundle)
      } catch {
         guard let fallbackLib = device.makeDefaultLibrary() else {
            Self.logger.error("Unable to load Metal shader library from bundle or default: \(error.localizedDescription, privacy: .public)")
            return nil
         }
         library = fallbackLib
      }

      let hdrFormat: MTLPixelFormat = .rgba16Float
      let depthFormat: MTLPixelFormat = .depth32Float
      let drawableFormat = view.colorPixelFormat
      let sampleCount = device.supportsTextureSampleCount(4) ? 4 : 1

      do {
         let singleSampleWorld = try Self.makeWorldPipelines(
            device: device,
            library: library,
            colorFormat: hdrFormat,
            depthFormat: depthFormat,
            sampleCount: 1,
            includeFloor: sampleCount == 1
         )
         self.reflPipelines = singleSampleWorld
         if sampleCount > 1 {
            self.mainPipelines = try Self.makeWorldPipelines(
               device: device,
               library: library,
               colorFormat: hdrFormat,
               depthFormat: depthFormat,
               sampleCount: sampleCount,
               includeFloor: true
            )
         } else {
            self.mainPipelines = singleSampleWorld
         }

         self.bloomExtractPipeline = try Self.makePipeline(
            device: device, library: library,
            vertex: "skyVertex", fragment: "bloomExtractFragment",
            colorFormat: hdrFormat, depthFormat: .invalid,
            sampleCount: 1,
            blendMode: .opaque, label: "BloomExtractPipeline"
         )
         self.bloomBlurPipeline = try Self.makePipeline(
            device: device, library: library,
            vertex: "skyVertex", fragment: "bloomBlurFragment",
            colorFormat: hdrFormat, depthFormat: .invalid,
            sampleCount: 1,
            blendMode: .opaque, label: "BloomBlurPipeline"
         )
         self.compositePipeline = try Self.makePipeline(
            device: device, library: library,
            vertex: "skyVertex", fragment: "compositeFragment",
            colorFormat: drawableFormat, depthFormat: .invalid,
            sampleCount: 1,
            blendMode: .opaque, label: "ACESCompositePipeline"
         )
         self.overlayPipeline = try Self.makePipeline(
            device: device, library: library,
            vertex: "overlayVertex", fragment: "overlayFragment",
            colorFormat: drawableFormat, depthFormat: .invalid,
            sampleCount: 1,
            blendMode: .premultipliedAlpha, label: "HUDOverlayPipeline"
         )
      } catch {
         Self.logger.error("Failed to create Metal render pipelines: \(error.localizedDescription, privacy: .public)")
         return nil
      }
      self.msaaSampleCount = sampleCount

      let opaqueDepthDesc = MTLDepthStencilDescriptor()
      opaqueDepthDesc.depthCompareFunction = .lessEqual
      opaqueDepthDesc.isDepthWriteEnabled = true
      let transparentDepthDesc = MTLDepthStencilDescriptor()
      transparentDepthDesc.depthCompareFunction = .lessEqual
      transparentDepthDesc.isDepthWriteEnabled = false
      let noDepthDesc = MTLDepthStencilDescriptor()
      noDepthDesc.depthCompareFunction = .always
      noDepthDesc.isDepthWriteEnabled = false

      let samplerDesc = MTLSamplerDescriptor()
      samplerDesc.minFilter = .linear
      samplerDesc.magFilter = .linear
      samplerDesc.sAddressMode = .clampToEdge
      samplerDesc.tAddressMode = .clampToEdge

      guard let opaqueDepth = device.makeDepthStencilState(descriptor: opaqueDepthDesc),
         let transparentDepth = device.makeDepthStencilState(descriptor: transparentDepthDesc),
         let noDepth = device.makeDepthStencilState(descriptor: noDepthDesc),
         let sampler = device.makeSamplerState(descriptor: samplerDesc)
      else {
         Self.logger.error("Failed to create Metal depth/sampler states")
         return nil
      }

      let geometry = MetropolisSceneMath.buildMetropolisGeometry()
      let fleet = MetropolisSceneMath.buildPacketFleet(routes: geometry.routeSamples)

      let floorExtent = Constants.floorHalfExtent
      let floorVerts: [SIMD4<Float>] = [
         SIMD4<Float>(-floorExtent, 0.0, floorExtent, 1.0),
         SIMD4<Float>(floorExtent, 0.0, floorExtent, 1.0),
         SIMD4<Float>(floorExtent, 0.0, -floorExtent, 1.0),
         SIMD4<Float>(-floorExtent, 0.0, floorExtent, 1.0),
         SIMD4<Float>(floorExtent, 0.0, -floorExtent, 1.0),
         SIMD4<Float>(-floorExtent, 0.0, -floorExtent, 1.0)
      ]

      let packetQuad: [SIMD2<Float>] = [
         SIMD2<Float>(-1.0, -1.0), SIMD2<Float>(1.0, -1.0), SIMD2<Float>(1.0, 1.0),
         SIMD2<Float>(-1.0, -1.0), SIMD2<Float>(1.0, 1.0), SIMD2<Float>(-1.0, 1.0)
      ]

      let fxQuad: [FXQuadVertexData] = [
         FXQuadVertexData(posAndUv: SIMD4<Float>(-1.0, -1.0, 0.0, 0.0)),
         FXQuadVertexData(posAndUv: SIMD4<Float>(1.0, -1.0, 1.0, 0.0)),
         FXQuadVertexData(posAndUv: SIMD4<Float>(1.0, 1.0, 1.0, 1.0)),
         FXQuadVertexData(posAndUv: SIMD4<Float>(-1.0, -1.0, 0.0, 0.0)),
         FXQuadVertexData(posAndUv: SIMD4<Float>(1.0, 1.0, 1.0, 1.0)),
         FXQuadVertexData(posAndUv: SIMD4<Float>(-1.0, 1.0, 0.0, 1.0))
      ]

      let packetBufferBytes = max(MemoryLayout<PacketInstanceData>.stride, MetropolisSceneMath.packetCount * MemoryLayout<PacketInstanceData>.stride)
      var ringBuffers: [MTLBuffer] = []
      for _ in 0..<Constants.tripleBufferCount {
         if let buf = device.makeBuffer(length: packetBufferBytes, options: .storageModeShared) {
            ringBuffers.append(buf)
         }
      }

      guard let floorVB = Self.makeBuffer(device: device, array: floorVerts),
         let pktQuadB = Self.makeBuffer(device: device, array: packetQuad),
         let fxQuadB = Self.makeBuffer(device: device, array: fxQuad),
         ringBuffers.count == Constants.tripleBufferCount
      else {
         Self.logger.error("Failed to allocate GPU geometry buffers")
         return nil
      }

      self.device = device
      self.commandQueue = queue
      self.textRasterizer = TextRasterizer(device: device)
      self.opaqueDepthState = opaqueDepth
      self.transparentDepthState = transparentDepth
      self.noDepthState = noDepth
      self.linearClampSampler = sampler
      self.geometryPack = geometry
      self.cityVertexBuffer = Self.makeBuffer(device: device, array: geometry.cityVertices)
      self.cityIndexBuffer = Self.makeBuffer(device: device, array: geometry.cityIndices)
      self.ribbonVertexBuffer = Self.makeBuffer(device: device, array: geometry.ribbonVertices)
      self.ribbonIndexBuffer = Self.makeBuffer(device: device, array: geometry.ribbonIndices)
      self.floorVertexBuffer = floorVB
      self.packetQuadBuffer = pktQuadB
      self.fxQuadBuffer = fxQuadB
      self.packetFleet = fleet
      self.packetScratch = []
      self.packetInstanceBuffers = ringBuffers
      self.mistPlumes = MetropolisSceneMath.buildMistPlumes()
      self.settings = settings
      self.telemetryUpdate = TelemetryUpdate(
         snapshot: nil,
         connectionState: settings.demoMode ? .demo : .connecting,
         lastSuccessDate: nil
      )

      super.init()
      Self.logger.info("Initialized Vigilia Metal 3 Real-Entity World (\(geometry.totalBuildingCount) real entities, \(fleet.count) motes)")
   }

   /// Updates settings at runtime (palette, redaction, FPS, demo mode).
   public func updateSettings(_ newSettings: VigiliaSettings) {
      settings = newSettings
   }

   /// Supplies the newest telemetry update from `TelemetryClient`.
   public func applyTelemetry(_ update: TelemetryUpdate) {
      telemetryUpdate = update
   }

   /// Releases all offscreen GPU render targets and HUD backing stores when the screen saver stops.
   public func releaseRenderTargets() {
      hdrMsaaColorTex = nil
      hdrMsaaDepthTex = nil
      hdrColorTex = nil
      hdrDepthTex = nil
      reflColorTex = nil
      reflDepthTex = nil
      bloomTightA = nil
      bloomTightB = nil
      bloomWideA = nil
      bloomWideB = nil
      latestHudTexture = nil
      drawablePixelSize = (0, 0)
      textRasterizer.releaseBackingStore()
   }

   // MARK: - MTKViewDelegate

   public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
      let width = max(1, Int(size.width.rounded(.down)))
      let height = max(1, Int(size.height.rounded(.down)))
      rebuildRenderTargets(width: width, height: height)
   }

   public func draw(in view: MTKView) {
      let now = CFAbsoluteTimeGetCurrent()
      let dt = Float(min(0.05, max(0.0, now - lastFrameTime)))
      lastFrameTime = now
      if useSharedClock {
         simulationTime = Float(max(0.0, now - Self.sharedClockEpoch))
      } else {
         simulationTime += dt
      }

      let width = max(1, Int(view.drawableSize.width.rounded(.down)))
      let height = max(1, Int(view.drawableSize.height.rounded(.down)))
      if drawablePixelSize.width != width || drawablePixelSize.height != height || hdrColorTex == nil {
         rebuildRenderTargets(width: width, height: height)
      }

      guard let drawable = view.currentDrawable,
         let hdrColor = hdrColorTex,
         let hdrDepth = hdrDepthTex,
         let reflColor = reflColorTex,
         let reflDepth = reflDepthTex,
         let tightA = bloomTightA,
         let tightB = bloomTightB,
         let wideA = bloomWideA,
         let wideB = bloomWideB,
         let commandBuffer = commandQueue.makeCommandBuffer()
      else {
         return
      }

      // 1. Resolve live or demo snapshot & effective visual modes
      let effectiveSnapshot: VigiliaSnapshot?
      if settings.demoMode {
         effectiveSnapshot = DemoSnapshotGenerator.makeSnapshot(
            elapsedSeconds: Double(simulationTime),
            spike: spikeOverride,
            nightWatch: nightWatchOverride,
            redacted: settings.redactedMode
         )
      } else if let live = telemetryUpdate.snapshot {
         effectiveSnapshot = settings.redactedMode ? live.redactedCopy() : live
      } else {
         effectiveSnapshot = nil
      }

      let isNightWatch = nightWatchOverride || (effectiveSnapshot?.mode == .nightWatch)
      let nightFactor: Float = isNightWatch ? 1.0 : 0.0
      let luminanceScale: Float = isNightWatch ? MetropolisPalette.nightWatchLuminanceMultiplier : 1.0
      let basePalette = MetropolisPalette.palette(for: settings.paletteId)
      let hudPalette = basePalette.appliedForNightWatch(isNightWatch)

      let heroBindings: [HeroCitadelBinding]
      if let snap = effectiveSnapshot {
         heroBindings = MetropolisSceneMath.bindHeroCitadels(from: snap)
      } else {
         let standby = DemoSnapshotGenerator.makeSnapshot(elapsedSeconds: Double(simulationTime), redacted: settings.redactedMode)
         heroBindings = MetropolisSceneMath.bindHeroCitadels(from: standby)
      }

      let darkHorseBinding = heroBindings.count > 1 ? heroBindings[1] : nil
      let darthOffline = heroBindings.count > 4 && heroBindings[4].isOffline
      let targetBottleneck: Float
      if spikeOverride {
         targetBottleneck = 1.0
      } else if let dh = darkHorseBinding {
         if dh.isBottlenecked {
            targetBottleneck = 1.0
         } else if dh.isStandby || dh.isOffline {
            targetBottleneck = 0.0
         } else {
            let ramp = min(1.0, max(0.0, (dh.normalizedLoad - 0.78) / 0.12))
            targetBottleneck = ramp * ramp * (3.0 - 2.0 * ramp) * 0.55
         }
      } else {
         targetBottleneck = 0.0
      }

      if !hasInitializedThermalEnvelope {
         smoothedBottleneck = targetBottleneck
         hasInitializedThermalEnvelope = true
      } else {
         let rate: Float = targetBottleneck > smoothedBottleneck ? 0.85 : 0.42
         let alpha = 1.0 - exp(-dt * rate)
         smoothedBottleneck += (targetBottleneck - smoothedBottleneck) * alpha
         if smoothedBottleneck < 0.002 && targetBottleneck <= 0.0 {
            smoothedBottleneck = 0.0
         }
      }
      let bottleneckActive = smoothedBottleneck
      let spikeAmp: Float = spikeOverride ? 1.0 : 0.0

      // 2. Rebuild real-entity world buffers ONLY if topology changed, then update translucent data motes
      let signature = MetropolisSceneMath.topologySignature(for: heroBindings)
      if signature != currentTopologySignature {
         let rebuilt = MetropolisSceneMath.buildDynamicWorldGeometry(from: heroBindings)
         geometryPack = rebuilt
         cityVertexBuffer = Self.makeBuffer(device: device, array: rebuilt.cityVertices)
         cityIndexBuffer = Self.makeBuffer(device: device, array: rebuilt.cityIndices)
         ribbonVertexBuffer = Self.makeBuffer(device: device, array: rebuilt.ribbonVertices)
         ribbonIndexBuffer = Self.makeBuffer(device: device, array: rebuilt.ribbonIndices)
         packetFleet = MetropolisSceneMath.buildPacketFleet(routes: rebuilt.routeSamples)
         currentTopologySignature = signature
      }

      MetropolisSceneMath.updatePacketInstances(
         fleet: packetFleet,
         routes: geometryPack.routeSamples,
         time: simulationTime,
         palette: basePalette,
         bottleneckIntensity: bottleneckActive,
         spikeAmp: spikeAmp,
         nightFactor: nightFactor,
         output: &packetScratch
      )
      currentBufferIndex = (currentBufferIndex + 1) % Constants.tripleBufferCount
      let activePacketBuffer = packetInstanceBuffers[currentBufferIndex]
      if !packetScratch.isEmpty {
         packetScratch.withUnsafeBytes { rawBytes in
            if let basePtr = rawBytes.baseAddress {
               let copyBytes = min(rawBytes.count, activePacketBuffer.length)
               activePacketBuffer.contents().copyMemory(from: basePtr, byteCount: copyBytes)
            }
         }
      }

      // 3. Camera matrices (Metal right-handed NDC z in [0, 1]) with adaptive canvas zoom-out & seamless off-axis projection
      let logicalBoundsW = Float(max(1.0, view.bounds.width))
      let logicalBoundsH = Float(max(1.0, view.bounds.height))
      let activeSpan = displaySpan ?? DisplaySpanViewport.singleScreen(width: logicalBoundsW, height: logicalBoundsH)
      let basePose = MetropolisSceneMath.cameraPose(at: simulationTime, mode: cameraMode)
      let pose = MetropolisSceneMath.zoomedCameraPose(basePose, for: activeSpan)
      let proj = MetropolisSceneMath.perspectiveMetalOffAxis(
         fovRadians: pose.fovDegrees * Float.pi / 180.0,
         span: activeSpan,
         nearZ: Constants.nearPlane,
         farZ: Constants.farPlane
      )
      let viewMat = MetropolisSceneMath.lookAt(eye: pose.eye, target: pose.target)
      let vp = simd_mul(proj, viewMat)
      let invVP = simd_inverse(vp)
      let driftClock = useSharedClock ? max(0.0, now - Self.sharedClockEpoch) : (now - startTime)
      let oledDrift = MetropolisSceneMath.oledPixelDriftOffset(elapsedSeconds: driftClock)

      var reflUniforms = makeFrameUniforms(
         vp: vp, invVP: invVP, camPos: pose.eye, mirrorY: -1.0,
         spikeAmp: spikeAmp, nightFactor: nightFactor, bottleneck: bottleneckActive,
         luminanceScale: luminanceScale, palette: basePalette,
         viewportPx: SIMD2<Float>(Float(width), Float(height)), driftPx: oledDrift
      )
      var mainUniforms = makeFrameUniforms(
         vp: vp, invVP: invVP, camPos: pose.eye, mirrorY: 1.0,
         spikeAmp: spikeAmp, nightFactor: nightFactor, bottleneck: bottleneckActive,
         luminanceScale: luminanceScale, palette: basePalette,
         viewportPx: SIMD2<Float>(Float(width), Float(height)), driftPx: oledDrift
      )

      // 4. PASS 1: Half-Resolution Planar Reflection Pass (mirrored across Y = 0, 1x non-MSAA)
      encodeWorldPass(
         commandBuffer: commandBuffer,
         colorTarget: reflColor,
         resolveTarget: nil,
         depthTarget: reflDepth,
         pipelines: reflPipelines,
         reflectionTexture: nil,
         uniforms: &reflUniforms,
         packetBuffer: activePacketBuffer,
         cameraPosition: pose.eye,
         palette: basePalette,
         heroBindings: heroBindings,
         bottleneckActive: bottleneckActive,
         darthOffline: darthOffline,
         spikeAmp: spikeAmp,
         nightFactor: nightFactor,
         label: "PlanarReflectionPass"
      )

      // 5. PASS 2: Full-Resolution HDR Main World Pass (4x MSAA resolving cleanly into non-MSAA hdrColor)
      let mainColorTarget = (msaaSampleCount > 1 ? hdrMsaaColorTex : nil) ?? hdrColor
      let mainResolveTarget: MTLTexture? = (msaaSampleCount > 1 && hdrMsaaColorTex != nil) ? hdrColor : nil
      let mainDepthTarget = (msaaSampleCount > 1 ? hdrMsaaDepthTex : nil) ?? hdrDepth
      encodeWorldPass(
         commandBuffer: commandBuffer,
         colorTarget: mainColorTarget,
         resolveTarget: mainResolveTarget,
         depthTarget: mainDepthTarget,
         pipelines: mainPipelines,
         reflectionTexture: reflColor,
         uniforms: &mainUniforms,
         packetBuffer: activePacketBuffer,
         cameraPosition: pose.eye,
         palette: basePalette,
         heroBindings: heroBindings,
         bottleneckActive: bottleneckActive,
         darthOffline: darthOffline,
         spikeAmp: spikeAmp,
         nightFactor: nightFactor,
         label: "HDRMainWorldPass"
      )

      // 6. PASS 3: Dual-Stage Separable Gaussian HDR Bloom
      encodeBloomPasses(
         commandBuffer: commandBuffer,
         hdrSource: hdrColor,
         tightA: tightA,
         tightB: tightB,
         wideA: wideA,
         wideB: wideB
      )

      // 7. Refresh CoreText HUD texture at lightweight 4 Hz cadence (prevents multi-monitor main-thread contention)
      if latestHudTexture == nil || (now - lastHudRasterTime) >= Constants.hudRefreshInterval {
         let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
         let logicalSize = CGSize(
            width: max(1.0, view.bounds.width),
            height: max(1.0, view.bounds.height)
         )
         let hudInput = HUDFrameInput(
            viewProjection: vp,
            viewportPoints: logicalSize,
            backingScale: scale,
            palette: hudPalette,
            snapshot: effectiveSnapshot,
            heroBindings: heroBindings,
            connectionState: settings.demoMode ? .demo : telemetryUpdate.connectionState,
            elapsedTime: simulationTime,
            isNightWatch: isNightWatch,
            isRedacted: settings.redactedMode,
            isDemoMode: settings.demoMode,
            isSpikeActive: spikeOverride,
            isPreviewApp: isPreviewApp,
            displaySpan: activeSpan
         )
         latestHudTexture = textRasterizer.rasterizeHUD(hudInput)
         lastHudRasterTime = now
      }

      // 8. PASS 4 & 5: ACES Filmic / EDR HDR Composite + CoreText HUD Overlay (with OLED Pixel Drift)
      let finalPassDesc = MTLRenderPassDescriptor()
      finalPassDesc.colorAttachments[0].texture = drawable.texture
      finalPassDesc.colorAttachments[0].loadAction = .dontCare
      finalPassDesc.colorAttachments[0].storeAction = .store

      if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: finalPassDesc) {
         encoder.label = "ACESCompositeAndHUDOverlay"
         encoder.setDepthStencilState(noDepthState)

         let isExtendedLinear = view.colorPixelFormat == .rgba16Float
         let rawEdr = Float(view.window?.screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0)
         let edrHeadroom: Float = isExtendedLinear ? max(1.0, rawEdr) : 1.0

         var compUniforms = MetropolisCompositeUniforms(
            resolution: SIMD2<Float>(Float(width), Float(height)),
            time: simulationTime,
            nightFactor: nightFactor,
            luminanceScale: luminanceScale,
            edrHeadroom: edrHeadroom,
            isExtendedLinear: isExtendedLinear ? 1.0 : 0.0,
            padding2: 0.0,
            virtualUvRect: activeSpan.virtualUvRect
         )
         encoder.setRenderPipelineState(compositePipeline)
         encoder.setFragmentBytes(&compUniforms, length: MemoryLayout<MetropolisCompositeUniforms>.stride, index: 0)
         encoder.setFragmentTexture(hdrColor, index: 0)
         encoder.setFragmentTexture(tightA, index: 1)
         encoder.setFragmentTexture(wideB, index: 2)
         encoder.setFragmentSamplerState(linearClampSampler, index: 0)
         encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

         if let hudTex = latestHudTexture {
            let uiEdrScale: Float = isExtendedLinear ? (edrHeadroom > 1.05 ? min(1.30, 1.0 + (edrHeadroom - 1.0) * 0.14) : 1.0) : 0.0
            var overlayUniforms = MetropolisOverlayUniforms(
               uvShift: SIMD2<Float>(oledDrift.x / Float(width), oledDrift.y / Float(height)),
               opacity: 1.0,
               edrUiScale: uiEdrScale
            )
            encoder.setRenderPipelineState(overlayPipeline)
            encoder.setFragmentBytes(&overlayUniforms, length: MemoryLayout<MetropolisOverlayUniforms>.stride, index: 0)
            encoder.setFragmentTexture(hudTex, index: 0)
            encoder.setFragmentSamplerState(linearClampSampler, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
         }

         encoder.endEncoding()
      }

      commandBuffer.present(drawable)
      commandBuffer.commit()
   }

   // MARK: - Render Passes

   private func encodeWorldPass(
      commandBuffer: MTLCommandBuffer,
      colorTarget: MTLTexture,
      resolveTarget: MTLTexture?,
      depthTarget: MTLTexture,
      pipelines: WorldPipelines,
      reflectionTexture: MTLTexture?,
      uniforms: inout MetropolisFrameUniforms,
      packetBuffer: MTLBuffer,
      cameraPosition: SIMD3<Float>,
      palette: MetropolisPalette,
      heroBindings: [HeroCitadelBinding],
      bottleneckActive: Float,
      darthOffline: Bool,
      spikeAmp: Float,
      nightFactor: Float,
      label: String
   ) {
      let passDesc = MTLRenderPassDescriptor()
      passDesc.colorAttachments[0].texture = colorTarget
      passDesc.colorAttachments[0].loadAction = .clear
      if let resolveTarget {
         passDesc.colorAttachments[0].resolveTexture = resolveTarget
         passDesc.colorAttachments[0].storeAction = .multisampleResolve
      } else {
         passDesc.colorAttachments[0].storeAction = .store
      }
      passDesc.colorAttachments[0].clearColor = MTLClearColorMake(0.0, 0.0, 0.0, 1.0)
      passDesc.depthAttachment.texture = depthTarget
      passDesc.depthAttachment.loadAction = .clear
      passDesc.depthAttachment.storeAction = .dontCare
      passDesc.depthAttachment.clearDepth = 1.0

      guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: passDesc) else {
         return
      }
      encoder.label = label
      encoder.setFrontFacing(.counterClockwise)

      let isMainPass = uniforms.flags.x > 0.0
      let uniformsLen = MemoryLayout<MetropolisFrameUniforms>.stride

      // 1. Pitch-obsidian night sky dome
      encoder.setRenderPipelineState(pipelines.sky)
      encoder.setDepthStencilState(noDepthState)
      encoder.setCullMode(.none)
      encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

      // 2. Opaque real-entity fleet citadels & active workload/service pavilions (ZERO filler, ZERO solid highway decks)
      encoder.setRenderPipelineState(pipelines.building)
      encoder.setDepthStencilState(opaqueDepthState)
      encoder.setCullMode(isMainPass ? .back : .front)
      encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
      encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)

      if let cityVB = cityVertexBuffer, let cityIB = cityIndexBuffer, !geometryPack.cityIndices.isEmpty {
         encoder.setVertexBuffer(cityVB, offset: 0, index: 0)
         encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: geometryPack.cityIndices.count,
            indexType: .uint32,
            indexBuffer: cityIB,
            indexBufferOffset: 0
         )
      }

      // 3. Wet obsidian PCB floor with soft blurred reflection (main pass only)
      if isMainPass, let reflectionTexture, let floorPipeline = pipelines.floor {
         encoder.setRenderPipelineState(floorPipeline)
         encoder.setCullMode(.none)
         encoder.setVertexBuffer(floorVertexBuffer, offset: 0, index: 0)
         encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
         encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
         encoder.setFragmentTexture(reflectionTexture, index: 0)
         encoder.setFragmentSamplerState(linearClampSampler, index: 0)
         encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
      }

      // 4. Transparent, unstructured gossamer energy links strictly between real active entities
      encoder.setRenderPipelineState(pipelines.highway)
      encoder.setDepthStencilState(transparentDepthState)
      encoder.setCullMode(.none)
      if let ribbonVB = ribbonVertexBuffer, let ribbonIB = ribbonIndexBuffer, !geometryPack.ribbonIndices.isEmpty {
         encoder.setVertexBuffer(ribbonVB, offset: 0, index: 0)
         encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
         encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
         encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: geometryPack.ribbonIndices.count,
            indexType: .uint32,
            indexBuffer: ribbonIB,
            indexBufferOffset: 0
         )
      }

      // 5. Restrained translucent drifting data motes along active entity links
      if !packetFleet.isEmpty {
         encoder.setRenderPipelineState(pipelines.packet)
         encoder.setVertexBuffer(packetQuadBuffer, offset: 0, index: 0)
         encoder.setVertexBuffer(packetBuffer, offset: 0, index: 1)
         encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 2)
         encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: packetFleet.count)
      }

      // 6. Holographic FX: Dark Horse shockwaves, Workstation orbitals, god-rays, mist plumes, Darth beacon
      encoder.setRenderPipelineState(pipelines.ring)
      encoder.setVertexBuffer(fxQuadBuffer, offset: 0, index: 0)
      encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
      encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)

      // 6a. Dark Horse molten crimson shockwave vortex rings (silky-smooth fade-in/fade-out — never abrupt pop!)
      if (bottleneckActive > 0.004 || spikeAmp > 0.05), heroBindings.count > 1 {
         let dh = heroBindings[1]
         let dhR = max(0.70, dh.radius / 9.5)
         let smoothFade = bottleneckActive * bottleneckActive * (3.0 - 2.0 * bottleneckActive)
         let radiusScale = (0.78 + 0.22 * smoothFade) * dhR
         let dhSpecs: [(y: Float, r: Float, tx: Float, tz: Float, p: Float)] = [
            (dh.height * 0.36, (34.0 + spikeAmp * 6.0) * radiusScale, 0.04, -0.05, 0.0),
            (dh.height * 0.42, (44.0 + spikeAmp * 8.0) * radiusScale, -0.05, 0.04, 1.0),
            (dh.height * 0.49, (27.0 + spikeAmp * 5.0) * radiusScale, 0.03, 0.03, 2.0)
         ]
         for rg in dhSpecs {
            let model = MetropolisSceneMath.horizontalRingMatrix(
               center: SIMD3<Float>(dh.position.x, rg.y, dh.position.z),
               radius: rg.r,
               tiltX: rg.tx,
               tiltZ: rg.tz
            )
            drawFXQuad(
               encoder: encoder,
               model: model,
               colorA: palette.crimson,
               colorB: SIMD3<Float>(1.0, 0.24, 0.03),
               param: rg.p,
               fxType: 0.0
            )
         }
      }

      // 6b. Workstation spinning cyan orbital halos scaled to local host hardware tower dimensions
      if let ws = heroBindings.first {
         let wsR = max(0.70, ws.radius / 9.5)
         let wsSpecs: [(y: Float, r: Float, tx: Float, tz: Float, p: Float)] = [
            (ws.height * 0.90, 14.0 * wsR, 0.18, -0.14, 0.0),
            (ws.height * 0.95, 11.4 * wsR, -0.22, 0.16, 1.4),
            (ws.height * 0.85, 16.0 * wsR, 0.08, 0.10, 2.8)
         ]
         for rg in wsSpecs {
            let model = MetropolisSceneMath.horizontalRingMatrix(
               center: SIMD3<Float>(ws.position.x, rg.y, ws.position.z),
               radius: rg.r,
               tiltX: rg.tx,
               tiltZ: rg.tz
            )
            drawFXQuad(
               encoder: encoder,
               model: model,
               colorA: palette.primary,
               colorB: palette.bright,
               param: rg.p,
               fxType: 1.0
            )
         }
      }

      // 6c & 6d. Diagonal volumetric god-rays & low-altitude ground mist plumes (main pass)
      if isMainPass {
         for ray in MetropolisSceneMath.godRays {
            let model = MetropolisSceneMath.godRayMatrix(spec: ray, cameraPosition: cameraPosition)
            drawFXQuad(
               encoder: encoder,
               model: model,
               colorA: palette.godRayColor,
               colorB: palette.bright,
               param: ray.intensity * (1.0 - nightFactor * 0.3),
               fxType: 2.0
            )
         }

         for plume in mistPlumes {
            let tint: SIMD3<Float>
            switch plume.tint {
            case .crimson:
               tint = SIMD3<Float>(palette.crimson.x * 0.55, palette.crimson.y * 0.32, palette.crimson.z * 0.22)
            case .bright:
               tint = SIMD3<Float>(palette.bright.x * 0.34, palette.bright.y * 0.42, palette.bright.z * 0.50)
            case .primary:
               tint = SIMD3<Float>(palette.primary.x * 0.30, palette.primary.y * 0.35, palette.primary.z * 0.42)
            case .secondary:
               tint = SIMD3<Float>(palette.secondary.x * 0.24, palette.secondary.y * 0.38, palette.secondary.z * 0.32)
            case .fog:
               tint = SIMD3<Float>(palette.skyHorizon.x * 1.15, palette.skyHorizon.y * 1.25, palette.skyHorizon.z * 1.35)
            }
            let model = MetropolisSceneMath.billboardMatrix(
               position: plume.position,
               cameraPosition: cameraPosition,
               scaleX: plume.scale,
               scaleY: plume.scale * 0.52
            )
            drawFXQuad(
               encoder: encoder,
               model: model,
               colorA: tint,
               colorB: tint,
               param: plume.seed,
               fxType: 3.0
            )
         }
      }

      // 6e. Darth outer-rim ghost lattice pulsing red aviation beacon (only when Slot 4 is genuinely offline)
      if darthOffline {
         let beaconModel = MetropolisSceneMath.billboardMatrix(
            position: SIMD3<Float>(122.0, 67.4, -64.0),
            cameraPosition: cameraPosition,
            scaleX: 13.5,
            scaleY: 13.5
         )
         drawFXQuad(
            encoder: encoder,
            model: beaconModel,
            colorA: SIMD3<Float>(1.0, 0.12, 0.05),
            colorB: SIMD3<Float>(1.0, 0.85, 0.80),
            param: 1.0,
            fxType: 4.0
         )
      }

      encoder.endEncoding()
   }

   private func drawFXQuad(
      encoder: MTLRenderCommandEncoder,
      model: simd_float4x4,
      colorA: SIMD3<Float>,
      colorB: SIMD3<Float>,
      param: Float,
      fxType: Float
   ) {
      var fxUniforms = MetropolisFXUniforms(
         modelMatrix: model,
         colorAAndParam: SIMD4<Float>(colorA.x, colorA.y, colorA.z, param),
         colorBAndType: SIMD4<Float>(colorB.x, colorB.y, colorB.z, fxType)
      )
      let fxLen = MemoryLayout<MetropolisFXUniforms>.stride
      encoder.setVertexBytes(&fxUniforms, length: fxLen, index: 2)
      encoder.setFragmentBytes(&fxUniforms, length: fxLen, index: 1)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
   }

   private func encodeBloomPasses(
      commandBuffer: MTLCommandBuffer,
      hdrSource: MTLTexture,
      tightA: MTLTexture,
      tightB: MTLTexture,
      wideA: MTLTexture,
      wideB: MTLTexture
   ) {
      // 1. Bright-pass extract -> tightA
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: tightA,
         pipeline: bloomExtractPipeline,
         source: hdrSource,
         blurDirection: nil,
         label: "BloomBrightPass"
      )

      // 2. Tight separable Gaussian blur (H -> tightB, V -> tightA)
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: tightB,
         pipeline: bloomBlurPipeline,
         source: tightA,
         blurDirection: SIMD2<Float>(1.35 / Float(max(1, tightA.width)), 0.0),
         label: "BloomTightBlurH"
      )
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: tightA,
         pipeline: bloomBlurPipeline,
         source: tightB,
         blurDirection: SIMD2<Float>(0.0, 1.35 / Float(max(1, tightA.height))),
         label: "BloomTightBlurV"
      )

      // 3. Wide atmospheric halation blur (2x H/V at 1/8 resolution)
      let wideInvW = 1.0 / Float(max(1, wideA.width))
      let wideInvH = 1.0 / Float(max(1, wideA.height))

      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: wideA,
         pipeline: bloomBlurPipeline,
         source: tightA,
         blurDirection: SIMD2<Float>(1.6 * wideInvW, 0.0),
         label: "BloomWideBlurH1"
      )
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: wideB,
         pipeline: bloomBlurPipeline,
         source: wideA,
         blurDirection: SIMD2<Float>(0.0, 1.6 * wideInvH),
         label: "BloomWideBlurV1"
      )
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: wideA,
         pipeline: bloomBlurPipeline,
         source: wideB,
         blurDirection: SIMD2<Float>(2.2 * wideInvW, 0.0),
         label: "BloomWideBlurH2"
      )
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: wideB,
         pipeline: bloomBlurPipeline,
         source: wideA,
         blurDirection: SIMD2<Float>(0.0, 2.2 * wideInvH),
         label: "BloomWideBlurV2"
      )
   }

   private func encodeFullscreenPostPass(
      commandBuffer: MTLCommandBuffer,
      target: MTLTexture,
      pipeline: MTLRenderPipelineState,
      source: MTLTexture,
      blurDirection: SIMD2<Float>?,
      label: String
   ) {
      let desc = MTLRenderPassDescriptor()
      desc.colorAttachments[0].texture = target
      desc.colorAttachments[0].loadAction = .dontCare
      desc.colorAttachments[0].storeAction = .store

      guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: desc) else {
         return
      }
      encoder.label = label
      encoder.setRenderPipelineState(pipeline)
      encoder.setDepthStencilState(noDepthState)
      if let dir = blurDirection {
         var blurUniforms = MetropolisBlurUniforms(texelDirection: dir, padding: .zero)
         encoder.setFragmentBytes(&blurUniforms, length: MemoryLayout<MetropolisBlurUniforms>.stride, index: 0)
      }
      encoder.setFragmentTexture(source, index: 0)
      encoder.setFragmentSamplerState(linearClampSampler, index: 0)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
      encoder.endEncoding()
   }

   // MARK: - Helpers

   private func makeFrameUniforms(
      vp: simd_float4x4,
      invVP: simd_float4x4,
      camPos: SIMD3<Float>,
      mirrorY: Float,
      spikeAmp: Float,
      nightFactor: Float,
      bottleneck: Float,
      luminanceScale: Float,
      palette: MetropolisPalette,
      viewportPx: SIMD2<Float>,
      driftPx: SIMD2<Float>
   ) -> MetropolisFrameUniforms {
      MetropolisFrameUniforms(
         viewProjection: vp,
         invViewProjection: invVP,
         cameraPosAndTime: SIMD4<Float>(camPos.x, camPos.y, camPos.z, simulationTime),
         flags: SIMD4<Float>(mirrorY, spikeAmp, nightFactor, bottleneck),
         skyZenithAndPadding: SIMD4<Float>(palette.skyZenith.x, palette.skyZenith.y, palette.skyZenith.z, luminanceScale),
         skyHorizonAndPadding: SIMD4<Float>(palette.skyHorizon.x, palette.skyHorizon.y, palette.skyHorizon.z, 0.0),
         fogColorAndPadding: SIMD4<Float>(palette.fogColor.x, palette.fogColor.y, palette.fogColor.z, 0.0),
         metalBaseAndPadding: SIMD4<Float>(palette.metalBase.x, palette.metalBase.y, palette.metalBase.z, 0.0),
         floorBaseAndPadding: SIMD4<Float>(palette.floorBase.x, palette.floorBase.y, palette.floorBase.z, 0.0),
         primaryAndPadding: SIMD4<Float>(palette.primary.x, palette.primary.y, palette.primary.z, 0.0),
         brightAndPadding: SIMD4<Float>(palette.bright.x, palette.bright.y, palette.bright.z, 0.0),
         secondaryAndPadding: SIMD4<Float>(palette.secondary.x, palette.secondary.y, palette.secondary.z, 0.0),
         amberAndPadding: SIMD4<Float>(palette.amber.x, palette.amber.y, palette.amber.z, 0.0),
         crimsonAndPadding: SIMD4<Float>(palette.crimson.x, palette.crimson.y, palette.crimson.z, 0.0),
         viewportAndDrift: SIMD4<Float>(viewportPx.x, viewportPx.y, driftPx.x, driftPx.y)
      )
   }

   private func rebuildRenderTargets(width: Int, height: Int) {
      let safeW = max(16, width)
      let safeH = max(16, height)
      drawablePixelSize = (safeW, safeH)

      // Cap internal offscreen HDR/MSAA/reflection/bloom render target longest edge to 2048 px
      // so 3x 5K/6K Retina multi-monitor arrays stay under ~400 MB VRAM instead of ballooning to >8 GB.
      let longestEdge = max(safeW, safeH)
      let renderScale: Double = longestEdge > Constants.maxOffscreenEdge
         ? Double(Constants.maxOffscreenEdge) / Double(longestEdge)
         : 1.0
      let internalW = max(16, Int((Double(safeW) * renderScale).rounded()))
      let internalH = max(16, Int((Double(safeH) * renderScale).rounded()))

      let halfW = max(8, internalW / 2)
      let halfH = max(8, internalH / 2)
      let quarterW = max(4, internalW / 4)
      let quarterH = max(4, internalH / 4)
      let eighthW = max(2, internalW / 8)
      let eighthH = max(2, internalH / 8)

      if msaaSampleCount > 1 {
         hdrMsaaColorTex = makePrivateTexture(
            width: internalW, height: internalH, format: .rgba16Float,
            usage: [.renderTarget], sampleCount: msaaSampleCount
         )
         hdrMsaaDepthTex = makePrivateTexture(
            width: internalW, height: internalH, format: .depth32Float,
            usage: [.renderTarget], sampleCount: msaaSampleCount
         )
      } else {
         hdrMsaaColorTex = nil
         hdrMsaaDepthTex = nil
      }

      hdrColorTex = makePrivateTexture(width: internalW, height: internalH, format: .rgba16Float, usage: [.renderTarget, .shaderRead])
      hdrDepthTex = makePrivateTexture(width: internalW, height: internalH, format: .depth32Float, usage: [.renderTarget])
      reflColorTex = makePrivateTexture(width: halfW, height: halfH, format: .rgba16Float, usage: [.renderTarget, .shaderRead])
      reflDepthTex = makePrivateTexture(width: halfW, height: halfH, format: .depth32Float, usage: [.renderTarget])
      bloomTightA = makePrivateTexture(width: quarterW, height: quarterH, format: .rgba16Float, usage: [.renderTarget, .shaderRead])
      bloomTightB = makePrivateTexture(width: quarterW, height: quarterH, format: .rgba16Float, usage: [.renderTarget, .shaderRead])
      bloomWideA = makePrivateTexture(width: eighthW, height: eighthH, format: .rgba16Float, usage: [.renderTarget, .shaderRead])
      bloomWideB = makePrivateTexture(width: eighthW, height: eighthH, format: .rgba16Float, usage: [.renderTarget, .shaderRead])
      latestHudTexture = nil
   }

   private func makePrivateTexture(
      width: Int,
      height: Int,
      format: MTLPixelFormat,
      usage: MTLTextureUsage,
      sampleCount: Int = 1
   ) -> MTLTexture? {
      let desc = MTLTextureDescriptor.texture2DDescriptor(
         pixelFormat: format,
         width: width,
         height: height,
         mipmapped: false
      )
      if sampleCount > 1 {
         desc.textureType = .type2DMultisample
         desc.sampleCount = sampleCount
      }
      desc.storageMode = .private
      desc.usage = usage
      return device.makeTexture(descriptor: desc)
   }

   private enum BlendMode {
      case opaque
      case additive
      case premultipliedAlpha
   }

   private static func makeWorldPipelines(
      device: MTLDevice,
      library: MTLLibrary,
      colorFormat: MTLPixelFormat,
      depthFormat: MTLPixelFormat,
      sampleCount: Int,
      includeFloor: Bool
   ) throws -> WorldPipelines {
      let suffix = sampleCount > 1 ? "_\(sampleCount)xMSAA" : "_1x"
      let sky = try makePipeline(
         device: device, library: library,
         vertex: "skyVertex", fragment: "skyFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount,
         blendMode: .opaque, label: "SkyPipeline\(suffix)"
      )
      let building = try makePipeline(
         device: device, library: library,
         vertex: "buildingVertex", fragment: "buildingFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount,
         blendMode: .opaque, label: "BuildingPipeline\(suffix)"
      )
      let floor: MTLRenderPipelineState? = includeFloor
         ? try makePipeline(
            device: device, library: library,
            vertex: "floorVertex", fragment: "floorFragment",
            colorFormat: colorFormat, depthFormat: depthFormat,
            sampleCount: sampleCount,
            blendMode: .opaque, label: "FloorPipeline\(suffix)"
         )
         : nil
      let highway = try makePipeline(
         device: device, library: library,
         vertex: "highwayVertex", fragment: "highwayFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount,
         blendMode: .additive, label: "HighwayPipeline\(suffix)"
      )
      let packet = try makePipeline(
         device: device, library: library,
         vertex: "packetVertex", fragment: "packetFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount,
         blendMode: .additive, label: "PacketPipeline\(suffix)"
      )
      let ring = try makePipeline(
         device: device, library: library,
         vertex: "ringVertex", fragment: "ringFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount,
         blendMode: .additive, label: "RingFXPipeline\(suffix)"
      )
      return WorldPipelines(sky: sky, building: building, floor: floor, highway: highway, packet: packet, ring: ring)
   }

   private static func makePipeline(
      device: MTLDevice,
      library: MTLLibrary,
      vertex: String,
      fragment: String,
      colorFormat: MTLPixelFormat,
      depthFormat: MTLPixelFormat,
      sampleCount: Int,
      blendMode: BlendMode,
      label: String
   ) throws -> MTLRenderPipelineState {
      let desc = MTLRenderPipelineDescriptor()
      desc.label = label
      desc.vertexFunction = library.makeFunction(name: vertex)
      desc.fragmentFunction = library.makeFunction(name: fragment)
      desc.depthAttachmentPixelFormat = depthFormat
      desc.rasterSampleCount = sampleCount

      if let attachment = desc.colorAttachments[0] {
         attachment.pixelFormat = colorFormat
         switch blendMode {
         case .opaque:
            attachment.isBlendingEnabled = false
         case .additive:
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            attachment.sourceRGBBlendFactor = .sourceAlpha
            attachment.destinationRGBBlendFactor = .one
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .one
         case .premultipliedAlpha:
            attachment.isBlendingEnabled = true
            attachment.rgbBlendOperation = .add
            attachment.alphaBlendOperation = .add
            attachment.sourceRGBBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
         }
      }

      return try device.makeRenderPipelineState(descriptor: desc)
   }

   private static func makeBuffer<T>(device: MTLDevice, array: [T]) -> MTLBuffer? {
      guard !array.isEmpty else {
         return nil
      }
      return array.withUnsafeBytes { bytes in
         guard let baseAddress = bytes.baseAddress else {
            return nil
         }
         return device.makeBuffer(bytes: baseAddress, length: bytes.count, options: .storageModeShared)
      }
   }
}
