import AppKit
import Foundation
import VigiliaCore

/// Native dark-mode AppKit Configure Sheet exposing all 6 Vigilia screen saver controls.
@MainActor
public final class ConfigureSheetController: NSObject {
   private enum Layout {
      static let sheetWidth: CGFloat = 480.0
      static let sheetHeight: CGFloat = 396.0
      static let padding: CGFloat = 22.0
   }

   /// Backing sheet window presented by System Settings.
   public let window: NSWindow

   private let onSave: @MainActor (VigiliaSettings) -> Void
   private var workingSettings: VigiliaSettings

   private var swatchButtons: [MetropolisPaletteID: NSButton] = [:]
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
      panel.backgroundColor = NSColor(red: 0.035, green: 0.055, blue: 0.085, alpha: 1.0)
      self.window = panel

      self.redactedCheckbox = NSButton(checkboxWithTitle: "Public / Redacted Mode (hide hostnames, projects & code)", target: nil, action: nil)
      self.demoCheckbox = NSButton(checkboxWithTitle: "Demo Mode Preview (animated synthetic fleet)", target: nil, action: nil)
      self.monitorPopup = NSPopUpButton(frame: .zero, pullsDown: false)
      self.fpsControl = NSSegmentedControl(labels: ["60 FPS Smooth", "30 FPS Eco"], trackingMode: .selectOne, target: nil, action: nil)
      self.daemonURLField = NSTextField(string: initialSettings.daemonUrl)

