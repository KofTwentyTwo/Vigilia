using Vigilia.Core;

namespace Vigilia.Windows;

internal sealed class SettingsForm : Form
{
   private readonly ComboBox _themeCombo;
   private readonly CheckBox _redactedCheck;
   private readonly ComboBox _multiMonitorCombo;
   private readonly TextBox _daemonUrlText;
   private readonly ComboBox _fpsCombo;
   private readonly CheckBox _demoModeCheck;

   public SettingsForm(VigiliaSettings currentSettings)
   {
      ConfigureFormChrome();

      AddHeaderTitle();
      _themeCombo = AddThemeControl(currentSettings, 54);
      _multiMonitorCombo = AddMultiMonitorControl(currentSettings, 94);
      _daemonUrlText = AddDaemonUrlControl(currentSettings, 134);
      _fpsCombo = AddFpsControl(currentSettings, 174);
      _redactedCheck = AddCheckControl("Public / Redacted Mode (mask hostnames, branches & ops)", 216, currentSettings.RedactedMode);
      _demoModeCheck = AddCheckControl("Demo Mode Preview (built-in synthetic fleet telemetry)", 248, currentSettings.DemoMode);
      AddActionButtons();
   }

   public VigiliaSettings BuildUpdatedSettings()
   {
      string paletteId = _themeCombo.SelectedItem is PaletteItem item
         ? item.Id
         : CyberdeckPalette.GibsonCobalt.Id;

      string daemonUrl = string.IsNullOrWhiteSpace(_daemonUrlText.Text)
         ? "http://127.0.0.1:19773"
         : _daemonUrlText.Text.Trim();

      return new VigiliaSettings
      {
         PaletteId = paletteId,
         RedactedMode = _redactedCheck.Checked,
         MultiMonitorMode = _multiMonitorCombo.SelectedIndex == 1 ? "mirror" : "role_aware",
         DaemonUrl = daemonUrl,
         TargetFps = _fpsCombo.SelectedIndex == 1 ? 30 : 60,
         DemoMode = _demoModeCheck.Checked,
      };
   }

   private void ConfigureFormChrome()
   {
      Text = "Vigilia // Mainframe Metropolis Settings";
      FormBorderStyle = FormBorderStyle.FixedDialog;
      MaximizeBox = false;
      MinimizeBox = false;
      StartPosition = FormStartPosition.CenterScreen;
      ClientSize = new Size(460, 344);
      BackColor = Color.FromArgb(10, 16, 26);
      ForeColor = Color.FromArgb(223, 245, 255);
      Font = new Font("Segoe UI", 9.5f, FontStyle.Regular);
   }

   private void AddHeaderTitle()
   {
      var titleLabel = new Label
      {
         Text = "VIGILIA // GRAND MAINFRAME METROPOLIS",
         Location = new Point(22, 16),
         Size = new Size(416, 24),
         ForeColor = Color.FromArgb(56, 216, 255),
         Font = new Font("Consolas", 10.5f, FontStyle.Bold),
      };
      Controls.Add(titleLabel);
   }

   private ComboBox AddThemeControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Theme", 22, y);
      ComboBox combo = CreateDarkComboBox(176, y - 3, 260);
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

      if(combo.SelectedIndex < 0)
      {
         combo.SelectedIndex = 0;
      }

      Controls.Add(combo);
      return combo;
   }

   private ComboBox AddMultiMonitorControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Multi-Monitor", 22, y);
      ComboBox combo = CreateDarkComboBox(176, y - 3, 260);
      combo.Items.Add("Unified Panoramic Span (Single Scene Across Displays)");
      combo.Items.Add("Mirror (Repeat Scene Per Monitor)");
      combo.SelectedIndex = currentSettings.IsMirrorMode ? 1 : 0;
      Controls.Add(combo);
      return combo;
   }

   private TextBox AddDaemonUrlControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Daemon URL", 22, y);
      var box = new TextBox
      {
         Location = new Point(176, y - 3),
         Size = new Size(260, 25),
         BackColor = Color.FromArgb(16, 26, 40),
         ForeColor = Color.FromArgb(223, 245, 255),
         BorderStyle = BorderStyle.FixedSingle,
         Text = currentSettings.DaemonUrl,
      };
      Controls.Add(box);
      return box;
   }

   private ComboBox AddFpsControl(VigiliaSettings currentSettings, int y)
   {
      AddFieldLabel("Frame Rate", 22, y);
      ComboBox combo = CreateDarkComboBox(176, y - 3, 260);
      combo.Items.Add("60 FPS");
      combo.Items.Add("30 FPS Eco");
      combo.SelectedIndex = currentSettings.NormalizedFps <= 35 ? 1 : 0;
      Controls.Add(combo);
      return combo;
   }

   private CheckBox AddCheckControl(string text, int y, bool isChecked)
   {
      var box = new CheckBox
      {
         Text = text,
         Location = new Point(22, y),
         Size = new Size(416, 24),
         Checked = isChecked,
         ForeColor = Color.FromArgb(200, 232, 248),
      };
      Controls.Add(box);
      return box;
   }

   private void AddActionButtons()
   {
      var saveButton = new Button
      {
         Text = "Save",
         DialogResult = DialogResult.OK,
         Location = new Point(256, 294),
         Size = new Size(86, 30),
         FlatStyle = FlatStyle.Flat,
         BackColor = Color.FromArgb(22, 68, 96),
         ForeColor = Color.FromArgb(223, 245, 255),
      };
      saveButton.FlatAppearance.BorderColor = Color.FromArgb(56, 216, 255);
      Controls.Add(saveButton);

      var cancelButton = new Button
      {
         Text = "Cancel",
         DialogResult = DialogResult.Cancel,
         Location = new Point(350, 294),
         Size = new Size(86, 30),
         FlatStyle = FlatStyle.Flat,
         BackColor = Color.FromArgb(20, 28, 40),
         ForeColor = Color.FromArgb(170, 198, 216),
      };
      cancelButton.FlatAppearance.BorderColor = Color.FromArgb(62, 86, 112);
      Controls.Add(cancelButton);

      AcceptButton = saveButton;
      CancelButton = cancelButton;
   }

   private void AddFieldLabel(string text, int x, int y)
   {
      var label = new Label
      {
         Text = text,
         Location = new Point(x, y),
         Size = new Size(144, 22),
         ForeColor = Color.FromArgb(164, 204, 228),
      };
      Controls.Add(label);
   }

   private static ComboBox CreateDarkComboBox(int x, int y, int width)
   {
      return new ComboBox
      {
         Location = new Point(x, y),
         Size = new Size(width, 25),
         DropDownStyle = ComboBoxStyle.DropDownList,
         FlatStyle = FlatStyle.Flat,
         BackColor = Color.FromArgb(16, 26, 40),
         ForeColor = Color.FromArgb(223, 245, 255),
      };
   }

   private sealed record PaletteItem(string Id, string DisplayName)
   {
      public override string ToString() => DisplayName;
   }
}
