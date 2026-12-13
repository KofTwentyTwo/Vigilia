import CoreGraphics
import Foundation
import simd
import Testing
import VigiliaCore

@Suite("VigiliaCore Protocol, Palettes, Settings & Metropolis 3D Engine")
struct VigiliaCoreTests {
   @Test("Decodes schema-compliant VigiliaSnapshot JSON accurately")
   func decodesSnapshotJSON() throws {
      let json = """
      {
         "schemaVersion": 1,
         "generatedAt": "2026-12-09T08:45:00Z",
         "mode": "active_ops",
         "redacted": false,
         "demo": false,
         "localNode": {
            "id": "workstation",
            "label": "WORKSTATION",
            "tailscaleIp": "100.64.0.10",
            "os": "macos",
            "isLocal": true,
            "source": "local",
            "status": "online",
            "cpuPercent": 46.2,
            "ramPercent": 54.0,
            "ramUsedGb": 69.1,
            "ramTotalGb": 128.0,
            "gpuPercent": 58.4,
            "activeAgents": 3,
            "latencyMs": 0,
            "sparkline": [42.0, 45.0, 46.2],
            "warning": null,
            "headline": "Building Metal 3 renderer",
            "activeProject": "KofTwentyTwo/Vigilia",
            "lastSeenAt": "2026-12-09T08:45:00Z"
         },
         "peers": [
            {
               "id": "dark-horse",
               "label": "DARK HORSE",
               "tailscaleIp": "100.64.0.14",
               "os": "windows",
               "isLocal": false,
               "source": "t3_linked",
               "status": "online",
               "cpuPercent": 74.0,
               "ramPercent": 78.0,
               "ramUsedGb": 50.0,
               "ramTotalGb": 64.0,
               "gpuPercent": 91.5,
               "activeAgents": 2,
               "latencyMs": 4,
               "sparkline": [86.0, 89.0, 91.5],
               "warning": "BOTTLENECK",
               "headline": "Running compute load",
               "activeProject": "KofTwentyTwo/Vigilia",
               "lastSeenAt": "2026-12-09T08:45:00Z"
            }
         ],
         "mission": {
            "headline": "BUILDING DUAL-NATIVE WORLD",
            "headlineSource": "template",
            "idleSeconds": 10,
            "activeThreads": [
               {
                  "threadId": "thr-1",
                  "title": "Metal 3 Screen Saver",
                  "project": "Vigilia",
                  "branch": "feat/macos-metal",
                  "status": "running",
                  "provider": "anthropic",
                  "model": "claude-opus-4",
                  "activeSubagents": 2,
                  "updatedAt": "2026-12-09T08:45:00Z"
               }
            ],
            "recentCompleted": [
               {
                  "title": "Protocol Contract",
                  "project": "Vigilia",
                  "completedAt": "2026-12-09T08:30:00Z"
               }
            ]
         },
         "opsStream": [
            {
               "id": "evt-1",
               "timestamp": "2026-12-09T08:44:59Z",
               "verb": "EXEC",
               "status": "ok",
               "project": "Vigilia",
               "summary": "swift test --package-path macos"
            }
         ]
      }
      """

      let data = Data(json.utf8)
      let snapshot = try VigiliaSnapshot.decodeJSON(data)
      #expect(snapshot.schemaVersion == 1)
      #expect(snapshot.mode == .activeOps)
      #expect(snapshot.localNode.label == "WORKSTATION")
      #expect(snapshot.peers.count == 1)
      #expect(snapshot.peers[0].isBottlenecked == true)
      #expect(snapshot.mission.activeThreads.count == 1)
      #expect(snapshot.opsStream.first?.verb == .exec)
   }

   @Test("Redaction scrubs hostnames, Tailscale IPs, projects, branches, and ops summaries")
   func redactsSensitiveFields() {
      let live = DemoSnapshotGenerator.makeSnapshot(elapsedSeconds: 4.0, spike: false, nightWatch: false, redacted: false)
      let redacted = live.redactedCopy()

      #expect(redacted.redacted == true)
      #expect(redacted.localNode.label == "NODE-ALPHA")
      #expect(redacted.localNode.tailscaleIp == nil)
      #expect(redacted.localNode.activeProject == "WORKSPACE")
      #expect(redacted.peers.allSatisfy { $0.tailscaleIp == nil })
      #expect(redacted.peers.allSatisfy { !$0.label.contains("DARK HORSE") && !$0.label.contains("DARTH") })
      #expect(redacted.mission.headline == "LIVE 3D MAINFRAME METROPOLIS TELEMETRY")
      #expect(redacted.mission.activeThreads.allSatisfy { $0.branch == nil && $0.project == "WORKSPACE" })
      #expect(redacted.opsStream.allSatisfy { !$0.summary.contains("cargo") && !$0.summary.contains("dark-horse") })
   }

   @Test("Hardware palettes match canonical IDs and Night Watch scales luminance by 0.55x")
   func palettesAndNightWatchScaling() {
      #expect(MetropolisPaletteID.allCases.count == 3)
      #expect(MetropolisPaletteID.gibsonCobalt.next == .s360Emerald)
      #expect(MetropolisPaletteID.s360Emerald.next == .amberCRT)
      #expect(MetropolisPaletteID.amberCRT.next == .gibsonCobalt)

      let cobalt = MetropolisPalette.palette(for: .gibsonCobalt)
      let dimmed = cobalt.appliedForNightWatch(true)
      let expectedPrimaryX = cobalt.primary.x * MetropolisPalette.nightWatchLuminanceMultiplier
      #expect(abs(dimmed.primary.x - expectedPrimaryX) < 1e-5)
      #expect(abs(dimmed.hudPrimary.red - cobalt.hudPrimary.red * 0.55) < 1e-5)
   }