      super.init()
      buildInterface()
      reload(with: initialSettings)
   }

   /// Refreshes all controls from the provided settings snapshot.
   public func reload(with settings: VigiliaSettings) {
      workingSettings = settings
      updatePaletteSelection(settings.paletteId)
      redactedCheckbox.state = settings.redactedMode ? .on : .off
      demoCheckbox.state = settings.demoMode ? .on : .off
      monitorPopup.selectItem(at: settings.multiMonitorMode == .roleAware ? 0 : 1)
      fpsControl.selectedSegment = settings.targetFps <= VigiliaSettings.ecoFps ? 1 : 0
      daemonURLField.stringValue = settings.daemonUrl
   }

   // MARK: - Interface Construction

   private func buildInterface() {
      guard let content = window.contentView else {
         return
      }

      let stack = NSStackView()
      stack.orientation = .vertical
      stack.alignment = .leading
      stack.spacing = 14.0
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
      header.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .bold)
      header.textColor = NSColor(red: 0.52, green: 0.88, blue: 1.0, alpha: 1.0)
      stack.addArrangedSubview(header)

      // 1. Hardware Theme Swatches
      let themeLabel = makeSectionLabel("Hardware Palette")
      stack.addArrangedSubview(themeLabel)

      let swatchRow = NSStackView()
      swatchRow.orientation = .horizontal
      swatchRow.distribution = .fillEqually
      swatchRow.spacing = 10.0
      swatchRow.translatesAutoresizingMaskIntoConstraints = false

      for paletteID in MetropolisPaletteID.allCases {
         let palette = MetropolisPalette.palette(for: paletteID)
         let button = NSButton(title: "● \(palette.name)", target: self, action: #selector(handlePaletteTap(_:)))
         button.bezelStyle = .rounded
         button.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold)
         button.contentTintColor = nsColor(palette.swatchAccent)
         button.identifier = NSUserInterfaceItemIdentifier(paletteID.rawValue)
         swatchButtons[paletteID] = button
         swatchRow.addArrangedSubview(button)
      }
      stack.addArrangedSubview(swatchRow)
      swatchRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      // 2. Multi-Monitor Role-Aware / Mirror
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

      daemonURLField.font = NSFont.monospacedSystemFont(ofSize: 12.0, weight: .regular)
      daemonURLField.placeholderString = VigiliaSettings.defaultDaemonURL
      daemonURLField.translatesAutoresizingMaskIntoConstraints = false
      stack.addArrangedSubview(daemonURLField)
      daemonURLField.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

      // 4. Target Frame Rate (60 / 30 FPS Eco)
      let fpsRow = NSStackView()
      fpsRow.orientation = .horizontal
      fpsRow.alignment = .centerY
      fpsRow.spacing = 12.0
      let fpsLabel = makeSectionLabel("Target Refresh Rate")
      fpsRow.addArrangedSubview(fpsLabel)
      fpsRow.addArrangedSubview(fpsControl)
      stack.addArrangedSubview(fpsRow)

      // 5 & 6. Public/Redacted & Demo Mode Checkboxes
      redactedCheckbox.font = NSFont.systemFont(ofSize: 12.0, weight: .regular)
      demoCheckbox.font = NSFont.systemFont(ofSize: 12.0, weight: .regular)
      stack.addArrangedSubview(redactedCheckbox)
      stack.addArrangedSubview(demoCheckbox)

      // Action Buttons (Cancel / Save)
      let spacer = NSView()
      spacer.setContentHuggingPriority(.defaultLow, for: .vertical)
      stack.addArrangedSubview(spacer)

      let buttonRow = NSStackView()
      buttonRow.orientation = .horizontal
      buttonRow.alignment = .centerY
      buttonRow.spacing = 10.0

      let flex = NSView()
      flex.setContentHuggingPriority(.defaultLow, for: .horizontal)
      buttonRow.addArrangedSubview(flex)

      let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(handleCancel))
      cancelButton.keyEquivalent = "\u{1b}"
      let saveButton = NSButton(title: "Save", target: self, action: #selector(handleSave))
      saveButton.keyEquivalent = "\r"
      saveButton.bezelColor = NSColor(red: 0.12, green: 0.56, blue: 1.0, alpha: 1.0)

      buttonRow.addArrangedSubview(cancelButton)
      buttonRow.addArrangedSubview(saveButton)
      stack.addArrangedSubview(buttonRow)
      buttonRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
   }

   private func makeSectionLabel(_ title: String) -> NSTextField {
      let label = NSTextField(labelWithString: title)
      label.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
      label.textColor = NSColor(red: 0.72, green: 0.84, blue: 0.94, alpha: 0.92)
      return label
   }

   private func nsColor(_ rgba: PaletteRGBA) -> NSColor {
      NSColor(red: rgba.red, green: rgba.green, blue: rgba.blue, alpha: rgba.alpha)
   }

   private func updatePaletteSelection(_ selected: MetropolisPaletteID) {
      workingSettings.paletteId = selected
      for (paletteID, button) in swatchButtons {
         let isSelected = paletteID == selected
         let palette = MetropolisPalette.palette(for: paletteID)
         button.title = isSelected ? "◉ \(palette.name)" : "○ \(palette.name)"
         button.layer?.borderWidth = isSelected ? 1.5 : 0.0
      }
   }

   // MARK: - Actions

   @objc private func handlePaletteTap(_ sender: NSButton) {
      guard let raw = sender.identifier?.rawValue,
         let paletteID = MetropolisPaletteID(rawValue: raw)
      else {
         return
      }
      updatePaletteSelection(paletteID)
   }

   @objc private func handleCancel() {
      dismissSheet()
   }

   @objc private func handleSave() {
      let updated = VigiliaSettings(
         paletteId: workingSettings.paletteId,
         redactedMode: redactedCheckbox.state == .on,
         multiMonitorMode: monitorPopup.indexOfSelectedItem == 0 ? .roleAware : .mirror,
         daemonUrl: daemonURLField.stringValue,
         targetFps: fpsControl.selectedSegment == 1 ? VigiliaSettings.ecoFps : VigiliaSettings.standardFps,
         demoMode: demoCheckbox.state == .on
      )
      workingSettings = updated
      onSave(updated)
      dismissSheet()
   }

   private func dismissSheet() {
      if let parent = window.sheetParent {
         parent.endSheet(window)
      } else {
         window.orderOut(nil)
      }
   }
}
