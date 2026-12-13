import AppKit
import Foundation
import VigiliaCore

/// Native dark-mode AppKit Configure Sheet exposing all 6 Vigilia screen saver controls.
@MainActor
public final class ConfigureSheetController: NSObject {
   /// Window geometry, typography, spacing, control indices, and palette constants for the Configure Sheet UI.
   private enum Layout {
      static let sheetWidth: CGFloat = 480.0
      static let sheetHeight: CGFloat = 648.0
      static let padding: CGFloat = 20.0
      static let mainStackSpacing: CGFloat = 10.0
      static let swatchRowSpacing: CGFloat = 10.0
      static let fpsRowSpacing: CGFloat = 12.0
      static let buttonRowSpacing: CGFloat = 10.0
      static let headerFontSize: CGFloat = 12.5
      static let swatchFontSize: CGFloat = 11.5
      static let urlFieldFontSize: CGFloat = 12.0
      static let checkboxFontSize: CGFloat = 12.0
      static let sectionLabelFontSize: CGFloat = 11.5
      static let selectedSwatchBorderWidth: CGFloat = 1.5
      static let roleAwarePopupIndex = 0
      static let mirrorPopupIndex = 1
      static let standardFpsSegmentIndex = 0
      static let ecoFpsSegmentIndex = 1
      static let speedPresets: [(speed: Float, title: String)] = [
         (0.35, "Serene (0.35× · Apple TV)"),
         (0.65, "Relaxed (0.65×)"),
         (1.00, "Normal (1.0×)"),
         (1.50, "Brisk (1.5×)"),
         (2.00, "Dynamic (2.0×)")
      ]

      static let panelBackgroundRed: CGFloat = 0.035
      static let panelBackgroundGreen: CGFloat = 0.055
      static let panelBackgroundBlue: CGFloat = 0.085
      static let headerTextRed: CGFloat = 0.52
      static let headerTextGreen: CGFloat = 0.88
      static let headerTextBlue: CGFloat = 1.0
      static let saveBezelRed: CGFloat = 0.12
      static let saveBezelGreen: CGFloat = 0.56
      static let saveBezelBlue: CGFloat = 1.0
      static let sectionLabelRed: CGFloat = 0.72
      static let sectionLabelGreen: CGFloat = 0.84
      static let sectionLabelBlue: CGFloat = 0.94
      static let sectionLabelAlpha: CGFloat = 0.92
   }

   /// Backing sheet window presented by System Settings.
   public let window: NSWindow

   private let onSave: @MainActor (VigiliaSettings) -> Void
   private var workingSettings: VigiliaSettings

   private var swatchButtons: [MetropolisPaletteID: NSButton] = [:]
   private let cameraStylePopup: NSPopUpButton
   private let cameraSpeedPopup: NSPopUpButton
   private let hudDensityPopup: NSPopUpButton
   private let calloutsCheckbox: NSButton
   private let fpsCounterCheckbox: NSButton
   private let internetMoonCheckbox: NSButton
   private let redactedCheckbox: NSButton
   private let demoCheckbox: NSButton
   private let monitorPopup: NSPopUpButton
   private let fpsControl: NSSegmentedControl
   private let daemonURLField: NSTextField

   /// Creates the Configure Sheet controller with initial settings and a save callback.
   public init(
      initialSettings: VigiliaSettings,
      onSave: @escaping @MainActor (VigiliaSettings) -> Void
   ) {
      self.workingSettings = initialSettings
      self.onSave = onSave

      let panel = NSPanel(
         contentRect: NSRect(x: 0, y: 0, width: Layout.sheetWidth, height: Layout.sheetHeight),
         styleMask: [.titled],
         backing: .buffered,
         defer: false
      )
      panel.title = "Vigilia — Grand Mainframe Metropolis"
      panel.appearance = NSAppearance(named: .darkAqua)
      panel.backgroundColor = NSColor(
         red: Layout.panelBackgroundRed,
         green: Layout.panelBackgroundGreen,
         blue: Layout.panelBackgroundBlue,
         alpha: 1.0
      )
      self.window = panel

      self.cameraStylePopup = NSPopUpButton(frame: .zero, pullsDown: false)
      self.cameraSpeedPopup = NSPopUpButton(frame: .zero, pullsDown: false)
      self.hudDensityPopup = NSPopUpButton(frame: .zero, pullsDown: false)
      self.calloutsCheckbox = NSButton(checkboxWithTitle: "Show Building Callouts (depth-occluded 3D tower labels)", target: nil, action: nil)
      self.fpsCounterCheckbox = NSButton(checkboxWithTitle: "Show FPS / EDR Counter (per-display top-right readout)", target: nil, action: nil)
      self.internetMoonCheckbox = NSButton(checkboxWithTitle: "Show Internet Moon & Uplinks (cloud-veiled moon & skyward wisps)", target: nil, action: nil)
      self.redactedCheckbox = NSButton(checkboxWithTitle: "Public / Redacted Mode (hide hostnames, projects & code)", target: nil, action: nil)
      self.demoCheckbox = NSButton(checkboxWithTitle: "Demo Mode Preview (animated synthetic fleet)", target: nil, action: nil)
      self.monitorPopup = NSPopUpButton(frame: .zero, pullsDown: false)
      self.fpsControl = NSSegmentedControl(labels: ["Native Refresh (VSync)", "30 FPS Eco"], trackingMode: .selectOne, target: nil, action: nil)
      self.daemonURLField = NSTextField(string: initialSettings.daemonUrl)

      super.init()
      buildInterface()
      reload(with: initialSettings)
   }