   @Test("VigiliaSettings validates URLs, clamps FPS, and round-trips through UserDefaults")
   func settingsValidationAndPersistence() {
      #expect(VigiliaSettings.sanitizedDaemonURL("   ") == VigiliaSettings.defaultDaemonURL)
      #expect(VigiliaSettings.sanitizedDaemonURL("ftp://bad-host") == VigiliaSettings.defaultDaemonURL)
      #expect(VigiliaSettings.sanitizedDaemonURL("http://127.0.0.1:19773/") == "http://127.0.0.1:19773")
      #expect(VigiliaSettings.sanitizedTargetFps(24) == 30)
      #expect(VigiliaSettings.sanitizedTargetFps(120) == 60)

      let suite = "com.koftwentytwo.vigilia.tests.\(UUID().uuidString)"
      let defaults = UserDefaults(suiteName: suite)
      defer { defaults?.removePersistentDomain(forName: suite) }

      let store = VigiliaSettingsStore(suiteName: suite)
      let defaultsLoaded = store.load(from: defaults)
      #expect(defaultsLoaded.hudDensity == .missionControl)
      #expect(defaultsLoaded.showBuildingCallouts == true)
      #expect(defaultsLoaded.showFpsCounter == false)
      #expect(defaultsLoaded.showInternetMoon == true)
      #expect(HudDensityPreset.missionControl.next == .compact)
      #expect(HudDensityPreset.compact.next == .cinematic)
      #expect(HudDensityPreset.cinematic.next == .pure3D)
      #expect(HudDensityPreset.pure3D.next == .missionControl)

      let original = VigiliaSettings(
         paletteId: .amberCRT,
         hudDensity: .compact,
         showBuildingCallouts: false,
         showFpsCounter: true,
         showInternetMoon: false,
         redactedMode: true,
         multiMonitorMode: .mirror,
         daemonUrl: "http://127.0.0.1:19888",
         targetFps: 30,
         demoMode: true
      )
      store.save(original, to: defaults)
      let restored = store.load(from: defaults)
      #expect(restored == original)
      #expect(restored.hudDensity == .compact)
      #expect(restored.showBuildingCallouts == false)
      #expect(restored.showFpsCounter == true)
      #expect(restored.showInternetMoon == false)
      #expect(restored.streamURL()?.absoluteString == "http://127.0.0.1:19888/v1/stream?redacted=1")
   }

   @Test("SSEFrameParser dispatches snapshot frames and atomic snapshot file fallback decodes cleanly")
   func sseParserAndSnapshotFileFallback() throws {
      var parser = SSEFrameParser()
      #expect(parser.feed(line: ": keepalive") == nil)
      #expect(parser.feed(line: "event: snapshot") == nil)
      #expect(parser.feed(line: "data: {\"hello\":") == nil)
      #expect(parser.feed(line: "data: \"world\"}") == nil)
      let frame = parser.feed(line: "")
      #expect(frame?.event == "snapshot")
      #expect(String(data: frame?.data ?? Data(), encoding: .utf8) == "{\"hello\":\n\"world\"}")

      let demo = DemoSnapshotGenerator.makeSnapshot(elapsedSeconds: 2.0)
      let encoded = try JSONEncoder().encode(demo)
      let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("vigilia-test-\(UUID().uuidString).json")
      try encoded.write(to: tempURL, options: .atomic)
      defer { try? FileManager.default.removeItem(at: tempURL) }

      let loaded = TelemetryClient.loadSnapshotFile(at: tempURL)
      #expect(loaded?.localNode.label == "WORKSTATION")
      #expect(loaded?.peers.count == 4)
   }

   @Test("Catmull-Rom 64s flythrough loop is periodic, clears all towers/piers, and Metal projection uses nearZ=2.5")
   func cameraSplineAndProjection() {
      #expect(MetropolisSceneMath.defaultNearPlane == 2.5)
      let startPose = MetropolisSceneMath.cameraPose(at: 0.0, mode: .flythrough)
      let endPose = MetropolisSceneMath.cameraPose(at: MetropolisSceneMath.loopDurationSeconds, mode: .flythrough)
      #expect(simd_distance(startPose.eye, endPose.eye) < 1e-3)
      #expect(simd_distance(startPose.target, endPose.target) < 1e-3)

      // Verify all camera modes stay at sweeping architectural distances clear of every hero citadel & viaduct pier
      for mode in MetropolisCameraMode.allCases {
         let minAltitude: Float = (mode == .coastalApproach || mode == .autoShowcase) ? 14.0 : 28.0
         for step in 0..<64 {
            let t = Float(step)
            let pose = MetropolisSceneMath.cameraPose(at: t, mode: mode)
            #expect(pose.eye.y >= minAltitude)
            for hero in MetropolisSceneMath.heroAnchors {
               let horizDist = hypot(pose.eye.x - hero.position.x, pose.eye.z - hero.position.z)
               #expect(horizDist > hero.exclusionRadius + 18.0)
            }
         }
      }

      let proj = MetropolisSceneMath.perspectiveMetal(
         fovRadians: startPose.fovDegrees * Float.pi / 180.0,
         aspect: 16.0 / 9.0,
         nearZ: MetropolisSceneMath.defaultNearPlane,
         farZ: MetropolisSceneMath.defaultFarPlane
      )
      let view = MetropolisSceneMath.lookAt(eye: startPose.eye, target: startPose.target)
      let vp = simd_mul(proj, view)
      let projected = MetropolisSceneMath.projectWorldToScreen(
         viewProjection: vp,
         worldPoint: SIMD3<Float>(0.0, 50.0, 0.0),
         viewportSize: SIMD2<Float>(1280.0, 720.0)
      )
      #expect(projected != nil)
      if let p = projected {
         #expect(p.x > 0.0 && p.x < 1280.0)
         #expect(p.y > 0.0 && p.y < 720.0)
         #expect(p.ndcZ >= 0.0 && p.ndcZ <= 1.0)
      }

      let drift = MetropolisSceneMath.oledPixelDriftOffset(elapsedSeconds: 15.0)
      #expect(abs(drift.x) <= MetropolisPalette.oledShiftMaxPixels + 1e-4)
      #expect(abs(drift.y) <= MetropolisPalette.oledShiftMaxPixels + 1e-4)
   }

   @Test("Real-entity world builder is deterministic, contains ZERO filler skyscrapers, ZERO solid highway decks, and only real active translucent links")
   func cityBuilderDeterminismAndScale() {
      let packA = MetropolisSceneMath.buildMetropolisGeometry()
      let packB = MetropolisSceneMath.buildMetropolisGeometry()

      #expect(packA.totalBuildingCount >= 5 && packA.totalBuildingCount <= 16)
      #expect(packA.cityVertices.count == packB.cityVertices.count)
      #expect(packA.cityIndices.count == packB.cityIndices.count)
      #expect(packA.viaductStructVertices.isEmpty)
      #expect(packA.viaductStructIndices.isEmpty)
      #expect(!packA.routeSamples.isEmpty)
      #expect(packA.routeSamples.allSatisfy { $0.isConduit && $0.positions.count == 65 })
      #expect(!packA.ribbonVertices.isEmpty)
      #expect(packA.cityVertices.first == packB.cityVertices.first)
   }

