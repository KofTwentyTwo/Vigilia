import AppKit
import CoreGraphics
import Foundation
import ImageIO
import Metal
import MetalKit
import os
import QuartzCore
import simd
import UniformTypeIdentifiers
import VigiliaCore

/// Process-wide shared Metal device, command queue, shader library, pipelines, and immutable states so
/// multi-monitor screen saver views share one GPU pipeline cache instead of compiling shaders N times.
private final class SharedMetalContext: @unchecked Sendable {
   /// Color attachment blending preset used when constructing Metal render pipeline states.
   enum BlendMode {
      case opaque
      case additive
      case premultipliedAlpha
   }

   /// Grouped Metal render pipeline states for one world pass sample configuration (reflection or main MSAA).
   struct WorldPipelines: @unchecked Sendable {
      let sky: MTLRenderPipelineState
      let building: MTLRenderPipelineState
      let floor: MTLRenderPipelineState?
      let highway: MTLRenderPipelineState
      let packet: MTLRenderPipelineState
      let ring: MTLRenderPipelineState
      let mist: MTLRenderPipelineState
   }

   /// Cached pipeline set keyed by final swapchain drawable pixel format.
   struct PipelineBundle: @unchecked Sendable {
      let msaaSampleCount: Int
      let reflPipelines: WorldPipelines
      let mainPipelines: WorldPipelines
      let bloomExtractPipeline: MTLRenderPipelineState
      let bloomBlurPipeline: MTLRenderPipelineState
      let compositePipeline: MTLRenderPipelineState
      let hudSpritePipeline: MTLRenderPipelineState
   }

   /// Thread-safe box for passing an optional `MTLDevice` across `OSAllocatedUnfairLock` on macOS 15 SDKs.
   private struct SendableDeviceBox: @unchecked Sendable {
      let device: MTLDevice?
   }

   private static let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "SharedMetalContext")
   private static let preferredMsaaSampleCount = 2
   private static let singleSampleCount = 1
   private static let noiseTextureSize = 256
   private static let noiseBytesPerPixel = 4
   private static let noiseCloudBasePeriod = 4
   private static let noiseCloudFinePeriod = 8
   private static let noisePuddleMacroPeriod = 4
   private static let noiseRippleMicroPeriod = 12
   private static let noiseCloudOctaves = 5
   private static let noiseFineOctaves = 4
   private static let noiseSeedCloud: UInt32 = 1013
   private static let noiseSeedFine: UInt32 = 4099
   private static let noiseSeedMacro: UInt32 = 7919
   private static let noiseSeedMicro: UInt32 = 15485
   private static let noiseOctaveSeedStep: UInt32 = 97
   private static let noiseHashMulX: UInt32 = 374_761_393
   private static let noiseHashMulY: UInt32 = 668_265_263
   private static let noiseHashMulSeed: UInt32 = 2_246_822_519
   private static let noiseHashXor1: UInt32 = 61
   private static let noiseHashMul2: UInt32 = 9
   private static let noiseHashMul3: UInt32 = 0x27d4eb2d
   private static let noiseHashMask: UInt32 = 0x00FF_FFFF
   private static let noiseHashInvScale: Float = 1.0 / 16_777_216.0
   private static let smoothstepA: Float = 3.0
   private static let smoothstepB: Float = 2.0
   private static let halfScale: Float = 0.5
   private static let maxByteFloat: Float = 255.0
   private static let lock = OSAllocatedUnfairLock<SharedMetalContext?>(initialState: nil)

   let device: MTLDevice
   let commandQueue: MTLCommandQueue
   let library: MTLLibrary
   let opaqueDepthState: MTLDepthStencilState
   let transparentDepthState: MTLDepthStencilState
   let noDepthState: MTLDepthStencilState
   let linearClampSampler: MTLSamplerState
   let linearWrapSampler: MTLSamplerState
   let noiseTexture: MTLTexture
   let supportsMemoryless: Bool

   private let pipelineCache = OSAllocatedUnfairLock<[UInt: PipelineBundle]>(initialState: [:])

   /// Returns the process-wide shared Metal context for the default system GPU, creating it lazily on first access.
   static func shared(preferredDevice: MTLDevice? = nil) -> SharedMetalContext? {
      let requested = SendableDeviceBox(device: preferredDevice)
      return lock.withLock { cached in
         if let cached, requested.device == nil || requested.device?.registryID == cached.device.registryID {
            return cached
         }
         guard let device = requested.device ?? MTLCreateSystemDefaultDevice(),
            let context = SharedMetalContext(device: device)
         else {
            return nil
         }
         if cached == nil {
            cached = context
         }
         return context
      }
   }

   /// Initializes the shared Metal command queue, bundled shader library, depth states, and bilinear sampler.
   private init?(device: MTLDevice) {
      guard let queue = device.makeCommandQueue() else {
         return nil
      }

      let bundle = Bundle(for: MetropolisRenderer.self)
      let loadedLibrary: MTLLibrary
      do {
         loadedLibrary = try device.makeDefaultLibrary(bundle: bundle)
      } catch {
         guard let fallbackLib = device.makeDefaultLibrary() else {
            Self.logger.error("Unable to load Metal shader library from bundle or default: \(error.localizedDescription, privacy: .public)")
            return nil
         }
         loadedLibrary = fallbackLib
      }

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

      let wrapSamplerDesc = MTLSamplerDescriptor()
      wrapSamplerDesc.minFilter = .linear
      wrapSamplerDesc.magFilter = .linear
      wrapSamplerDesc.sAddressMode = .repeat
      wrapSamplerDesc.tAddressMode = .repeat

      guard let opaqueDepth = device.makeDepthStencilState(descriptor: opaqueDepthDesc),
         let transparentDepth = device.makeDepthStencilState(descriptor: transparentDepthDesc),
         let noDepth = device.makeDepthStencilState(descriptor: noDepthDesc),
         let sampler = device.makeSamplerState(descriptor: samplerDesc),
         let wrapSampler = device.makeSamplerState(descriptor: wrapSamplerDesc),
         let noiseTex = Self.makeProceduralNoiseTexture(device: device)
      else {
         Self.logger.error("Failed to create shared Metal depth/sampler/noise states")
         return nil
      }

      self.device = device
      self.commandQueue = queue
      self.library = loadedLibrary
      self.opaqueDepthState = opaqueDepth
      self.transparentDepthState = transparentDepth
      self.noDepthState = noDepth
      self.linearClampSampler = sampler
      self.linearWrapSampler = wrapSampler
      self.noiseTexture = noiseTex
      self.supportsMemoryless = device.supportsFamily(.apple4)
   }

   /// Generates a seamless 256x256 RGBA8 tileable noise texture once per process to replace per-pixel procedural FBM loops.
   private static func makeProceduralNoiseTexture(device: MTLDevice) -> MTLTexture? {
      let size = noiseTextureSize
      var pixels = [UInt8](repeating: 0, count: size * size * noiseBytesPerPixel)
      let invSize = 1.0 / Float(size)

      for y in 0..<size {
         let v = Float(y) * invSize
         for x in 0..<size {
            let u = Float(x) * invSize
            let r = evaluateTileableFbm(u: u, v: v, basePeriod: noiseCloudBasePeriod, octaves: noiseCloudOctaves, seed: noiseSeedCloud)
            let g = evaluateTileableFbm(u: u, v: v, basePeriod: noiseCloudFinePeriod, octaves: noiseFineOctaves, seed: noiseSeedFine)
            let b = evaluateTileableValueNoise(x: u * Float(noisePuddleMacroPeriod), y: v * Float(noisePuddleMacroPeriod), period: noisePuddleMacroPeriod, seed: noiseSeedMacro)
            let a = evaluateTileableValueNoise(x: u * Float(noiseRippleMicroPeriod), y: v * Float(noiseRippleMicroPeriod), period: noiseRippleMicroPeriod, seed: noiseSeedMicro)

            let idx = (y * size + x) * noiseBytesPerPixel
            pixels[idx] = UInt8(min(255, max(0, Int((r * maxByteFloat).rounded()))))
            pixels[idx + 1] = UInt8(min(255, max(0, Int((g * maxByteFloat).rounded()))))
            pixels[idx + 2] = UInt8(min(255, max(0, Int((b * maxByteFloat).rounded()))))
            pixels[idx + 3] = UInt8(min(255, max(0, Int((a * maxByteFloat).rounded()))))
         }
      }

      let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: false)
      desc.usage = [.shaderRead]
      desc.storageMode = .shared
      guard let tex = device.makeTexture(descriptor: desc) else {
         return nil
      }

      pixels.withUnsafeBytes { raw in
         if let base = raw.baseAddress {
            tex.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0, withBytes: base, bytesPerRow: size * noiseBytesPerPixel)
         }
      }
      return tex
   }

   /// Evaluates seamless periodic fractal Brownian motion over `[0, 1)^2` with integer base frequency `basePeriod`.
   private static func evaluateTileableFbm(u: Float, v: Float, basePeriod: Int, octaves: Int, seed: UInt32) -> Float {
      var sum: Float = 0.0
      var amp: Float = halfScale
      var norm: Float = 0.0
      var period = basePeriod
      for o in 0..<octaves {
         let pFloat = Float(period)
         sum += amp * evaluateTileableValueNoise(x: u * pFloat, y: v * pFloat, period: period, seed: seed &+ UInt32(o) &* noiseOctaveSeedStep)
         norm += amp
         period *= 2
         amp *= halfScale
      }
      return norm > 0.0 ? sum / norm : 0.0
   }

   /// Evaluates Hermite-interpolated periodic 2D value noise wrapping seamlessly across `period`.
   private static func evaluateTileableValueNoise(x: Float, y: Float, period: Int, seed: UInt32) -> Float {
      var x0 = Int(floor(x)) % period
      if x0 < 0 { x0 += period }
      var y0 = Int(floor(y)) % period
      if y0 < 0 { y0 += period }
      let x1 = (x0 + 1) % period
      let y1 = (y0 + 1) % period

      var fx = x - floor(x)
      var fy = y - floor(y)
      fx = fx * fx * (smoothstepA - smoothstepB * fx)
      fy = fy * fy * (smoothstepA - smoothstepB * fy)

      let v00 = hashTileCoord(x: x0, y: y0, seed: seed)
      let v10 = hashTileCoord(x: x1, y: y0, seed: seed)
      let v01 = hashTileCoord(x: x0, y: y1, seed: seed)
      let v11 = hashTileCoord(x: x1, y: y1, seed: seed)
      let row0 = v00 + (v10 - v00) * fx
      let row1 = v01 + (v11 - v01) * fx
      return row0 + (row1 - row0) * fy
   }

   /// Computes an unsigned integer avalanche hash in `[0, 1)` for periodic noise texture lattice points.
   private static func hashTileCoord(x: Int, y: Int, seed: UInt32) -> Float {
      var h = (UInt32(bitPattern: Int32(x)) &* noiseHashMulX)
         ^ (UInt32(bitPattern: Int32(y)) &* noiseHashMulY)
         ^ (seed &* noiseHashMulSeed)
      h = (h ^ noiseHashXor1) ^ (h >> 16)
      h = h &* noiseHashMul2
      h ^= h >> 4
      h = h &* noiseHashMul3
      h ^= h >> 15
      return Float(h & noiseHashMask) * noiseHashInvScale
   }

   /// Returns (or compiles and caches) the full world and post-process pipeline bundle for `drawableFormat`.
   func pipelineBundle(for drawableFormat: MTLPixelFormat) -> PipelineBundle? {
      pipelineCache.withLock { cache in
         if let existing = cache[drawableFormat.rawValue] {
            return existing
         }

         let hdrFormat: MTLPixelFormat = .rgba16Float
         let depthFormat: MTLPixelFormat = .depth32Float
         let sampleCount = device.supportsTextureSampleCount(Self.preferredMsaaSampleCount)
            ? Self.preferredMsaaSampleCount
            : Self.singleSampleCount

         do {
            let singleSampleWorld = try makeWorldPipelines(
               colorFormat: hdrFormat,
               depthFormat: depthFormat,
               sampleCount: Self.singleSampleCount,
               includeFloor: sampleCount == Self.singleSampleCount
            )
            let mainWorld: WorldPipelines
            if sampleCount > Self.singleSampleCount {
               mainWorld = try makeWorldPipelines(
                  colorFormat: hdrFormat,
                  depthFormat: depthFormat,
                  sampleCount: sampleCount,
                  includeFloor: true
               )
            } else {
               mainWorld = singleSampleWorld
            }

            let bundle = PipelineBundle(
               msaaSampleCount: sampleCount,
               reflPipelines: singleSampleWorld,
               mainPipelines: mainWorld,
               bloomExtractPipeline: try makePipeline(
                  vertex: "skyVertex", fragment: "bloomExtractFragment",
                  colorFormat: hdrFormat, depthFormat: .invalid,
                  sampleCount: Self.singleSampleCount,
                  blendMode: .opaque, label: "BloomExtractPipeline"
               ),
               bloomBlurPipeline: try makePipeline(
                  vertex: "skyVertex", fragment: "bloomBlurFragment",
                  colorFormat: hdrFormat, depthFormat: .invalid,
                  sampleCount: Self.singleSampleCount,
                  blendMode: .opaque, label: "BloomBlurPipeline"
               ),
               compositePipeline: try makePipeline(
                  vertex: "skyVertex", fragment: "compositeFragment",
                  colorFormat: drawableFormat, depthFormat: .invalid,
                  sampleCount: Self.singleSampleCount,
                  blendMode: .opaque, label: "ACESCompositePipeline"
               ),
               hudSpritePipeline: try makePipeline(
                  vertex: "hudSpriteVertex", fragment: "hudSpriteFragment",
                  colorFormat: drawableFormat, depthFormat: .invalid,
                  sampleCount: Self.singleSampleCount,
                  blendMode: .premultipliedAlpha, label: "HUDSmoothSpritePipeline"
               )
            )
            cache[drawableFormat.rawValue] = bundle
            return bundle
         } catch {
            Self.logger.error("Failed to compile Metal render pipelines: \(error.localizedDescription, privacy: .public)")
            return nil
         }
      }
   }

   /// Builds all world-pass Metal render pipelines for the specified MSAA sample count.
   private func makeWorldPipelines(
      colorFormat: MTLPixelFormat,
      depthFormat: MTLPixelFormat,
      sampleCount: Int,
      includeFloor: Bool
   ) throws -> WorldPipelines {
      let suffix = sampleCount > Self.singleSampleCount ? "_\(sampleCount)xMSAA" : "_1x"
      let sky = try makePipeline(
         vertex: "skyVertex", fragment: "skyFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount, blendMode: .opaque, label: "SkyPipeline\(suffix)"
      )
      let building = try makePipeline(
         vertex: "buildingVertex", fragment: "buildingFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount, blendMode: .opaque, label: "BuildingPipeline\(suffix)"
      )
      let floor: MTLRenderPipelineState? = includeFloor
         ? try makePipeline(
            vertex: "floorVertex", fragment: "floorFragment",
            colorFormat: colorFormat, depthFormat: depthFormat,
            sampleCount: sampleCount, blendMode: .opaque, label: "FloorPipeline\(suffix)"
         )
         : nil
      let highway = try makePipeline(
         vertex: "highwayVertex", fragment: "highwayFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount, blendMode: .additive, label: "HighwayPipeline\(suffix)"
      )
      let packet = try makePipeline(
         vertex: "packetVertex", fragment: "packetFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount, blendMode: .additive, label: "PacketPipeline\(suffix)"
      )
      let ring = try makePipeline(
         vertex: "ringVertex", fragment: "ringFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount, blendMode: .additive, label: "RingFXPipeline\(suffix)"
      )
      let mist = try makePipeline(
         vertex: "ringVertex", fragment: "ringFragment",
         colorFormat: colorFormat, depthFormat: depthFormat,
         sampleCount: sampleCount, blendMode: .premultipliedAlpha, label: "GroundFogMistPipeline\(suffix)"
      )
      return WorldPipelines(sky: sky, building: building, floor: floor, highway: highway, packet: packet, ring: ring, mist: mist)
   }

   /// Compiles one `MTLRenderPipelineState` from named shader functions, pixel formats, and blend mode.
   private func makePipeline(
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
}

