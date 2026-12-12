using System.Diagnostics;
using System.Reflection;
using Vigilia.Core;

namespace Vigilia.Windows;

/// <summary>
/// Native Windows 11 Fluent About dialog showing Vigilia's running version, author &amp; KofTwentyTwo attribution,
/// live update checking against Gitea Releases, and open-source software credits.
/// </summary>
internal sealed class AboutDialog : Form
{
   private const int DialogWidth = 580;
   private const int DialogHeight = 620;
   private const int OuterMargin = 20;
   private const int CardWidth = DialogWidth - (OuterMargin * 2);
   private const int IconSize = 44;
   private const int HeaderCardHeight = 112;
   private const int UpdateCardHeight = 84;
   private const int CreditsCardHeight = 252;
   private const int FooterHeight = 60;
   private const int ButtonHeight = 32;
   private const int CloseButtonWidth = 96;
   private const int CheckButtonWidth = 144;
   private const float TitleFontSize = 15.5f;
   private const float SectionFontSize = 9.5f;
   private const float BodyFontSize = 9.0f;
   private const float SmallFontSize = 8.25f;
   private const string PrimaryFontFamily = "Segoe UI";
   private const string RepoUrl = "https://git.kof22.com/KofTwentyTwo/Vigilia";

   private static readonly (string Name, string Role, string License)[] s_openSourceCredits =
   [
      ("Vortice.Windows", "Direct3D 11, Direct2D, DXGI & D3DCompiler bindings", "MIT"),
      (".NET 10 & Windows Forms", "Cross-platform runtime & native Windows UI", "MIT"),
      ("Tokio & Axum", "Async Rust runtime & local telemetry HTTP/SSE server", "MIT"),
      ("Reqwest & Serde", "Bounded Tailscale peer HTTP client & JSON schema", "MIT/Apache-2.0"),
      ("sysinfo & rusqlite", "Unprivileged hardware metrics & read-only T3 reader", "MIT"),
      ("Clap, Tracing, Chrono, Regex, TOML, dirs", "Rust daemon CLI, structured logging & config", "MIT/Apache-2.0"),
      ("JetBrains Mono", "Bundled monospace HUD telemetry typeface", "SIL OFL 1.1"),
      ("Inno Setup 6 & XcodeGen", "Native Windows Setup wizard & macOS project tooling", "Inno / MIT"),
      ("xUnit & Swift Testing", "Automated cross-platform regression test suites", "Apache-2.0"),
   ];

   private readonly Win11ThemePalette _palette;
   private readonly string _runningVersion;
   private readonly Font _titleFont = new(PrimaryFontFamily, TitleFontSize, FontStyle.Bold);
   private readonly Font _sectionFont = new(PrimaryFontFamily, SectionFontSize, FontStyle.Bold);
   private readonly Font _bodyFont = new(PrimaryFontFamily, BodyFontSize, FontStyle.Regular);
   private readonly Font _smallFont = new(PrimaryFontFamily, SmallFontSize, FontStyle.Regular);

   private readonly FluentButton _checkUpdatesButton;
   private readonly Label _updateStatusLabel;
   private readonly LinkLabel _releaseLink;
   private string _latestReleaseUrl = UpdateChecker.ReleasesPageUrl;

   /// <summary>
   /// Initializes the Windows 11 About Vigilia dialog.
   /// </summary>
   /// <param name="palette">Active Windows 11 Fluent palette.</param>
   public AboutDialog(Win11ThemePalette palette)
   {
      _palette = palette;
      _runningVersion = ResolveRunningVersion();
      ConfigureChrome();

      int cursorY = 18;
      BuildIdentityCard(cursorY);
      cursorY += HeaderCardHeight + 14;

      AddSectionLabel("Updates", cursorY);
      cursorY += 24;
      (_checkUpdatesButton, _updateStatusLabel, _releaseLink) = BuildUpdateCard(cursorY);
      cursorY += UpdateCardHeight + 14;

      AddSectionLabel("Open-Source Libraries & Tools", cursorY);
      cursorY += 24;
      BuildCreditsCard(cursorY);

      BuildFooter();
   }

   /// <summary>
   /// Resolves the normalized semantic version embedded in the running Vigilia assembly.
   /// </summary>
   public static string ResolveRunningVersion()
   {
      Assembly assembly = typeof(AboutDialog).Assembly;
      string? infoVer = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion;
      if(!string.IsNullOrWhiteSpace(infoVer))
      {
         return UpdateChecker.NormalizeVersionString(infoVer);
      }

      Version? v = assembly.GetName().Version;
      return v is not null ? $"{v.Major}.{v.Minor}.{v.Build}" : "0.0.0";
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
         _titleFont.Dispose();
         _sectionFont.Dispose();
         _bodyFont.Dispose();
         _smallFont.Dispose();
      }

