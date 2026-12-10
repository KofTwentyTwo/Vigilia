import Foundation
import os

/// Connection state exposed by `TelemetryClient` to the renderer HUD.
public enum TelemetryConnectionState: String, Sendable, Equatable {
   /// Initial handshake with the local Vigilia daemon.
   case connecting
   /// Receiving live Server-Sent Events from `http://127.0.0.1:19773/v1/stream`.
   case liveStream
   /// Reading the daemon's atomic snapshot file (fallback when `legacyScreenSaver` blocks loopback sockets).
   case snapshotFileFallback
   /// Daemon unreachable via both SSE and snapshot file; standby state active.
   case disconnected
   /// Demo Mode active; synthetic telemetry driven locally.
   case demo
}

/// Immutable telemetry state snapshot read by the renderer on each frame.
public struct TelemetryUpdate: Sendable, Equatable {
   /// Most recent decoded telemetry snapshot, if any.
   public let snapshot: VigiliaSnapshot?
   /// Active transport state.
   public let connectionState: TelemetryConnectionState
   /// Timestamp of the last successful snapshot receipt.
   public let lastSuccessDate: Date?

   /// Creates a `TelemetryUpdate` value.
   public init(
      snapshot: VigiliaSnapshot?,
      connectionState: TelemetryConnectionState,
      lastSuccessDate: Date?
   ) {
      self.snapshot = snapshot
      self.connectionState = connectionState
      self.lastSuccessDate = lastSuccessDate
   }
}

/// Incremental SSE event parser supporting multi-line `data:` frames.
public struct SSEFrameParser: Sendable {
   private var currentEventName: String?
   private var dataLines: [String] = []

   /// Creates a fresh SSE parser.
   public init() {}

   /// Feeds one line (without trailing newline) into the parser and returns a completed payload if dispatched.
   public mutating func feed(line: String) -> (event: String, data: Data)? {
      if line.isEmpty {
         guard !dataLines.isEmpty else {
            currentEventName = nil
            return nil
         }
         let eventName = currentEventName ?? "message"
         let joined = dataLines.joined(separator: "\n")
         currentEventName = nil
         dataLines.removeAll(keepingCapacity: true)
         guard let payload = joined.data(using: .utf8) else {
            return nil
         }
         return (event: eventName, data: payload)
      }

      if line.hasPrefix(":") {
         return nil
      }

      if line.hasPrefix("event:") {
         let value = line.dropFirst("event:".count).trimmingCharacters(in: .whitespaces)
         currentEventName = value
      } else if line.hasPrefix("data:") {
         var value = line.dropFirst("data:".count)
         if value.first == " " {
            value = value.dropFirst()
         }
         dataLines.append(String(value))
      }
      return nil
   }

   /// Resets any partial frame state.
   public mutating func reset() {
      currentEventName = nil
      dataLines.removeAll(keepingCapacity: false)
   }
}