/// Native Metal 3 renderer for the Vigilia Grand Mainframe Metropolis with Apple Silicon zero-bandwidth
/// `.memoryless` 4x MSAA, half-res planar reflections, dual-stage Gaussian HDR bloom, ACES/EDR tone mapping,
/// lock-free async CoreText HUD rasterization, and parallel per-display background frame submission.
public final class MetropolisRenderer: NSObject, MTKViewDelegate, @unchecked Sendable {
   /// Architectural specification for a molten crimson compute-bottleneck shockwave ring.
   private struct ShockwaveRingSpec: Sendable {
      let heightFraction: Float
      let baseRadius: Float
      let spikeRadiusGain: Float
      let tiltX: Float
      let tiltZ: Float
      let phase: Float
   }

   /// Architectural specification for a spinning primary-host cyan orbital halo ring.
   private struct OrbitalRingSpec: Sendable {
      let heightFraction: Float
      let baseRadius: Float
      let tiltX: Float
      let tiltZ: Float
      let phase: Float
   }

   /// Immutable snapshot of cross-thread configuration updated by AppKit and read by the render queue.
   private struct RuntimeConfig: Sendable {
      var settings: VigiliaSettings
      var cameraMode: MetropolisCameraMode = .flythrough
      var spikeOverride: Bool = false
      var nightWatchOverride: Bool = false
      var isPreviewApp: Bool = false
      var useSharedClock: Bool = false
      var displaySpan: DisplaySpanViewport?
      var telemetryUpdate: TelemetryUpdate
   }

   /// Thread-safe asynchronous HUD atlas handoff state shared between the render queue and HUD queue.
   private struct HudAsyncState: Sendable {
      var latestAtlas: HUDAtlasFrame?
      var lastStateKey: String = ""
      var isRasterizing: Bool = false
      var lastKickoffTime: CFAbsoluteTime = 0.0
   }

   /// Summary metrics returned by `runBenchmark(width:height:frames:)`.
   public struct BenchmarkResult: Sendable {
      /// GPU device display name reported by Metal.
      public let deviceName: String
      /// Target drawable width in pixels.
      public let drawableWidth: Int
      /// Target drawable height in pixels.
      public let drawableHeight: Int
      /// Internal 3D render target width in pixels.
      public let internalWidth: Int
      /// Internal 3D render target height in pixels.
      public let internalHeight: Int
      /// Number of timed frames measured.
      public let frameCount: Int
      /// Average pipelined frame time in milliseconds (triple-buffered GPU throughput).
      public let pipelinedAvgFrameMs: Double
      /// Sustained uncapped pipelined frames per second.
      public let pipelinedFps: Double
      /// Total elapsed wall time in seconds for the pipelined pass.
      public let pipelinedTotalSeconds: Double
      /// Average serial frame latency in milliseconds (per-frame waitUntilCompleted).
      public let serialAvgFrameMs: Double
      /// Uncapped serial frames per second.
      public let serialFps: Double
   }

   /// Render pass sizing, thermal smoothing, holographic FX, bloom radius, FPS smoothing, and EDR headroom constants.
   private enum Constants {
      static let tripleBufferCount = 3
      static let singleSampleCount = 1
      static let nearPlane: Float = MetropolisSceneMath.defaultNearPlane
      static let farPlane: Float = MetropolisSceneMath.defaultFarPlane
      static let floorHalfExtent: Float = 1_150.0
      static let oceanGridCells = 160
      static let oceanGridLinearWeight: Float = 0.24
      static let oceanGridCubicWeight: Float = 0.76
      static let maxBuildingFootprints = 64
      static let maxHeroTelemetrySlots = 16
      static let maxTrackedCalloutSlots = 24
      static let noGpuSentinel: Float = -1.0
      static let buildingSatelliteVertexIndex = 2
      static let buildingTelemetryAFragmentIndex = 1
      static let buildingTelemetryBFragmentIndex = 2
      static let buildingTelemetryCFragmentIndex = 3
      static let buildingSatelliteFragmentIndex = 4
      static let highwaySatelliteFragmentIndex = 1
      static let fleetLoadRiseRate: Float = 1.25
      static let fleetLoadDecayRate: Float = 0.65
      static let oceanWaveSpeedCalm: Float = 0.52
      static let oceanWaveSpeedStorm: Float = 1.95
      static let oceanSurfSpeedCalm: Float = 0.65
      static let oceanSurfSpeedStorm: Float = 1.85
      static let oceanFogSpeedCalm: Float = 0.55
      static let oceanFogSpeedStorm: Float = 1.65
      static let floorFootprintsVertexIndex = 2
      static let floorFootprintsFragmentIndex = 1
      static let maxOffscreenEdge = 2_560
      static let hudRefreshInterval: CFAbsoluteTime = 0.40
      static let maxHudSpriteQuads = 128
      static let maxHudSpriteVertices = maxHudSpriteQuads * quadVertexCount
      static let hudSpriteAaLineModeU: Float = -2.0
      static let hudSpriteAaLineInner: Float = 0.42
      static let hudSpriteMinLineHalfWidth: Float = 1.15
      static let hudSpriteMinLineLength: Float = 0.5
      static let halfFactor: CGFloat = 0.5
      static let standbyReservedWidth: CGFloat = 420.0
      static let standbyReservedHeight: CGFloat = 56.0
      static let standbyYOffset: CGFloat = 8.0
      static let cornerReservedWidth: CGFloat = 260.0
      static let cornerReservedHeight: CGFloat = 42.0
      static let hintFallbackWidth: CGFloat = 220.0
      static let hintReservedHeight: CGFloat = 44.0
      static let hintYOffset: CGFloat = 2.0
      static let hintPadX: CGFloat = 18.0
      static let hintPadTop: CGFloat = 26.0
      static let fpsSwaySpeedX: Float = 0.042
      static let fpsSwayAmpX: CGFloat = 24.0
      static let fpsSwaySpeedY: Float = 0.031
      static let fpsSwayAmpY: CGFloat = 5.0
      static let fpsYOffset: CGFloat = 12.0
      static let fpsPadX: CGFloat = 18.0
      static let fpsReservedHeight: CGFloat = 44.0
      static let footprintPadLeft: CGFloat = 28.0
      static let footprintPadTop: CGFloat = 26.0
      static let footprintPadWidth: CGFloat = 60.0
      static let footprintPadHeight: CGFloat = 52.0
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
      static let calloutFadeDurationSeconds: Float = 0.25
      static let calloutFadeMaxDeltaSeconds: Float = 0.15
      static let calloutFadeVisibleEpsilon: Float = 0.005
      static let calloutHeight: CGFloat = 21.0
      static let calloutGap: CGFloat = 7.0
      static let calloutMinYOffset: CGFloat = 14.0
      static let calloutMaxYOffset: CGFloat = 34.0
      static let spireTipOffsetY: Float = 1.5
      static let spireLabelOffsetY: Float = 9.0
      static let spireTipMinScreenY: Float = -20.0
      static let spireLabelBottomPad: Float = 24.0
      static let calloutEdgeInset: CGFloat = 6.0
      static let calloutBoundsPadX: CGFloat = 6.0
      static let calloutBoundsPadWidth: CGFloat = 12.0
      static let calloutBoundsPadHeight: CGFloat = 10.0
      static let calloutOverlayHoistPad: CGFloat = 8.0
      static let calloutOverlayRightPad: CGFloat = 12.0
      static let calloutMaxResolveAttempts = 12
      static let leaderMinYOffset: CGFloat = 6.0
      static let leaderMaxLengthY: CGFloat = 48.0
      static let diamondMarkerRadius: CGFloat = 3.5
      static let leaderLineWidthScale: CGFloat = 1.1
      static let leaderAnchorYOffset: CGFloat = 5.0
      static let calloutTextYOffset: CGFloat = 4.0
      static let demoSnapshotRefreshInterval: Float = 0.50
      static let benchmarkWarmupFrames = 10
      static let benchmarkFrameStep: Float = 1.0 / 60.0
      static let millisecondsPerSecond: Double = 1_000.0
      static let maxDeltaTimeSeconds: CFAbsoluteTime = 0.05
      static let inFlightWaitMilliseconds = 12
      static let degreesToRadians: Float = Float.pi / 180.0
      static let defaultBackingScale: CGFloat = 2.0
      static let fullscreenTriangleVertexCount = 3
      static let quadVertexCount = 6

      static let maxTrackedHeroSlots = 16
      static let heroSlotPrimary = 0
      static let heroSlotBottleneck = 1
      static let heroSlotSecondary = 2
      static let heroSlotTertiary = 3
      static let heroSlotOffline = 4
      static let wideBloomTextureIndex = 2
      static let packetFrameUniformsIndex = 2
      static let fxUniformsVertexIndex = 2

      static let bottleneckRampStartLoad: Float = 0.78
      static let bottleneckRampSpan: Float = 0.12
      static let smoothstepCoeffA: Float = 3.0
      static let smoothstepCoeffB: Float = 2.0
      static let subThresholdBottleneckWeight: Float = 0.55
      static let thermalRiseRate: Float = 0.85
      static let thermalDecayRate: Float = 0.42
      static let thermalZeroEpsilon: Float = 0.002

      static let fpsSmoothingHistoryWeight: Double = 0.88
      static let fpsSmoothingSampleWeight: Double = 0.12
      static let fpsMinDeltaSeconds: Double = 0.001
      static let fpsMaxDeltaSeconds: Double = 1.0
      static let fpsMaxDisplayCap: Double = 240.0
      static let captureSyntheticFps: Double = 60.0

      static let edrActivationThreshold: Float = 1.05
      static let edrUiMaxScale: Float = 1.30
      static let edrUiHeadroomSlope: Float = 0.14

      static let shockwaveBottleneckThreshold: Float = 0.004
      static let shockwaveSpikeThreshold: Float = 0.05
      static let heroRadiusMinScale: Float = 0.72
      static let heroRadiusMaxScale: Float = 1.38
      static let heroBaselineRadius: Float = 10.0
      static let orbitalBaselineRadius: Float = 10.5
      static let orbitalMinScale: Float = 0.75
      static let orbitalMaxScale: Float = 1.35
      static let shockwaveRadiusBase: Float = 0.78
      static let shockwaveRadiusFadeGain: Float = 0.22
      static let shockwaveSecondaryColor = SIMD3<Float>(1.0, 0.24, 0.03)
      static let fxTypeShockwave: Float = 0.0
      static let fxTypeOrbitalHalo: Float = 1.0
      static let fxTypeGodRay: Float = 2.0
      static let fxTypeMistPlume: Float = 3.0
      static let fxTypeAviationBeacon: Float = 4.0
      static let godRayNightDimFactor: Float = 0.3

      static let mistCrimsonScale = SIMD3<Float>(0.52, 0.30, 0.20)
      static let mistBrightScale = SIMD3<Float>(0.32, 0.40, 0.48)
      static let mistPrimaryScale = SIMD3<Float>(0.28, 0.33, 0.40)
      static let mistSecondaryScale = SIMD3<Float>(0.22, 0.36, 0.30)
      static let mistFogScale = SIMD3<Float>(1.12, 1.22, 1.32)
      static let mistAspectRatioY: Float = 0.52

      static let offlineBeaconHeightOffset: Float = 3.4
      static let offlineBeaconScale: Float = 13.5
      static let offlineBeaconPrimaryColor = SIMD3<Float>(1.0, 0.12, 0.05)
      static let offlineBeaconCoreColor = SIMD3<Float>(1.0, 0.85, 0.80)

      static let bloomTightBlurRadius: Float = 1.35
      static let bloomWideBlurRadiusPass1: Float = 2.0

      static let minRenderTargetDimension = 16
      static let reflectionDivisor = 2
      static let reflectionUpdateIntervalFrames = 1
      static let minReflectionDimension = 8
      static let bloomTightDivisor = 4
      static let minBloomTightDimension = 4
      static let bloomWideDivisor = 8
      static let minBloomWideDimension = 2
      static let bytesPerPixelBGRA8 = 4
      static let bitsPerComponent8 = 8

      static let shockwaveRings: [ShockwaveRingSpec] = [
         ShockwaveRingSpec(heightFraction: 0.36, baseRadius: 30.0, spikeRadiusGain: 6.0, tiltX: 0.04, tiltZ: -0.05, phase: 0.0),
         ShockwaveRingSpec(heightFraction: 0.43, baseRadius: 39.0, spikeRadiusGain: 8.0, tiltX: -0.05, tiltZ: 0.04, phase: 1.0),
         ShockwaveRingSpec(heightFraction: 0.50, baseRadius: 24.0, spikeRadiusGain: 5.0, tiltX: 0.03, tiltZ: 0.03, phase: 2.0)
      ]

      static let orbitalRings: [OrbitalRingSpec] = [
         OrbitalRingSpec(heightFraction: 0.90, baseRadius: 14.5, tiltX: 0.18, tiltZ: -0.14, phase: 0.0),
         OrbitalRingSpec(heightFraction: 0.95, baseRadius: 11.8, tiltX: -0.22, tiltZ: 0.16, phase: 1.4),
         OrbitalRingSpec(heightFraction: 0.85, baseRadius: 16.5, tiltX: 0.08, tiltZ: 0.10, phase: 2.8)
      ]
   }

   /// Process-wide animation epoch so all monitors inside `legacyScreenSaver` lock to the exact same camera & roaming phase.
   public static let sharedClockEpoch: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