      base.Dispose(disposing);
   }

   /// <summary>
   /// Configures dialog sizing, icon, and Fluent surface colors.
   /// </summary>
   private void ConfigureChrome()
   {
      Text = "About Vigilia";
      FormBorderStyle = FormBorderStyle.FixedDialog;
      MaximizeBox = false;
      MinimizeBox = false;
      StartPosition = FormStartPosition.CenterParent;
      AutoScaleMode = AutoScaleMode.Dpi;
      ClientSize = new Size(DialogWidth, DialogHeight);
      BackColor = _palette.WindowBack;
      ForeColor = _palette.PrimaryText;
      Font = _bodyFont;
      Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
   }

   /// <summary>
   /// Builds the top identity card with Vigilia emblem, running version, and James Maes / KofTwentyTwo attribution.
   /// </summary>
   private void BuildIdentityCard(int topY)
   {
      var card = new FluentCardPanel(_palette)
      {
         Location = new Point(OuterMargin, topY),
         Size = new Size(CardWidth, HeaderCardHeight),
      };

      var appIcon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
      if(appIcon is not null)
      {
         var iconBox = new PictureBox
         {
            Location = new Point(16, 18),
            Size = new Size(IconSize, IconSize),
            SizeMode = PictureBoxSizeMode.Zoom,
            BackColor = _palette.CardBack,
            Image = appIcon.ToBitmap(),
         };
         card.Controls.Add(iconBox);
      }

      card.Controls.Add(new Label
      {
         Text = $"Vigilia  v{_runningVersion}",
         Location = new Point(74, 12),
         Size = new Size(CardWidth - 90, 34),
         Font = _titleFont,
         ForeColor = _palette.PrimaryText,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      });

      card.Controls.Add(new Label
      {
         Text = "Created by James Maes · KofTwentyTwo  (MIT License)",
         Location = new Point(74, 48),
         Size = new Size(CardWidth - 90, 20),
         Font = _bodyFont,
         ForeColor = _palette.SecondaryText,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      });

      var repoLink = new LinkLabel
      {
         Text = "git.kof22.com/KofTwentyTwo/Vigilia",
         Location = new Point(74, 72),
         AutoSize = true,
         Font = _smallFont,
         BackColor = _palette.CardBack,
         LinkColor = _palette.Accent,
         ActiveLinkColor = _palette.AccentHover,
         VisitedLinkColor = _palette.Accent,
         LinkBehavior = LinkBehavior.HoverUnderline,
      };
      repoLink.LinkClicked += (_, _) => OpenExternalUrl(RepoUrl);
      card.Controls.Add(repoLink);

      Controls.Add(card);
   }

   /// <summary>
   /// Builds the Updates card containing the running version status, Check for Updates button, and release download link.
   /// </summary>
   private (FluentButton Button, Label Status, LinkLabel Link) BuildUpdateCard(int topY)
   {
      var card = new FluentCardPanel(_palette)
      {
         Location = new Point(OuterMargin, topY),
         Size = new Size(CardWidth, UpdateCardHeight),
      };

      var statusLabel = new Label
      {
         Text = $"Installed: v{_runningVersion} (Direct3D 11 + Rust daemon)",
         Location = new Point(16, 16),
         Size = new Size(CardWidth - CheckButtonWidth - 36, 22),
         Font = _bodyFont,
         ForeColor = _palette.PrimaryText,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      };
      card.Controls.Add(statusLabel);

      var releaseLink = new LinkLabel
      {
         Text = "Open Gitea Releases",
         Location = new Point(16, 44),
         AutoSize = true,
         Font = _smallFont,
         BackColor = _palette.CardBack,
         LinkColor = _palette.Accent,
         ActiveLinkColor = _palette.AccentHover,
         VisitedLinkColor = _palette.Accent,
         LinkBehavior = LinkBehavior.HoverUnderline,
      };
      releaseLink.LinkClicked += (_, _) => OpenExternalUrl(_latestReleaseUrl);
      card.Controls.Add(releaseLink);

      var checkButton = new FluentButton(_palette, isPrimary: true)
      {
         Text = "Check for updates",
         Location = new Point(CardWidth - CheckButtonWidth - 16, (UpdateCardHeight - ButtonHeight) / 2),
         Size = new Size(CheckButtonWidth, ButtonHeight),
         Font = _bodyFont,
      };
      checkButton.Click += async (_, _) => await RunUpdateCheckAsync().ConfigureAwait(true);
      card.Controls.Add(checkButton);

      Controls.Add(card);
      return (checkButton, statusLabel, releaseLink);
   }

   /// <summary>
   /// Builds the scrollable Open-Source Credits card listing all third-party libraries, tools, and fonts.
   /// </summary>
   private void BuildCreditsCard(int topY)
   {
      var card = new FluentCardPanel(_palette)
      {
         Location = new Point(OuterMargin, topY),
         Size = new Size(CardWidth, CreditsCardHeight),
      };

      var scrollPanel = new Panel
      {
         Location = new Point(8, 8),
         Size = new Size(CardWidth - 16, CreditsCardHeight - 16),
         AutoScroll = true,
         BackColor = _palette.CardBack,
      };
      scrollPanel.HorizontalScroll.Enabled = false;
      scrollPanel.HorizontalScroll.Visible = false;
      scrollPanel.HorizontalScroll.Maximum = 0;

      int rowY = 4;
      const int RowHeight = 42;
      int rowWidth = scrollPanel.Width - SystemInformation.VerticalScrollBarWidth - 20;

      for(int i = 0; i < s_openSourceCredits.Length; i++)
      {
         (string name, string role, string license) = s_openSourceCredits[i];
         AddCreditRow(scrollPanel, rowY, rowWidth, name, role, license, includeDivider: i < s_openSourceCredits.Length - 1);
         rowY += RowHeight;
      }

      card.Controls.Add(scrollPanel);
      Controls.Add(card);
   }

   /// <summary>
   /// Appends a single credit entry (library name, license badge, description, and optional divider) to the scroll panel.
   /// </summary>
   private void AddCreditRow(Panel scrollPanel, int rowY, int rowWidth, string name, string role, string license, bool includeDivider)
   {
      const int LicenseColumnWidth = 128;
      scrollPanel.Controls.Add(new Label
      {
         Text = name,
         Location = new Point(8, rowY + 2),
         Size = new Size(rowWidth - LicenseColumnWidth - 8, 19),
         Font = _sectionFont,
         ForeColor = _palette.PrimaryText,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      });
      scrollPanel.Controls.Add(new Label
      {
         Text = license,
         Location = new Point(rowWidth - LicenseColumnWidth, rowY + 3),
         Size = new Size(LicenseColumnWidth, 18),
         TextAlign = ContentAlignment.TopRight,
         Font = _smallFont,
         ForeColor = _palette.Accent,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      });
      scrollPanel.Controls.Add(new Label
      {
         Text = role,
         Location = new Point(8, rowY + 21),
         Size = new Size(rowWidth, 17),
         Font = _smallFont,
         ForeColor = _palette.SecondaryText,
         BackColor = _palette.CardBack,
         UseMnemonic = false,
      });

      if(includeDivider)
      {
         scrollPanel.Controls.Add(new Panel
         {
            Location = new Point(8, rowY + 40),
            Size = new Size(rowWidth, 1),
            BackColor = _palette.Divider,
         });
      }
   }

   /// <summary>
   /// Builds the dialog footer bar with a Close button.
   /// </summary>
   private void BuildFooter()
   {
      Controls.Add(new Panel
      {
         Location = new Point(0, DialogHeight - FooterHeight),
         Size = new Size(DialogWidth, 1),
         BackColor = _palette.Divider,
      });

      var closeButton = new FluentButton(_palette, isPrimary: false)
      {
         Text = "Close",
         DialogResult = DialogResult.OK,
         Location = new Point(DialogWidth - OuterMargin - CloseButtonWidth, DialogHeight - FooterHeight + ((FooterHeight - ButtonHeight) / 2)),
         Size = new Size(CloseButtonWidth, ButtonHeight),
         Font = _bodyFont,
      };
      Controls.Add(closeButton);
      AcceptButton = closeButton;
      CancelButton = closeButton;
   }

   /// <summary>
   /// Adds a section heading label above a card.
   /// </summary>
   private void AddSectionLabel(string text, int y)
   {
      Controls.Add(new Label
      {
         Text = text,
         Location = new Point(OuterMargin + 2, y),
         Size = new Size(CardWidth, 20),
         Font = _sectionFont,
         ForeColor = _palette.PrimaryText,
         BackColor = Color.Transparent,
         UseMnemonic = false,
      });
   }

   /// <summary>
   /// Queries Gitea Releases asynchronously and updates the UI with the comparison result.
   /// </summary>
   private async Task RunUpdateCheckAsync()
   {
      _checkUpdatesButton.Enabled = false;
      _updateStatusLabel.Text = "Checking git.kof22.com for updates…";

      UpdateCheckResult result = await UpdateChecker.CheckForUpdatesAsync(_runningVersion).ConfigureAwait(true);
      if(IsDisposed)
      {
         return;
      }

      _updateStatusLabel.Text = result.StatusMessage;
      _latestReleaseUrl = result.ReleaseUrl ?? UpdateChecker.ReleasesPageUrl;
      _releaseLink.Text = result.UpdateAvailable && !string.IsNullOrWhiteSpace(result.LatestVersion)
         ? $"Download Vigilia v{result.LatestVersion} from Gitea Releases"
         : "Open Gitea Releases";
      _checkUpdatesButton.Enabled = true;
   }

   /// <summary>
   /// Launches a trusted HTTPS URL in the user's default web browser.
   /// </summary>
   private static void OpenExternalUrl(string url)
   {
      if(!Uri.TryCreate(url, UriKind.Absolute, out Uri? uri)
         || (!string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase)
             && !string.Equals(uri.Scheme, Uri.UriSchemeHttp, StringComparison.OrdinalIgnoreCase)))
      {
         return;
      }

      try
      {
         Process.Start(new ProcessStartInfo(uri.AbsoluteUri) { UseShellExecute = true });
      }
      catch
      {
         // Ignore shell-launch failures on headless environments.
      }
   }
}
