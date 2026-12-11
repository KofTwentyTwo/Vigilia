using Vigilia.Core;

namespace Vigilia.Windows;

/// <summary>
/// Modal configuration dialog allowing the user to customize theme, multi-monitor layout, daemon endpoint, and frame rate.
/// </summary>
internal sealed class SettingsForm : Form
{
   private const int FormWidth = 460;
   private const int FormHeight = 452;
   private const float BaseFontSize = 9.5f;
   private const float HeaderFontSize = 10.5f;
   private const int LeftMargin = 22;
   private const int HeaderTop = 16;
   private const int HeaderWidth = 416;
   private const int HeaderHeight = 24;
   private const int ThemeRowY = 54;
   private const int HudDensityRowY = 94;
   private const int MultiMonitorRowY = 134;
   private const int DaemonUrlRowY = 174;
   private const int FpsRowY = 214;
   private const int CalloutsRowY = 256;
   private const int FpsCounterRowY = 288;
   private const int RedactedRowY = 320;
   private const int DemoModeRowY = 352;
   private const int InputColumnX = 176;
   private const int InputVerticalOffset = -3;
   private const int InputWidth = 260;
   private const int InputHeight = 25;
   private const int LabelWidth = 144;
   private const int LabelHeight = 22;
   private const int CheckBoxWidth = 416;
   private const int CheckBoxHeight = 24;
   private const int SaveButtonX = 256;
   private const int CancelButtonX = 350;
   private const int ActionButtonY = 402;
   private const int ActionButtonWidth = 86;
   private const int ActionButtonHeight = 30;
   private const int DefaultOptionIndex = 0;
   private const int SecondaryOptionIndex = 1;
   private const int EcoTargetFps = 30;
   private const int StandardTargetFps = 60;
   private const int EcoFpsThreshold = 35;
   private const string DefaultDaemonUrl = "http://127.0.0.1:19773";

   private static readonly Color s_formBackColor = Color.FromArgb(10, 16, 26);
   private static readonly Color s_formForeColor = Color.FromArgb(223, 245, 255);
   private static readonly Color s_accentColor = Color.FromArgb(56, 216, 255);
   private static readonly Color s_inputBackColor = Color.FromArgb(16, 26, 40);
   private static readonly Color s_checkForeColor = Color.FromArgb(200, 232, 248);
   private static readonly Color s_labelForeColor = Color.FromArgb(164, 204, 228);
   private static readonly Color s_saveButtonBackColor = Color.FromArgb(22, 68, 96);
   private static readonly Color s_cancelButtonBackColor = Color.FromArgb(20, 28, 40);
   private static readonly Color s_cancelButtonForeColor = Color.FromArgb(170, 198, 216);
   private static readonly Color s_cancelButtonBorderColor = Color.FromArgb(62, 86, 112);

   private readonly ComboBox _themeCombo;
   private readonly ComboBox _hudDensityCombo;
   private readonly CheckBox _calloutsCheck;
   private readonly CheckBox _fpsCounterCheck;
   private readonly CheckBox _redactedCheck;
   private readonly ComboBox _multiMonitorCombo;
   private readonly TextBox _daemonUrlText;
   private readonly ComboBox _fpsCombo;
   private readonly CheckBox _demoModeCheck;

   /// <summary>
   /// Initializes the settings dialog pre-populated with the user's current <see cref="VigiliaSettings"/>.
   /// </summary>
   public SettingsForm(VigiliaSettings currentSettings)
   {
      ConfigureFormChrome();

      AddHeaderTitle();
      _themeCombo = AddThemeControl(currentSettings, ThemeRowY);
      _hudDensityCombo = AddHudDensityControl(currentSettings, HudDensityRowY);
      _multiMonitorCombo = AddMultiMonitorControl(currentSettings, MultiMonitorRowY);
      _daemonUrlText = AddDaemonUrlControl(currentSettings, DaemonUrlRowY);
      _fpsCombo = AddFpsControl(currentSettings, FpsRowY);
      _calloutsCheck = AddCheckControl("Show Building Callouts (floating 3D tower labels)", CalloutsRowY, currentSettings.ShowBuildingCallouts);
      _fpsCounterCheck = AddCheckControl("Show FPS / HDR Counter (per-display top-right readout)", FpsCounterRowY, currentSettings.ShowFpsCounter);
      _redactedCheck = AddCheckControl("Public / Redacted Mode (mask hostnames, branches & ops)", RedactedRowY, currentSettings.RedactedMode);
      _demoModeCheck = AddCheckControl("Demo Mode Preview (built-in synthetic fleet telemetry)", DemoModeRowY, currentSettings.DemoMode);
      AddActionButtons();
   }

