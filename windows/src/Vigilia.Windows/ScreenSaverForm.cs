using System.Diagnostics;
using Vigilia.Core;

namespace Vigilia.Windows;

/// <summary>
/// WinForms host window that drives the Direct3D 11 Metropolis renderer across fullscreen, preview, and windowed modes.
/// </summary>
internal sealed class ScreenSaverForm : Form
{
   private const double WakeGuardGraceSeconds = 0.5;
   private const int WakeGuardThresholdPixels = 8;
   private const int PreviewDefaultWidth = 152;
   private const int PreviewDefaultHeight = 112;
   private const int WindowedDefaultWidth = 1280;
   private const int WindowedDefaultHeight = 720;
   private const int WindowedMinWidth = 480;
   private const int WindowedMinHeight = 270;
   private const int EcoFpsThreshold = 35;
   private const int EcoFrameIntervalMs = 33;
   private const int StandardFrameIntervalMs = 16;
   private const int MinViewportDimension = 16;
   private const nint NoParentHwnd = 0;

   private static readonly Color s_backgroundColor = Color.FromArgb(3, 6, 12);

   private readonly SseTelemetryClient _telemetryClient;
   private readonly LaunchMode _launchMode;
   private readonly MonitorRole _role;
   private readonly nint _previewParentHwnd;
   private readonly string _fontFamilyName;
   private readonly Action _requestExit;
   private readonly WakeGuard _wakeGuard = new(graceSeconds: WakeGuardGraceSeconds, thresholdPixels: WakeGuardThresholdPixels);
   private readonly Stopwatch _clock;
   private readonly System.Windows.Forms.Timer _renderTimer;
   private readonly bool _useSpanViewport;

   private DisplaySpanViewport _displaySpan;
   private MetropolisD3D11Renderer? _renderer;
   private CyberdeckPalette _palette;
   private MetropolisCameraMode _cameraMode;
   private bool _redacted;
   private bool _forceBottleneckSpike;
   private bool _forceNightWatch;
   private bool _cursorHidden;

   /// <summary>
   /// Initializes a new screen saver host window bound to the telemetry client and display span configuration.
   /// </summary>
   public ScreenSaverForm(
      SseTelemetryClient telemetryClient,
      LaunchMode launchMode,
      MonitorRole role,
      Rectangle bounds,
      DisplaySpanViewport displaySpan,
      Stopwatch sharedClock,
      nint previewParentHwnd,
      CyberdeckPalette initialPalette,
      bool redacted,
      int targetFps,
      string fontFamilyName,
      Action requestExit,
      MetropolisCameraMode? initialCameraMode = null)
   {
      _telemetryClient = telemetryClient;
      _launchMode = launchMode;
      _role = role;
      _displaySpan = displaySpan;
      _useSpanViewport = launchMode == LaunchMode.Fullscreen && displaySpan.IsMultiMonitor;
      _clock = sharedClock;
      _previewParentHwnd = previewParentHwnd;
      _palette = initialPalette;
      _redacted = redacted;
      _fontFamilyName = fontFamilyName;
      _requestExit = requestExit;
      _cameraMode = initialCameraMode ?? (role == MonitorRole.Secondary ? MetropolisCameraMode.GrandAerial : MetropolisCameraMode.Flythrough);

      BackColor = s_backgroundColor;
      SetStyle(ControlStyles.Opaque | ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint, true);
      ConfigureWindowChrome(launchMode, bounds);

      int intervalMs = targetFps <= EcoFpsThreshold ? EcoFrameIntervalMs : StandardFrameIntervalMs;
      _renderTimer = new System.Windows.Forms.Timer { Interval = intervalMs };
      _renderTimer.Tick += OnRenderTick;
   }

   /// <summary>
   /// Attaches the window to the Windows Screen Saver preview host when running in preview mode.
   /// </summary>
   protected override void OnHandleCreated(EventArgs e)
   {
      base.OnHandleCreated(e);

      if(_launchMode == LaunchMode.Preview && _previewParentHwnd != NoParentHwnd)
      {
         AttachToPreviewParent();
      }
   }