   @Test("Packet congestion bunches packets and shifts hue toward crimson on bottlenecked routes")
   func packetCongestionPhysics() {
      let geometry = MetropolisSceneMath.buildMetropolisGeometry()
      let fleet = MetropolisSceneMath.buildPacketFleet(routes: geometry.routeSamples)
      #expect(fleet.count == MetropolisSceneMath.packetCount)

      let palette = MetropolisPalette.palette(for: .gibsonCobalt)
      var clearInstances: [PacketInstance] = []
      var bottleneckInstances: [PacketInstance] = []

      MetropolisSceneMath.updatePacketInstances(
         fleet: fleet,
         routes: geometry.routeSamples,
         time: 12.0,
         palette: palette,
         bottleneckIntensity: 0.0,
         spikeAmp: 0.0,
         nightFactor: 0.0,
         output: &clearInstances
      )
      MetropolisSceneMath.updatePacketInstances(
         fleet: fleet,
         routes: geometry.routeSamples,
         time: 12.0,
         palette: palette,
         bottleneckIntensity: 1.0,
         spikeAmp: 1.0,
         nightFactor: 0.0,
         output: &bottleneckInstances
      )

      var shiftedCount = 0
      var shortenedCount = 0
      for idx in 0..<fleet.count where fleet[idx].isCongestedRoute && fleet[idx].direction > 0.0 {
         if bottleneckInstances[idx].colorAndBoost.x > clearInstances[idx].colorAndBoost.x + 0.05 {
            shiftedCount += 1
         }
         if bottleneckInstances[idx].positionAndLength.w < clearInstances[idx].positionAndLength.w * 1.24 {
            shortenedCount += 1
         }
      }
      #expect(shiftedCount > 10)
      #expect(shortenedCount > 10)
   }

   @Test("Dynamic hero binding maps local node, real peers, and active workloads with zero phantom placeholders")
   func heroCitadelDynamicBinding() {
      let snapshot = DemoSnapshotGenerator.makeSnapshot(elapsedSeconds: 5.0, spike: true)
      let bindings = MetropolisSceneMath.bindHeroCitadels(from: snapshot)
      #expect(bindings.count >= 5)
      #expect(bindings[0].displayName == "WORKSTATION")
      #expect(bindings[1].displayName == "DARK HORSE")
      #expect(bindings[1].isBottlenecked == true)
      #expect(bindings[1].isStandby == false)
      #expect(bindings[1].tone == .crimson)
      #expect(bindings[4].displayName == "DARTH")
      #expect(bindings[4].isOffline == true)
      #expect(bindings[4].tone == .offline)
   }

   @Test("Linked-without-telemetry peers render as calm dark-glass skyscrapers and ONLY real peers are bound")
   func linkedNoTelemetryPeersStayMonumentalGlassTowers() {
      let local = NodeTelemetry(
         id: "workstation",
         label: "WORKSTATION",
         os: .macos,
         isLocal: true,
         source: .local,
         status: .online,
         cpuPercent: 34.0,
         ramPercent: 48.0,
         ramUsedGb: 61.4,
         ramTotalGb: 128.0,
         gpuPercent: 28.0,
         activeAgents: 2,
         sparkline: [30.0, 32.0, 34.0]
      )
      let darkHorseStandby = NodeTelemetry(
         id: "dark-horse",
         label: "DARK HORSE",
         os: .windows,
         isLocal: false,
         source: .t3Linked,
         status: .t3LinkedNoTelemetry,
         cpuPercent: 0.0,
         ramPercent: 0.0,
         ramUsedGb: 0.0,
         ramTotalGb: 64.0,
         gpuPercent: nil,
         activeAgents: 0,
         sparkline: []
      )
      let groguStandby = NodeTelemetry(
         id: "grogu",
         label: "GROGU",
         os: .macos,
         isLocal: false,
         source: .t3Linked,
         status: .t3LinkedNoTelemetry,
         cpuPercent: 0.0,
         ramPercent: 0.0,
         ramUsedGb: 0.0,
         ramTotalGb: 64.0,
         gpuPercent: nil,
         activeAgents: 0,
         sparkline: []
      )
      let darthOffline = NodeTelemetry(
         id: "darth",
         label: "DARTH",
         os: .windows,
         isLocal: false,
         source: .manual,
         status: .offline,
         cpuPercent: 0.0,
         ramPercent: 0.0,
         ramUsedGb: 0.0,
         ramTotalGb: 32.0,
         gpuPercent: nil,
         activeAgents: 0,
         sparkline: []
      )

      let snapshot = VigiliaSnapshot(
         generatedAt: "2026-12-09T12:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: false,
         localNode: local,
         peers: [darkHorseStandby, groguStandby, darthOffline],
         mission: MissionSpotlight(
            headline: "Standby Fleet Verification",
            headlineSource: .template,
            idleSeconds: 5,
            activeThreads: [],
            recentCompleted: []
         ),
         opsStream: []
      )

      let bindings = MetropolisSceneMath.bindHeroCitadels(from: snapshot)
      #expect(bindings.count == 4)

      // Dark Horse & Grogu must stay full dark-glass skyscrapers in calm standby lighting (never offline lattice, never crimson alert)
      #expect(bindings[1].displayName == "DARK HORSE")
      #expect(bindings[1].shaderRole < 4.5)
      #expect(bindings[1].isOffline == false)
      #expect(bindings[1].isStandby == true)
      #expect(bindings[1].isBottlenecked == false)
      #expect(bindings[1].tone != .offline && bindings[1].tone != .crimson)

      #expect(bindings[2].displayName == "GROGU")
      #expect(bindings[2].shaderRole < 4.5)
      #expect(bindings[2].isOffline == false)
      #expect(bindings[2].isStandby == true)
      #expect(bindings[2].tone != .offline && bindings[2].tone != .crimson)

      // ONLY genuinely offline Darth uses role 5.0 steel lattice
      #expect(bindings[3].displayName == "DARTH")
      #expect(bindings[3].shaderRole == 5.0)
      #expect(bindings[3].isOffline == true)
      #expect(bindings[3].tone == .offline)
   }