   /// <summary>
   /// Constructs a new <see cref="VigiliaSettings"/> instance from the dialog's current control values.
   /// </summary>
   public VigiliaSettings BuildUpdatedSettings()
   {
      string paletteId = _themeCombo.SelectedItem is PaletteItem item
         ? item.Id
         : CyberdeckPalette.GibsonCobalt.Id;
      HudDensityPreset hudPreset = _hudDensityCombo.SelectedItem is HudDensityItem densityItem
         ? densityItem.Preset
         : HudDensityPreset.MissionControl;

      string daemonUrl = string.IsNullOrWhiteSpace(_daemonUrlText.Text)
         ? DefaultDaemonUrl
         : _daemonUrlText.Text.Trim();

      return new VigiliaSettings
      {
         PaletteId = paletteId,
         HudDensity = VigiliaSettings.ToConfigValue(hudPreset),
         ShowBuildingCallouts = _calloutsCheck.Checked,
         ShowFpsCounter = _fpsCounterCheck.Checked,
         RedactedMode = _redactedCheck.Checked,
         MultiMonitorMode = _multiMonitorCombo.SelectedIndex == SecondaryOptionIndex ? "mirror" : "role_aware",
         DaemonUrl = daemonUrl,
         TargetFps = _fpsCombo.SelectedIndex == SecondaryOptionIndex ? EcoTargetFps : StandardTargetFps,
         DemoMode = _demoModeCheck.Checked,
      };
   }

   /// <summary>
   /// Configures the dialog window style, dimensions, dark theme colors, and base font.
   /// </summary>
   private void ConfigureFormChrome()
   {
      Text = "Vigilia // Mainframe Metropolis Settings";
      FormBorderStyle = FormBorderStyle.FixedDialog;
      MaximizeBox = false;
      MinimizeBox = false;
      StartPosition = FormStartPosition.CenterScreen;
      ClientSize = new Size(FormWidth, FormHeight);
      BackColor = s_formBackColor;
      ForeColor = s_formForeColor;
      Font = new Font("Segoe UI", BaseFontSize, FontStyle.Regular);
   }

   /// <summary>
   /// Adds the stylized monospace title header label at the top of the settings dialog.
   /// </summary>
   private void AddHeaderTitle()
   {
      var titleLabel = new Label
      {
         Text = "VIGILIA // GRAND MAINFRAME METROPOLIS",
         Location = new Point(LeftMargin, HeaderTop),
         Size = new Size(HeaderWidth, HeaderHeight),
         ForeColor = s_accentColor,
         Font = new Font("Consolas", HeaderFontSize, FontStyle.Bold),
      };
      Controls.Add(titleLabel);
   }

   /// <summary>
   /// Adds the color-palette selector combo box and selects the currently configured palette.
   /// </summary>
   private ComboBox AddThemeControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Theme", LeftMargin, y);
      ComboBox combo = CreateDarkComboBox(InputColumnX, y + InputVerticalOffset, InputWidth);
      foreach(CyberdeckPalette p in CyberdeckPalette.All)
      {
         combo.Items.Add(new PaletteItem(p.Id, p.Name));
      }

      var resolvedPalette = CyberdeckPalette.Resolve(currentSettings.PaletteId);
      for(int i = 0; i < combo.Items.Count; i++)
      {
         if(combo.Items[i] is PaletteItem item && string.Equals(item.Id, resolvedPalette.Id, StringComparison.OrdinalIgnoreCase))
         {
            combo.SelectedIndex = i;
            break;
         }
      }

      if(combo.SelectedIndex < DefaultOptionIndex)
      {
         combo.SelectedIndex = DefaultOptionIndex;
      }