   private static let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "MetropolisRenderer")

   private let sharedContext: SharedMetalContext
   private let pipelines: SharedMetalContext.PipelineBundle
   private let drawablePixelFormat: MTLPixelFormat
   private let textRasterizer: TextRasterizer
   private let hudQueue: DispatchQueue
   private let hudState = OSAllocatedUnfairLock<HudAsyncState>(initialState: HudAsyncState())
   private let configLock: OSAllocatedUnfairLock<RuntimeConfig>
   private let inFlightSemaphore = DispatchSemaphore(value: Constants.tripleBufferCount)

   // Dynamic Real-Entity GPU Geometry Buffers (owned exclusively by the single render thread)
   private var geometryPack: MetropolisGeometryPack
   private var currentTopologySignature: String = ""
   private var cityVertexBuffer: MTLBuffer?
   private var cityIndexBuffer: MTLBuffer?
   private var ribbonVertexBuffer: MTLBuffer?
   private var ribbonIndexBuffer: MTLBuffer?
   private let floorVertexBuffer: MTLBuffer
   private let floorIndexBuffer: MTLBuffer
   private let floorIndexCount: Int
   private let packetQuadBuffer: MTLBuffer
   private let fxQuadBuffer: MTLBuffer

   // Dynamic Triple-Buffered Translucent Data Motes & Smooth 120 Hz HUD Sprites
   private var packetFleet: [PacketAgentSpec]
   private var packetScratch: [PacketInstance]
   private let packetInstanceBuffers: [MTLBuffer]
   private var hudSpriteScratch: [MetropolisHudSpriteVertex] = []
   private let hudSpriteBuffers: [MTLBuffer]
   private var currentBufferIndex = 0
   private var mistPlumes: [MistPlumeSpec]

   // Resize-Aware Offscreen HDR (+ Memoryless 4x MSAA) + Reflection + Bloom Render Targets
   private var drawablePixelSize: (width: Int, height: Int) = (0, 0)
   private var internalRenderSize: (width: Int, height: Int) = (0, 0)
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

   // Runtime Simulation, Per-Hero Thermal Envelopes & Live FPS State
   private let startTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
   private var lastFrameTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()
   private var lastFpsTimestamp: CFAbsoluteTime = 0.0
   private var smoothedFps: Double = 0.0
   private var simulationTime: Float = 0.0
   private var cameraClock: Float = 0.0
   private var hasInitializedCameraClock: Bool = false
   private let satelliteLifecycle = SatelliteLifecycleManager()
   private var smoothedHeroHot: [Float] = Array(repeating: 0.0, count: Constants.maxTrackedHeroSlots)
   private var smoothedFleetLoad: Float = 0.0
   private var oceanWaveClock: Float = 0.0
   private var oceanSurfClock: Float = 0.0
   private var oceanFogClock: Float = 0.0
   private var lastThermalSimTime: Float = -1.0
   private var calloutOpacity: [Float] = Array(repeating: 0.0, count: Constants.maxTrackedCalloutSlots)
   private var lastCalloutFadeTime: Float = -10.0
   private var hasInitializedThermalEnvelopes: Bool = false
   private var cachedDemoSnapshot: VigiliaSnapshot?
   private var cachedDemoSnapshotTime: Float = -10.0
   private var cachedDemoSpike: Bool = false
   private var cachedDemoNight: Bool = false
   private var cachedDemoRedacted: Bool = false
   private var reflectionFrameCounter: Int = 0
   private var hasValidReflection: Bool = false

   /// Active user settings controlling palette, redaction, FPS, and demo mode.
   public var settings: VigiliaSettings {
      get { configLock.withLock { $0.settings } }
      set { configLock.withLock { $0.settings = newValue } }
   }

   /// Active camera preset (Flythrough, Aerial Orbit, or Canyon Dive).
   public var cameraMode: MetropolisCameraMode {
      get { configLock.withLock { $0.cameraMode } }
      set { configLock.withLock { $0.cameraMode = newValue } }
   }

   /// Interactive spike override (primarily for Preview App testing).
   public var spikeOverride: Bool {
      get { configLock.withLock { $0.spikeOverride } }
      set { configLock.withLock { $0.spikeOverride = newValue } }
   }

   /// Interactive Night Watch override (primarily for Preview App testing).
   public var nightWatchOverride: Bool {
      get { configLock.withLock { $0.nightWatchOverride } }
      set { configLock.withLock { $0.nightWatchOverride = newValue } }
   }

   /// True when hosted inside the standalone `VigiliaPreview` app (enables subtle bottom-right hotkey hint).
   public var isPreviewApp: Bool {
      get { configLock.withLock { $0.isPreviewApp } }
      set { configLock.withLock { $0.isPreviewApp = newValue } }
   }

   /// When true, locks simulation time to `sharedClockEpoch` so multiple screens animate in exact unison.
   public var useSharedClock: Bool {
      get { configLock.withLock { $0.useSharedClock } }
      set { configLock.withLock { $0.useSharedClock = newValue } }
   }

   /// Multi-monitor panoramic span descriptor for this view (`nil` falls back to single-screen viewport).
   public var displaySpan: DisplaySpanViewport? {
      get { configLock.withLock { $0.displaySpan } }
      set { configLock.withLock { $0.displaySpan = newValue } }
   }

   /// Latest telemetry update supplied by `TelemetryClient`.
   public var telemetryUpdate: TelemetryUpdate {
      get { configLock.withLock { $0.telemetryUpdate } }
      set { configLock.withLock { $0.telemetryUpdate = newValue } }
   }

   /// Creates a `MetropolisRenderer` sharing the process-wide Metal context for a specific drawable pixel format.
   public init?(
      device: MTLDevice? = nil,
      drawablePixelFormat: MTLPixelFormat = .rgba16Float,
      settings: VigiliaSettings = VigiliaSettings()
   ) {
      guard let context = SharedMetalContext.shared(preferredDevice: device),
         let bundle = context.pipelineBundle(for: drawablePixelFormat)
      else {
         return nil
      }

      let geometry = MetropolisSceneMath.buildMetropolisGeometry()
      let fleet = MetropolisSceneMath.buildPacketFleet(routes: geometry.routeSamples)

      let (floorVerts, floorIndices) = Self.buildOceanGridMesh()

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
      let hudSpriteBufferBytes = Constants.maxHudSpriteVertices * MemoryLayout<MetropolisHudSpriteVertex>.stride
      var ringBuffers: [MTLBuffer] = []
      var hudRingBuffers: [MTLBuffer] = []
      for _ in 0..<Constants.tripleBufferCount {
         if let buf = context.device.makeBuffer(length: packetBufferBytes, options: .storageModeShared) {
            ringBuffers.append(buf)
         }
         if let hudBuf = context.device.makeBuffer(length: hudSpriteBufferBytes, options: .storageModeShared) {
            hudRingBuffers.append(hudBuf)
         }
      }

      guard let floorVB = Self.makeBuffer(device: context.device, array: floorVerts),
         let floorIB = Self.makeBuffer(device: context.device, array: floorIndices),
         let pktQuadB = Self.makeBuffer(device: context.device, array: packetQuad),
         let fxQuadB = Self.makeBuffer(device: context.device, array: fxQuad),
         ringBuffers.count == Constants.tripleBufferCount,
         hudRingBuffers.count == Constants.tripleBufferCount
      else {
         Self.logger.error("Failed to allocate GPU geometry buffers")
         return nil
      }

      self.sharedContext = context
      self.pipelines = bundle
      self.drawablePixelFormat = drawablePixelFormat
      self.textRasterizer = TextRasterizer(device: context.device)
      self.hudQueue = DispatchQueue(label: "com.koftwentytwo.vigilia.hud-raster.\(UUID().uuidString)", qos: .utility)
      self.configLock = OSAllocatedUnfairLock(
         initialState: RuntimeConfig(
            settings: settings,
            cameraMode: settings.cameraMode,
            telemetryUpdate: TelemetryUpdate(
               snapshot: nil,
               connectionState: settings.demoMode ? .demo : .connecting,
               lastSuccessDate: nil
            )
         )
      )
      self.geometryPack = geometry
      self.cityVertexBuffer = Self.makeBuffer(device: context.device, array: geometry.cityVertices)
      self.cityIndexBuffer = Self.makeBuffer(device: context.device, array: geometry.cityIndices)
      self.ribbonVertexBuffer = Self.makeBuffer(device: context.device, array: geometry.ribbonVertices)
      self.ribbonIndexBuffer = Self.makeBuffer(device: context.device, array: geometry.ribbonIndices)
      self.floorVertexBuffer = floorVB
      self.floorIndexBuffer = floorIB
      self.floorIndexCount = floorIndices.count
      self.packetQuadBuffer = pktQuadB
      self.fxQuadBuffer = fxQuadB
      self.packetFleet = fleet
      self.packetScratch = []
      self.packetInstanceBuffers = ringBuffers
      self.hudSpriteBuffers = hudRingBuffers
      self.mistPlumes = MetropolisSceneMath.buildMistPlumes()

      super.init()
      Self.logger.info("Initialized Vigilia Metal 3 Renderer (\(geometry.totalBuildingCount) entities, \(bundle.msaaSampleCount)x MSAA, memoryless=\(context.supportsMemoryless))")
   }

   /// Convenience initializer binding `MetropolisRenderer` to an `MTKView` (used by `VigiliaPreview`).
   @MainActor
   public convenience init?(view: MTKView, settings: VigiliaSettings = VigiliaSettings()) {
      self.init(device: view.device, drawablePixelFormat: view.colorPixelFormat, settings: settings)
   }

   /// Updates settings at runtime (palette, camera style/speed, redaction, FPS, demo mode).
   public func updateSettings(_ newSettings: VigiliaSettings) {
      configLock.withLock {
         $0.settings = newSettings
         $0.cameraMode = newSettings.cameraMode
      }
   }

   /// Supplies the newest telemetry update from `TelemetryClient`.
   public func applyTelemetry(_ update: TelemetryUpdate) {
      configLock.withLock { $0.telemetryUpdate = update }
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
      drawablePixelSize = (0, 0)
      internalRenderSize = (0, 0)
      hudState.withLock {
         $0.latestAtlas = nil
         $0.lastKickoffTime = 0.0
      }
      hudQueue.async { [textRasterizer] in
         textRasterizer.releaseBackingStore()
      }
   }

   /// Renders one complete Metal frame directly to a `CAMetalLayer` from a dedicated background render queue.
   /// Uses non-blocking triple-buffered pacing so multi-monitor arrays never serialize VSync waits on `DispatchQueue.main`.
   public func renderFrame(
      to layer: CAMetalLayer,
      logicalBounds: CGSize,
      backingScale: CGFloat,
      edrHeadroom: Float
   ) {
      let waitResult = inFlightSemaphore.wait(timeout: .now() + .milliseconds(Constants.inFlightWaitMilliseconds))
      guard waitResult == .success else {
         return
      }

      var signaled = false
      defer {
         if !signaled {
            inFlightSemaphore.signal()
         }
      }

      let pixelWidth = max(Constants.minRenderTargetDimension, Int(layer.drawableSize.width.rounded(.down)))
      let pixelHeight = max(Constants.minRenderTargetDimension, Int(layer.drawableSize.height.rounded(.down)))
      guard let drawable = layer.nextDrawable(),
         let commandBuffer = sharedContext.commandQueue.makeCommandBuffer()
      else {
         return
      }

      let semaphore = inFlightSemaphore
      commandBuffer.addCompletedHandler { _ in
         semaphore.signal()
      }
      signaled = true

      encodeCompleteFrame(
         commandBuffer: commandBuffer,
         targetTexture: drawable.texture,
         drawableWidth: pixelWidth,
         drawableHeight: pixelHeight,
         logicalBounds: logicalBounds,
         backingScale: backingScale,
         edrHeadroom: edrHeadroom,
         explicitTimeSeconds: nil,
         synchronousHud: false
      )

      commandBuffer.present(drawable)
      commandBuffer.commit()
   }

   /// Renders a single high-resolution offscreen Metal frame at `elapsedSeconds` and saves an sRGB PNG to `outputURL`.
   public func renderAndSavePNG(
      to outputURL: URL,
      width: Int,
      height: Int,
      elapsedSeconds: Float,
      edrHeadroom: Float = 1.0
   ) throws {
      let safeW = max(Constants.minRenderTargetDimension, width)
      let safeH = max(Constants.minRenderTargetDimension, height)
      let outDesc = MTLTextureDescriptor.texture2DDescriptor(
         pixelFormat: .bgra8Unorm,
         width: safeW,
         height: safeH,
         mipmapped: false
      )
      outDesc.usage = [.renderTarget, .shaderRead]
      outDesc.storageMode = .shared

      guard let outputTex = sharedContext.device.makeTexture(descriptor: outDesc),
         let commandBuffer = sharedContext.commandQueue.makeCommandBuffer()
      else {
         throw NSError(domain: "com.koftwentytwo.vigilia", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate Metal capture target"])
      }

      smoothedFps = Constants.captureSyntheticFps
      encodeCompleteFrame(
         commandBuffer: commandBuffer,
         targetTexture: outputTex,
         drawableWidth: safeW,
         drawableHeight: safeH,
         logicalBounds: CGSize(width: safeW, height: safeH),
         backingScale: 1.0,
         edrHeadroom: edrHeadroom,
         explicitTimeSeconds: elapsedSeconds,
         synchronousHud: true
      )

      commandBuffer.commit()
      commandBuffer.waitUntilCompleted()

      let bytesPerRow = safeW * Constants.bytesPerPixelBGRA8
      var pixels = [UInt8](repeating: 0, count: bytesPerRow * safeH)
      pixels.withUnsafeMutableBytes { ptr in
         if let base = ptr.baseAddress {
            outputTex.getBytes(base, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, safeW, safeH), mipmapLevel: 0)
         }
      }

      let colorSpace = CGColorSpaceCreateDeviceRGB()
      let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
      guard let provider = CGDataProvider(data: Data(pixels) as CFData),
         let cgImage = CGImage(
            width: safeW,
            height: safeH,
            bitsPerComponent: Constants.bitsPerComponent8,
            bitsPerPixel: Constants.bitsPerComponent8 * Constants.bytesPerPixelBGRA8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
         )
      else {
         throw NSError(domain: "com.koftwentytwo.vigilia", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to construct CGImage from Metal texture"])
      }

      try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      guard let dest = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
         throw NSError(domain: "com.koftwentytwo.vigilia", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to create PNG image destination"])
      }
      CGImageDestinationAddImage(dest, cgImage, nil)
      guard CGImageDestinationFinalize(dest) else {
         throw NSError(domain: "com.koftwentytwo.vigilia", code: 4, userInfo: [NSLocalizedDescriptionKey: "Failed to write PNG capture to disk"])
      }
   }

   /// Benchmarks sustained Metal 3 GPU throughput (both pipelined triple-buffered and serial latency) over `frames` frames.
   public func runBenchmark(
      width: Int,
      height: Int,
      frames: Int = 120
   ) throws -> BenchmarkResult {
      let safeW = max(Constants.minRenderTargetDimension, width)
      let safeH = max(Constants.minRenderTargetDimension, height)
      let count = max(1, frames)

      let outDesc = MTLTextureDescriptor.texture2DDescriptor(
         pixelFormat: drawablePixelFormat,
         width: safeW,
         height: safeH,
         mipmapped: false
      )
      outDesc.usage = [.renderTarget, .shaderRead]
      outDesc.storageMode = .private

      guard let outputTex = sharedContext.device.makeTexture(descriptor: outDesc) else {
         throw NSError(domain: "com.koftwentytwo.vigilia", code: 10, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate Metal benchmark target"])
      }

      let logicalSize = CGSize(width: safeW, height: safeH)
      let warmup = Constants.benchmarkWarmupFrames
      for i in 0..<warmup {
         guard let cb = sharedContext.commandQueue.makeCommandBuffer() else { continue }
         encodeCompleteFrame(
            commandBuffer: cb,
            targetTexture: outputTex,
            drawableWidth: safeW,
            drawableHeight: safeH,
            logicalBounds: logicalSize,
            backingScale: 1.0,
            edrHeadroom: 1.0,
            explicitTimeSeconds: Float(i) * Constants.benchmarkFrameStep,
            synchronousHud: false
         )
         cb.commit()
         cb.waitUntilCompleted()
      }
      hudQueue.sync {}

      // 1. Pipelined triple-buffered GPU throughput (matches live CAMetalLayer submission & Windows D3D11 RunBenchmark)
      let pipeStart = CFAbsoluteTimeGetCurrent()
      var lastCommandBuffer: MTLCommandBuffer?
      for i in 0..<count {
         inFlightSemaphore.wait()
         guard let cb = sharedContext.commandQueue.makeCommandBuffer() else {
            inFlightSemaphore.signal()
            continue
         }
         let sem = inFlightSemaphore
         cb.addCompletedHandler { _ in sem.signal() }
         encodeCompleteFrame(
            commandBuffer: cb,
            targetTexture: outputTex,
            drawableWidth: safeW,
            drawableHeight: safeH,
            logicalBounds: logicalSize,
            backingScale: 1.0,
            edrHeadroom: 1.0,
            explicitTimeSeconds: Float(warmup + i) * Constants.benchmarkFrameStep,
            synchronousHud: false
         )
         cb.commit()
         lastCommandBuffer = cb
      }
      lastCommandBuffer?.waitUntilCompleted()
      hudQueue.sync {}
      let pipeTotalSec = CFAbsoluteTimeGetCurrent() - pipeStart
      let pipeAvgMs = (pipeTotalSec * Constants.millisecondsPerSecond) / Double(count)
      let pipeFps = pipeAvgMs > 0.0 ? Constants.millisecondsPerSecond / pipeAvgMs : 0.0

      // 2. Serial per-frame latency (includes per-frame waitUntilCompleted synchronization)
      let serialStart = CFAbsoluteTimeGetCurrent()
      for i in 0..<count {
         guard let cb = sharedContext.commandQueue.makeCommandBuffer() else { continue }
         encodeCompleteFrame(
            commandBuffer: cb,
            targetTexture: outputTex,
            drawableWidth: safeW,
            drawableHeight: safeH,
            logicalBounds: logicalSize,
            backingScale: 1.0,
            edrHeadroom: 1.0,
            explicitTimeSeconds: Float(warmup + count + i) * Constants.benchmarkFrameStep,
            synchronousHud: false
         )
         cb.commit()
         cb.waitUntilCompleted()
      }
      hudQueue.sync {}
      let serialTotalSec = CFAbsoluteTimeGetCurrent() - serialStart
      let serialAvgMs = (serialTotalSec * Constants.millisecondsPerSecond) / Double(count)
      let serialFps = serialAvgMs > 0.0 ? Constants.millisecondsPerSecond / serialAvgMs : 0.0

      return BenchmarkResult(
         deviceName: sharedContext.device.name,
         drawableWidth: safeW,
         drawableHeight: safeH,
         internalWidth: internalRenderSize.width,
         internalHeight: internalRenderSize.height,
         frameCount: count,
         pipelinedAvgFrameMs: pipeAvgMs,
         pipelinedFps: pipeFps,
         pipelinedTotalSeconds: pipeTotalSec,
         serialAvgFrameMs: serialAvgMs,
         serialFps: serialFps
      )
   }

   // MARK: - MTKViewDelegate (VigiliaPreview Interactive Window)

   /// Rebuilds offscreen HDR, reflection, and bloom render targets whenever the `MTKView` drawable dimensions change.
   @MainActor
   public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
      let width = max(Constants.minRenderTargetDimension, Int(size.width.rounded(.down)))
      let height = max(Constants.minRenderTargetDimension, Int(size.height.rounded(.down)))
      rebuildRenderTargets(width: width, height: height)
   }

   /// Advances simulation state and encodes one complete frame into an `MTKView` drawable.
   @MainActor
   public func draw(in view: MTKView) {
      let width = max(Constants.minRenderTargetDimension, Int(view.drawableSize.width.rounded(.down)))
      let height = max(Constants.minRenderTargetDimension, Int(view.drawableSize.height.rounded(.down)))
      guard let drawable = view.currentDrawable,
         let commandBuffer = sharedContext.commandQueue.makeCommandBuffer()
      else {
         return
      }

      let rawEdr = Float(view.window?.screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0)
      let scale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? Constants.defaultBackingScale
      encodeCompleteFrame(
         commandBuffer: commandBuffer,
         targetTexture: drawable.texture,
         drawableWidth: width,
         drawableHeight: height,
         logicalBounds: view.bounds.size,
         backingScale: scale,
         edrHeadroom: rawEdr,
         explicitTimeSeconds: nil,
         synchronousHud: false
      )

      commandBuffer.present(drawable)
      commandBuffer.commit()
   }

   // MARK: - Core Frame Graph

   /// Encodes planar reflection, memoryless MSAA HDR world, dual-stage Gaussian bloom, ACES/EDR composite, and async CoreText HUD passes.
   private func encodeCompleteFrame(
      commandBuffer: MTLCommandBuffer,
      targetTexture: MTLTexture,
      drawableWidth: Int,
      drawableHeight: Int,
      logicalBounds: CGSize,
      backingScale: CGFloat,
      edrHeadroom rawEdrHeadroom: Float,
      explicitTimeSeconds: Float?,
      synchronousHud: Bool
   ) {
      let now = CFAbsoluteTimeGetCurrent()
      let dt = Float(min(Constants.maxDeltaTimeSeconds, max(0.0, now - lastFrameTime)))
      lastFrameTime = now

      if explicitTimeSeconds == nil {
         if lastFpsTimestamp > 0.0 {
            let wallDelta = now - lastFpsTimestamp
            if wallDelta >= Constants.fpsMinDeltaSeconds && wallDelta <= Constants.fpsMaxDeltaSeconds {
               let instantFps = min(Constants.fpsMaxDisplayCap, 1.0 / wallDelta)
               smoothedFps = smoothedFps <= 0.0
                  ? instantFps
                  : (smoothedFps * Constants.fpsSmoothingHistoryWeight + instantFps * Constants.fpsSmoothingSampleWeight)
            }
         }
         lastFpsTimestamp = now
      }

      let config = configLock.withLock { $0 }
      let safeSpeed = VigiliaSettings.sanitizedCameraSpeed(config.settings.cameraSpeed)
      if let explicitTimeSeconds {
         simulationTime = explicitTimeSeconds
         cameraClock = explicitTimeSeconds * safeSpeed
         hasInitializedCameraClock = true
      } else if config.useSharedClock {
         simulationTime = Float(max(0.0, now - Self.sharedClockEpoch))
         cameraClock = simulationTime * safeSpeed
         hasInitializedCameraClock = true
      } else {
         simulationTime += dt
         if !hasInitializedCameraClock {
            cameraClock = simulationTime * safeSpeed
            hasInitializedCameraClock = true
         } else {
            cameraClock += dt * safeSpeed
         }
      }

      if drawablePixelSize.width != drawableWidth || drawablePixelSize.height != drawableHeight || hdrColorTex == nil {
         rebuildRenderTargets(width: drawableWidth, height: drawableHeight)
      }

      guard let hdrColor = hdrColorTex,
         let reflColor = reflColorTex,
         let reflDepth = reflDepthTex,
         let tightA = bloomTightA,
         let tightB = bloomTightB,
         let wideA = bloomWideA,
         let wideB = bloomWideB
      else {
         return
      }

      // 1. Resolve live or cached demo snapshot & effective visual modes (avoids 600 Hz heap churn)
      let effectiveSnapshot: VigiliaSnapshot?
      if config.settings.demoMode {
         effectiveSnapshot = resolveCachedDemoSnapshot(
            at: simulationTime,
            spike: config.spikeOverride,
            nightWatch: config.nightWatchOverride,
            redacted: config.settings.redactedMode
         )
      } else if let live = config.telemetryUpdate.snapshot {
         effectiveSnapshot = config.settings.redactedMode ? live.redactedCopy() : live
      } else {
         effectiveSnapshot = nil
      }

      let isNightWatch = config.nightWatchOverride || (effectiveSnapshot?.mode == .nightWatch)
      let nightFactor: Float = isNightWatch ? 1.0 : 0.0
      let luminanceScale: Float = isNightWatch ? MetropolisPalette.nightWatchLuminanceMultiplier : 1.0
      let basePalette = MetropolisPalette.palette(for: config.settings.paletteId)
      let hudPalette = basePalette.appliedForNightWatch(isNightWatch)

      let resolvedSnapForLifecycle = effectiveSnapshot ?? resolveCachedDemoSnapshot(
         at: simulationTime,
         spike: false,
         nightWatch: false,
         redacted: config.settings.redactedMode
      )
      satelliteLifecycle.update(
         snapshot: resolvedSnapForLifecycle,
         deltaSeconds: dt,
         now: Date()
      )
      let heroBindings = MetropolisSceneMath.bindHeroCitadels(
         from: resolvedSnapForLifecycle,
         lifecycleManager: satelliteLifecycle
      )

      updateSmoothedThermalEnvelopes(
         snapshot: effectiveSnapshot,
         heroBindings: heroBindings,
         spikeOverride: config.spikeOverride,
         simulationTime: simulationTime,
         dt: dt
      )
      let spikeAmp: Float = config.spikeOverride ? 1.0 : 0.0
      var bottleneckActive: Float = spikeAmp
      for binding in heroBindings where !binding.isSatellite && !binding.isOffline && !binding.isStandby {
         let sIdx = binding.slotIndex
         if sIdx >= 0 && sIdx < Constants.maxTrackedHeroSlots {
            bottleneckActive = max(bottleneckActive, smoothedHeroHot[sIdx])
         }
      }

      // 2. Rebuild real-entity world buffers ONLY if topology or moon toggle changed, then update translucent data motes
      let showInternetMoon = config.settings.showInternetMoon
      let signature = MetropolisSceneMath.topologySignature(for: heroBindings) + (showInternetMoon ? "|M1" : "|M0")
      if signature != currentTopologySignature {
         let rebuilt = MetropolisSceneMath.buildDynamicWorldGeometry(from: heroBindings, showInternetMoon: showInternetMoon)
         geometryPack = rebuilt
         cityVertexBuffer = Self.makeBuffer(device: sharedContext.device, array: rebuilt.cityVertices)
         cityIndexBuffer = Self.makeBuffer(device: sharedContext.device, array: rebuilt.cityIndices)
         ribbonVertexBuffer = Self.makeBuffer(device: sharedContext.device, array: rebuilt.ribbonVertices)
         ribbonIndexBuffer = Self.makeBuffer(device: sharedContext.device, array: rebuilt.ribbonIndices)
         packetFleet = MetropolisSceneMath.buildPacketFleet(routes: rebuilt.routeSamples)
         mistPlumes = MetropolisSceneMath.buildMistPlumes(for: heroBindings)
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
      let logicalBoundsW = Float(max(1.0, logicalBounds.width))
      let logicalBoundsH = Float(max(1.0, logicalBounds.height))
      let activeSpan = config.displaySpan ?? DisplaySpanViewport.singleScreen(width: logicalBoundsW, height: logicalBoundsH)
      let basePose = MetropolisSceneMath.cameraPose(at: cameraClock, mode: config.cameraMode)
      let clusterScale = MetropolisSceneMath.clusterFramingScale(for: heroBindings)
      let framedPose = MetropolisSceneMath.applyClusterFramingScale(basePose, scale: clusterScale)
      let pose = MetropolisSceneMath.zoomedCameraPose(framedPose, for: activeSpan)
      let proj = MetropolisSceneMath.perspectiveMetalOffAxis(
         fovRadians: pose.fovDegrees * Constants.degreesToRadians,
         span: activeSpan,
         nearZ: Constants.nearPlane,
         farZ: Constants.farPlane
      )
      let viewMat = MetropolisSceneMath.lookAt(eye: pose.eye, target: pose.target)
      let vp = simd_mul(proj, viewMat)
      let invVP = simd_inverse(vp)
      let driftClock = config.useSharedClock ? max(0.0, now - Self.sharedClockEpoch) : (now - startTime)
      let oledDrift = MetropolisSceneMath.oledPixelDriftOffset(elapsedSeconds: driftClock)

      let heroUniformLoads = packHeroLoadUniforms(heroBindings: heroBindings)
      let heroTelemetry = packHeroTelemetryArrays(heroBindings: heroBindings)
      let accentLights = computeDynamicAccentLights(heroBindings: heroBindings, spikeAmp: spikeAmp)
      var satUniforms = packSatelliteLifecycleUniforms()
      let (buildingFootprints, activeFootprintCount) = MetropolisSceneMath.packBuildingFootprints(
         bindings: heroBindings,
         maxCount: Constants.maxBuildingFootprints
      )
      let bottleneckWithCount = SIMD4<Float>(
         heroUniformLoads.bottleneckB.x,
         heroUniformLoads.bottleneckB.y,
         Float(activeFootprintCount),
         0.0
      )
      var reflUniforms = makeFrameUniforms(
         vp: vp, invVP: invVP, camPos: pose.eye, mirrorY: -1.0,
         spikeAmp: spikeAmp, nightFactor: nightFactor, bottleneck: bottleneckActive,
         fleetLoad: smoothedFleetLoad,
         showInternetMoon: showInternetMoon,
         luminanceScale: luminanceScale, palette: basePalette,
         viewportPx: SIMD2<Float>(Float(drawableWidth), Float(drawableHeight)), driftPx: oledDrift,
         heroLoads0: heroUniformLoads.loads0, heroLoads1: heroUniformLoads.loads1, heroBottleneckB: bottleneckWithCount,
         accentLights: accentLights
      )
      var mainUniforms = makeFrameUniforms(
         vp: vp, invVP: invVP, camPos: pose.eye, mirrorY: 1.0,
         spikeAmp: spikeAmp, nightFactor: nightFactor, bottleneck: bottleneckActive,
         fleetLoad: smoothedFleetLoad,
         showInternetMoon: showInternetMoon,
         luminanceScale: luminanceScale, palette: basePalette,
         viewportPx: SIMD2<Float>(Float(drawableWidth), Float(drawableHeight)), driftPx: oledDrift,
         heroLoads0: heroUniformLoads.loads0, heroLoads1: heroUniformLoads.loads1, heroBottleneckB: bottleneckWithCount,
         accentLights: accentLights
      )

      // 4. PASS 1: Quarter-Resolution Planar Reflection Pass (refreshed every 2nd frame for blurred dark puddles, always on capture)
      let shouldUpdateReflection = synchronousHud || !hasValidReflection || (reflectionFrameCounter % Constants.reflectionUpdateIntervalFrames == 0)
      reflectionFrameCounter += 1
      if shouldUpdateReflection {
         encodeWorldPass(
            commandBuffer: commandBuffer,
            colorTarget: reflColor,
            resolveTarget: nil,
            depthTarget: reflDepth,
            pipelines: pipelines.reflPipelines,
            reflectionTexture: nil,
            uniforms: &reflUniforms,
            satUniforms: &satUniforms,
            buildingFootprints: buildingFootprints,
            heroTelemetryA: heroTelemetry.telemetryA,
            heroTelemetryB: heroTelemetry.telemetryB,
            heroTelemetryC: heroTelemetry.telemetryC,
            packetBuffer: activePacketBuffer,
            cameraPosition: pose.eye,
            palette: basePalette,
            heroBindings: heroBindings,
            bottleneckActive: bottleneckActive,
            spikeAmp: spikeAmp,
            nightFactor: nightFactor,
            label: "PlanarReflectionPass"
         )
         hasValidReflection = true
      }

      // 5. PASS 2: Full-Resolution HDR Main World Pass (Apple Silicon memoryless 4x MSAA resolving cleanly into hdrColor)
      let useMsaa = pipelines.msaaSampleCount > Constants.singleSampleCount && hdrMsaaColorTex != nil && hdrMsaaDepthTex != nil
      let mainColorTarget = useMsaa ? (hdrMsaaColorTex ?? hdrColor) : hdrColor
      let mainResolveTarget: MTLTexture? = useMsaa ? hdrColor : nil
      let mainDepthTarget = useMsaa ? hdrMsaaDepthTex : hdrDepthTex
      if let mainDepthTarget {
         encodeWorldPass(
            commandBuffer: commandBuffer,
            colorTarget: mainColorTarget,
            resolveTarget: mainResolveTarget,
            depthTarget: mainDepthTarget,
            pipelines: pipelines.mainPipelines,
            reflectionTexture: reflColor,
            uniforms: &mainUniforms,
            satUniforms: &satUniforms,
            buildingFootprints: buildingFootprints,
            heroTelemetryA: heroTelemetry.telemetryA,
            heroTelemetryB: heroTelemetry.telemetryB,
            heroTelemetryC: heroTelemetry.telemetryC,
            packetBuffer: activePacketBuffer,
            cameraPosition: pose.eye,
            palette: basePalette,
            heroBindings: heroBindings,
            bottleneckActive: bottleneckActive,
            spikeAmp: spikeAmp,
            nightFactor: nightFactor,
            label: "HDRMainWorldPass"
         )
      }

      // 6. PASS 3: Dual-Stage Separable Gaussian HDR Bloom
      encodeBloomPasses(
         commandBuffer: commandBuffer,
         hdrSource: hdrColor,
         tightA: tightA,
         tightB: tightB,
         wideA: wideA,
         wideB: wideB
      )

      // 7. Trigger zero-stall async CoreText HUD rasterization on dedicated background queue (or sync for offscreen capture)
      let isExtendedLinear = drawablePixelFormat == .rgba16Float
      let edrHeadroom: Float = isExtendedLinear ? max(1.0, rawEdrHeadroom) : 1.0
      let isEdrActive = isExtendedLinear && edrHeadroom > Constants.edrActivationThreshold

      let hudStateKey = "\(config.settings.paletteId.rawValue)|\(config.settings.hudDensity.rawValue)|\(config.settings.showBuildingCallouts)|\(config.settings.showFpsCounter)|\(config.settings.redactedMode)|\(config.settings.demoMode)|\(isNightWatch)|\(config.spikeOverride)"
      let hudAtlas = resolveOrScheduleHudAtlas(
         now: now,
         stateKey: hudStateKey,
         synchronous: synchronousHud,
         makeInput: {
            HUDFrameInput(
               viewProjection: vp,
               viewportPoints: CGSize(width: max(1.0, logicalBounds.width), height: max(1.0, logicalBounds.height)),
               backingScale: backingScale,
               palette: hudPalette,
               snapshot: effectiveSnapshot,
               heroBindings: heroBindings,
               connectionState: config.settings.demoMode ? .demo : config.telemetryUpdate.connectionState,
               elapsedTime: simulationTime,
               isNightWatch: isNightWatch,
               isRedacted: config.settings.redactedMode,
               isDemoMode: config.settings.demoMode,
               isSpikeActive: config.spikeOverride,
               isPreviewApp: config.isPreviewApp,
               displaySpan: activeSpan,
               measuredFps: smoothedFps,
               isEdrActive: isEdrActive,
               renderPixelWidth: internalRenderSize.width,
               renderPixelHeight: internalRenderSize.height,
               hudDensity: config.settings.hudDensity,
               showBuildingCallouts: config.settings.showBuildingCallouts,
               showFpsCounter: config.settings.showFpsCounter
            )
         }
      )

      // 8. PASS 4 & 5: ACES Filmic / EDR HDR Composite + Smooth 120 Hz GPU HUD Sprites
      let finalPassDesc = MTLRenderPassDescriptor()
      finalPassDesc.colorAttachments[0].texture = targetTexture
      finalPassDesc.colorAttachments[0].loadAction = .dontCare
      finalPassDesc.colorAttachments[0].storeAction = .store

      if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: finalPassDesc) {
         encoder.label = "ACESCompositeAndHUDOverlay"
         encoder.setDepthStencilState(sharedContext.noDepthState)

         var compUniforms = MetropolisCompositeUniforms(
            resolution: SIMD2<Float>(Float(drawableWidth), Float(drawableHeight)),
            time: simulationTime,
            nightFactor: nightFactor,
            luminanceScale: luminanceScale,
            edrHeadroom: edrHeadroom,
            isExtendedLinear: isExtendedLinear ? 1.0 : 0.0,
            padding2: 0.0,
            virtualUvRect: activeSpan.virtualUvRect
         )
         encoder.setRenderPipelineState(pipelines.compositePipeline)
         encoder.setFragmentBytes(&compUniforms, length: MemoryLayout<MetropolisCompositeUniforms>.stride, index: 0)
         encoder.setFragmentTexture(hdrColor, index: 0)
         encoder.setFragmentTexture(tightA, index: 1)
         encoder.setFragmentTexture(wideB, index: Constants.wideBloomTextureIndex)
         encoder.setFragmentSamplerState(sharedContext.linearClampSampler, index: 0)
         encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Constants.fullscreenTriangleVertexCount)

         if let atlas = hudAtlas {
            let uiEdrScale: Float = isExtendedLinear
               ? (isEdrActive
                  ? min(Constants.edrUiMaxScale, 1.0 + (edrHeadroom - 1.0) * Constants.edrUiHeadroomSlope)
                  : 1.0)
               : 0.0
            let driftPoints = SIMD2<Float>(
               oledDrift.x / Float(max(1.0, backingScale)),
               oledDrift.y / Float(max(1.0, backingScale))
            )
            encodeSmoothHudSprites(
               encoder: encoder,
               atlas: atlas,
               viewProjection: vp,
               cameraEye: pose.eye,
               span: activeSpan,
               viewportPoints: CGSize(width: max(1.0, logicalBounds.width), height: max(1.0, logicalBounds.height)),
               heroBindings: heroBindings,
               driftPoints: driftPoints,
               edrUiScale: uiEdrScale,
               elapsedSeconds: simulationTime,
               spriteBuffer: hudSpriteBuffers[currentBufferIndex]
            )
         }

         encoder.endEncoding()
      }
   }

   /// Encodes per-frame continuous floating-point sky columns, hero spire callouts, roaming telemetry overlay,
   /// and corner chrome into `encoder` for buttery 120 Hz ProMotion motion without CPU re-rasterization.
   private func encodeSmoothHudSprites(
      encoder: MTLRenderCommandEncoder,
      atlas: HUDAtlasFrame,
      viewProjection: simd_float4x4,
      cameraEye: SIMD3<Float>,
      span: DisplaySpanViewport,
      viewportPoints: CGSize,
      heroBindings: [HeroCitadelBinding],
      driftPoints: SIMD2<Float>,
      edrUiScale: Float,
      elapsedSeconds: Float,
      spriteBuffer: MTLBuffer
   ) {
      let width = viewportPoints.width
      let height = viewportPoints.height
      let uiScale = atlas.uiScale
      let margin = atlas.margin
      let driftX = CGFloat(driftPoints.x)
      let driftY = CGFloat(driftPoints.y)
      let viewportVec = SIMD2<Float>(Float(width), Float(height))

      // Live roaming overlay origin in logical points (continuous floats every frame).
      let virtualOrigin = MetropolisSceneMath.roamingOverlayOrigin(
         in: span,
         overlaySize: SIMD2<Float>(Float(atlas.overlayContentSize.width), Float(atlas.overlayContentSize.height)),
         margin: Float(margin),
         elapsedSeconds: Double(elapsedSeconds)
      )
      let overlayOriginX = CGFloat(virtualOrigin.x - span.screenX)
      let overlayTopY = CGFloat(virtualOrigin.y - span.screenY)
      let localBounds = CGRect(x: 0.0, y: 0.0, width: width, height: height)
      let rawScrimRect = CGRect(
         x: overlayOriginX - atlas.overlayOriginOffset.x,
         y: overlayTopY - atlas.overlayOriginOffset.y,
         width: atlas.overlayLogicalSize.width,
         height: atlas.overlayLogicalSize.height
      )
      let overlayVisible = atlas.overlayTexture != nil && rawScrimRect.intersects(localBounds)
      let overlayFootprint: CGRect
      if overlayVisible {
         let rawFootprint = CGRect(
            x: overlayOriginX - Constants.footprintPadLeft * uiScale,
            y: overlayTopY - Constants.footprintPadTop * uiScale,
            width: atlas.overlayContentSize.width + Constants.footprintPadWidth * uiScale,
            height: atlas.overlayContentSize.height + Constants.footprintPadHeight * uiScale
         )
         overlayFootprint = rawFootprint.intersection(localBounds)
      } else {
         overlayFootprint = .null
      }

      // Compute live corner reserved rectangles for collision-free hero spire callouts.
      let topLeftReserved: CGRect = (atlas.connectionState == .disconnected && !atlas.isDemoMode)
         ? CGRect(x: 0.0, y: 0.0, width: min(width, Constants.standbyReservedWidth * uiScale), height: Constants.standbyReservedHeight * uiScale)
         : CGRect(x: 0.0, y: 0.0, width: min(width, Constants.cornerReservedWidth * uiScale), height: Constants.cornerReservedHeight * uiScale)

      let topRightReserved: CGRect
      let fpsPos: CGPoint?
      if let fps = atlas.fpsSprite {
         let swayX = CGFloat(sin(elapsedSeconds * Constants.fpsSwaySpeedX)) * Constants.fpsSwayAmpX * uiScale
         let swayY = CGFloat(cos(elapsedSeconds * Constants.fpsSwaySpeedY)) * Constants.fpsSwayAmpY * uiScale
         let fx = max(margin, min(width - margin - fps.contentWidth, width - margin - fps.contentWidth - Constants.fpsSwayAmpX * uiScale + swayX))
         let fy = max(margin, margin + Constants.fpsYOffset * uiScale + swayY)
         fpsPos = CGPoint(x: fx, y: fy)
         topRightReserved = CGRect(x: max(0.0, fx - Constants.fpsPadX * uiScale), y: 0.0, width: fps.contentWidth + Constants.fpsPadX * uiScale + margin, height: Constants.fpsReservedHeight * uiScale)
      } else {
         fpsPos = nil
         topRightReserved = CGRect(x: max(0.0, width - Constants.cornerReservedWidth * uiScale), y: 0.0, width: min(width, Constants.cornerReservedWidth * uiScale), height: Constants.cornerReservedHeight * uiScale)
      }

      let bottomRightReserved: CGRect
      let hotkeyPos: CGPoint?
      if atlas.isPreviewApp, let hotkey = atlas.hotkeySprite {
         let hx = max(margin, width - margin - hotkey.contentWidth)
         let hy = height - margin + Constants.hintYOffset * uiScale
         hotkeyPos = CGPoint(x: hx, y: hy)
         bottomRightReserved = CGRect(x: max(0.0, hx - Constants.hintPadX * uiScale), y: max(0.0, hy - Constants.hintPadTop * uiScale), width: hotkey.contentWidth + margin + Constants.hintPadX * uiScale, height: Constants.hintReservedHeight * uiScale)
      } else {
         hotkeyPos = nil
         bottomRightReserved = CGRect(x: max(0.0, width - Constants.hintFallbackWidth * uiScale), y: max(0.0, height - Constants.hintReservedHeight * uiScale), width: Constants.hintFallbackWidth * uiScale, height: Constants.hintReservedHeight * uiScale)
      }

      hudSpriteScratch.removeAll(keepingCapacity: true)

      // Slice 1: 3D hero spire callouts with true 3D building depth occlusion and smooth ~0.25s fade (drawn from spriteAtlasTexture).
      let worldHudStart = hudSpriteScratch.count
      if atlas.hudDensity != .pure3D && atlas.showBuildingCallouts {
         appendHeroSpireCalloutSprites(
            atlas: atlas,
            viewProjection: viewProjection,
            cameraEye: cameraEye,
            viewport: viewportVec,
            heroBindings: heroBindings,
            reservedRects: [topLeftReserved, topRightReserved, overlayFootprint, bottomRightReserved],
            elapsedSeconds: elapsedSeconds,
            driftX: driftX,
            driftY: driftY
         )
      }
      let worldHudCount = hudSpriteScratch.count - worldHudStart

      // Slice 2: Roaming telemetry overlay + feathered scrim (drawn from overlayTexture).
      let overlayStart = hudSpriteScratch.count
      if overlayVisible {
         let x0 = Float(rawScrimRect.minX + driftX)
         let y0 = Float(rawScrimRect.minY + driftY)
         let x1 = x0 + Float(atlas.overlayLogicalSize.width)
         let y1 = y0 + Float(atlas.overlayLogicalSize.height)
         appendHudTexturedQuad(x0: x0, y0: y0, x1: x1, y1: y1, uvRect: SIMD4<Float>(0.0, 0.0, 1.0, 1.0), color: SIMD4<Float>(1.0, 1.0, 1.0, 1.0))
      }
      let overlayCount = hudSpriteScratch.count - overlayStart

      // Slice 3: Corner chrome (FPS badge, preview hotkey hint, centered amber reconnecting banner) (drawn from spriteAtlasTexture).
      let chromeStart = hudSpriteScratch.count
      if atlas.hudDensity != .pure3D && atlas.showFpsCounter, let fps = atlas.fpsSprite, let pos = fpsPos {
         let x0 = Float(pos.x - fps.padX + driftX)
         let y0 = Float(pos.y - fps.baselineOffsetY + driftY)
         appendHudTexturedQuad(x0: x0, y0: y0, x1: x0 + Float(fps.spriteWidth), y1: y0 + Float(fps.spriteHeight), uvRect: fps.uvRect, color: SIMD4<Float>(1.0, 1.0, 1.0, 1.0))
      }
      if let hotkey = atlas.hotkeySprite, let pos = hotkeyPos {
         let x0 = Float(pos.x - hotkey.padX + driftX)
         let y0 = Float(pos.y - hotkey.baselineOffsetY + driftY)
         appendHudTexturedQuad(x0: x0, y0: y0, x1: x0 + Float(hotkey.spriteWidth), y1: y0 + Float(hotkey.spriteHeight), uvRect: hotkey.uvRect, color: SIMD4<Float>(1.0, 1.0, 1.0, 1.0))
      }
      if atlas.hudDensity != .pure3D, let standby = atlas.standbySprite {
         let sx = (width - standby.contentWidth) * Constants.halfFactor
         let sy = margin + Constants.standbyYOffset * uiScale
         let x0 = Float(sx - standby.padX + driftX)
         let y0 = Float(sy - standby.baselineOffsetY + driftY)
         appendHudTexturedQuad(x0: x0, y0: y0, x1: x0 + Float(standby.spriteWidth), y1: y0 + Float(standby.spriteHeight), uvRect: standby.uvRect, color: SIMD4<Float>(1.0, 1.0, 1.0, 1.0))
      }
      let chromeCount = hudSpriteScratch.count - chromeStart

      guard !hudSpriteScratch.isEmpty else {
         return
      }

      hudSpriteScratch.withUnsafeBytes { rawBytes in
         if let basePtr = rawBytes.baseAddress {
            let copyBytes = min(rawBytes.count, spriteBuffer.length)
            spriteBuffer.contents().copyMemory(from: basePtr, byteCount: copyBytes)
         }
      }

      var spriteUniforms = MetropolisHudSpriteUniforms(
         viewportPoints: viewportVec,
         edrUiScale: edrUiScale,
         opacity: 1.0
      )
      encoder.setRenderPipelineState(pipelines.hudSpritePipeline)
      encoder.setVertexBuffer(spriteBuffer, offset: 0, index: 0)
      encoder.setVertexBytes(&spriteUniforms, length: MemoryLayout<MetropolisHudSpriteUniforms>.stride, index: 1)
      encoder.setFragmentBytes(&spriteUniforms, length: MemoryLayout<MetropolisHudSpriteUniforms>.stride, index: 0)
      encoder.setFragmentSamplerState(sharedContext.linearClampSampler, index: 0)

      if worldHudCount > 0, let atlasTex = atlas.spriteAtlasTexture {
         encoder.setFragmentTexture(atlasTex, index: 0)
         encoder.drawPrimitives(type: .triangle, vertexStart: worldHudStart, vertexCount: worldHudCount)
      }
      if overlayCount > 0, let overlayTex = atlas.overlayTexture {
         encoder.setFragmentTexture(overlayTex, index: 0)
         encoder.drawPrimitives(type: .triangle, vertexStart: overlayStart, vertexCount: overlayCount)
      }
      if chromeCount > 0, let atlasTex = atlas.spriteAtlasTexture {
         encoder.setFragmentTexture(atlasTex, index: 0)
         encoder.drawPrimitives(type: .triangle, vertexStart: chromeStart, vertexCount: chromeCount)
      }
   }

   /// Projects every hero citadel spire tip using the live frame matrix and appends smoothly fading sub-pixel leader lines, diamonds, and callout strips.
   private func appendHeroSpireCalloutSprites(
      atlas: HUDAtlasFrame,
      viewProjection: simd_float4x4,
      cameraEye: SIMD3<Float>,
      viewport: SIMD2<Float>,
      heroBindings: [HeroCitadelBinding],
      reservedRects: [CGRect],
      elapsedSeconds: Float,
      driftX: CGFloat,
      driftY: CGFloat
   ) {
      let uiScale = atlas.uiScale
      let margin = atlas.margin
      let width = CGFloat(viewport.x)
      let height = CGFloat(viewport.y)
      let calloutHeight = Constants.calloutHeight * uiScale
      let minY = margin + Constants.calloutMinYOffset * uiScale
      let maxY = max(minY, height - margin - Constants.calloutMaxYOffset * uiScale)
      let diamondHalfQuad = Float(Constants.diamondMarkerRadius * uiScale * atlas.diamondQuadScaleRatio)
      let lineHalfWidth = max(Constants.hudSpriteMinLineHalfWidth, Float(max(1.0, Constants.leaderLineWidthScale * uiScale) * Constants.halfFactor) / Constants.hudSpriteAaLineInner)

      let isFirstFade = lastCalloutFadeTime < 0.0
      let dt: Float = isFirstFade
         ? Constants.calloutFadeDurationSeconds
         : min(Constants.calloutFadeMaxDeltaSeconds, max(0.0, elapsedSeconds - lastCalloutFadeTime))
      lastCalloutFadeTime = elapsedSeconds
      let fadeStep = dt / Constants.calloutFadeDurationSeconds

      var placedRects = reservedRects

      for sprite in atlas.calloutSprites {
         guard let bindingIndex = heroBindings.firstIndex(where: { $0.slotIndex == sprite.slotIndex }) else {
            continue
         }
         let node = heroBindings[bindingIndex]
         let fadeSlotIdx: Int
         if node.isSatellite {
            fadeSlotIdx = min(Constants.maxTrackedCalloutSlots - 1, Constants.maxHeroTelemetrySlots + max(0, node.satelliteParcelIndex))
         } else {
            fadeSlotIdx = min(Constants.maxHeroTelemetrySlots - 1, max(0, node.slotIndex))
         }

         let effectiveTop = node.effectiveSpireTop
         let tipWorld = SIMD3<Float>(node.position.x, effectiveTop + Constants.spireTipOffsetY, node.position.z)
         let labelWorld = SIMD3<Float>(node.position.x, effectiveTop + Constants.spireLabelOffsetY, node.position.z)
         guard let pTip = MetropolisSceneMath.projectWorldToScreen(viewProjection: viewProjection, worldPoint: tipWorld, viewportSize: viewport),
            let pLbl = MetropolisSceneMath.projectWorldToScreen(viewProjection: viewProjection, worldPoint: labelWorld, viewportSize: viewport)
         else {
            calloutOpacity[fadeSlotIdx] = isFirstFade ? 0.0 : max(0.0, calloutOpacity[fadeSlotIdx] - fadeStep)
            continue
         }

         let inViewport = pLbl.x > Float(margin)
            && pLbl.x < viewport.x - Float(margin)
            && pTip.y > Constants.spireTipMinScreenY * Float(uiScale)
            && pLbl.y < viewport.y - Float(margin) - Constants.spireLabelBottomPad * Float(uiScale)

         let lineWidth = sprite.lineWidth
         let lx = max(margin + Constants.calloutEdgeInset * uiScale, min(width - margin - Constants.calloutEdgeInset * uiScale, CGFloat(pLbl.x)))
         let startX = max(margin, min(max(margin, width - lineWidth - margin), lx - lineWidth * Constants.halfFactor))
         let ly = max(minY, min(maxY, CGFloat(pLbl.y)))

         let labelRect = CGRect(
            x: startX - Constants.calloutBoundsPadX * uiScale,
            y: ly - calloutHeight,
            width: lineWidth + Constants.calloutBoundsPadWidth * uiScale,
            height: calloutHeight + Constants.calloutBoundsPadHeight * uiScale
         )

         let is3DOccluded = CalloutOcclusionSolver.isBuildingOccluded(cameraEye: cameraEye, bindings: heroBindings, targetIndex: bindingIndex)
         let unoccluded = inViewport && !is3DOccluded && !placedRects.contains(where: { $0.intersects(labelRect) })
         if unoccluded && node.calloutOpacity > Constants.calloutFadeVisibleEpsilon {
            placedRects.append(labelRect)
         }

         let targetFade: Float = unoccluded ? node.calloutOpacity : 0.0
         let nextFade: Float
         if isFirstFade {
            nextFade = targetFade
         } else {
            let delta = min(fadeStep, max(-fadeStep, targetFade - calloutOpacity[fadeSlotIdx]))
            nextFade = calloutOpacity[fadeSlotIdx] + delta
         }
         calloutOpacity[fadeSlotIdx] = nextFade
         let smoothFade = nextFade * nextFade * (Constants.smoothstepCoeffA - Constants.smoothstepCoeffB * nextFade)
         guard smoothFade > Constants.calloutFadeVisibleEpsilon else {
            continue
         }

         let anchorX = max(startX, min(startX + lineWidth, lx))
         let tx = max(margin, min(width - margin, CGFloat(pTip.x)))
         let ty = max(ly + Constants.leaderMinYOffset * uiScale, min(height - margin, CGFloat(pTip.y)))
         let leaderEndY = min(ty, ly + Constants.leaderMaxLengthY * uiScale)
         let anchorY = ly + Constants.leaderAnchorYOffset * uiScale

         let lc = sprite.leaderColor
         appendHudAntiAliasedLineQuad(
            x0: Float(tx + driftX),
            y0: Float(leaderEndY + driftY),
            x1: Float(anchorX + driftX),
            y1: Float(anchorY + driftY),
            halfWidth: lineHalfWidth,
            color: SIMD4<Float>(Float(lc.red), Float(lc.green), Float(lc.blue), Float(lc.alpha) * smoothFade)
         )

         let tc = sprite.toneColor
         let dCx = Float(anchorX + driftX)
         let dCy = Float(anchorY + driftY)
         appendHudTexturedQuad(
            x0: dCx - diamondHalfQuad,
            y0: dCy - diamondHalfQuad,
            x1: dCx + diamondHalfQuad,
            y1: dCy + diamondHalfQuad,
            uvRect: atlas.diamondUvRect,
            color: SIMD4<Float>(Float(tc.red), Float(tc.green), Float(tc.blue), Float(tc.alpha) * smoothFade)
         )

         let textBaselineY = ly - Constants.calloutTextYOffset * uiScale
         let textX0 = Float(startX - sprite.padX + driftX)
         let textY0 = Float(textBaselineY - sprite.baselineOffsetY + driftY)
         appendHudTexturedQuad(
            x0: textX0,
            y0: textY0,
            x1: textX0 + Float(sprite.spriteWidth),
            y1: textY0 + Float(sprite.spriteHeight),
            uvRect: sprite.uvRect,
            color: SIMD4<Float>(1.0, 1.0, 1.0, smoothFade)
         )
      }
   }

   /// Appends a textured screen-space HUD quad (6 vertices) to `hudSpriteScratch`.
   private func appendHudTexturedQuad(
      x0: Float,
      y0: Float,
      x1: Float,
      y1: Float,
      uvRect: SIMD4<Float>,
      color: SIMD4<Float>
   ) {
      guard hudSpriteScratch.count + Constants.quadVertexCount <= Constants.maxHudSpriteVertices else {
         return
      }
      let tl = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x0, y0), uv: SIMD2<Float>(uvRect.x, uvRect.y), color: color)
      let tr = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x1, y0), uv: SIMD2<Float>(uvRect.z, uvRect.y), color: color)
      let br = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x1, y1), uv: SIMD2<Float>(uvRect.z, uvRect.w), color: color)
      let bl = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x0, y1), uv: SIMD2<Float>(uvRect.x, uvRect.w), color: color)
      hudSpriteScratch.append(tl)
      hudSpriteScratch.append(tr)
      hudSpriteScratch.append(br)
      hudSpriteScratch.append(tl)
      hudSpriteScratch.append(br)
      hudSpriteScratch.append(bl)
   }

   /// Appends an analytically anti-aliased leader-line ribbon quad (6 vertices) to `hudSpriteScratch`.
   private func appendHudAntiAliasedLineQuad(
      x0: Float,
      y0: Float,
      x1: Float,
      y1: Float,
      halfWidth: Float,
      color: SIMD4<Float>
   ) {
      guard hudSpriteScratch.count + Constants.quadVertexCount <= Constants.maxHudSpriteVertices else {
         return
      }
      let dx = x1 - x0
      let dy = y1 - y0
      let len = hypot(dx, dy)
      guard len >= Constants.hudSpriteMinLineLength else {
         return
      }
      let nx = (-dy / len) * halfWidth
      let ny = (dx / len) * halfWidth
      let uvNeg = SIMD2<Float>(Constants.hudSpriteAaLineModeU, -1.0)
      let uvPos = SIMD2<Float>(Constants.hudSpriteAaLineModeU, 1.0)
      let v0 = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x0 - nx, y0 - ny), uv: uvNeg, color: color)
      let v1 = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x0 + nx, y0 + ny), uv: uvPos, color: color)
      let v2 = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x1 + nx, y1 + ny), uv: uvPos, color: color)
      let v3 = MetropolisHudSpriteVertex(posPx: SIMD2<Float>(x1 - nx, y1 - ny), uv: uvNeg, color: color)
      hudSpriteScratch.append(v0)
      hudSpriteScratch.append(v1)
      hudSpriteScratch.append(v2)
      hudSpriteScratch.append(v0)
      hudSpriteScratch.append(v2)
      hudSpriteScratch.append(v3)
   }

   /// Returns a cached synthetic demo snapshot refreshed at 2 Hz or immediately when demo mode flags change.
   private func resolveCachedDemoSnapshot(
      at elapsedSeconds: Float,
      spike: Bool,
      nightWatch: Bool,
      redacted: Bool
   ) -> VigiliaSnapshot {
      if let cached = cachedDemoSnapshot,
         spike == cachedDemoSpike,
         nightWatch == cachedDemoNight,
         redacted == cachedDemoRedacted,
         abs(elapsedSeconds - cachedDemoSnapshotTime) < Constants.demoSnapshotRefreshInterval
      {
         return cached
      }

      let generated = DemoSnapshotGenerator.makeSnapshot(
         elapsedSeconds: Double(elapsedSeconds),
         spike: spike,
         nightWatch: nightWatch,
         redacted: redacted
      )
      cachedDemoSnapshot = generated
      cachedDemoSnapshotTime = elapsedSeconds
      cachedDemoSpike = spike
      cachedDemoNight = nightWatch
      cachedDemoRedacted = redacted
      return generated
   }

   /// Returns the latest completed HUD atlas frame lock-free and kicks off a background raster pass when due or on settings change.
   private func resolveOrScheduleHudAtlas(
      now: CFAbsoluteTime,
      stateKey: String,
      synchronous: Bool,
      makeInput: () -> HUDFrameInput
   ) -> HUDAtlasFrame? {
      if synchronous {
         let input = makeInput()
         let atlas = textRasterizer.rasterizeHUDAtlas(input)
         hudState.withLock {
            $0.latestAtlas = atlas
            $0.lastStateKey = stateKey
            $0.lastKickoffTime = now
         }
         return atlas
      }

      let (currentAtlas, shouldDispatch) = hudState.withLock { state -> (HUDAtlasFrame?, Bool) in
         let stateChanged = state.lastStateKey != stateKey
         let due = state.latestAtlas == nil || stateChanged || (now - state.lastKickoffTime) >= Constants.hudRefreshInterval
         if due && !state.isRasterizing {
            state.isRasterizing = true
            state.lastStateKey = stateKey
            state.lastKickoffTime = now
            return (state.latestAtlas, true)
         }
         return (state.latestAtlas, false)
      }

      if shouldDispatch {
         let input = makeInput()
         hudQueue.async { [textRasterizer, hudState] in
            let renderedAtlas = textRasterizer.rasterizeHUDAtlas(input)
            hudState.withLock { state in
               if let renderedAtlas {
                  state.latestAtlas = renderedAtlas
               }
               state.isRasterizing = false
            }
         }
      }

      return currentAtlas
   }

   /// Smooths per-hero thermal envelopes, full-fleet ocean roughness, and monotonic wave/surf/fog phase clocks.
   private func updateSmoothedThermalEnvelopes(
      snapshot: VigiliaSnapshot?,
      heroBindings: [HeroCitadelBinding],
      spikeOverride: Bool,
      simulationTime: Float,
      dt: Float
   ) {
      let spikeAmp: Float = spikeOverride ? 1.0 : 0.0
      let targetFleetLoad = snapshot != nil
         ? MetropolisSceneMath.computeAggregateFleetLoad(snapshot: snapshot, spikeAmp: spikeAmp)
         : MetropolisSceneMath.computeAggregateFleetLoad(bindings: heroBindings, spikeAmp: spikeAmp)
      let isReset = !hasInitializedThermalEnvelopes || simulationTime < lastThermalSimTime
      let stepDt = isReset ? 0.0 : max(0.0, min(Float(Constants.maxDeltaTimeSeconds), dt > 0.0 ? dt : (simulationTime - lastThermalSimTime)))
      lastThermalSimTime = simulationTime

      if isReset {
         smoothedFleetLoad = targetFleetLoad
         oceanWaveClock = simulationTime * (Constants.oceanWaveSpeedCalm + (Constants.oceanWaveSpeedStorm - Constants.oceanWaveSpeedCalm) * smoothedFleetLoad)
         oceanSurfClock = simulationTime * (Constants.oceanSurfSpeedCalm + (Constants.oceanSurfSpeedStorm - Constants.oceanSurfSpeedCalm) * smoothedFleetLoad)
         oceanFogClock = simulationTime * (Constants.oceanFogSpeedCalm + (Constants.oceanFogSpeedStorm - Constants.oceanFogSpeedCalm) * smoothedFleetLoad)
      } else {
         let seaRate = targetFleetLoad > smoothedFleetLoad ? Constants.fleetLoadRiseRate : Constants.fleetLoadDecayRate
         smoothedFleetLoad += (targetFleetLoad - smoothedFleetLoad) * (1.0 - exp(-stepDt * seaRate))
         oceanWaveClock += stepDt * (Constants.oceanWaveSpeedCalm + (Constants.oceanWaveSpeedStorm - Constants.oceanWaveSpeedCalm) * smoothedFleetLoad)
         oceanSurfClock += stepDt * (Constants.oceanSurfSpeedCalm + (Constants.oceanSurfSpeedStorm - Constants.oceanSurfSpeedCalm) * smoothedFleetLoad)
         oceanFogClock += stepDt * (Constants.oceanFogSpeedCalm + (Constants.oceanFogSpeedStorm - Constants.oceanFogSpeedCalm) * smoothedFleetLoad)
      }

      let riseAlpha = 1.0 - exp(-stepDt * Constants.thermalRiseRate)
      let decayAlpha = 1.0 - exp(-stepDt * Constants.thermalDecayRate)

      for slotIdx in 0..<Constants.maxTrackedHeroSlots {
         let binding = heroBindings.first(where: { $0.slotIndex == slotIdx })
         let target: Float
         if spikeOverride && slotIdx == Constants.heroSlotBottleneck {
            target = 1.0
         } else if let b = binding {
            if b.isBottlenecked {
               target = 1.0
            } else if b.isStandby || b.isOffline {
               target = 0.0
            } else {
               let ramp = min(1.0, max(0.0, (b.normalizedLoad - Constants.bottleneckRampStartLoad) / Constants.bottleneckRampSpan))
               target = ramp * ramp * (Constants.smoothstepCoeffA - Constants.smoothstepCoeffB * ramp) * Constants.subThresholdBottleneckWeight
            }
         } else {
            target = 0.0
         }

         if !hasInitializedThermalEnvelopes {
            smoothedHeroHot[slotIdx] = target
         } else {
            let alpha = target > smoothedHeroHot[slotIdx] ? riseAlpha : decayAlpha
            smoothedHeroHot[slotIdx] += (target - smoothedHeroHot[slotIdx]) * alpha
            if smoothedHeroHot[slotIdx] < Constants.thermalZeroEpsilon && target <= 0.0 {
               smoothedHeroHot[slotIdx] = 0.0
            }
         }
      }
      hasInitializedThermalEnvelopes = true
   }

   /// Packs per-hero live compute load and smoothed thermal bottleneck uniforms matching Windows `BuildingConstants`.
   private func packHeroLoadUniforms(heroBindings: [HeroCitadelBinding]) -> (
      loads0: SIMD4<Float>,
      loads1: SIMD4<Float>,
      bottleneckB: SIMD4<Float>
   ) {
      /// Resolves normalized compute load for `slotIndex`, returning `0` when absent, offline, or standby.
      func loadFor(_ slotIndex: Int) -> Float {
         guard let b = heroBindings.first(where: { $0.slotIndex == slotIndex }), !b.isOffline, !b.isStandby else {
            return 0.0
         }
         return b.normalizedLoad
      }

      let loads0 = SIMD4<Float>(
         loadFor(Constants.heroSlotPrimary),
         loadFor(Constants.heroSlotBottleneck),
         loadFor(Constants.heroSlotSecondary),
         loadFor(Constants.heroSlotTertiary)
      )
      let loads1 = SIMD4<Float>(
         loadFor(Constants.heroSlotOffline),
         smoothedHeroHot[Constants.heroSlotPrimary],
         smoothedHeroHot[Constants.heroSlotBottleneck],
         smoothedHeroHot[Constants.heroSlotSecondary]
      )
      let bottleneckB = SIMD4<Float>(
         smoothedHeroHot[Constants.heroSlotTertiary],
         smoothedHeroHot[Constants.heroSlotOffline],
         0.0,
         0.0
      )
      return (loads0, loads1, bottleneckB)
   }

   /// Packs per-host CPU, GPU, memory, directional network RX/TX, standby state, smoothed thermal envelope, SSD, and HDD normalized telemetry vectors for up to 16 fleet slots.
   private func packHeroTelemetryArrays(heroBindings: [HeroCitadelBinding]) -> (
      telemetryA: [SIMD4<Float>],
      telemetryB: [SIMD4<Float>],
      telemetryC: [SIMD4<Float>]
   ) {
      var telA = Array(repeating: SIMD4<Float>(0.0, Constants.noGpuSentinel, 0.0, 0.0), count: Constants.maxHeroTelemetrySlots)
      var telB = Array(repeating: SIMD4<Float>(0.0, 0.0, 0.0, 0.0), count: Constants.maxHeroTelemetrySlots)
      var telC = Array(repeating: SIMD4<Float>(0.0, 0.0, 0.0, 0.0), count: Constants.maxHeroTelemetrySlots)
      for binding in heroBindings {
         let slotIdx = binding.slotIndex
         if binding.isSatellite || slotIdx < 0 || slotIdx >= Constants.maxHeroTelemetrySlots {
            continue
         }
         telA[slotIdx] = SIMD4<Float>(
            binding.cpuLoad,
            binding.hasGpu ? binding.gpuLoad : Constants.noGpuSentinel,
            binding.ramLoad,
            binding.ramActivity
         )
         telB[slotIdx] = SIMD4<Float>(
            binding.netRxActivity,
            binding.netTxActivity,
            binding.isStandby ? 1.0 : 0.0,
            smoothedHeroHot[slotIdx]
         )
         telC[slotIdx] = SIMD4<Float>(
            binding.ssdUsedLoad,
            binding.ssdActivity,
            binding.hddUsedLoad,
            binding.hddActivity
         )
      }
      return (telA, telB, telC)
   }

   /// Computes dynamic spire/water accent lights strictly from active fleet towers (zero phantom lights on 1-node clusters).
   private func computeDynamicAccentLights(heroBindings: [HeroCitadelBinding], spikeAmp: Float) -> (
      primary: SIMD4<Float>,
      alert: SIMD4<Float>,
      secondary: SIMD4<Float>
   ) {
      var primaryLight = SIMD4<Float>(0.0, 42.0, 0.0, 0.0)
      var alertLight = SIMD4<Float>(0.0, 34.0, 0.0, 0.0)
      var secondaryLight = SIMD4<Float>(0.0, 28.0, 0.0, 0.0)

      var hottestScore: Float = 0.0
      var bestSecondaryLoad: Float = -1.0
      var firstPeer: HeroCitadelBinding?

      for binding in heroBindings where !binding.isSatellite && !binding.isOffline {
         let yPos = max(18.0, binding.height * 0.52)
         if binding.slotIndex == Constants.heroSlotPrimary {
            primaryLight = SIMD4<Float>(binding.position.x, yPos, binding.position.z, binding.isStandby ? 0.25 : 1.0)
            continue
         }

         if binding.isStandby {
            continue
         }

         if firstPeer == nil {
            firstPeer = binding
         }

         let sIdx = binding.slotIndex
         let hot = (sIdx >= 0 && sIdx < Constants.maxTrackedHeroSlots) ? smoothedHeroHot[sIdx] : 0.0
         if hot > hottestScore {
            hottestScore = hot
            alertLight = SIMD4<Float>(binding.position.x, yPos, binding.position.z, min(1.0, hot))
         }

         if binding.normalizedLoad > bestSecondaryLoad {
            bestSecondaryLoad = binding.normalizedLoad
            secondaryLight = SIMD4<Float>(binding.position.x, yPos, binding.position.z, min(1.0, 0.45 + binding.normalizedLoad * 0.55))
         }
      }

      if spikeAmp > 0.05 && alertLight.w < spikeAmp {
         if let target = firstPeer ?? heroBindings.first(where: { !$0.isSatellite && !$0.isOffline }) {
            alertLight = SIMD4<Float>(target.position.x, max(18.0, target.height * 0.52), target.position.z, spikeAmp)
         }
      }

      return (primaryLight, alertLight, secondaryLight)
   }

   /// Packs organic satellite parcel elevation, scale, tilt, power, weathering decay, surge wake, and link opacity for Metal shaders.
   private func packSatelliteLifecycleUniforms() -> SatelliteLifecycleUniforms {
      let parcels = satelliteLifecycle.parcels
      let anchors = MetropolisSceneMath.satelliteAnchors

      func aAt(_ idx: Int) -> SIMD4<Float> {
         guard idx < parcels.count, parcels[idx].isOccupied else {
            return SIMD4<Float>(0.0, 1.0, 0.0, 0.0)
         }
         let p = parcels[idx]
         return SIMD4<Float>(p.sinkOffsetY, p.heightScale, p.tiltX, p.tiltZ)
      }

      func bAt(_ idx: Int) -> SIMD4<Float> {
         guard idx < parcels.count, parcels[idx].isOccupied else {
            return SIMD4<Float>(1.0, 0.0, 0.0, 1.0)
         }
         let p = parcels[idx]
         return SIMD4<Float>(p.powerLevel, p.decayFactor, p.surgeWake, p.baseHeight)
      }

      func anchorAt(_ idx: Int) -> SIMD4<Float> {
         guard idx < parcels.count, parcels[idx].isOccupied, idx < anchors.count else {
            return SIMD4<Float>(0.0, 0.0, 1.0, 0.0)
         }
         let anchor = anchors[idx]
         return SIMD4<Float>(anchor.x, anchor.z, parcels[idx].linkOpacity, 0.0)
      }

      return SatelliteLifecycleUniforms(
         lifecycleA: (aAt(0), aAt(1), aAt(2), aAt(3), aAt(4), aAt(5), aAt(6), aAt(7)),
         lifecycleB: (bAt(0), bAt(1), bAt(2), bAt(3), bAt(4), bAt(5), bAt(6), bAt(7)),
         anchorAndLink: (anchorAt(0), anchorAt(1), anchorAt(2), anchorAt(3), anchorAt(4), anchorAt(5), anchorAt(6), anchorAt(7))
      )
   }

   // MARK: - Render Passes

   /// Encodes one full 3D world pass (sky dome, real-entity citadels, wet reflective floor, gossamer links, data motes, and holographic FX) into `colorTarget`.
   private func encodeWorldPass(
      commandBuffer: MTLCommandBuffer,
      colorTarget: MTLTexture,
      resolveTarget: MTLTexture?,
      depthTarget: MTLTexture,
      pipelines: SharedMetalContext.WorldPipelines,
      reflectionTexture: MTLTexture?,
      uniforms: inout MetropolisFrameUniforms,
      satUniforms: inout SatelliteLifecycleUniforms,
      buildingFootprints: [SIMD4<Float>],
      heroTelemetryA: [SIMD4<Float>],
      heroTelemetryB: [SIMD4<Float>],
      heroTelemetryC: [SIMD4<Float>],
      packetBuffer: MTLBuffer,
      cameraPosition: SIMD3<Float>,
      palette: MetropolisPalette,
      heroBindings: [HeroCitadelBinding],
      bottleneckActive: Float,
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
      let satUniformsLen = MemoryLayout<SatelliteLifecycleUniforms>.stride

      // 1. Opaque real-entity fleet citadels & active workload/service pavilions (populate depth first for Early-Z sky)
      encoder.setRenderPipelineState(pipelines.building)
      encoder.setDepthStencilState(sharedContext.opaqueDepthState)
      encoder.setCullMode(isMainPass ? .back : .front)
      encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
      encoder.setVertexBytes(&satUniforms, length: satUniformsLen, index: Constants.buildingSatelliteVertexIndex)
      encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
      heroTelemetryA.withUnsafeBytes { rawA in
         if let base = rawA.baseAddress {
            encoder.setFragmentBytes(base, length: rawA.count, index: Constants.buildingTelemetryAFragmentIndex)
         }
      }
      heroTelemetryB.withUnsafeBytes { rawB in
         if let base = rawB.baseAddress {
            encoder.setFragmentBytes(base, length: rawB.count, index: Constants.buildingTelemetryBFragmentIndex)
         }
      }
      heroTelemetryC.withUnsafeBytes { rawC in
         if let base = rawC.baseAddress {
            encoder.setFragmentBytes(base, length: rawC.count, index: Constants.buildingTelemetryCFragmentIndex)
         }
      }
      encoder.setFragmentBytes(&satUniforms, length: satUniformsLen, index: Constants.buildingSatelliteFragmentIndex)
      encoder.setFragmentTexture(sharedContext.noiseTexture, index: 0)
      encoder.setFragmentSamplerState(sharedContext.linearWrapSampler, index: 0)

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

      // 2. Load-reactive 6-wave Gerstner ocean with broken skyline reflections, crashing building surf, and swirling sea fog (main pass only)
      if isMainPass, let reflectionTexture, let floorPipeline = pipelines.floor {
         encoder.setRenderPipelineState(floorPipeline)
         encoder.setCullMode(.none)
         encoder.setVertexBuffer(floorVertexBuffer, offset: 0, index: 0)
         encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
         buildingFootprints.withUnsafeBytes { rawFp in
            if let base = rawFp.baseAddress {
               encoder.setVertexBytes(base, length: rawFp.count, index: Constants.floorFootprintsVertexIndex)
               encoder.setFragmentBytes(base, length: rawFp.count, index: Constants.floorFootprintsFragmentIndex)
            }
         }
         encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
         encoder.setFragmentTexture(reflectionTexture, index: 0)
         encoder.setFragmentTexture(sharedContext.noiseTexture, index: 1)
         encoder.setFragmentSamplerState(sharedContext.linearClampSampler, index: 0)
         encoder.setFragmentSamplerState(sharedContext.linearWrapSampler, index: 1)
         encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: floorIndexCount,
            indexType: .uint32,
            indexBuffer: floorIndexBuffer,
            indexBufferOffset: 0
         )
      }

      // 3. Pitch-obsidian night sky dome at far depth Z=0.9999 with Early-Z rejection against buildings & floor
      encoder.setRenderPipelineState(pipelines.sky)
      encoder.setDepthStencilState(sharedContext.transparentDepthState)
      encoder.setCullMode(.none)
      encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
      encoder.setFragmentTexture(sharedContext.noiseTexture, index: 0)
      encoder.setFragmentSamplerState(sharedContext.linearWrapSampler, index: 0)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Constants.fullscreenTriangleVertexCount)

      // 4. Transparent gossamer energy links strictly between real active entities
      encoder.setRenderPipelineState(pipelines.highway)
      encoder.setDepthStencilState(sharedContext.transparentDepthState)
      encoder.setCullMode(.none)
      if let ribbonVB = ribbonVertexBuffer, let ribbonIB = ribbonIndexBuffer, !geometryPack.ribbonIndices.isEmpty {
         encoder.setVertexBuffer(ribbonVB, offset: 0, index: 0)
         encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
         encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
         encoder.setFragmentBytes(&satUniforms, length: satUniformsLen, index: Constants.highwaySatelliteFragmentIndex)
         encoder.setFragmentTexture(sharedContext.noiseTexture, index: 0)
         encoder.setFragmentSamplerState(sharedContext.linearWrapSampler, index: 0)
         encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: geometryPack.ribbonIndices.count,
            indexType: .uint32,
            indexBuffer: ribbonIB,
            indexBufferOffset: 0
         )
      }

      // 5. Restrained translucent drifting data motes along active entity links (main pass only)
      if isMainPass, !packetFleet.isEmpty {
         encoder.setRenderPipelineState(pipelines.packet)
         encoder.setVertexBuffer(packetQuadBuffer, offset: 0, index: 0)
         encoder.setVertexBuffer(packetBuffer, offset: 0, index: 1)
         encoder.setVertexBytes(&uniforms, length: uniformsLen, index: Constants.packetFrameUniformsIndex)
         encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Constants.quadVertexCount, instanceCount: packetFleet.count)
      }

      // 6. Holographic FX: shockwave rings, primary orbital halos, god-rays, mist plumes, and offline lattice beacons
      encoder.setRenderPipelineState(pipelines.ring)
      encoder.setVertexBuffer(fxQuadBuffer, offset: 0, index: 0)
      encoder.setVertexBytes(&uniforms, length: uniformsLen, index: 1)
      encoder.setFragmentBytes(&uniforms, length: uniformsLen, index: 0)
      encoder.setFragmentTexture(sharedContext.noiseTexture, index: 0)
      encoder.setFragmentSamplerState(sharedContext.linearWrapSampler, index: 0)

      // 6a. Molten crimson shockwave vortex rings rendered dynamically on every active bottlenecked fleet tower
      var drewShockwave = false
      for tower in heroBindings where !tower.isSatellite && !tower.isOffline && !tower.isStandby {
         let sIdx = tower.slotIndex
         let hot = (sIdx >= 0 && sIdx < Constants.maxTrackedHeroSlots) ? smoothedHeroHot[sIdx] : 0.0
         let effectiveHot = (spikeAmp > Constants.shockwaveSpikeThreshold && !drewShockwave && sIdx == Constants.heroSlotBottleneck)
            ? max(hot, spikeAmp)
            : hot
         guard effectiveHot > Constants.shockwaveBottleneckThreshold else {
            continue
         }
         drewShockwave = true
         let towerR = min(Constants.heroRadiusMaxScale, max(Constants.heroRadiusMinScale, tower.radius / Constants.heroBaselineRadius))
         let smoothFade = effectiveHot * effectiveHot * (Constants.smoothstepCoeffA - Constants.smoothstepCoeffB * effectiveHot)
         let radiusScale = (Constants.shockwaveRadiusBase + Constants.shockwaveRadiusFadeGain * smoothFade) * towerR
         for ring in Constants.shockwaveRings {
            let model = MetropolisSceneMath.horizontalRingMatrix(
               center: SIMD3<Float>(tower.position.x, tower.height * ring.heightFraction, tower.position.z),
               radius: (ring.baseRadius + spikeAmp * ring.spikeRadiusGain) * radiusScale,
               tiltX: ring.tiltX,
               tiltZ: ring.tiltZ
            )
            drawFXQuad(
               encoder: encoder,
               model: model,
               colorA: palette.crimson,
               colorB: Constants.shockwaveSecondaryColor,
               param: ring.phase,
               fxType: Constants.fxTypeShockwave
            )
         }
      }

      // 6b. Primary host spinning cyan orbital halos
      if let ws = heroBindings.first {
         let wsR = min(Constants.orbitalMaxScale, max(Constants.orbitalMinScale, ws.radius / Constants.orbitalBaselineRadius))
         for ring in Constants.orbitalRings {
            let model = MetropolisSceneMath.horizontalRingMatrix(
               center: SIMD3<Float>(ws.position.x, ws.height * ring.heightFraction, ws.position.z),
               radius: ring.baseRadius * wsR,
               tiltX: ring.tiltX,
               tiltZ: ring.tiltZ
            )
            drawFXQuad(
               encoder: encoder,
               model: model,
               colorA: palette.primary,
               colorB: palette.bright,
               param: ring.phase,
               fxType: Constants.fxTypeOrbitalHalo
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
               param: ray.intensity * (1.0 - nightFactor * Constants.godRayNightDimFactor),
               fxType: Constants.fxTypeGodRay
            )
         }

         // Billowing low-altitude ground fog banks rendered with premultiplied alpha so they veil tower bases above the ocean
         encoder.setRenderPipelineState(pipelines.mist)
         for plume in mistPlumes {
            let tint: SIMD3<Float>
            switch plume.tint {
            case .crimson:
               tint = palette.crimson * Constants.mistCrimsonScale
            case .bright:
               tint = palette.bright * Constants.mistBrightScale
            case .primary:
               tint = palette.primary * Constants.mistPrimaryScale
            case .secondary:
               tint = palette.secondary * Constants.mistSecondaryScale
            case .fog:
               tint = palette.skyHorizon * Constants.mistFogScale
            }
            let model = MetropolisSceneMath.billboardMatrix(
               position: plume.position,
               cameraPosition: cameraPosition,
               scaleX: plume.scale,
               scaleY: plume.scale * Constants.mistAspectRatioY
            )
            drawFXQuad(
               encoder: encoder,
               model: model,
               colorA: tint,
               colorB: palette.fogColor,
               param: plume.seed,
               fxType: Constants.fxTypeMistPlume
            )
         }
         encoder.setRenderPipelineState(pipelines.ring)
      }

      // 6e. Offline lattice pulsing red aviation beacons placed dynamically on every offline peer mast
      for binding in heroBindings where binding.isOffline {
         let beaconPos = SIMD3<Float>(binding.position.x, binding.height + Constants.offlineBeaconHeightOffset, binding.position.z)
         let beaconModel = MetropolisSceneMath.billboardMatrix(
            position: beaconPos,
            cameraPosition: cameraPosition,
            scaleX: Constants.offlineBeaconScale,
            scaleY: Constants.offlineBeaconScale
         )
         drawFXQuad(
            encoder: encoder,
            model: beaconModel,
            colorA: Constants.offlineBeaconPrimaryColor,
            colorB: Constants.offlineBeaconCoreColor,
            param: 1.0,
            fxType: Constants.fxTypeAviationBeacon
         )
      }

      encoder.endEncoding()
   }

   /// Uploads per-effect `MetropolisFXUniforms` and draws one additive holographic quad primitive.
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
      encoder.setVertexBytes(&fxUniforms, length: fxLen, index: Constants.fxUniformsVertexIndex)
      encoder.setFragmentBytes(&fxUniforms, length: fxLen, index: 1)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Constants.quadVertexCount)
   }

   /// Encodes the bright-pass extraction and dual-stage separable Gaussian bloom passes (tight 1/4-res and wide 1/8-res).
   private func encodeBloomPasses(
      commandBuffer: MTLCommandBuffer,
      hdrSource: MTLTexture,
      tightA: MTLTexture,
      tightB: MTLTexture,
      wideA: MTLTexture,
      wideB: MTLTexture
   ) {
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: tightA,
         pipeline: pipelines.bloomExtractPipeline,
         source: hdrSource,
         blurDirection: nil,
         label: "BloomBrightPass"
      )
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: tightB,
         pipeline: pipelines.bloomBlurPipeline,
         source: tightA,
         blurDirection: SIMD2<Float>(Constants.bloomTightBlurRadius / Float(max(1, tightA.width)), 0.0),
         label: "BloomTightBlurH"
      )
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: tightA,
         pipeline: pipelines.bloomBlurPipeline,
         source: tightB,
         blurDirection: SIMD2<Float>(0.0, Constants.bloomTightBlurRadius / Float(max(1, tightA.height))),
         label: "BloomTightBlurV"
      )

      let wideInvW = 1.0 / Float(max(1, wideA.width))
      let wideInvH = 1.0 / Float(max(1, wideA.height))

      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: wideA,
         pipeline: pipelines.bloomBlurPipeline,
         source: tightA,
         blurDirection: SIMD2<Float>(Constants.bloomWideBlurRadiusPass1 * wideInvW, 0.0),
         label: "BloomWideBlurH1"
      )
      encodeFullscreenPostPass(
         commandBuffer: commandBuffer,
         target: wideB,
         pipeline: pipelines.bloomBlurPipeline,
         source: wideA,
         blurDirection: SIMD2<Float>(0.0, Constants.bloomWideBlurRadiusPass1 * wideInvH),
         label: "BloomWideBlurV1"
      )
   }

   /// Encodes one fullscreen triangle post-processing pass sampling `source` into `target` with an optional blur direction uniform.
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
      encoder.setDepthStencilState(sharedContext.noDepthState)
      if let dir = blurDirection {
         var blurUniforms = MetropolisBlurUniforms(texelDirection: dir, padding: .zero)
         encoder.setFragmentBytes(&blurUniforms, length: MemoryLayout<MetropolisBlurUniforms>.stride, index: 0)
      }
      encoder.setFragmentTexture(source, index: 0)
      encoder.setFragmentSamplerState(sharedContext.linearClampSampler, index: 0)
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: Constants.fullscreenTriangleVertexCount)
      encoder.endEncoding()
   }

   // MARK: - Uniform & Render Target Helpers

   /// Packs camera matrices, palette colors, simulation flags, OLED drift, fleet sea-load, dynamic accent lights, and per-hero loads into `MetropolisFrameUniforms`.
   private func makeFrameUniforms(
      vp: simd_float4x4,
      invVP: simd_float4x4,
      camPos: SIMD3<Float>,
      mirrorY: Float,
      spikeAmp: Float,
      nightFactor: Float,
      bottleneck: Float,
      fleetLoad: Float,
      showInternetMoon: Bool,
      luminanceScale: Float,
      palette: MetropolisPalette,
      viewportPx: SIMD2<Float>,
      driftPx: SIMD2<Float>,
      heroLoads0: SIMD4<Float>,
      heroLoads1: SIMD4<Float>,
      heroBottleneckB: SIMD4<Float>,
      accentLights: (primary: SIMD4<Float>, alert: SIMD4<Float>, secondary: SIMD4<Float>)
   ) -> MetropolisFrameUniforms {
      MetropolisFrameUniforms(
         viewProjection: vp,
         invViewProjection: invVP,
         cameraPosAndTime: SIMD4<Float>(camPos.x, camPos.y, camPos.z, simulationTime),
         flags: SIMD4<Float>(mirrorY, spikeAmp, nightFactor, bottleneck),
         skyZenithAndPadding: SIMD4<Float>(palette.skyZenith.x, palette.skyZenith.y, palette.skyZenith.z, luminanceScale),
         skyHorizonAndPadding: SIMD4<Float>(palette.skyHorizon.x, palette.skyHorizon.y, palette.skyHorizon.z, fleetLoad),
         fogColorAndPadding: SIMD4<Float>(palette.fogColor.x, palette.fogColor.y, palette.fogColor.z, showInternetMoon ? 1.0 : 0.0),
         metalBaseAndPadding: SIMD4<Float>(palette.metalBase.x, palette.metalBase.y, palette.metalBase.z, 0.0),
         floorBaseAndPadding: SIMD4<Float>(palette.floorBase.x, palette.floorBase.y, palette.floorBase.z, 0.0),
         primaryAndPadding: SIMD4<Float>(palette.primary.x, palette.primary.y, palette.primary.z, 0.0),
         brightAndPadding: SIMD4<Float>(palette.bright.x, palette.bright.y, palette.bright.z, 0.0),
         secondaryAndPadding: SIMD4<Float>(palette.secondary.x, palette.secondary.y, palette.secondary.z, 0.0),
         amberAndPadding: SIMD4<Float>(palette.amber.x, palette.amber.y, palette.amber.z, 0.0),
         crimsonAndPadding: SIMD4<Float>(palette.crimson.x, palette.crimson.y, palette.crimson.z, 0.0),
         viewportAndDrift: SIMD4<Float>(viewportPx.x, viewportPx.y, driftPx.x, driftPx.y),
         heroLoads0: heroLoads0,
         heroLoads1: heroLoads1,
         heroBottleneckB: heroBottleneckB,
         oceanClocks: SIMD4<Float>(oceanWaveClock, oceanSurfClock, oceanFogClock, simulationTime),
         accentLightPrimary: accentLights.primary,
         accentLightAlert: accentLights.alert,
         accentLightSecondary: accentLights.secondary
      )
   }

   /// Reallocates memoryless MSAA/depth attachments and offscreen HDR/reflection/bloom targets up to `Constants.maxOffscreenEdge`.
   private func rebuildRenderTargets(width: Int, height: Int) {
      let safeW = max(Constants.minRenderTargetDimension, width)
      let safeH = max(Constants.minRenderTargetDimension, height)
      drawablePixelSize = (safeW, safeH)

      let longestEdge = max(safeW, safeH)
      let renderScale: Double = longestEdge > Constants.maxOffscreenEdge
         ? Double(Constants.maxOffscreenEdge) / Double(longestEdge)
         : 1.0
      let internalW = max(Constants.minRenderTargetDimension, Int((Double(safeW) * renderScale).rounded()))
      let internalH = max(Constants.minRenderTargetDimension, Int((Double(safeH) * renderScale).rounded()))
      internalRenderSize = (internalW, internalH)

      let halfW = max(Constants.minReflectionDimension, internalW / Constants.reflectionDivisor)
      let halfH = max(Constants.minReflectionDimension, internalH / Constants.reflectionDivisor)
      let quarterW = max(Constants.minBloomTightDimension, internalW / Constants.bloomTightDivisor)
      let quarterH = max(Constants.minBloomTightDimension, internalH / Constants.bloomTightDivisor)
      let eighthW = max(Constants.minBloomWideDimension, internalW / Constants.bloomWideDivisor)
      let eighthH = max(Constants.minBloomWideDimension, internalH / Constants.bloomWideDivisor)

      let transientMode: MTLStorageMode = sharedContext.supportsMemoryless ? .memoryless : .private

      if pipelines.msaaSampleCount > Constants.singleSampleCount {
         hdrMsaaColorTex = makeOffscreenTexture(
            width: internalW, height: internalH, format: .rgba16Float,
            usage: [.renderTarget], sampleCount: pipelines.msaaSampleCount, storageMode: transientMode
         )
         hdrMsaaDepthTex = makeOffscreenTexture(
            width: internalW, height: internalH, format: .depth32Float,
            usage: [.renderTarget], sampleCount: pipelines.msaaSampleCount, storageMode: transientMode
         )
         hdrDepthTex = nil
      } else {
         hdrMsaaColorTex = nil
         hdrMsaaDepthTex = nil
         hdrDepthTex = makeOffscreenTexture(
            width: internalW, height: internalH, format: .depth32Float,
            usage: [.renderTarget], storageMode: transientMode
         )
      }

      hdrColorTex = makeOffscreenTexture(width: internalW, height: internalH, format: .rgba16Float, usage: [.renderTarget, .shaderRead], storageMode: .private)
      reflColorTex = makeOffscreenTexture(width: halfW, height: halfH, format: .rgba16Float, usage: [.renderTarget, .shaderRead], storageMode: .private)
      reflDepthTex = makeOffscreenTexture(width: halfW, height: halfH, format: .depth32Float, usage: [.renderTarget], storageMode: transientMode)
      bloomTightA = makeOffscreenTexture(width: quarterW, height: quarterH, format: .rgba16Float, usage: [.renderTarget, .shaderRead], storageMode: .private)
      bloomTightB = makeOffscreenTexture(width: quarterW, height: quarterH, format: .rgba16Float, usage: [.renderTarget, .shaderRead], storageMode: .private)
      bloomWideA = makeOffscreenTexture(width: eighthW, height: eighthH, format: .rgba16Float, usage: [.renderTarget, .shaderRead], storageMode: .private)
      bloomWideB = makeOffscreenTexture(width: eighthW, height: eighthH, format: .rgba16Float, usage: [.renderTarget, .shaderRead], storageMode: .private)
      hasValidReflection = false
      hudState.withLock {
         $0.latestAtlas = nil
         $0.lastKickoffTime = 0.0
      }
   }

   /// Allocates an offscreen 2D or multisample Metal texture with explicit `MTLStorageMode` (`.memoryless` or `.private`).
   private func makeOffscreenTexture(
      width: Int,
      height: Int,
      format: MTLPixelFormat,
      usage: MTLTextureUsage,
      sampleCount: Int = Constants.singleSampleCount,
      storageMode: MTLStorageMode
   ) -> MTLTexture? {
      let desc = MTLTextureDescriptor.texture2DDescriptor(
         pixelFormat: format,
         width: width,
         height: height,
         mipmapped: false
      )
      if sampleCount > Constants.singleSampleCount {
         desc.textureType = .type2DMultisample
         desc.sampleCount = sampleCount
      }
      desc.storageMode = storageMode
      desc.usage = usage
      return sharedContext.device.makeTexture(descriptor: desc)
   }

   /// Generates a non-uniform concentric ocean grid mesh denser near the metropolis towers for crisp 3D Gerstner waves and crashing surf.
   private static func buildOceanGridMesh() -> (vertices: [SIMD4<Float>], indices: [UInt32]) {
      let cells = Constants.oceanGridCells
      let stride = cells + 1
      let waterY = MetropolisSceneMath.oceanWaterLevelY
      let invHalfCells = 2.0 / Float(cells)
      let extent = Constants.floorHalfExtent

      var vertices: [SIMD4<Float>] = []
      vertices.reserveCapacity(stride * stride)
      for iz in 0...cells {
         let tz = Float(iz) * invHalfCells - 1.0
         let wz = tz * (Constants.oceanGridLinearWeight + Constants.oceanGridCubicWeight * tz * tz) * extent
         for ix in 0...cells {
            let tx = Float(ix) * invHalfCells - 1.0
            let wx = tx * (Constants.oceanGridLinearWeight + Constants.oceanGridCubicWeight * tx * tx) * extent
            vertices.append(SIMD4<Float>(wx, waterY, wz, 1.0))
         }
      }

      var indices: [UInt32] = []
      indices.reserveCapacity(cells * cells * Constants.quadVertexCount)
      for iz in 0..<cells {
         let row0 = UInt32(iz * stride)
         let row1 = UInt32((iz + 1) * stride)
         for ix in 0..<cells {
            let ux = UInt32(ix)
            let i00 = row0 + ux
            let i10 = i00 + 1
            let i01 = row1 + ux
            let i11 = i01 + 1
            indices.append(i00)
            indices.append(i01)
            indices.append(i11)
            indices.append(i00)
            indices.append(i11)
            indices.append(i10)
         }
      }
      return (vertices, indices)
   }

   /// Copies a non-empty typed Swift array into a shared-storage `MTLBuffer`, returning `nil` when empty or allocation fails.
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