   /// Refreshes all controls from the provided settings snapshot.
   public func reload(with settings: VigiliaSettings) {
      workingSettings = settings
      updatePaletteSelection(settings.paletteId)
      if let camIdx = MetropolisCameraMode.allCases.firstIndex(of: settings.cameraMode) {
         cameraStylePopup.selectItem(at: camIdx)
      }
      var bestSpeedIdx = 2
      var bestDelta: Float = .greatestFiniteMagnitude
      for (idx, preset) in Layout.speedPresets.enumerated() {
         let delta = abs(preset.speed - settings.cameraSpeed)
         if delta < bestDelta {
            bestDelta = delta
            bestSpeedIdx = idx
         }
      }
      cameraSpeedPopup.selectItem(at: bestSpeedIdx)
      if let densityIdx = HudDensityPreset.allCases.firstIndex(of: settings.hudDensity) {
         hudDensityPopup.selectItem(at: densityIdx)
      }
      calloutsCheckbox.state = settings.showBuildingCallouts ? .on : .off
      fpsCounterCheckbox.state = settings.showFpsCounter ? .on : .off
      internetMoonCheckbox.state = settings.showInternetMoon ? .on : .off
      redactedCheckbox.state = settings.redactedMode ? .on : .off
      demoCheckbox.state = settings.demoMode ? .on : .off
      monitorPopup.selectItem(
         at: settings.multiMonitorMode == .roleAware ? Layout.roleAwarePopupIndex : Layout.mirrorPopupIndex
      )
      fpsControl.selectedSegment = settings.targetFps <= VigiliaSettings.ecoFps
         ? Layout.ecoFpsSegmentIndex
         : Layout.standardFpsSegmentIndex
      daemonURLField.stringValue = settings.daemonUrl
   }

   // MARK: - Interface Construction

