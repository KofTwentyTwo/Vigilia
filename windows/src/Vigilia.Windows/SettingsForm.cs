using Vigilia.Core;

namespace Vigilia.Windows;

/// <summary>
/// Native Windows 11 Fluent Settings dialog allowing the user to customize visual theme, HUD density,
/// multi-monitor layout, privacy toggles, daemon endpoint, and frame rate, plus launch About &amp; Updates.
/// </summary>
internal sealed class SettingsForm : Form
{
   private const int FormWidth = 640;
   private const int FormHeight = 756;
   private const int OuterMargin = 20;
   private const int CardWidth = FormWidth - (OuterMargin * 2);
   private const int HeaderTitleY = 16;
   private const int HeaderSubtitleY = 52;
   private const int SectionGap = 14;
   private const int SectionLabelHeight = 22;
   private const int RowHeight = 54;
   private const int CardPaddingX = 16;
   private const int ComboWidth = 236;
   private const int ComboHeight = 28;
   private const int SwatchGap = 10;
   private const int SwatchWidth = 48;
   private const int ToggleWidth = 82;
   private const int FooterHeight = 62;
   private const int ButtonWidth = 96;
   private const int AboutButtonWidth = 128;
   private const int ButtonHeight = 32;
   private const int ButtonGap = 10;
   private const float HeaderFontSize = 16.0f;
   private const float SectionFontSize = 9.5f;
   private const float BodyFontSize = 9.0f;
   private const float SubtitleFontSize = 8.25f;
   private const int DefaultOptionIndex = 0;
   private const int SecondaryOptionIndex = 1;
   private const int EcoTargetFps = 30;
   private const int StandardTargetFps = 60;
   private const int EcoFpsThreshold = 35;
   private const string PrimaryFontFamily = "Segoe UI";
   private const string DefaultDaemonUrl = "http://127.0.0.1:19773";

   private readonly Win11ThemePalette _palette;
   private readonly Font _headerFont = new(PrimaryFontFamily, HeaderFontSize, FontStyle.Bold);
   private readonly Font _sectionFont = new(PrimaryFontFamily, SectionFontSize, FontStyle.Bold);
   private readonly Font _bodyFont = new(PrimaryFontFamily, BodyFontSize, FontStyle.Regular);
   private readonly Font _subtitleFont = new(PrimaryFontFamily, SubtitleFontSize, FontStyle.Regular);

   private readonly ComboBox _themeCombo;
   private readonly ComboBox _hudDensityCombo;
   private readonly ComboBox _multiMonitorCombo;
   private readonly FluentToggleSwitch _calloutsToggle;
   private readonly FluentToggleSwitch _fpsCounterToggle;
   private readonly FluentToggleSwitch _redactedToggle;
   private readonly ComboBox _fpsCombo;
   private readonly TextBox _daemonUrlText;
   private readonly FluentToggleSwitch _demoModeToggle;

   /// <summary>
   /// Initializes the Windows 11 Settings dialog pre-populated with <paramref name="currentSettings"/>.
   /// </summary>
   /// <param name="currentSettings">Current persisted Vigilia settings.</param>
   /// <param name="forceDarkOverride">Optional explicit Dark/Light override used for visual verification.</param>
   public SettingsForm(VigiliaSettings currentSettings, bool? forceDarkOverride = null)
   {
      _palette = Win11ThemePalette.Resolve(forceDarkOverride);
      ConfigureFormChrome();

      AddHeader();

      int cursorY = 86;
      AddSectionHeading("Appearance", cursorY);
      cursorY += SectionLabelHeight + 4;
      (_themeCombo, _hudDensityCombo, _multiMonitorCombo) = BuildAppearanceCard(currentSettings, cursorY);
      cursorY += (RowHeight * 3) + SectionGap;

      AddSectionHeading("Overlay & Privacy", cursorY);
      cursorY += SectionLabelHeight + 4;
      (_calloutsToggle, _fpsCounterToggle, _redactedToggle) = BuildOverlayCard(currentSettings, cursorY);
      cursorY += (RowHeight * 3) + SectionGap;

      AddSectionHeading("Telemetry & Performance", cursorY);
      cursorY += SectionLabelHeight + 4;
      (_fpsCombo, _daemonUrlText, _demoModeToggle) = BuildTelemetryCard(currentSettings, cursorY);

      AddFooterButtons();
   }