   /// <summary>
   /// Hides the cursor in fullscreen mode, initializes the D3D11 renderer, and starts the frame timer.
   /// </summary>
   protected override void OnShown(EventArgs e)
   {
      base.OnShown(e);

      if(_launchMode == LaunchMode.Fullscreen && !_cursorHidden)
      {
         Cursor.Hide();
         _cursorHidden = true;
      }

      InitializeRenderer();
      _renderTimer.Start();
   }

   /// <summary>
   /// Updates the single-screen viewport span and resizes the Direct3D swap chain to match client bounds.
   /// </summary>
   protected override void OnResize(EventArgs e)
   {
      base.OnResize(e);
      if(ClientSize.Width > 0 && ClientSize.Height > 0)
      {
         if(!_useSpanViewport)
         {
            _displaySpan = DisplaySpanViewport.SingleScreen(ClientSize.Width, ClientSize.Height);
         }

         _renderer?.Resize(ClientSize.Width, ClientSize.Height);
      }
   }

   /// <summary>
   /// Suppresses GDI foreground painting because presentation is driven by the Direct3D 11 swap chain.
   /// </summary>
   protected override void OnPaint(PaintEventArgs e)
   {
      // Rendering is driven directly by the D3D11 swapchain present loop.
   }

   /// <summary>
   /// Suppresses GDI background erasing to prevent flicker over the Direct3D 11 surface.
   /// </summary>
   protected override void OnPaintBackground(PaintEventArgs e)
   {
      // Suppress GDI background erase to prevent flicker over D3D11 swapchain.
   }

   /// <summary>
   /// Requests screen saver exit when mouse motion exceeds the wake guard threshold in fullscreen mode.
   /// </summary>
   protected override void OnMouseMove(MouseEventArgs e)
   {
      base.OnMouseMove(e);
      if(_launchMode == LaunchMode.Fullscreen && _wakeGuard.ShouldWakeOnMouseMove(e.X, e.Y, _clock.Elapsed.TotalSeconds))
      {
         _requestExit();
      }
   }

   /// <summary>
   /// Requests screen saver exit on mouse button input after the fullscreen wake guard grace period.
   /// </summary>
   protected override void OnMouseDown(MouseEventArgs e)
   {
      base.OnMouseDown(e);
      if(_launchMode == LaunchMode.Fullscreen && _wakeGuard.ShouldWakeOnInput(_clock.Elapsed.TotalSeconds))
      {
         _requestExit();
      }
   }

   /// <summary>
   /// Exits on keyboard input in fullscreen mode or dispatches interactive developer hotkeys in windowed mode.
   /// </summary>
   protected override void OnKeyDown(KeyEventArgs e)
   {
      base.OnKeyDown(e);
      if(_launchMode == LaunchMode.Fullscreen)
      {
         if(_wakeGuard.ShouldWakeOnInput(_clock.Elapsed.TotalSeconds))
         {
            _requestExit();
         }

         return;
      }

      if(_launchMode == LaunchMode.Windowed)
      {
         HandleWindowedHotkey(e.KeyCode);
      }
   }

   /// <summary>
   /// Stops the render timer, restores the cursor if hidden, and disposes the Direct3D 11 renderer.
   /// </summary>
   protected override void OnFormClosed(FormClosedEventArgs e)
   {
      _renderTimer.Stop();
      _renderTimer.Dispose();

      if(_cursorHidden)
      {
         Cursor.Show();
         _cursorHidden = false;
      }

      _renderer?.Dispose();
      _renderer = null;

      base.OnFormClosed(e);
   }