      Controls.Add(combo);
      return combo;
   }

   /// <summary>
   /// Adds the HUD telemetry density preset selector combo box and selects the currently configured preset.
   /// </summary>
   private ComboBox AddHudDensityControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("HUD Density", LeftMargin, y);
      ComboBox combo = CreateDarkComboBox(InputColumnX, y + InputVerticalOffset, InputWidth);
      combo.Items.Add(new HudDensityItem(HudDensityPreset.MissionControl, "Mission Control (Full Telemetry)"));
      combo.Items.Add(new HudDensityItem(HudDensityPreset.Compact, "Compact (Slim Telemetry)"));
      combo.Items.Add(new HudDensityItem(HudDensityPreset.Cinematic, "Cinematic (Spire Callouts Only)"));
      combo.Items.Add(new HudDensityItem(HudDensityPreset.Pure3D, "Pure 3D (No HUD)"));

      HudDensityPreset activePreset = currentSettings.ResolvedHudDensity;
      for(int i = 0; i < combo.Items.Count; i++)
      {
         if(combo.Items[i] is HudDensityItem item && item.Preset == activePreset)
         {
            combo.SelectedIndex = i;
            break;
         }
      }

      if(combo.SelectedIndex < DefaultOptionIndex)
      {
         combo.SelectedIndex = DefaultOptionIndex;
      }

      Controls.Add(combo);
      return combo;
   }

   /// <summary>
   /// Adds the multi-monitor layout selector combo box.
   /// </summary>
   private ComboBox AddMultiMonitorControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Multi-Monitor", LeftMargin, y);
      ComboBox combo = CreateDarkComboBox(InputColumnX, y + InputVerticalOffset, InputWidth);
      combo.Items.Add("Unified Panoramic Span (Single Scene Across Displays)");
      combo.Items.Add("Mirror (Repeat Scene Per Monitor)");
      combo.SelectedIndex = currentSettings.IsMirrorMode ? SecondaryOptionIndex : DefaultOptionIndex;
      Controls.Add(combo);
      return combo;
   }

   /// <summary>
   /// Adds the daemon SSE endpoint URL text input field.
   /// </summary>
   private TextBox AddDaemonUrlControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Daemon URL", LeftMargin, y);
      var box = new TextBox
      {
         Location = new Point(InputColumnX, y + InputVerticalOffset),
         Size = new Size(InputWidth, InputHeight),
         BackColor = s_inputBackColor,
         ForeColor = s_formForeColor,
         BorderStyle = BorderStyle.FixedSingle,
         Text = currentSettings.DaemonUrl,
      };
      Controls.Add(box);
      return box;
   }

   /// <summary>
   /// Adds the target frame-rate selector combo box.
   /// </summary>
   private ComboBox AddFpsControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Frame Rate", LeftMargin, y);
      ComboBox combo = CreateDarkComboBox(InputColumnX, y + InputVerticalOffset, InputWidth);
      combo.Items.Add("Native Refresh (VSync)");
      combo.Items.Add("30 FPS Eco");
      combo.SelectedIndex = currentSettings.NormalizedFps <= EcoFpsThreshold ? SecondaryOptionIndex : DefaultOptionIndex;
      Controls.Add(combo);
      return combo;
   }

   /// <summary>
   /// Adds a dark-styled checkbox control at the specified vertical offset.
   /// </summary>
   private CheckBox AddCheckControl(string text, int y, bool isChecked)
   {
      var box = new CheckBox
      {
         Text = text,
         Location = new Point(LeftMargin, y),
         Size = new Size(CheckBoxWidth, CheckBoxHeight),
         Checked = isChecked,
         ForeColor = s_checkForeColor,
      };
      Controls.Add(box);
      return box;
   }

   /// <summary>
   /// Adds the flat-styled Save and Cancel buttons and wires dialog accept/cancel defaults.
   /// </summary>
   private void AddActionButtons()
   {
      var saveButton = new Button
      {
         Text = "Save",
         DialogResult = DialogResult.OK,
         Location = new Point(SaveButtonX, ActionButtonY),
         Size = new Size(ActionButtonWidth, ActionButtonHeight),
         FlatStyle = FlatStyle.Flat,
         BackColor = s_saveButtonBackColor,
         ForeColor = s_formForeColor,
      };
      saveButton.FlatAppearance.BorderColor = s_accentColor;
      Controls.Add(saveButton);

      var cancelButton = new Button
      {
         Text = "Cancel",
         DialogResult = DialogResult.Cancel,
         Location = new Point(CancelButtonX, ActionButtonY),
         Size = new Size(ActionButtonWidth, ActionButtonHeight),
         FlatStyle = FlatStyle.Flat,
         BackColor = s_cancelButtonBackColor,
         ForeColor = s_cancelButtonForeColor,
      };
      cancelButton.FlatAppearance.BorderColor = s_cancelButtonBorderColor;
      Controls.Add(cancelButton);

      AcceptButton = saveButton;
      CancelButton = cancelButton;
   }

   /// <summary>
   /// Adds a left-aligned field caption label for a settings row.
   /// </summary>
   private void AddFieldLabel(string text, int x, int y)
   {
      var label = new Label
      {
         Text = text,
         Location = new Point(x, y),
         Size = new Size(LabelWidth, LabelHeight),
         ForeColor = s_labelForeColor,
      };
      Controls.Add(label);
   }

   /// <summary>
   /// Creates a flat dark-themed drop-down list combo box positioned at the given coordinates.
   /// </summary>
   private static ComboBox CreateDarkComboBox(int x, int y, int width)
   {
      return new ComboBox
      {
         Location = new Point(x, y),
         Size = new Size(width, InputHeight),
         DropDownStyle = ComboBoxStyle.DropDownList,
         FlatStyle = FlatStyle.Flat,
         BackColor = s_inputBackColor,
         ForeColor = s_formForeColor,
      };
   }

   /// <summary>
   /// Represents a selectable HUD density preset entry in the HUD Density drop-down list.
   /// </summary>
   private sealed record HudDensityItem(HudDensityPreset Preset, string DisplayName)
   {
      /// <summary>
      /// Returns the human-readable HUD density name for display inside the combo box.
      /// </summary>
      public override string ToString() => DisplayName;
   }

   /// <summary>
   /// Represents a selectable color palette entry in the theme drop-down list.
   /// </summary>
   private sealed record PaletteItem(string Id, string DisplayName)
   {
      /// <summary>
      /// Returns the human-readable palette name for combo box display.
      /// </summary>
      public override string ToString() => DisplayName;
   }
}