/// Resilient async telemetry client connecting via `URLSession.bytes` SSE with automatic atomic snapshot file fallback.
public actor TelemetryClient {
   /// Default maximum age in seconds before an on-disk snapshot fallback file is treated as stale.
   public static let defaultSnapshotMaxAgeSeconds: TimeInterval = 20.0

   /// Transport timeout, polling cadence, and HTTP status bounds for telemetry ingestion.
   private enum Constants {
      static let retryBackoffSeconds: UInt64 = 3
      static let filePollIntervalNanoseconds: UInt64 = 1_000_000_000
      static let sseConnectTimeoutSeconds: TimeInterval = 5.0
      static let sseResourceTimeoutSeconds: TimeInterval = 3600.0
      static let snapshotStaleThresholdSeconds: TimeInterval = TelemetryClient.defaultSnapshotMaxAgeSeconds
      static let httpSuccessStatusMin = 200
      static let httpSuccessStatusMaxExclusive = 300
   }

   private let logger = Logger(subsystem: "com.koftwentytwo.vigilia", category: "TelemetryClient")
   private let session: URLSession
   private let snapshotFileURL: URL

   private var settings: VigiliaSettings
   private var currentUpdate: TelemetryUpdate
   private var streamTask: Task<Void, Never>?

   /// Default atomic snapshot path written by `vigilia-daemon` on macOS.
   public static func defaultSnapshotFileURL() -> URL {
      let base = FileManager.default.homeDirectoryForCurrentUser
      return base
         .appendingPathComponent("Library", isDirectory: true)
         .appendingPathComponent("Application Support", isDirectory: true)
         .appendingPathComponent("Vigilia", isDirectory: true)
         .appendingPathComponent("snapshot.json", isDirectory: false)
   }

   /// Creates a `TelemetryClient` configured with initial settings and an optional custom snapshot fallback path.
   public init(
      settings: VigiliaSettings = VigiliaSettings(),
      snapshotFileURL: URL? = nil
   ) {
      let config = URLSessionConfiguration.ephemeral
      config.timeoutIntervalForRequest = Constants.sseConnectTimeoutSeconds
      config.timeoutIntervalForResource = Constants.sseResourceTimeoutSeconds
      config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
      self.session = URLSession(configuration: config)
      self.snapshotFileURL = snapshotFileURL ?? Self.defaultSnapshotFileURL()
      self.settings = settings
      self.currentUpdate = TelemetryUpdate(
         snapshot: nil,
         connectionState: settings.demoMode ? .demo : .connecting,
         lastSuccessDate: nil
      )
   }

   /// Returns the latest telemetry update for consumption by the renderer.
   public func latestUpdate() -> TelemetryUpdate {
      currentUpdate
   }

   /// Starts or restarts streaming with the supplied configuration.
   public func start(settings newSettings: VigiliaSettings) {
      settings = newSettings
      streamTask?.cancel()

      if newSettings.demoMode {
         currentUpdate = TelemetryUpdate(snapshot: nil, connectionState: .demo, lastSuccessDate: Date())
         return
      }

      currentUpdate = TelemetryUpdate(
         snapshot: currentUpdate.snapshot,
         connectionState: .connecting,
         lastSuccessDate: currentUpdate.lastSuccessDate
      )

      streamTask = Task { [weak self] in
         await self?.runConnectionLoop()
      }
   }

   /// Updates active settings and reconnects if transport parameters changed.
   public func updateSettings(_ newSettings: VigiliaSettings) {
      let transportChanged =
         settings.daemonUrl != newSettings.daemonUrl
         || settings.redactedMode != newSettings.redactedMode
         || settings.demoMode != newSettings.demoMode
      settings = newSettings
      if transportChanged {
         start(settings: newSettings)
      }
   }

   /// Cancels active background network or file polling tasks.
   public func stop() {
      streamTask?.cancel()
      streamTask = nil
   }

   /// Loads and validates a `VigiliaSnapshot` from an atomic JSON file on disk, returning `nil` if missing, stale, or undecodable.
   public static func loadSnapshotFile(
      at url: URL,
      maxAgeSeconds: TimeInterval = TelemetryClient.defaultSnapshotMaxAgeSeconds,
      now: Date = Date()
   ) -> VigiliaSnapshot? {
      guard FileManager.default.fileExists(atPath: url.path) else {
         return nil
      }
      if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
         let modified = attrs[.modificationDate] as? Date
      {
         let age = now.timeIntervalSince(modified)
         if age > maxAgeSeconds {
            return nil
         }
      }
      guard let data = try? Data(contentsOf: url) else {
         return nil
      }
      return try? VigiliaSnapshot.decodeJSON(data)
   }

   /// Continuously attempts live SSE streaming and falls back to atomic snapshot file polling while the task remains active.
   private func runConnectionLoop() async {
      while !Task.isCancelled {
         if settings.demoMode {
            currentUpdate = TelemetryUpdate(snapshot: nil, connectionState: .demo, lastSuccessDate: Date())
            return
         }

         let streamSucceeded = await attemptSSEStream()
         if Task.isCancelled {
            return
         }

         if !streamSucceeded {
            await pollSnapshotFallbackWindow()
         }
      }
   }

   /// Opens a Server-Sent Events HTTP stream to the configured daemon and decodes incoming snapshots until closed or cancelled.
   /// Returns `true` only when terminated cleanly by task cancellation; returns `false` to trigger fallback polling.
   private func attemptSSEStream() async -> Bool {
      guard let url = settings.streamURL() else {
         logger.error("Invalid Vigilia daemon stream URL: \(self.settings.daemonUrl, privacy: .public)")
         return false
      }

      var request = URLRequest(url: url)
      request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
      request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

      do {
         let (bytes, response) = try await session.bytes(for: request)
         let successRange = Constants.httpSuccessStatusMin..<Constants.httpSuccessStatusMaxExclusive
         guard let http = response as? HTTPURLResponse, successRange.contains(http.statusCode) else {
            logger.warning("Vigilia SSE stream returned non-2xx response")
            return false
         }

         var parser = SSEFrameParser()
         for try await line in bytes.lines {
            if Task.isCancelled {
               return true
            }
            if let frame = parser.feed(line: line) {
               if frame.event == "snapshot" || frame.event == "message" {
                  if let decoded = try? VigiliaSnapshot.decodeJSON(frame.data) {
                     let finalSnapshot = settings.redactedMode ? decoded.redactedCopy() : decoded
                     currentUpdate = TelemetryUpdate(
                        snapshot: finalSnapshot,
                        connectionState: .liveStream,
                        lastSuccessDate: Date()
                     )
                  }
               }
            }
         }
         return false
      } catch is CancellationError {
         return true
      } catch {
         logger.info("SSE stream unavailable (\(error.localizedDescription, privacy: .public)); checking atomic snapshot fallback")
         return false
      }
   }

   /// Polls the daemon's atomic on-disk snapshot file during the SSE reconnect backoff window.
   private func pollSnapshotFallbackWindow() async {
      for _ in 0..<Int(Constants.retryBackoffSeconds) {
         if Task.isCancelled {
            return
         }
         if let fileSnapshot = Self.loadSnapshotFile(
            at: snapshotFileURL,
            maxAgeSeconds: Constants.snapshotStaleThresholdSeconds
         ) {
            let finalSnapshot = settings.redactedMode ? fileSnapshot.redactedCopy() : fileSnapshot
            currentUpdate = TelemetryUpdate(
               snapshot: finalSnapshot,
               connectionState: .snapshotFileFallback,
               lastSuccessDate: Date()
            )
         } else {
            currentUpdate = TelemetryUpdate(
               snapshot: currentUpdate.snapshot,
               connectionState: .disconnected,
               lastSuccessDate: currentUpdate.lastSuccessDate
            )
         }
         try? await Task.sleep(nanoseconds: Constants.filePollIntervalNanoseconds)
      }
   }
}