   @Test("Building height and footprint scale proportionally with machine CPU cores, RAM, and GPU VRAM")
   func buildingSizeScalesWithMachineHardwareResources() {
      let mid = NodeTelemetry(
         id: "mid", label: "WORKSTATION", os: .macos, isLocal: true, source: .local, status: .online,
         cpuPercent: 35.0, ramPercent: 50.0, ramUsedGb: 32.0, ramTotalGb: 64.0,
         cpuCores: 16, gpuPercent: 40.0, gpuVramGb: 16.0, activeAgents: 2, sparkline: []
      )
      let heavy = NodeTelemetry(
         id: "heavy", label: "DARK HORSE", os: .windows, isLocal: false, source: .t3Linked, status: .online,
         cpuPercent: 50.0, ramPercent: 60.0, ramUsedGb: 76.8, ramTotalGb: 128.0,
         cpuCores: 32, gpuPercent: 55.0, gpuVramGb: 96.0, activeAgents: 2, sparkline: []
      )
      let compact = NodeTelemetry(
         id: "compact", label: "COMPACT", os: .linux, isLocal: false, source: .t3Linked, status: .online,
         cpuPercent: 25.0, ramPercent: 40.0, ramUsedGb: 6.4, ramTotalGb: 16.0,
         cpuCores: 8, gpuPercent: nil, gpuVramGb: nil, activeAgents: 0, sparkline: []
      )
      let noSpecs = NodeTelemetry(
         id: "nospec", label: "DARTH", os: .macos, isLocal: false, source: .t3Linked, status: .t3LinkedNoTelemetry,
         cpuPercent: 0.0, ramPercent: 0.0, ramUsedGb: 0.0, ramTotalGb: 0.0,
         cpuCores: nil, gpuPercent: nil, gpuVramGb: nil, activeAgents: 0, sparkline: []
      )

      let snapshot = VigiliaSnapshot(
         generatedAt: "2026-12-09T12:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: false,
         localNode: mid,
         peers: [heavy, compact, noSpecs],
         mission: MissionSpotlight(headline: "Scale Test", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
         opsStream: []
      )

      let bindings = MetropolisSceneMath.bindHeroCitadels(from: snapshot)
      #expect(bindings.count == 4)
      #expect(bindings[1].height > bindings[0].height + 12.0)
      #expect(bindings[0].height > bindings[2].height + 12.0)
      #expect(bindings[1].radius > bindings[0].radius + 1.5)
      #expect(bindings[0].radius > bindings[2].radius + 1.5)
      #expect(bindings[3].height < bindings[0].height - 15.0)
   }

   @Test("Roaming status overlay glides across all four quadrants within screen margins to prevent burn-in")
   func roamingOverlayPreventsStaticBurnIn() {
      let viewport = SIMD2<Float>(1920.0, 1080.0)
      let overlay = SIMD2<Float>(1080.0, 620.0)
      let margin: Float = 28.0

      let start = MetropolisSceneMath.roamingOverlayOrigin(
         viewportSize: viewport,
         overlaySize: overlay,
         margin: margin,
         elapsedSeconds: 0.0
      )
      #expect(abs(start.x - margin) < 0.1)
      #expect(abs(start.y - (viewport.y - overlay.y - margin)) < 0.1)

      var minX = Float.greatestFiniteMagnitude
      var maxX: Float = 0.0
      var minY = Float.greatestFiniteMagnitude
      var maxY: Float = 0.0
      for sec in stride(from: 0, through: 400, by: 5) {
         let origin = MetropolisSceneMath.roamingOverlayOrigin(
            viewportSize: viewport,
            overlaySize: overlay,
            margin: margin,
            elapsedSeconds: Double(sec)
         )
         #expect(origin.x >= margin - 0.1 && origin.x <= viewport.x - overlay.x - margin + 0.1)
         #expect(origin.y >= margin - 0.1 && origin.y <= viewport.y - overlay.y - margin + 0.1)
         minX = min(minX, origin.x)
         maxX = max(maxX, origin.x)
         minY = min(minY, origin.y)
         maxY = max(maxY, origin.y)
      }

      #expect(maxX - minX > 650.0)
      #expect(maxY - minY > 320.0)
   }

   @Test("Off-axis panoramic Metal projection is pixel-continuous across mixed portrait/landscape multi-monitor bezels")
   func panoramicOffAxisProjectionSeamlessAcrossGroguThreeDisplays() {
      // Exact AppKit Y-up frames of Grogu's 3-display wall: Portrait 5K Left, Landscape 6K XDR Center, Portrait 5K Right
      let left = CGRect(x: -1440.0, y: -374.0, width: 1440.0, height: 2560.0)
      let center = CGRect(x: 0.0, y: 0.0, width: 3008.0, height: 1692.0)
      let right = CGRect(x: 3008.0, y: -401.0, width: 1440.0, height: 2560.0)
      let all = [left, center, right]

      let leftSpan = DisplaySpanViewport.fromAppKitScreens(allFrames: all, primaryFrame: center, currentFrame: left)
      let centerSpan = DisplaySpanViewport.fromAppKitScreens(allFrames: all, primaryFrame: center, currentFrame: center)
      let rightSpan = DisplaySpanViewport.fromAppKitScreens(allFrames: all, primaryFrame: center, currentFrame: right)

      #expect(abs(leftSpan.virtualWidth - 5888.0) < 0.5)
      #expect(abs(leftSpan.virtualHeight - 2587.0) < 0.5)
      #expect(abs(leftSpan.screenX - 0.0) < 0.5)
      #expect(abs(centerSpan.screenX - 1440.0) < 0.5)
      #expect(abs(rightSpan.screenX - 4448.0) < 0.5)

      let basePose = MetropolisSceneMath.cameraPose(at: 4.0, mode: .flythrough)
      let pose = MetropolisSceneMath.zoomedCameraPose(basePose, for: centerSpan)
      let view = MetropolisSceneMath.lookAt(eye: pose.eye, target: pose.target)

      let vpLeft = simd_mul(
         MetropolisSceneMath.perspectiveMetalOffAxis(
            fovRadians: pose.fovDegrees * Float.pi / 180.0,
            span: leftSpan,
            nearZ: MetropolisSceneMath.defaultNearPlane,
            farZ: MetropolisSceneMath.defaultFarPlane
         ),
         view
      )
      let vpCenter = simd_mul(
         MetropolisSceneMath.perspectiveMetalOffAxis(
            fovRadians: pose.fovDegrees * Float.pi / 180.0,
            span: centerSpan,
            nearZ: MetropolisSceneMath.defaultNearPlane,
            farZ: MetropolisSceneMath.defaultFarPlane
         ),
         view
      )
      let vpRight = simd_mul(
         MetropolisSceneMath.perspectiveMetalOffAxis(
            fovRadians: pose.fovDegrees * Float.pi / 180.0,
            span: rightSpan,
            nearZ: MetropolisSceneMath.defaultNearPlane,
            farZ: MetropolisSceneMath.defaultFarPlane
         ),
         view
      )

      let sample = SIMD3<Float>(-28.0, 42.0, -12.0)
      let pLeft = MetropolisSceneMath.projectWorldToScreen(viewProjection: vpLeft, worldPoint: sample, viewportSize: SIMD2<Float>(leftSpan.screenWidth, leftSpan.screenHeight))
      let pCenter = MetropolisSceneMath.projectWorldToScreen(viewProjection: vpCenter, worldPoint: sample, viewportSize: SIMD2<Float>(centerSpan.screenWidth, centerSpan.screenHeight))
      let pRight = MetropolisSceneMath.projectWorldToScreen(viewProjection: vpRight, worldPoint: sample, viewportSize: SIMD2<Float>(rightSpan.screenWidth, rightSpan.screenHeight))

      #expect(pLeft != nil && pCenter != nil && pRight != nil)
      if let pL = pLeft, let pC = pCenter, let pR = pRight {
         #expect(abs((leftSpan.screenX + pL.x) - (centerSpan.screenX + pC.x)) < 0.25)
         #expect(abs((rightSpan.screenX + pR.x) - (centerSpan.screenX + pC.x)) < 0.25)
         #expect(abs((leftSpan.screenY + pL.y) - (centerSpan.screenY + pC.y)) < 0.25)
         #expect(abs((rightSpan.screenY + pR.y) - (centerSpan.screenY + pC.y)) < 0.25)
      }
   }

   @Test("Adaptive zoom-out pulls camera back smoothly for larger displays and multi-monitor canvases")
   func adaptiveZoomOutScalesWithCanvasSize() {
      let laptop = DisplaySpanViewport.singleScreen(width: 1440.0, height: 900.0)
      let fullHd = DisplaySpanViewport.singleScreen(width: 1920.0, height: 1080.0)
      let xdr6k = DisplaySpanViewport.singleScreen(width: 3008.0, height: 1692.0)
      let left = CGRect(x: -1440.0, y: -374.0, width: 1440.0, height: 2560.0)
      let center = CGRect(x: 0.0, y: 0.0, width: 3008.0, height: 1692.0)
      let right = CGRect(x: 3008.0, y: -401.0, width: 1440.0, height: 2560.0)
      let triple = DisplaySpanViewport.fromAppKitScreens(allFrames: [left, center, right], primaryFrame: center, currentFrame: center)

      let zLaptop = MetropolisSceneMath.canvasZoomOutFactor(for: laptop)
      let zFullHd = MetropolisSceneMath.canvasZoomOutFactor(for: fullHd)
      let zXdr = MetropolisSceneMath.canvasZoomOutFactor(for: xdr6k)
      let zTriple = MetropolisSceneMath.canvasZoomOutFactor(for: triple)

      #expect(zLaptop == 1.0)
      #expect(zFullHd > zLaptop)
      #expect(zXdr > zFullHd)
      #expect(zTriple > zXdr)
      #expect(zTriple >= 1.35 && zTriple <= 1.55)

      let basePose = MetropolisSceneMath.cameraPose(at: 3.0, mode: .flythrough)
      let zoomed = MetropolisSceneMath.zoomedCameraPose(basePose, for: triple)
      let ratio = simd_distance(zoomed.eye, zoomed.target) / simd_distance(basePose.eye, basePose.target)
      #expect(abs(ratio - zTriple) < 1e-3)
   }

   @Test("Single unified roaming overlay traverses all 3 monitors inside the shared visible band")
   func unifiedRoamingOverlayTraversesAllThreeDisplaysSafely() {
      let left = CGRect(x: -1440.0, y: -374.0, width: 1440.0, height: 2560.0)
      let center = CGRect(x: 0.0, y: 0.0, width: 3008.0, height: 1692.0)
      let right = CGRect(x: 3008.0, y: -401.0, width: 1440.0, height: 2560.0)
      let span = DisplaySpanViewport.fromAppKitScreens(allFrames: [left, center, right], primaryFrame: center, currentFrame: center)

      let overlay = SIMD2<Float>(1400.0, 900.0)
      let margin: Float = 32.0
      var visitsLeft = false
      var visitsCenter = false
      var visitsRight = false

      for sec in stride(from: 0, through: 360, by: 10) {
         let origin = MetropolisSceneMath.roamingOverlayOrigin(in: span, overlaySize: overlay, margin: margin, elapsedSeconds: Double(sec))
         #expect(origin.x >= span.roamX + margin - 0.5 && origin.x <= span.roamX + span.roamWidth - overlay.x - margin + 0.5)
         #expect(origin.y >= span.roamY + margin - 0.5 && origin.y <= span.roamY + span.roamHeight - overlay.y - margin + 0.5)
         #expect(origin.y >= span.screenY - 0.5 && origin.y + overlay.y <= span.screenY + span.screenHeight + 0.5)
         if origin.x < 1200.0 { visitsLeft = true }
         if origin.x >= 1440.0 && origin.x < 3400.0 { visitsCenter = true }
         if origin.x + overlay.x > 4600.0 { visitsRight = true }
      }
      #expect(visitsLeft && visitsCenter && visitsRight)
   }

   @Test("Ocean aggregate fleet load includes all unique online peers beyond visible slot cap and excludes offline/standby")
   func aggregateFleetLoadCoversFullSnapshot() {
      let local = NodeTelemetry(
         id: "local", label: "LOCAL", os: .macos, isLocal: true, source: .local, status: .online,
         cpuPercent: 10.0, ramPercent: 10.0, ramUsedGb: 6.4, ramTotalGb: 64.0,
         gpuPercent: 10.0, activeAgents: 0, sparkline: []
      )
      func onlinePeer(_ id: String, load: Double) -> NodeTelemetry {
         NodeTelemetry(
            id: id, label: id.uppercased(), os: .linux, isLocal: false, source: .t3Linked, status: .online,
            cpuPercent: load, ramPercent: 10.0, ramUsedGb: 3.2, ramTotalGb: 32.0,
            gpuPercent: load, activeAgents: 0, sparkline: []
         )
      }
      let offlinePeer = NodeTelemetry(
         id: "p17", label: "OFFLINE", os: .linux, isLocal: false, source: .manual, status: .offline,
         cpuPercent: 100.0, ramPercent: 0.0, ramUsedGb: 0.0, ramTotalGb: 32.0,
         gpuPercent: 100.0, activeAgents: 0, sparkline: []
      )
      let standbyPeer = NodeTelemetry(
         id: "p18", label: "STANDBY", os: .linux, isLocal: false, source: .t3Linked, status: .t3LinkedNoTelemetry,
         cpuPercent: 100.0, ramPercent: 0.0, ramUsedGb: 0.0, ramTotalGb: 32.0,
         gpuPercent: 100.0, activeAgents: 0, sparkline: []
      )

      var peers: [NodeTelemetry] = (1...15).map { onlinePeer("p\($0)", load: 10.0) }
      peers.append(onlinePeer("p16", load: 98.0))
      peers.append(onlinePeer("p16", load: 98.0))
      peers.append(offlinePeer)
      peers.append(standbyPeer)

      let snapshot = VigiliaSnapshot(
         generatedAt: "2026-12-11T12:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: false,
         localNode: local,
         peers: peers,
         mission: MissionSpotlight(headline: "Fleet Ocean Test", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
         opsStream: []
      )

      let bindings = MetropolisSceneMath.bindHeroCitadels(from: snapshot)
      let fullLoad = MetropolisSceneMath.computeAggregateFleetLoad(snapshot: snapshot, spikeAmp: 0.0)
      let bindingsOnlyLoad = MetropolisSceneMath.computeAggregateFleetLoad(bindings: bindings, spikeAmp: 0.0)

      #expect(bindings.count == MetropolisSceneMath.maxFleetTowerSlots)
      #expect(bindingsOnlyLoad >= 0.09 && bindingsOnlyLoad <= 0.11)
      #expect(fullLoad > bindingsOnlyLoad + 0.25)
      #expect(fullLoad >= 0.37 && fullLoad <= 0.40)
   }

   @Test("Legacy and HDD-only nodes omit fabricated SSD/network wings and emit honest footprints")
   func honestHardwareWingsWithoutFabrication() {
      let local = NodeTelemetry(
         id: "archive", label: "ARCHIVE", os: .macos, isLocal: true, source: .local, status: .online,
         cpuPercent: 24.0, ramPercent: 40.0, ramUsedGb: 12.8, ramTotalGb: 32.0,
         gpuPercent: nil, netRxMbps: nil, netTxMbps: nil, netLinkGbps: nil,
         ssdTotalGb: nil, hddTotalGb: 4_096.0, hddUsedPercent: 55.0,
         activeAgents: 0, sparkline: []
      )
      let snapshot = VigiliaSnapshot(
         generatedAt: "2026-12-11T12:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: false,
         localNode: local,
         peers: [],
         mission: MissionSpotlight(headline: "Honest Wings", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
         opsStream: []
      )

      let bindings = MetropolisSceneMath.bindHeroCitadels(from: snapshot)
      #expect(bindings[0].ssdTotalGb == 0.0)
      #expect(bindings[0].netLinkGbps == 0.0)
      #expect(bindings[0].hddTotalGb == 4_096.0)

      let world = MetropolisSceneMath.buildDynamicWorldGeometry(from: bindings)
      let partTypes = Set(world.cityVertices.map { Int($0.uvAndTowerMeta.w.rounded()) })
      #expect(!partTypes.contains(6))
      #expect(partTypes.contains(7))
      #expect(!partTypes.contains(8))
      #expect(partTypes.contains(9))

      let packed = MetropolisSceneMath.packBuildingFootprints(bindings: bindings)
      #expect(packed.activeCount == 3)
      #expect(packed.footprints[1].x > bindings[0].position.x)
      #expect(packed.footprints[2].w == -1.0)
   }

   @Test("Asymmetric wing boxes and twin circular HDD silos pack accurately into 32-slot ocean footprints")
   func asymmetricFootprintsAndTwinCircularSilos() {
      let local = NodeTelemetry(
         id: "lore", label: "LORE", os: .windows, isLocal: true, source: .local, status: .online,
         cpuPercent: 45.0, ramPercent: 50.0, ramUsedGb: 64.0, ramTotalGb: 128.0,
         gpuPercent: 40.0, netLinkGbps: 10.0,
         ssdTotalGb: 4_096.0, ssdUsedPercent: 60.0,
         hddTotalGb: 16_384.0, hddUsedPercent: 70.0,
         activeAgents: 1, sparkline: []
      )
      let snapshot = VigiliaSnapshot(
         generatedAt: "2026-12-11T12:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: false,
         localNode: local,
         peers: [],
         mission: MissionSpotlight(headline: "Footprints", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
         opsStream: []
      )

      let bindings = MetropolisSceneMath.bindHeroCitadels(from: snapshot)
      let packed = MetropolisSceneMath.packBuildingFootprints(bindings: bindings)
      #expect(packed.activeCount == 5)
      #expect(packed.footprints[0].w > 0.0)
      #expect(packed.footprints[1].x > bindings[0].position.x && packed.footprints[1].w > 0.0)
      #expect(packed.footprints[2].x < bindings[0].position.x && packed.footprints[2].w > 0.0)
      #expect(packed.footprints[3].w == -1.0 && packed.footprints[3].y < bindings[0].position.z)
      #expect(packed.footprints[4].w == -1.0 && packed.footprints[4].y < bindings[0].position.z)
   }

   @Test("Topology signature detects exact 8192 GiB twin-HDD threshold and hardware wing transitions")
   func topologySignatureTracksExactHardwareThresholds() {
      func sig(net: Double, ssd: Double, hdd: Double) -> String {
         let node = NodeTelemetry(
            id: "h1", label: "HOST", os: .macos, isLocal: true, source: .local, status: .online,
            cpuPercent: 20.0, ramPercent: 30.0, ramUsedGb: 19.2, ramTotalGb: 64.0,
            gpuPercent: nil, netLinkGbps: net, ssdTotalGb: ssd, hddTotalGb: hdd,
            activeAgents: 0, sparkline: []
         )
         let snap = VigiliaSnapshot(
            generatedAt: "2026-12-11T12:00:00Z",
            mode: .activeOps,
            redacted: false,
            demo: false,
            localNode: node,
            peers: [],
            mission: MissionSpotlight(headline: "Topo", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
            opsStream: []
         )
         return MetropolisSceneMath.topologySignature(for: MetropolisSceneMath.bindHeroCitadels(from: snap))
      }

      let zeroHdd = sig(net: 1.0, ssd: 0.0, hdd: 0.0)
      let oneGbHdd = sig(net: 1.0, ssd: 0.0, hdd: 1.0)
      let preTwinHdd = sig(net: 1.0, ssd: 0.0, hdd: 8_191.0)
      let twinHdd = sig(net: 1.0, ssd: 0.0, hdd: 8_192.0)
      let withSsd = sig(net: 1.0, ssd: 512.0, hdd: 0.0)
      let tenGig = sig(net: 10.0, ssd: 0.0, hdd: 0.0)

      #expect(zeroHdd != oneGbHdd)
      #expect(preTwinHdd != twinHdd)
      #expect(zeroHdd != withSsd)
      #expect(zeroHdd != tenGig)
   }

   @Test("Bindings preserve separate RX/TX network activity, RAM activity, and explicit idle vs standby state")
   func separateRxTxRamActivityAndIdleVsStandby() {
      let idleLocal = NodeTelemetry(
         id: "idle", label: "IDLE", os: .macos, isLocal: true, source: .local, status: .online,
         cpuPercent: 0.0, ramPercent: 10.0, ramUsedGb: 6.4, ramTotalGb: 64.0,
         ramActivityMbps: 400.0, gpuPercent: 0.0,
         netRxMbps: 500.0, netTxMbps: 0.0, netLinkGbps: 10.0,
         activeAgents: 0, sparkline: []
      )
      let standby = NodeTelemetry(
         id: "standby", label: "GROGU", os: .macos, isLocal: false, source: .t3Linked, status: .t3LinkedNoTelemetry,
         cpuPercent: 0.0, ramPercent: 0.0, ramUsedGb: 0.0, ramTotalGb: 0.0,
         gpuPercent: nil, activeAgents: 0, sparkline: []
      )
      let snapshot = VigiliaSnapshot(
         generatedAt: "2026-12-11T12:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: false,
         localNode: idleLocal,
         peers: [standby],
         mission: MissionSpotlight(headline: "Telemetry Split", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
         opsStream: []
      )

      let bindings = MetropolisSceneMath.bindHeroCitadels(from: snapshot)
      #expect(bindings[0].isStandby == false)
      #expect(bindings[0].isOffline == false)
      #expect(bindings[0].netRxActivity > 0.8)
      #expect(bindings[0].netTxActivity == 0.0)
      #expect(bindings[0].ramActivity > 0.5)
      #expect(bindings[1].isStandby == true)
      #expect(bindings[1].isOffline == false)
   }

   @Test("HDD silo structural bands sit strictly below the main silo roof and GPU vertex strides match 48-byte Metal layout")
   func hddSiloNonCoplanarBandsAndGpuVertexStrides() {
      #expect(MemoryLayout<CityVertex>.stride == 48)
      #expect(MemoryLayout<HighwayRibbonVertex>.stride == 48)
      #expect(MemoryLayout<PacketInstance>.stride == 48)

      let local = NodeTelemetry(
         id: "silo", label: "SILO", os: .macos, isLocal: true, source: .local, status: .online,
         cpuPercent: 30.0, ramPercent: 40.0, ramUsedGb: 25.6, ramTotalGb: 64.0,
         gpuPercent: nil, hddTotalGb: 4_096.0, hddUsedPercent: 50.0,
         activeAgents: 0, sparkline: []
      )
      let snapshot = VigiliaSnapshot(
         generatedAt: "2026-12-11T12:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: false,
         localNode: local,
         peers: [],
         mission: MissionSpotlight(headline: "Silo Bands", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
         opsStream: []
      )

      let world = MetropolisSceneMath.buildDynamicWorldGeometry(from: MetropolisSceneMath.bindHeroCitadels(from: snapshot))
      var maxSiloWallY: Float = 0.0
      var minSiloZ: Float = .greatestFiniteMagnitude
      for v in world.cityVertices where Int(v.uvAndTowerMeta.w.rounded()) == 9 {
         maxSiloWallY = max(maxSiloWallY, v.positionAndBldId.y)
         minSiloZ = min(minSiloZ, v.positionAndBldId.z)
      }

      #expect(maxSiloWallY > 10.0)
      for v in world.cityVertices where Int(v.uvAndTowerMeta.w.rounded()) == 1 && v.positionAndBldId.z < minSiloZ + 4.5 && v.normalAndRole.y > 0.9 {
         let isMainRoof = abs(v.positionAndBldId.y - maxSiloWallY) < 0.001
         let isClearBelowRoof = v.positionAndBldId.y <= maxSiloWallY - 0.10
         let isClearAboveRoof = v.positionAndBldId.y >= maxSiloWallY + 0.10
         #expect(isMainRoof || isClearBelowRoof || isClearAboveRoof)
      }
   }

   @Test("SatelliteLifecycleManager surges active threads, keeps stable parcels, decays in 3 stages, and re-awakens in place")
   func organicSatelliteLifecycleAndDecay() {
      let manager = SatelliteLifecycleManager()
      let now = Date(timeIntervalSince1970: 1_797_100_000)
      let thread = ThreadSummary(
         threadId: "thr-mac-1",
         title: "Metal 3 Shaders",
         project: "Vigilia",
         branch: "main",
         status: "running",
         provider: "anthropic",
         model: "claude-opus-4",
         activeSubagents: 1,
         updatedAt: "2026-12-12T18:00:00Z"
      )
      let local = NodeTelemetry(
         id: "grogu", label: "GROGU", os: .macos, isLocal: true, source: .local, status: .online,
         cpuPercent: 30.0, ramPercent: 40.0, ramUsedGb: 51.2, ramTotalGb: 128.0,
         gpuPercent: 20.0, activeAgents: 1, sparkline: []
      )
      let activeSnap = VigiliaSnapshot(
         generatedAt: "2026-12-12T18:00:00Z",
         mode: .activeOps,
         redacted: false,
         demo: true,
         localNode: local,
         peers: [],
         mission: MissionSpotlight(headline: "Organic Lifecycle", headlineSource: .template, idleSeconds: 0, activeThreads: [thread], recentCompleted: []),
         opsStream: []
      )
      let emptySnap = VigiliaSnapshot(
         generatedAt: "2026-12-12T18:01:00Z",
         mode: .activeOps,
         redacted: false,
         demo: true,
         localNode: local,
         peers: [],
         mission: MissionSpotlight(headline: "Idle", headlineSource: .template, idleSeconds: 10, activeThreads: [], recentCompleted: []),
         opsStream: []
      )

      manager.update(snapshot: activeSnap, deltaSeconds: 0.0, now: now)
      guard let parcel = manager.parcels.first(where: { $0.entityKey == "thread:thr-mac-1" }) else {
         Issue.record("Expected satellite parcel to spawn for active thread")
         return
      }
      let assignedSlot = parcel.parcelIndex
      #expect(parcel.phase == .emerging)
      #expect(parcel.sinkOffsetY < 0.0)

      for i in 1...80 {
         manager.update(snapshot: activeSnap, deltaSeconds: 0.1, now: now.addingTimeInterval(Double(i) * 0.1))
      }
      #expect(manager.parcels[assignedSlot].phase == .emerging)
      #expect(manager.parcels[assignedSlot].elevation > 0.40 && manager.parcels[assignedSlot].elevation < 0.60)

      for i in 81...170 {
         manager.update(snapshot: activeSnap, deltaSeconds: 0.1, now: now.addingTimeInterval(Double(i) * 0.1))
      }
      #expect(manager.parcels[assignedSlot].phase == .active)
      #expect(manager.parcels[assignedSlot].powerLevel > 0.98)

      for i in 1...64 {
         manager.update(snapshot: emptySnap, deltaSeconds: 0.5, now: now.addingTimeInterval(17.0 + Double(i) * 0.5))
      }
      #expect(manager.parcels[assignedSlot].phase == .weathering)
      #expect(manager.parcels[assignedSlot].decayFactor > 0.15)
      #expect(manager.parcels[assignedSlot].calloutOpacity == 0.0)

      for i in 1...120 {
         manager.update(snapshot: emptySnap, deltaSeconds: 0.5, now: now.addingTimeInterval(49.0 + Double(i) * 0.5))
      }
      #expect(manager.parcels[assignedSlot].phase == .submerging)
      #expect(manager.parcels[assignedSlot].sinkOffsetY < -1.0)

      // Re-awaken same thread in place
      for i in 1...160 {
         manager.update(snapshot: activeSnap, deltaSeconds: 0.1, now: now.addingTimeInterval(109.0 + Double(i) * 0.1))
      }
      #expect(manager.parcels[assignedSlot].phase == .active)
      #expect(manager.parcels[assignedSlot].decayFactor < 0.05)
   }

   @Test("CalloutOcclusionSolver hides rear building labels behind taller foreground skyscrapers and camera speed clamps cleanly")
   func calloutOcclusionAndCameraSpeedSanitization() {
      let front = HeroCitadelBinding(
         slotIndex: 0, shaderRole: 1.0, position: SIMD3<Float>(0.0, 0.0, 0.0),
         height: 90.0, spireTop: 100.0, radius: 12.0,
         displayName: "FRONT", metricsSummary: "CPU 40%", tone: .accent,
         normalizedLoad: 0.4, isOffline: false, isStandby: false, isBottlenecked: false
      )
      let rear = HeroCitadelBinding(
         slotIndex: 1, shaderRole: 2.0, position: SIMD3<Float>(0.0, 0.0, -60.0),
         height: 34.0, spireTop: 42.0, radius: 7.0,
         displayName: "REAR", metricsSummary: "CPU 20%", tone: .accent,
         normalizedLoad: 0.2, isOffline: false, isStandby: false, isBottlenecked: false
      )
      let bindings = [front, rear]
      #expect(CalloutOcclusionSolver.isBuildingOccluded(cameraEye: SIMD3<Float>(0.0, 40.0, 95.0), bindings: bindings, targetIndex: 0) == false)
      #expect(CalloutOcclusionSolver.isBuildingOccluded(cameraEye: SIMD3<Float>(0.0, 40.0, 95.0), bindings: bindings, targetIndex: 1) == true)
      #expect(CalloutOcclusionSolver.isBuildingOccluded(cameraEye: SIMD3<Float>(80.0, 45.0, 30.0), bindings: bindings, targetIndex: 1) == false)

      #expect(VigiliaSettings.sanitizedCameraSpeed(0.01) == VigiliaSettings.minCameraSpeed)
      #expect(VigiliaSettings.sanitizedCameraSpeed(9.0) == VigiliaSettings.maxCameraSpeed)
      #expect(VigiliaSettings.sanitizedCameraSpeed(.nan) == VigiliaSettings.defaultCameraSpeed)
   }

   @Test("16-node generic fleet spaces towers cleanly, assigns diverse styles, adapts camera framing, and toggles Internet Moon uplinks")
   func genericSixteenNodeFleetAndInternetMoonToggle() {
      let local = NodeTelemetry(
         id: "primary", label: "PRIMARY", os: .macos, isLocal: true, source: .local, status: .online,
         cpuPercent: 30.0, ramPercent: 40.0, ramUsedGb: 25.6, ramTotalGb: 64.0,
         cpuCores: 16, gpuPercent: 35.0, gpuVramGb: 16.0, activeAgents: 1, sparkline: []
      )
      var peers: [NodeTelemetry] = []
      for i in 1...15 {
         peers.append(
            NodeTelemetry(
               id: "cluster-\(i)", label: "NODE-\(i)", os: .linux, isLocal: false, source: .t3Linked, status: .online,
               cpuPercent: Double(25 + i * 2), ramPercent: 45.0, ramUsedGb: 16.0,
               ramTotalGb: i % 3 == 0 ? 128.0 : (i % 3 == 1 ? 64.0 : 32.0),
               cpuCores: i % 2 == 0 ? 32 : 12,
               gpuPercent: i % 3 == 0 ? 60.0 : nil,
               gpuVramGb: i % 3 == 0 ? 24.0 : nil,
               ssdTotalGb: 2_048.0,
               hddTotalGb: i % 4 == 0 ? 8_192.0 : nil,
               activeAgents: 0, sparkline: []
            )
         )
      }

      let largeSnap = VigiliaSnapshot(
         generatedAt: "2026-12-13T12:00:00Z", mode: .activeOps, redacted: false, demo: false,
         localNode: local, peers: peers,
         mission: MissionSpotlight(headline: "16-Node Fleet", headlineSource: .template, idleSeconds: 0, activeThreads: [], recentCompleted: []),
         opsStream: []
      )
      let bindings = MetropolisSceneMath.bindHeroCitadels(from: largeSnap)
      #expect(bindings.count == 16)
      for a in 0..<bindings.count {
         for b in (a + 1)..<bindings.count {
            let d = simd_distance(bindings[a].position, bindings[b].position)
            #expect(d >= 40.0)
         }
      }
      let styles = Set(bindings.map(\.buildingStyle))
      #expect(styles.count >= 4)
      #expect(MetropolisSceneMath.clusterFramingScale(for: bindings) > 1.15)
      let packed = MetropolisSceneMath.packBuildingFootprints(bindings: bindings)
      #expect(packed.activeCount >= 32 && packed.activeCount <= MetropolisSceneMath.maxOceanFootprints)

      let withMoon = MetropolisSceneMath.buildDynamicWorldGeometry(from: bindings, showInternetMoon: true)
      let noMoon = MetropolisSceneMath.buildDynamicWorldGeometry(from: bindings, showInternetMoon: false)
      #expect(withMoon.routeSamples.contains { $0.name.hasPrefix("link-internet-") })
      #expect(!noMoon.routeSamples.contains { $0.name.hasPrefix("link-internet-") })

      let hasFoundation = withMoon.cityVertices.contains { Int($0.uvAndTowerMeta.w.rounded()) == 10 }
      #expect(hasFoundation)
      let minGlassY = withMoon.cityVertices
         .filter {
            let pt = Int($0.uvAndTowerMeta.w.rounded())
            return pt == 0 || pt == 7 || pt == 8 || pt == 9
         }
         .map(\.positionAndBldId.y)
         .min() ?? 0.0
      #expect(minGlassY >= 5.19)
   }
}
