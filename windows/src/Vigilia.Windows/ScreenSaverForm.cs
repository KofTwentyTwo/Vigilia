using System.Diagnostics;
using Vigilia.Core;

namespace Vigilia.Windows;

internal sealed class ScreenSaverForm : Form
{
   private readonly SseTelemetryClient _telemetryClient;
   private readonly LaunchMode _launchMode;
   private readonly MonitorRole _role;
   private readonly nint _previewParentHwnd;
   private readonly string _fontFamilyName;
   private readonly Action _requestExit;
   private readonly WakeGuard _wakeGuard = new(graceSeconds: 0.5, thresholdPixels: 8);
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

      BackColor = Color.FromArgb(3, 6, 12);
      SetStyle(ControlStyles.Opaque | ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint, true);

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
         Size = new Size(152, 112);
      }
      else
      {
         Text = "Vigilia // Grand Mainframe Metropolis";
         FormBorderStyle = FormBorderStyle.Sizable;
         StartPosition = FormStartPosition.CenterScreen;
         ClientSize = new Size(1280, 720);
         MinimumSize = new Size(480, 270);
      }

      int intervalMs = targetFps <= 35 ? 33 : 16;
      _renderTimer = new System.Windows.Forms.Timer { Interval = intervalMs };
      _renderTimer.Tick += OnRenderTick;
   }

   protected override void OnHandleCreated(EventArgs e)
   {
      base.OnHandleCreated(e);

      if(_launchMode == LaunchMode.Preview && _previewParentHwnd != 0)
      {
         AttachToPreviewParent();
      }
   }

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

   protected override void OnPaint(PaintEventArgs e)
   {
      // Rendering is driven directly by the D3D11 swapchain present loop.
   }

   protected override void OnPaintBackground(PaintEventArgs e)
   {
      // Suppress GDI background erase to prevent flicker over D3D11 swapchain.
   }

   protected override void OnMouseMove(MouseEventArgs e)
   {
      base.OnMouseMove(e);
      if(_launchMode == LaunchMode.Fullscreen && _wakeGuard.ShouldWakeOnMouseMove(e.X, e.Y, _clock.Elapsed.TotalSeconds))
      {
         _requestExit();
      }
   }

   protected override void OnMouseDown(MouseEventArgs e)
   {
      base.OnMouseDown(e);
      if(_launchMode == LaunchMode.Fullscreen && _wakeGuard.ShouldWakeOnInput(_clock.Elapsed.TotalSeconds))
      {
         _requestExit();
      }
   }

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

   private void InitializeRenderer()
   {
      if(_renderer is not null)
      {
         return;
      }

      int w = Math.Max(16, ClientSize.Width);
      int h = Math.Max(16, ClientSize.Height);
      _renderer = new MetropolisD3D11Renderer(Handle, w, h, _fontFamilyName);
   }

   private void OnRenderTick(object? sender, EventArgs e)
   {
      if(_renderer is null || IsDisposed)
      {
         return;
      }

      (VigiliaSnapshot? snapshot, TelemetryConnectionState connState) = _telemetryClient.ReadCurrent();
      DisplaySpanViewport span = _useSpanViewport
         ? _displaySpan
         : DisplaySpanViewport.SingleScreen(Math.Max(16, ClientSize.Width), Math.Max(16, ClientSize.Height));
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