   /// Constructs and lays out all dark-mode AppKit controls inside the backing `NSPanel`.
   private func buildInterface() {
      guard let content = window.contentView else {
         return
      }

      let stack = NSStackView()
      stack.orientation = .vertical
      stack.alignment = .leading
      stack.spacing = Layout.mainStackSpacing
      stack.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(stack)

      NSLayoutConstraint.activate([
         stack.topAnchor.constraint(equalTo: content.topAnchor, constant: Layout.padding),
         stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Layout.padding),
         stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Layout.padding),
         stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Layout.padding)
      ])

      // Header
      let header = NSTextField(labelWithString: "VIGILIA // HARDWARE THEME & TELEMETRY")
      header.font = NSFont.monospacedSystemFont(ofSize: Layout.headerFontSize, weight: .bold)
      header.textColor = NSColor(
         red: Layout.headerTextRed,
         green: Layout.headerTextGreen,
         blue: Layout.headerTextBlue,
         alpha: 1.0
      )
      stack.addArrangedSubview(header)

      // 1. Hardware Theme Swatches
      let themeLabel = makeSectionLabel("Hardware Palette")
      stack.addArrangedSubview(themeLabel)

      let swatchRow = NSStackView()
      swatchRow.orientation = .horizontal
      swatchRow.distribution = .fillEqually
      swatchRow.spacing = Layout.swatchRowSpacing
      swatchRow.translatesAutoresizingMaskIntoConstraints = false

      for paletteID in MetropolisPaletteID.allCases {
         let palette = MetropolisPalette.palette(for: paletteID)
         let button = NSButton(title: "● \(palette.name)", target: self, action: #selector(handlePaletteTap(_:)))
         button.bezelStyle = .rounded
         button.font = NSFont.monospacedSystemFont(ofSize: Layout.swatchFontSize, weight: .semibold)
         button.contentTintColor = nsColor(palette.swatchAccent)
         button.identifier = NSUserInterfaceItemIdentifier(paletteID.rawValue)
         swatchButtons[paletteID] = button
         swatchRow.addArrangedSubview(button)
      }
      stack.addArrangedSubview(swatchRow)
      swatchRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      // 2. Camera Style & Speed (including Apple TV Aerial Flyover)
      let cameraLabel = makeSectionLabel("Camera Fly-Around Style & Motion Speed")
      stack.addArrangedSubview(cameraLabel)

      let cameraRow = NSStackView()
      cameraRow.orientation = .horizontal
      cameraRow.distribution = .fillEqually
      cameraRow.spacing = Layout.swatchRowSpacing
      cameraRow.translatesAutoresizingMaskIntoConstraints = false

      cameraStylePopup.removeAllItems()
      cameraStylePopup.addItems(withTitles: MetropolisCameraMode.allCases.map(\.displayName))
      cameraSpeedPopup.removeAllItems()
      cameraSpeedPopup.addItems(withTitles: Layout.speedPresets.map(\.title))
      cameraRow.addArrangedSubview(cameraStylePopup)
      cameraRow.addArrangedSubview(cameraSpeedPopup)
      stack.addArrangedSubview(cameraRow)
      cameraRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      // 3. HUD Density Preset
      let densityLabel = makeSectionLabel("HUD Density")
      stack.addArrangedSubview(densityLabel)

      hudDensityPopup.removeAllItems()
      hudDensityPopup.addItems(withTitles: HudDensityPreset.allCases.map(\.displayName))
      hudDensityPopup.translatesAutoresizingMaskIntoConstraints = false
      stack.addArrangedSubview(hudDensityPopup)
      hudDensityPopup.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      // 3. Multi-Monitor Role-Aware / Mirror
      let monitorLabel = makeSectionLabel("Multi-Monitor Mode")
      stack.addArrangedSubview(monitorLabel)

      monitorPopup.removeAllItems()
      monitorPopup.addItems(withTitles: [
         MultiMonitorMode.roleAware.displayName,
         MultiMonitorMode.mirror.displayName
      ])
      monitorPopup.translatesAutoresizingMaskIntoConstraints = false
      stack.addArrangedSubview(monitorPopup)
      monitorPopup.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      // 3. Daemon URL
      let urlLabel = makeSectionLabel("Local Daemon URL (SSE stream + automatic snapshot fallback)")
      stack.addArrangedSubview(urlLabel)

      daemonURLField.font = NSFont.monospacedSystemFont(ofSize: Layout.urlFieldFontSize, weight: .regular)
      daemonURLField.placeholderString = VigiliaSettings.defaultDaemonURL
      daemonURLField.translatesAutoresizingMaskIntoConstraints = false
      stack.addArrangedSubview(daemonURLField)
      daemonURLField.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      // 4. Target Frame Rate (60 / 30 FPS Eco)
      let fpsRow = NSStackView()
      fpsRow.orientation = .horizontal
      fpsRow.alignment = .centerY
      fpsRow.spacing = Layout.fpsRowSpacing
      let fpsLabel = makeSectionLabel("Target Refresh Rate")
      fpsRow.addArrangedSubview(fpsLabel)
      fpsRow.addArrangedSubview(fpsControl)
      stack.addArrangedSubview(fpsRow)

      // 6. HUD, Internet Moon, Public/Redacted & Demo Mode Checkboxes
      calloutsCheckbox.font = NSFont.systemFont(ofSize: Layout.checkboxFontSize, weight: .regular)
      fpsCounterCheckbox.font = NSFont.systemFont(ofSize: Layout.checkboxFontSize, weight: .regular)
      internetMoonCheckbox.font = NSFont.systemFont(ofSize: Layout.checkboxFontSize, weight: .regular)
      redactedCheckbox.font = NSFont.systemFont(ofSize: Layout.checkboxFontSize, weight: .regular)
      demoCheckbox.font = NSFont.systemFont(ofSize: Layout.checkboxFontSize, weight: .regular)
      stack.addArrangedSubview(calloutsCheckbox)
      stack.addArrangedSubview(fpsCounterCheckbox)
      stack.addArrangedSubview(internetMoonCheckbox)
      stack.addArrangedSubview(redactedCheckbox)
      stack.addArrangedSubview(demoCheckbox)

      // Action Buttons (Cancel / Save)
      let spacer = NSView()
      spacer.setContentHuggingPriority(.defaultLow, for: .vertical)
      stack.addArrangedSubview(spacer)

      let buttonRow = NSStackView()
      buttonRow.orientation = .horizontal
      buttonRow.alignment = .centerY
      buttonRow.spacing = Layout.buttonRowSpacing

      let flex = NSView()
      flex.setContentHuggingPriority(.defaultLow, for: .horizontal)
      buttonRow.addArrangedSubview(flex)

      let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(handleCancel))
      cancelButton.keyEquivalent = "\u{1b}"
      let saveButton = NSButton(title: "Save", target: self, action: #selector(handleSave))
      saveButton.keyEquivalent = "\r"
      saveButton.bezelColor = NSColor(
         red: Layout.saveBezelRed,
         green: Layout.saveBezelGreen,
         blue: Layout.saveBezelBlue,
         alpha: 1.0
      )

      buttonRow.addArrangedSubview(cancelButton)
      buttonRow.addArrangedSubview(saveButton)
      stack.addArrangedSubview(buttonRow)
      buttonRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
   }

   /// Creates a styled dark-mode section caption label with the specified title string.
   private func makeSectionLabel(_ title: String) -> NSTextField {
      let label = NSTextField(labelWithString: title)
      label.font = NSFont.systemFont(ofSize: Layout.sectionLabelFontSize, weight: .medium)
      label.textColor = NSColor(
         red: Layout.sectionLabelRed,
         green: Layout.sectionLabelGreen,
         blue: Layout.sectionLabelBlue,
         alpha: Layout.sectionLabelAlpha
      )
      return label
   }

   /// Converts a platform-neutral `PaletteRGBA` color value into an `NSColor`.
   private func nsColor(_ rgba: PaletteRGBA) -> NSColor {
      NSColor(red: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.alpha)
   }

   /// Highlights the selected hardware palette swatch button and updates `workingSettings.paletteId`.
   private func updatePaletteSelection(_ selected: MetropolisPaletteID) {
      workingSettings.paletteId = selected
      for (paletteID, button) in swatchButtons {
         let isSelected = paletteID == selected
         let palette = MetropolisPalette.palette(for: paletteID)
         button.title = isSelected ? "◉ \(palette.name)" : "○ \(palette.name)"
         button.layer?.borderWidth = isSelected ? Layout.selectedSwatchBorderWidth : 0.0
      }
   }

   // MARK: - Actions

   /// Handles clicks on a hardware palette swatch button and updates the active selection.
   @objc private func handlePaletteTap(_ sender: NSButton) {
      guard let raw = sender.identifier?.rawValue,
         let paletteID = MetropolisPaletteID(rawValue: raw)
      else {
         return
      }
      updatePaletteSelection(paletteID)
   }

   /// Cancels editing and dismisses the sheet without persisting changes.
   @objc private func handleCancel() {
      dismissSheet()
   }

   /// Collects values from all controls, invokes `onSave` with validated `VigiliaSettings`, and closes the sheet.
   @objc private func handleSave() {
      let camIndex = cameraStylePopup.indexOfSelectedItem
      let resolvedCamera = (camIndex >= 0 && camIndex < MetropolisCameraMode.allCases.count)
         ? MetropolisCameraMode.allCases[camIndex]
         : .flythrough
      let speedIndex = cameraSpeedPopup.indexOfSelectedItem
      let resolvedSpeed = (speedIndex >= 0 && speedIndex < Layout.speedPresets.count)
         ? Layout.speedPresets[speedIndex].speed
         : VigiliaSettings.defaultCameraSpeed
      let densityIndex = hudDensityPopup.indexOfSelectedItem
      let resolvedDensity = (densityIndex >= 0 && densityIndex < HudDensityPreset.allCases.count)
         ? HudDensityPreset.allCases[densityIndex]
         : .missionControl
      let updated = VigiliaSettings(
         paletteId: workingSettings.paletteId,
         hudDensity: resolvedDensity,
         showBuildingCallouts: calloutsCheckbox.state == .on,
         showFpsCounter: fpsCounterCheckbox.state == .on,
         showInternetMoon: internetMoonCheckbox.state == .on,
         redactedMode: redactedCheckbox.state == .on,
         multiMonitorMode: monitorPopup.indexOfSelectedItem == Layout.roleAwarePopupIndex ? .roleAware : .mirror,
         daemonUrl: daemonURLField.stringValue,
         targetFps: fpsControl.selectedSegment == Layout.ecoFpsSegmentIndex ? VigiliaSettings.ecoFps : VigiliaSettings.standardFps,
         demoMode: demoCheckbox.state == .on,
         cameraMode: resolvedCamera,
         cameraSpeed: resolvedSpeed
      )
      workingSettings = updated
      onSave(updated)
      dismissSheet()
   }

   /// Ends the modal sheet session on its parent window, or orders the panel out if presented standalone.
   private func dismissSheet() {
      if let parent = window.sheetParent {
         parent.endSheet(window)
      } else {
         window.orderOut(nil)
      }
   }
}