   /// <summary>
   /// Applies border style, positioning, and initial dimensions appropriate for the active launch mode.
   /// </summary>
   private void ConfigureWindowChrome(LaunchMode launchMode, Rectangle bounds)
   {
      if(launchMode == LaunchMode.Fullscreen)
      {
         FormBorderStyle = FormBorderStyle.None;
         StartPosition = FormStartPosition.Manual;
         Bounds = bounds;
         TopMost = true;
         ShowInTaskbar = false;
      }
      else if(launchMode == LaunchMode.Preview)
      {
         FormBorderStyle = FormBorderStyle.None;
         StartPosition = FormStartPosition.Manual;
         ShowInTaskbar = false;
         Size = new Size(PreviewDefaultWidth, PreviewDefaultHeight);
      }
      else
      {
         Text = "Vigilia // Grand Mainframe Metropolis";
         FormBorderStyle = FormBorderStyle.Sizable;
         StartPosition = FormStartPosition.CenterScreen;
         ClientSize = new Size(WindowedDefaultWidth, WindowedDefaultHeight);
         MinimumSize = new Size(WindowedMinWidth, WindowedMinHeight);
      }
   }

   /// <summary>
   /// Reparents this form as a Win32 child window inside the Screen Saver Settings preview rectangle.
   /// </summary>
   private void AttachToPreviewParent()
   {
      NativeWin32.SetParent(Handle, _previewParentHwnd);
      nint currentStyle = NativeWin32.GetWindowLongPtr(Handle, NativeWin32.GwlStyle);
      NativeWin32.SetWindowLongPtr(Handle, NativeWin32.GwlStyle, currentStyle | NativeWin32.WsChild);

      if(NativeWin32.GetClientRect(_previewParentHwnd, out NativeWin32.NativeRect rect))
      {
         Location = new Point(0, 0);
         Size = new Size(rect.Width, rect.Height);
      }
   }

   /// <summary>
   /// Lazily constructs the Direct3D 11 renderer sized to the clamped client area.
   /// </summary>
   private void InitializeRenderer()
   {
      if(_renderer is not null)
      {
         return;
      }

      int w = Math.Max(MinViewportDimension, ClientSize.Width);
      int h = Math.Max(MinViewportDimension, ClientSize.Height);
      _renderer = new MetropolisD3D11Renderer(Handle, w, h, _fontFamilyName);
   }

   /// <summary>
   /// Reads the latest telemetry snapshot and submits one frame to the Direct3D 11 renderer.
   /// </summary>
   private void OnRenderTick(object? sender, EventArgs e)
   {
      if(_renderer is null || IsDisposed)
      {
         return;
      }

      (VigiliaSnapshot? snapshot, TelemetryConnectionState connState) = _telemetryClient.ReadCurrent();
      DisplaySpanViewport span = _useSpanViewport
         ? _displaySpan
         : DisplaySpanViewport.SingleScreen(Math.Max(MinViewportDimension, ClientSize.Width), Math.Max(MinViewportDimension, ClientSize.Height));
      _renderer.Render(
         (float)_clock.Elapsed.TotalSeconds,
         snapshot,
         connState,
         _palette,
         _cameraMode,
         _role,
         _redacted,
         _forceBottleneckSpike,
         _forceNightWatch,
         showDevHotkeys: _launchMode == LaunchMode.Windowed,
         isPreview: _launchMode == LaunchMode.Preview,
         displaySpan: span);
   }

   /// <summary>
   /// Handles interactive camera, palette, surge, night-watch, redaction, and exit hotkeys in windowed mode.
   /// </summary>
   private void HandleWindowedHotkey(Keys key)
   {
      switch(key)
      {
         case Keys.D1:
         case Keys.NumPad1:
            _cameraMode = MetropolisCameraMode.Flythrough;
            break;
         case Keys.D2:
         case Keys.NumPad2:
            _cameraMode = MetropolisCameraMode.GrandAerial;
            break;
         case Keys.D3:
         case Keys.NumPad3:
            _cameraMode = MetropolisCameraMode.CanyonDive;
            break;
         case Keys.T:
            _palette = _palette.Next();
            break;
         case Keys.S:
            _forceBottleneckSpike = !_forceBottleneckSpike;
            break;
         case Keys.N:
            _forceNightWatch = !_forceNightWatch;
            break;
         case Keys.R:
            _redacted = !_redacted;
            break;
         case Keys.Escape:
            _requestExit();
            break;
      }
   }
}