   /// <summary>
   /// Constructs an updated <see cref="VigiliaSettings"/> record from the dialog's current control values.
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
         ShowBuildingCallouts = _calloutsToggle.Checked,
         ShowFpsCounter = _fpsCounterToggle.Checked,
         RedactedMode = _redactedToggle.Checked,
         MultiMonitorMode = _multiMonitorCombo.SelectedIndex == SecondaryOptionIndex ? "mirror" : "role_aware",
         DaemonUrl = daemonUrl,
         TargetFps = _fpsCombo.SelectedIndex == SecondaryOptionIndex ? EcoTargetFps : StandardTargetFps,
         DemoMode = _demoModeToggle.Checked,
      };
   }

   /// <inheritdoc />
   protected override void OnHandleCreated(EventArgs e)
   {
      base.OnHandleCreated(e);
      NativeWin32.ApplyWindows11Chrome(Handle, _palette.IsDark, _palette.WindowBack);
   }

   /// <inheritdoc />
   protected override void Dispose(bool disposing)
   {
      if(disposing)
      {
         _headerFont.Dispose();
         _sectionFont.Dispose();
         _bodyFont.Dispose();
         _subtitleFont.Dispose();
      }

      base.Dispose(disposing);
   }

   /// <summary>
   /// Configures dialog dimensions, DPI scaling, icon, and Fluent surface colors.
   /// </summary>
   private void ConfigureFormChrome()
   {
      Text = "Vigilia Settings";
      FormBorderStyle = FormBorderStyle.FixedDialog;
      MaximizeBox = false;
      MinimizeBox = false;
      StartPosition = FormStartPosition.CenterScreen;
      AutoScaleMode = AutoScaleMode.Dpi;
      ClientSize = new Size(FormWidth, FormHeight);
      BackColor = _palette.WindowBack;
      ForeColor = _palette.PrimaryText;
      Font = _bodyFont;
      Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
   }

   /// <summary>
   /// Adds the clean Windows 11 Settings title and version subtitle header.
   /// </summary>
   private void AddHeader()
   {
      Controls.Add(new Label
      {
         Text = "Vigilia Settings",
         Location = new Point(OuterMargin, HeaderTitleY),
         Size = new Size(CardWidth, 34),
         Font = _headerFont,
         ForeColor = _palette.PrimaryText,
         BackColor = Color.Transparent,
         UseMnemonic = false,
      });

      Controls.Add(new Label
      {
         Text = $"Customize visual theme, telemetry HUD, and local daemon · v{AboutDialog.ResolveRunningVersion()}",
         Location = new Point(OuterMargin, HeaderSubtitleY),
         Size = new Size(CardWidth, 22),
         Font = _subtitleFont,
         ForeColor = _palette.SecondaryText,
         BackColor = Color.Transparent,
         UseMnemonic = false,
      });
   }

   /// <summary>
   /// Adds a section heading label above a grouped Fluent Settings card.
   /// </summary>
   private void AddSectionHeading(string title, int y)
   {
      Controls.Add(new Label
      {
         Text = title,
         Location = new Point(OuterMargin + 2, y),
         Size = new Size(CardWidth, SectionLabelHeight),
         Font = _sectionFont,
         ForeColor = _palette.PrimaryText,
         BackColor = Color.Transparent,
         UseMnemonic = false,
      });
   }

   /// <summary>
   /// Builds the Appearance card with Theme (+ live color swatches), HUD Density, and Multi-Monitor selectors.
   /// </summary>
   private (ComboBox Theme, ComboBox Hud, ComboBox Multi) BuildAppearanceCard(VigiliaSettings settings, int topY)
   {
      FluentCardPanel card = CreateCard(topY, rows: 3);

      // Row 0: Color Theme + live swatch preview
      AddRowText(card, 0, "Color theme", "Skyline palette and accent lighting", reserveWidth: ComboWidth + SwatchGap + SwatchWidth);
      var resolved = CyberdeckPalette.Resolve(settings.PaletteId);
      var swatch = new PaletteSwatchPreview(_palette, resolved)
      {
         Location = new Point(CardWidth - CardPaddingX - ComboWidth - SwatchGap - SwatchWidth, 18),
      };
      ComboBox themeCombo = CreateFluentCombo(CardWidth - CardPaddingX - ComboWidth, 12, ComboWidth);
      foreach(CyberdeckPalette p in CyberdeckPalette.All)
      {
         themeCombo.Items.Add(new PaletteItem(p.Id, p.Name));
      }

      SelectPaletteItem(themeCombo, resolved.Id);
      themeCombo.SelectedIndexChanged += (_, _) =>
      {
         if(themeCombo.SelectedItem is PaletteItem item)
         {
            swatch.SetPalette(CyberdeckPalette.Resolve(item.Id));
         }
      };
      card.Controls.Add(swatch);
      card.Controls.Add(themeCombo);

      // Row 1: HUD Density
      AddRowText(card, 1, "HUD density", "Telemetry overlay detail over the 3D skyline");
      ComboBox hudCombo = CreateFluentCombo(CardWidth - CardPaddingX - ComboWidth, RowHeight + 12, ComboWidth);
      hudCombo.Items.Add(new HudDensityItem(HudDensityPreset.MissionControl, "Mission Control (Full)"));
      hudCombo.Items.Add(new HudDensityItem(HudDensityPreset.Compact, "Compact (Slim)"));
      hudCombo.Items.Add(new HudDensityItem(HudDensityPreset.Cinematic, "Cinematic (Callouts Only)"));
      hudCombo.Items.Add(new HudDensityItem(HudDensityPreset.Pure3D, "Pure 3D (No HUD)"));
      SelectHudDensityItem(hudCombo, settings.ResolvedHudDensity);
      card.Controls.Add(hudCombo);

      // Row 2: Multi-Monitor Layout
      AddRowText(card, 2, "Multi-monitor layout", "Span one panoramic scene or repeat per screen");
      ComboBox multiCombo = CreateFluentCombo(CardWidth - CardPaddingX - ComboWidth, (RowHeight * 2) + 12, ComboWidth);
      multiCombo.Items.Add("Unified Panoramic Span");
      multiCombo.Items.Add("Mirror Per Monitor");
      multiCombo.SelectedIndex = settings.IsMirrorMode ? SecondaryOptionIndex : DefaultOptionIndex;
      card.Controls.Add(multiCombo);

      Controls.Add(card);
      return (themeCombo, hudCombo, multiCombo);
   }

   /// <summary>
   /// Builds the Overlay &amp; Privacy card with Windows 11 pill toggle switches.
   /// </summary>
   private (FluentToggleSwitch Callouts, FluentToggleSwitch Fps, FluentToggleSwitch Redacted) BuildOverlayCard(VigiliaSettings settings, int topY)
   {
      FluentCardPanel card = CreateCard(topY, rows: 3);

      FluentToggleSwitch callouts = AddToggleRow(card, 0, "Building callouts", "Show floating 3D labels above host towers", settings.ShowBuildingCallouts);
      FluentToggleSwitch fps = AddToggleRow(card, 1, "FPS & HDR counter", "Show live frame rate and HDR status in top-right", settings.ShowFpsCounter);
      FluentToggleSwitch redacted = AddToggleRow(card, 2, "Public / redacted mode", "Mask hostnames, Tailscale IPs, branches, and ops", settings.RedactedMode);

      Controls.Add(card);
      return (callouts, fps, redacted);
   }

   /// <summary>
   /// Builds the Telemetry &amp; Performance card with Frame Rate, Daemon Endpoint, and Demo Mode toggle.
   /// </summary>
   private (ComboBox Fps, TextBox DaemonUrl, FluentToggleSwitch Demo) BuildTelemetryCard(VigiliaSettings settings, int topY)
   {
      FluentCardPanel card = CreateCard(topY, rows: 3);

      AddRowText(card, 0, "Frame rate", "Match display refresh rate or cap at 30 FPS eco");
      ComboBox fpsCombo = CreateFluentCombo(CardWidth - CardPaddingX - ComboWidth, 12, ComboWidth);
      fpsCombo.Items.Add("Native Refresh (VSync)");
      fpsCombo.Items.Add("30 FPS Eco");
      fpsCombo.SelectedIndex = settings.NormalizedFps <= EcoFpsThreshold ? SecondaryOptionIndex : DefaultOptionIndex;
      card.Controls.Add(fpsCombo);

      AddRowText(card, 1, "Daemon endpoint", "Local vigilia-daemon SSE address");
      var urlBox = new TextBox
      {
         Location = new Point(CardWidth - CardPaddingX - ComboWidth, RowHeight + 13),
         Size = new Size(ComboWidth, ComboHeight),
         BackColor = _palette.ControlBack,
         ForeColor = _palette.PrimaryText,
         BorderStyle = BorderStyle.FixedSingle,
         Font = _bodyFont,
         Text = settings.DaemonUrl,
      };
      card.Controls.Add(urlBox);

      FluentToggleSwitch demo = AddToggleRow(card, 2, "Demo mode preview", "Use built-in synthetic fleet telemetry", settings.DemoMode);

      Controls.Add(card);
      return (fpsCombo, urlBox, demo);
   }

   /// <summary>
   /// Adds the footer hairline and About Vigilia, Save, and Cancel buttons.
   /// </summary>
   private void AddFooterButtons()
   {
      Controls.Add(new Panel
      {
         Location = new Point(0, FormHeight - FooterHeight),
         Size = new Size(FormWidth, 1),
         BackColor = _palette.Divider,
      });

      int buttonY = FormHeight - FooterHeight + ((FooterHeight - ButtonHeight) / 2);
      int cancelX = FormWidth - OuterMargin - ButtonWidth;
      int saveX = cancelX - ButtonGap - ButtonWidth;

      var aboutButton = new FluentButton(_palette, isPrimary: false)
      {
         Text = "About Vigilia…",
         Location = new Point(OuterMargin, buttonY),
         Size = new Size(AboutButtonWidth, ButtonHeight),
         Font = _bodyFont,
      };
      aboutButton.Click += (_, _) =>
      {
         using var about = new AboutDialog(_palette);
         about.ShowDialog(this);
      };
      Controls.Add(aboutButton);

      var saveButton = new FluentButton(_palette, isPrimary: true)
      {
         Text = "Save",
         DialogResult = DialogResult.OK,
         Location = new Point(saveX, buttonY),
         Size = new Size(ButtonWidth, ButtonHeight),
         Font = _bodyFont,
      };
      Controls.Add(saveButton);

      var cancelButton = new FluentButton(_palette, isPrimary: false)
      {
         Text = "Cancel",
         DialogResult = DialogResult.Cancel,
         Location = new Point(cancelX, buttonY),
         Size = new Size(ButtonWidth, ButtonHeight),
         Font = _bodyFont,
      };
      Controls.Add(cancelButton);

      AcceptButton = saveButton;
      CancelButton = cancelButton;
   }

   /// <summary>
   /// Creates a rounded Fluent Settings card with <paramref name="rows"/> evenly spaced rows and internal hairlines.
   /// </summary>
   private FluentCardPanel CreateCard(int topY, int rows)
   {
      var card = new FluentCardPanel(_palette)
      {
         Location = new Point(OuterMargin, topY),
         Size = new Size(CardWidth, rows * RowHeight),
      };
      for(int r = 1; r < rows; r++)
      {
         card.AddRowDivider(r * RowHeight);
      }

      return card;
   }

   /// <summary>
   /// Adds primary title and muted subtitle labels to a specific row inside a Fluent card.
   /// </summary>
   private void AddRowText(FluentCardPanel card, int rowIndex, string title, string subtitle, int reserveWidth = ComboWidth)
   {
      int baseY = rowIndex * RowHeight;
      int textWidth = CardWidth - reserveWidth - (CardPaddingX * 3);
      card.Controls.Add(new Label
      {
         Text = title,
         Location = new Point(CardPaddingX, baseY + 8),
         Size = new Size(textWidth, 20),
         Font = _bodyFont,
         ForeColor = _palette.PrimaryText,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      });
      card.Controls.Add(new Label
      {
         Text = subtitle,
         Location = new Point(CardPaddingX, baseY + 29),
         Size = new Size(textWidth, 18),
         Font = _subtitleFont,
         ForeColor = _palette.SecondaryText,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      });
   }

   /// <summary>
   /// Adds a settings row paired with a right-aligned Windows 11 pill toggle switch.
   /// </summary>
   private FluentToggleSwitch AddToggleRow(FluentCardPanel card, int rowIndex, string title, string subtitle, bool isChecked)
   {
      AddRowText(card, rowIndex, title, subtitle, reserveWidth: ToggleWidth);
      var toggle = new FluentToggleSwitch(_palette, isChecked)
      {
         Location = new Point(CardWidth - CardPaddingX - ToggleWidth, (rowIndex * RowHeight) + 15),
         Font = _subtitleFont,
      };
      card.Controls.Add(toggle);
      return toggle;
   }

   /// <summary>
   /// Creates a theme-styled drop-down selector aligned cleanly inside a Fluent Settings card.
   /// </summary>
   private ComboBox CreateFluentCombo(int x, int y, int width)
   {
      var combo = new ComboBox
      {
         Location = new Point(x, y),
         Size = new Size(width, ComboHeight),
         DropDownStyle = ComboBoxStyle.DropDownList,
         DrawMode = DrawMode.OwnerDrawFixed,
         ItemHeight = 22,
         FlatStyle = FlatStyle.Flat,
         BackColor = _palette.ControlBack,
         ForeColor = _palette.PrimaryText,
         Font = _bodyFont,
      };
      combo.DrawItem += OnDrawComboItem;
      return combo;
   }

   /// <summary>
   /// Renders each combo box item using the active Windows 11 Light or Dark Fluent surface colors.
   /// </summary>
   private void OnDrawComboItem(object? sender, DrawItemEventArgs e)
   {
      if(sender is not ComboBox combo || e.Index < 0)
      {
         return;
      }

      bool selected = (e.State & DrawItemState.Selected) != DrawItemState.None && (e.State & DrawItemState.ComboBoxEdit) == DrawItemState.None;
      Color back = selected ? _palette.Accent : _palette.ControlBack;
      Color fore = selected ? _palette.AccentText : _palette.PrimaryText;
      using var bgBrush = new SolidBrush(back);
      e.Graphics.FillRectangle(bgBrush, e.Bounds);

      string label = combo.Items[e.Index]?.ToString() ?? string.Empty;
      Rectangle textRect = new(e.Bounds.X + 6, e.Bounds.Y, Math.Max(1, e.Bounds.Width - 10), e.Bounds.Height);
      TextRenderer.DrawText(e.Graphics, label, _bodyFont, textRect, fore, TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.NoPrefix);
   }

   /// <summary>
   /// Selects the palette combo item matching <paramref name="paletteId"/>.
   /// </summary>
   private static void SelectPaletteItem(ComboBox combo, string paletteId)
   {
      for(int i = 0; i < combo.Items.Count; i++)
      {
         if(combo.Items[i] is PaletteItem item && string.Equals(item.Id, paletteId, StringComparison.OrdinalIgnoreCase))
         {
            combo.SelectedIndex = i;
            return;
         }
      }

      if(combo.Items.Count > 0)
      {
         combo.SelectedIndex = DefaultOptionIndex;
      }
   }

   /// <summary>
   /// Selects the HUD density combo item matching <paramref name="preset"/>.
   /// </summary>
   private static void SelectHudDensityItem(ComboBox combo, HudDensityPreset preset)
   {
      for(int i = 0; i < combo.Items.Count; i++)
      {
         if(combo.Items[i] is HudDensityItem item && item.Preset == preset)
         {
            combo.SelectedIndex = i;
            return;
         }
      }

      if(combo.Items.Count > 0)
      {
         combo.SelectedIndex = DefaultOptionIndex;
      }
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
