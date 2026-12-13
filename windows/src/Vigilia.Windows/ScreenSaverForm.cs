using System.Diagnostics;
using Vigilia.Core;

namespace Vigilia.Windows;

/// <summary>
/// WinForms host window that drives the Direct3D 11 Metropolis renderer on a dedicated per-monitor background thread
/// so multi-monitor fullscreen arrays present in true parallel at native refresh rates without UI-thread VSync stalls.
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
   private const double EcoFrameBudgetMs = 1000.0 / 30.0;
   private const double MinSleepThresholdMs = 1.5;
   private const int MinViewportDimension = 16;
   private const int RenderThreadJoinTimeoutMs = 1500;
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
   private readonly bool _useSpanViewport;
   private readonly bool _ecoPacing;
   private readonly Lock _stateLock = new();

   private DisplaySpanViewport _displaySpan;
   private CyberdeckPalette _palette;
   private MetropolisCameraMode _cameraMode;
   private float _cameraSpeed;
   private HudDensityPreset _hudDensity;
   private bool _showBuildingCallouts;
   private bool _showFpsCounter;
   private bool _showInternetMoon;
   private bool _redacted;
   private bool _forceBottleneckSpike;
   private bool _forceNightWatch;
   private bool _isBorderlessFullscreen;
   private FormWindowState _savedWindowState = FormWindowState.Normal;
   private Rectangle _savedWindowBounds;
   private int _pendingWidth;
   private int _pendingHeight;
   private bool _cursorHidden;
   private volatile bool _stopRenderLoop;
   private Thread? _renderThread;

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
      MetropolisCameraMode? initialCameraMode = null,
      HudDensityPreset initialHudDensity = HudDensityPreset.MissionControl,
      bool showBuildingCallouts = true,
      bool showFpsCounter = false,
      float initialCameraSpeed = VigiliaSettings.DefaultCameraSpeed,
      bool showInternetMoon = true)
   {
      _telemetryClient = telemetryClient;
      _launchMode = launchMode;
      _role = role;
      _displaySpan = displaySpan;
      _useSpanViewport = launchMode == LaunchMode.Fullscreen && displaySpan.IsMultiMonitor;
      _clock = sharedClock;
      _previewParentHwnd = previewParentHwnd;
      _palette = initialPalette;
      _hudDensity = initialHudDensity;
      _showBuildingCallouts = showBuildingCallouts;
      _showFpsCounter = showFpsCounter;
      _showInternetMoon = showInternetMoon;
      _redacted = redacted;
      _ecoPacing = targetFps <= EcoFpsThreshold;
      _fontFamilyName = fontFamilyName;
      _requestExit = requestExit;
      _cameraMode = initialCameraMode ?? (role == MonitorRole.Secondary ? MetropolisCameraMode.GrandAerial : MetropolisCameraMode.Flythrough);
      _cameraSpeed = Math.Clamp(initialCameraSpeed, VigiliaSettings.MinCameraSpeed, VigiliaSettings.MaxCameraSpeed);

      BackColor = s_backgroundColor;
      SetStyle(ControlStyles.Opaque | ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint, true);
      ConfigureWindowChrome(launchMode, bounds);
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
      else if(_launchMode == LaunchMode.Windowed)
      {
         NativeWin32.ApplyWindows11Chrome(Handle, useDarkMode: true, s_backgroundColor);
      }
   }

   /// <summary>
   /// Hides the cursor in fullscreen mode and starts the dedicated background Direct3D 11 render thread.
   /// </summary>
   protected override void OnShown(EventArgs e)
   {
      base.OnShown(e);

      if(_launchMode == LaunchMode.Fullscreen && !_cursorHidden)
      {
         Cursor.Hide();
         _cursorHidden = true;
      }

      StartRenderThread();
   }

   /// <summary>
   /// Publishes updated client dimensions so the background render thread resizes its swap chain safely.
   /// </summary>
   protected override void OnResize(EventArgs e)
   {
      base.OnResize(e);
      if(ClientSize.Width > 0 && ClientSize.Height > 0)
      {
         lock(_stateLock)
         {
            _pendingWidth = Math.Max(MinViewportDimension, ClientSize.Width);
            _pendingHeight = Math.Max(MinViewportDimension, ClientSize.Height);
            if(!_useSpanViewport)
            {
               _displaySpan = DisplaySpanViewport.SingleScreen(_pendingWidth, _pendingHeight);
            }
         }
      }
   }

   /// <summary>
   /// Suppresses GDI foreground painting because presentation is driven by the Direct3D 11 swap chain.
   /// </summary>
   protected override void OnPaint(PaintEventArgs e)
   {
      // Rendering is driven directly by the background D3D11 swapchain present loop.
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
         HandleWindowedKeyEvent(e);
      }
   }

   /// <summary>
   /// Signals the background render thread to stop, joins it cleanly, and restores the cursor if hidden.
   /// </summary>
   protected override void OnFormClosed(FormClosedEventArgs e)
   {
      _stopRenderLoop = true;
      if(_renderThread is not null && _renderThread.IsAlive)
      {
         _renderThread.Join(RenderThreadJoinTimeoutMs);
      }

      _renderThread = null;

      if(_cursorHidden)
      {
         Cursor.Show();
         _cursorHidden = false;
      }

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
         FormBorderStyle = FormBorderStyle.Sizable;
         StartPosition = FormStartPosition.CenterScreen;
         ClientSize = new Size(WindowedDefaultWidth, WindowedDefaultHeight);
         MinimumSize = new Size(WindowedMinWidth, WindowedMinHeight);
         RefreshWindowTitle();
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
   /// Launches the dedicated background Direct3D 11 render thread bound to this form's native window handle.
   /// </summary>
   private void StartRenderThread()
   {
      if(_renderThread is not null)
      {
         return;
      }

      nint hwnd = Handle;
      int initialW = Math.Max(MinViewportDimension, ClientSize.Width);
      int initialH = Math.Max(MinViewportDimension, ClientSize.Height);
      lock(_stateLock)
      {
         _pendingWidth = initialW;
         _pendingHeight = initialH;
      }

      _stopRenderLoop = false;
      _renderThread = new Thread(() => RunRenderLoop(hwnd, initialW, initialH))
      {
         IsBackground = true,
         Priority = ThreadPriority.AboveNormal,
         Name = $"VigiliaRender-{hwnd}",
      };
      _renderThread.Start();
   }

   /// <summary>
   /// Owns the <see cref="MetropolisD3D11Renderer"/> lifecycle on the background thread and presents frames at native VSync or Eco 30 FPS.
   /// </summary>
   private void RunRenderLoop(nint hwnd, int initialWidth, int initialHeight)
   {
      using var renderer = new MetropolisD3D11Renderer(hwnd, initialWidth, initialHeight, _fontFamilyName);
      int currentWidth = initialWidth;
      int currentHeight = initialHeight;

      while(!_stopRenderLoop)
      {
         long frameStartTicks = Stopwatch.GetTimestamp();
         (RenderStateSnapshot state, int targetW, int targetH) = ReadRenderState();
         if(targetW != currentWidth || targetH != currentHeight)
         {
            renderer.Resize(targetW, targetH);
            currentWidth = targetW;
            currentHeight = targetH;
         }

         (VigiliaSnapshot? snapshot, TelemetryConnectionState connState) = _telemetryClient.ReadCurrent();
         renderer.Render(
            (float)_clock.Elapsed.TotalSeconds,
            snapshot,
            connState,
            state.Palette,
            state.CameraMode,
            _role,
            state.Redacted,
            state.ForceBottleneckSpike,
            state.ForceNightWatch,
            showDevHotkeys: _launchMode == LaunchMode.Windowed,
            isPreview: _launchMode == LaunchMode.Preview,
            displaySpan: state.DisplaySpan,
            hudDensity: state.HudDensity,
            showBuildingCallouts: state.ShowBuildingCallouts,
            showFpsCounter: state.ShowFpsCounter,
            cameraSpeed: state.CameraSpeed,
            showInternetMoon: state.ShowInternetMoon);

         if(_ecoPacing && !_stopRenderLoop)
         {
            double elapsedMs = (Stopwatch.GetTimestamp() - frameStartTicks) * 1000.0 / Stopwatch.Frequency;
            double remainingMs = EcoFrameBudgetMs - elapsedMs;
            if(remainingMs >= MinSleepThresholdMs)
            {
               Thread.Sleep((int)remainingMs);
            }
         }
      }
   }

   /// <summary>
   /// Copies the latest UI-configured rendering state and pending client dimensions under a lightweight lock.
   /// </summary>
   private (RenderStateSnapshot State, int Width, int Height) ReadRenderState()
   {
      lock(_stateLock)
      {
         var state = new RenderStateSnapshot(
            _palette,
            _cameraMode,
            _cameraSpeed,
            _hudDensity,
            _showBuildingCallouts,
            _showFpsCounter,
            _showInternetMoon,
            _redacted,
            _forceBottleneckSpike,
            _forceNightWatch,
            _displaySpan);
         return (state, _pendingWidth, _pendingHeight);
      }
   }

   /// <summary>
   /// Handles interactive camera, palette, HUD density, settings, fullscreen, surge, night-watch, redaction, and exit hotkeys in desktop monitor mode.
   /// </summary>
   private void HandleWindowedKeyEvent(KeyEventArgs e)
   {
      if(e.Control && e.KeyCode == Keys.Oemcomma)
      {
         OpenSettingsDialog();
         return;
      }

      if(e.KeyCode == Keys.F11)
      {
         ToggleBorderlessFullscreen();
         return;
      }

      if(e.KeyCode == Keys.C)
      {
         OpenSettingsDialog();
         return;
      }

      if(e.KeyCode == Keys.Escape)
      {
         if(_isBorderlessFullscreen)
         {
            ToggleBorderlessFullscreen();
            return;
         }

         _requestExit();
         return;
      }

      ApplyWindowedRenderHotkey(e.KeyCode);
      RefreshWindowTitle();
   }

   /// <summary>
   /// Mutates interactive camera, palette, HUD, surge, night-watch, and redaction flags under the render state lock.
   /// </summary>
   private void ApplyWindowedRenderHotkey(Keys key)
   {
      lock(_stateLock)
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
            case Keys.D4:
            case Keys.NumPad4:
               _cameraMode = MetropolisCameraMode.AerialSlowDrift;
               break;
            case Keys.D5:
            case Keys.NumPad5:
               _cameraMode = MetropolisCameraMode.CoastalApproach;
               break;
            case Keys.D6:
            case Keys.NumPad6:
               _cameraMode = MetropolisCameraMode.AutoShowcase;
               break;
            case Keys.OemMinus:
            case Keys.Subtract:
               _cameraSpeed = Math.Clamp(_cameraSpeed - 0.25f, VigiliaSettings.MinCameraSpeed, VigiliaSettings.MaxCameraSpeed);
               break;
            case Keys.Oemplus:
            case Keys.Add:
               _cameraSpeed = Math.Clamp(_cameraSpeed + 0.25f, VigiliaSettings.MinCameraSpeed, VigiliaSettings.MaxCameraSpeed);
               break;
            case Keys.T:
               _palette = _palette.Next();
               break;
            case Keys.H:
               _hudDensity = VigiliaSettings.NextHudDensity(_hudDensity);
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
            case Keys.M:
               _showInternetMoon = !_showInternetMoon;
               break;
         }
      }
   }

   /// <summary>
   /// Opens the native Windows 11 Settings dialog and applies saved appearance and overlay changes live.
   /// </summary>
   private void OpenSettingsDialog()
   {
      var current = VigiliaSettings.Load();
      using var dialog = new SettingsForm(current);
      if(dialog.ShowDialog(this) != DialogResult.OK)
      {
         return;
      }

      VigiliaSettings updated = dialog.BuildUpdatedSettings();
      updated.Save();
      lock(_stateLock)
      {
         _palette = CyberdeckPalette.Resolve(updated.PaletteId);
         _cameraMode = updated.ResolvedCameraMode;
         _cameraSpeed = updated.NormalizedCameraSpeed;
         _hudDensity = updated.ResolvedHudDensity;
         _showBuildingCallouts = updated.ShowBuildingCallouts;
         _showFpsCounter = updated.ShowFpsCounter;
         _showInternetMoon = updated.ShowInternetMoon;
         _redacted = updated.RedactedMode;
      }

      RefreshWindowTitle();
   }

   /// <summary>
   /// Toggles borderless fullscreen monitoring on the current display without enabling mouse-wake exit.
   /// </summary>
   private void ToggleBorderlessFullscreen()
   {
      if(!_isBorderlessFullscreen)
      {
         _savedWindowState = WindowState;
         _savedWindowBounds = Bounds;
         WindowState = FormWindowState.Normal;
         FormBorderStyle = FormBorderStyle.None;
         Bounds = Screen.FromControl(this).Bounds;
         _isBorderlessFullscreen = true;
      }
      else
      {
         FormBorderStyle = FormBorderStyle.Sizable;
         Bounds = _savedWindowBounds;
         WindowState = _savedWindowState;
         _isBorderlessFullscreen = false;
      }
   }

   /// <summary>
   /// Updates the desktop monitor title bar with the active theme, camera mode, and interactive shortcuts.
   /// </summary>
   private void RefreshWindowTitle()
   {
      string paletteName;
      string cameraName;
      float speed;
      lock(_stateLock)
      {
         paletteName = _palette.Name;
         cameraName = VigiliaSettings.FormatCameraModeTag(_cameraMode);
         speed = _cameraSpeed;
      }

      Text = $"Vigilia — Live Fleet Monitor · {paletteName} · {cameraName} {speed:0.##}×  (C Settings · F11 Fullscreen · 1-6 Cam · -/+ Speed · T Theme · H HUD)";
   }

   /// <summary>
   /// Immutable cross-thread handoff payload carrying user interaction state from the WinForms thread to the render thread.
   /// </summary>
   private readonly record struct RenderStateSnapshot(
      CyberdeckPalette Palette,
      MetropolisCameraMode CameraMode,
      float CameraSpeed,
      HudDensityPreset HudDensity,
      bool ShowBuildingCallouts,
      bool ShowFpsCounter,
      bool ShowInternetMoon,
      bool Redacted,
      bool ForceBottleneckSpike,
      bool ForceNightWatch,
      DisplaySpanViewport DisplaySpan);
}
