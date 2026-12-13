using System.Diagnostics;
using Vigilia.Core;

namespace Vigilia.Windows;

/// <summary>
/// Application entry point responsible for CLI dispatch, offscreen capture, settings UI, and screen saver launch.
/// </summary>
internal static class Program
{
   private const int ExitCodeSuccess = 0;
   private const int DemoCaptureTick = 18;
   private const float CanyonDiveCaptureTimeSeconds = 33.5f;
   private const float DefaultCaptureTimeSeconds = 3.5f;
   private const int DefaultCaptureWidth = 1920;
   private const int DefaultCaptureHeight = 1080;
   private const int MinCaptureWidth = 320;
   private const int MaxCaptureWidth = 7680;
   private const int MinCaptureHeight = 240;
   private const int MaxCaptureHeight = 4320;
   private const int OffscreenHostCoordinate = -32000;
   private const float PreviewDefaultWidth = 152f;
   private const float PreviewDefaultHeight = 112f;
   private const float WindowedDefaultWidth = 1280f;
   private const float WindowedDefaultHeight = 720f;
   private const float FallbackPrimaryWidth = 1920f;
   private const float FallbackPrimaryHeight = 1080f;
   private const int SingleMonitorThreshold = 1;
   private const nint NoParentHwnd = 0;
   private const nint PrivateFontReservedArg = 0;
   private const int BundledFontCapacity = 3;

   /// <summary>
   /// Parses command-line arguments and runs shader validation, offscreen capture, configuration, or the screen saver.
   /// </summary>
   [STAThread]
   private static int Main(string[] args)
   {
      if(HasFlag(args, "--validate-shaders"))
      {
         int compiled = MetropolisShaders.ValidateAllShaders();
         Console.WriteLine($"Validated {compiled} HLSL shaders cleanly.");
         return ExitCodeSuccess;
      }

      ApplicationConfiguration.Initialize();
      Application.SetColorMode(SystemColorMode.System);

      var options = ScreenSaverLaunchOptions.Parse(args);
      var settings = VigiliaSettings.Load();

      string? captureSettingsPath = GetFlagValue(args, "--capture-settings");
      if(!string.IsNullOrWhiteSpace(captureSettingsPath))
      {
         CaptureDialogScreenshot(captureSettingsPath, settings, captureAbout: false, forceLight: HasFlag(args, "--light"));
         return ExitCodeSuccess;
      }

      string? captureAboutPath = GetFlagValue(args, "--capture-about");
      if(!string.IsNullOrWhiteSpace(captureAboutPath))
      {
         CaptureDialogScreenshot(captureAboutPath, settings, captureAbout: true, forceLight: HasFlag(args, "--light"));
         return ExitCodeSuccess;
      }

      if(HasFlag(args, "--benchmark"))
      {
         RunBenchmark(options, settings);
         return ExitCodeSuccess;
      }

      if(!string.IsNullOrWhiteSpace(options.CapturePath))
      {
         RunOffscreenCapture(options, settings, forceNoMoon: HasFlag(args, "--no-moon"));
         return ExitCodeSuccess;
      }

      if(options.Mode == LaunchMode.Configure)
      {
         RunConfigureDialog(settings);
         return ExitCodeSuccess;
      }

      RunScreenSaver(options, settings);
      return ExitCodeSuccess;
   }

   /// <summary>
   /// Renders a single frame to a hidden Win32 window and exports the result to a PNG file.
   /// </summary>
   private static void RunOffscreenCapture(ScreenSaverLaunchOptions options, VigiliaSettings settings, bool forceNoMoon = false)
   {
      List<string> registeredFonts = RegisterPrivateFonts();
      try
      {
         string fontFamily = registeredFonts.Count > 0 ? "JetBrains Mono" : "Consolas";
         bool redacted = options.ForceRedacted || settings.RedactedMode;
         bool showMoon = !forceNoMoon && settings.ShowInternetMoon;
         var palette = CyberdeckPalette.Resolve(options.PaletteOverride ?? settings.PaletteId);
         MetropolisCameraMode cameraMode = options.CameraOverride ?? settings.ResolvedCameraMode;
         float sampleTime = cameraMode == MetropolisCameraMode.CanyonDive ? CanyonDiveCaptureTimeSeconds : DefaultCaptureTimeSeconds;
         VigiliaSnapshot? snapshot = options.ForceDemo || settings.DemoMode
            ? DemoSnapshotGenerator.Generate(tick: DemoCaptureTick, redacted)
            : null;

         int captureWidth = Math.Clamp(options.CaptureWidth ?? DefaultCaptureWidth, MinCaptureWidth, MaxCaptureWidth);
         int captureHeight = Math.Clamp(options.CaptureHeight ?? DefaultCaptureHeight, MinCaptureHeight, MaxCaptureHeight);

         using var hostForm = new Form
         {
            FormBorderStyle = FormBorderStyle.None,
            ShowInTaskbar = false,
            StartPosition = FormStartPosition.Manual,
            Location = new Point(OffscreenHostCoordinate, OffscreenHostCoordinate),
            ClientSize = new Size(captureWidth, captureHeight),
         };
         hostForm.CreateControl();

         using var renderer = new MetropolisD3D11Renderer(hostForm.Handle, captureWidth, captureHeight, fontFamily);
         renderer.RenderAndSavePng(
            options.CapturePath!,
            sampleTime,
            snapshot,
            TelemetryConnectionState.Connected,
            palette,
            cameraMode,
            options.WindowedRole,
            redacted,
            forceBottleneckSpike: false,
            forceNightWatch: false,
            showDevHotkeys: true,
            hudDensity: settings.ResolvedHudDensity,
            showBuildingCallouts: settings.ShowBuildingCallouts,
            showFpsCounter: true,
            cameraSpeed: settings.NormalizedCameraSpeed,
            showInternetMoon: showMoon);
      }
      finally
      {
         UnregisterPrivateFonts(registeredFonts);
      }
   }

   /// <summary>
   /// Runs an offscreen GPU + HUD throughput benchmark at the requested resolution and prints timing statistics.
   /// </summary>
   private static void RunBenchmark(ScreenSaverLaunchOptions options, VigiliaSettings settings)
   {
      const int BenchmarkFrames = 120;
      const int DefaultBenchmarkWidth = 2560;
      const int DefaultBenchmarkHeight = 1440;
      List<string> registeredFonts = RegisterPrivateFonts();
      try
      {
         string fontFamily = registeredFonts.Count > 0 ? "JetBrains Mono" : "Consolas";
         var palette = CyberdeckPalette.Resolve(options.PaletteOverride ?? settings.PaletteId);
         MetropolisCameraMode cameraMode = options.CameraOverride ?? MetropolisCameraMode.Flythrough;
         VigiliaSnapshot snapshot = DemoSnapshotGenerator.Generate(tick: DemoCaptureTick, redacted: false);

         int benchW = Math.Clamp(options.CaptureWidth ?? DefaultBenchmarkWidth, MinCaptureWidth, MaxCaptureWidth);
         int benchH = Math.Clamp(options.CaptureHeight ?? DefaultBenchmarkHeight, MinCaptureHeight, MaxCaptureHeight);

         using var hostForm = new Form
         {
            FormBorderStyle = FormBorderStyle.None,
            ShowInTaskbar = false,
            StartPosition = FormStartPosition.Manual,
            Location = new Point(OffscreenHostCoordinate, OffscreenHostCoordinate),
            ClientSize = new Size(benchW, benchH),
         };
         hostForm.CreateControl();

         using var renderer = new MetropolisD3D11Renderer(hostForm.Handle, benchW, benchH, fontFamily);
         (double totalMs, double avgMs, double fps) = renderer.RunBenchmark(BenchmarkFrames, snapshot, palette, cameraMode, includeHud: true);
         Console.WriteLine($"BENCHMARK Windows {benchW}x{benchH} ({BenchmarkFrames} frames, 3D+HUD): {avgMs:F3} ms/frame | {fps:F1} FPS | total {totalMs:F1} ms");
      }
      finally
      {
         UnregisterPrivateFonts(registeredFonts);
      }
   }

   /// <summary>
   /// Checks whether the command-line arguments contain the specified flag using case-insensitive matching.
   /// </summary>
   private static bool HasFlag(string[] args, string flag)
   {
      foreach(string arg in args)
      {
         if(string.Equals(arg.Trim(), flag, StringComparison.OrdinalIgnoreCase))
         {
            return true;
         }
      }

      return false;
   }

   /// <summary>
   /// Reads the string value following a CLI flag (e.g. <c>--capture-settings out.png</c>), if present.
   /// </summary>
   private static string? GetFlagValue(string[] args, string flag)
   {
      for(int i = 0; i < args.Length - 1; i++)
      {
         if(string.Equals(args[i].Trim(), flag, StringComparison.OrdinalIgnoreCase))
         {
            return args[i + 1];
         }
      }

      return null;
   }

   /// <summary>
   /// Renders the Windows 11 Settings or About dialog offscreen to a PNG file for visual verification.
   /// </summary>
   private static void CaptureDialogScreenshot(string outputPath, VigiliaSettings settings, bool captureAbout, bool forceLight)
   {
      bool forceDark = !forceLight;
      using Form form = captureAbout
         ? new AboutDialog(Win11ThemePalette.Resolve(forceDark))
         : new SettingsForm(settings, forceDark);
      form.StartPosition = FormStartPosition.Manual;
      form.Location = new Point(OffscreenHostCoordinate, OffscreenHostCoordinate);
      form.ShowInTaskbar = false;
      form.Show();
      form.PerformLayout();
      Application.DoEvents();
      using var bmp = new Bitmap(form.Width, form.Height);
      form.DrawToBitmap(bmp, new Rectangle(Point.Empty, form.Size));
      form.Close();
      string? dir = Path.GetDirectoryName(outputPath);
      if(!string.IsNullOrWhiteSpace(dir))
      {
         Directory.CreateDirectory(dir);
      }

      bmp.Save(outputPath, System.Drawing.Imaging.ImageFormat.Png);
   }

   /// <summary>
   /// Opens the modal settings dialog and persists updated preferences when confirmed.
   /// </summary>
   private static void RunConfigureDialog(VigiliaSettings settings)
   {
      using var dialog = new SettingsForm(settings);
      if(dialog.ShowDialog() == DialogResult.OK)
      {
         VigiliaSettings updated = dialog.BuildUpdatedSettings();
         updated.Save();
      }
   }

   /// <summary>
   /// Initializes private fonts, starts telemetry streaming, opens screen saver windows, and runs the WinForms message loop.
   /// </summary>
   private static void RunScreenSaver(ScreenSaverLaunchOptions options, VigiliaSettings settings)
   {
      List<string> registeredFonts = RegisterPrivateFonts();
      try
      {
         string fontFamily = registeredFonts.Count > 0 ? "JetBrains Mono" : "Consolas";
         bool redacted = options.ForceRedacted || settings.RedactedMode;
         bool demoMode = options.ForceDemo || settings.DemoMode;
         var palette = CyberdeckPalette.Resolve(options.PaletteOverride ?? settings.PaletteId);

         using var telemetryClient = new SseTelemetryClient(settings.DaemonUrl, redacted, demoMode);
         telemetryClient.Start();

         var forms = new List<ScreenSaverForm>();
         bool exiting = false;

         void RequestExit()
         {
            if(exiting)
            {
               return;
            }

            exiting = true;
            foreach(ScreenSaverForm form in forms)
            {
               if(!form.IsDisposed)
               {
                  form.Close();
               }
            }

            Application.ExitThread();
         }

         BuildForms(forms, options, settings, telemetryClient, palette, redacted, fontFamily, RequestExit);
         if(forms.Count == 0)
         {
            return;
         }

         foreach(ScreenSaverForm form in forms)
         {
            form.Show();
         }

         Application.Run();
      }
      finally
      {
         UnregisterPrivateFonts(registeredFonts);
      }
   }

   /// <summary>
   /// Instantiates the appropriate screen saver form(s) for preview, windowed, or multi-monitor fullscreen launch modes.
   /// </summary>
   private static void BuildForms(
      List<ScreenSaverForm> forms,
      ScreenSaverLaunchOptions options,
      VigiliaSettings settings,
      SseTelemetryClient telemetryClient,
      CyberdeckPalette palette,
      bool redacted,
      string fontFamily,
      Action requestExit)
   {
      if(options.Mode == LaunchMode.Preview)
      {
         forms.Add(new ScreenSaverForm(
            telemetryClient,
            LaunchMode.Preview,
            MonitorRole.Primary,
            Rectangle.Empty,
            DisplaySpanViewport.SingleScreen(PreviewDefaultWidth, PreviewDefaultHeight),
            Stopwatch.StartNew(),
            options.PreviewParentHwnd,
            palette,
            redacted,
            settings.NormalizedFps,
            fontFamily,
            requestExit,
            initialCameraMode: settings.ResolvedCameraMode,
            initialHudDensity: settings.ResolvedHudDensity,
            showBuildingCallouts: settings.ShowBuildingCallouts,
            showFpsCounter: settings.ShowFpsCounter,
            initialCameraSpeed: settings.NormalizedCameraSpeed,
            showInternetMoon: settings.ShowInternetMoon));
         return;
      }

      if(options.Mode == LaunchMode.Windowed)
      {
         var windowedForm = new ScreenSaverForm(
            telemetryClient,
            LaunchMode.Windowed,
            options.WindowedRole,
            Rectangle.Empty,
            DisplaySpanViewport.SingleScreen(WindowedDefaultWidth, WindowedDefaultHeight),
            Stopwatch.StartNew(),
            NoParentHwnd,
            palette,
            redacted,
            settings.NormalizedFps,
            fontFamily,
            requestExit,
            options.CameraOverride ?? settings.ResolvedCameraMode,
            settings.ResolvedHudDensity,
            settings.ShowBuildingCallouts,
            settings.ShowFpsCounter,
            settings.NormalizedCameraSpeed,
            settings.ShowInternetMoon);
         windowedForm.FormClosed += (_, _) => requestExit();
         forms.Add(windowedForm);
         return;
      }

      AddFullscreenForms(forms, settings, telemetryClient, palette, redacted, fontFamily, requestExit);
   }

   /// <summary>
   /// Creates one fullscreen screen saver form per attached display, sharing a synchronized animation clock.
   /// </summary>
   private static void AddFullscreenForms(
      List<ScreenSaverForm> forms,
      VigiliaSettings settings,
      SseTelemetryClient telemetryClient,
      CyberdeckPalette palette,
      bool redacted,
      string fontFamily,
      Action requestExit)
   {
      Screen[] allScreens = Screen.AllScreens;
      var sharedClock = Stopwatch.StartNew();
      DisplayRect[] displayRects = BuildDisplayRects(allScreens);
      DisplayRect primaryRect = ResolvePrimaryDisplayRect(allScreens, displayRects);

      for(int i = 0; i < allScreens.Length; i++)
      {
         Screen screen = allScreens[i];
         DisplayRect currentRect = displayRects[i];
         DisplaySpanViewport span = settings.IsMirrorMode || allScreens.Length <= SingleMonitorThreshold
            ? DisplaySpanViewport.SingleScreen(currentRect.Width, currentRect.Height)
            : DisplaySpanViewport.FromScreens(displayRects, primaryRect, currentRect);

         var fsForm = new ScreenSaverForm(
            telemetryClient,
            LaunchMode.Fullscreen,
            MonitorRole.Primary,
            screen.Bounds,
            span,
            sharedClock,
            NoParentHwnd,
            palette,
            redacted,
            settings.NormalizedFps,
            fontFamily,
            requestExit,
            initialCameraMode: settings.ResolvedCameraMode,
            initialHudDensity: settings.ResolvedHudDensity,
            showBuildingCallouts: settings.ShowBuildingCallouts,
            showFpsCounter: settings.ShowFpsCounter,
            initialCameraSpeed: settings.NormalizedCameraSpeed);
         fsForm.FormClosed += (_, _) => requestExit();
         forms.Add(fsForm);
      }
   }

   /// <summary>
   /// Converts WinForms <see cref="Screen"/> bounds into core <see cref="DisplayRect"/> descriptors.
   /// </summary>
   private static DisplayRect[] BuildDisplayRects(Screen[] screens)
   {
      var rects = new DisplayRect[screens.Length];
      for(int i = 0; i < screens.Length; i++)
      {
         Rectangle b = screens[i].Bounds;
         rects[i] = new DisplayRect(b.X, b.Y, b.Width, b.Height);
      }

      return rects;
   }

   /// <summary>
   /// Resolves the primary monitor's display rectangle, falling back to the first display or a default 1080p rect.
   /// </summary>
   private static DisplayRect ResolvePrimaryDisplayRect(Screen[] screens, DisplayRect[] rects)
   {
      for(int i = 0; i < screens.Length; i++)
      {
         if(screens[i].Primary)
         {
            return rects[i];
         }
      }

      return rects.Length > 0 ? rects[0] : new DisplayRect(0f, 0f, FallbackPrimaryWidth, FallbackPrimaryHeight);
   }

   /// <summary>
   /// Registers bundled JetBrains Mono TrueType fonts privately for the current process.
   /// </summary>
   private static List<string> RegisterPrivateFonts()
   {
      var loaded = new List<string>(BundledFontCapacity);
      string fontDir = Path.Combine(AppContext.BaseDirectory, "Fonts");
      string[] files =
      [
         "JetBrainsMono-Regular.ttf",
         "JetBrainsMono-Medium.ttf",
         "JetBrainsMono-Bold.ttf",
      ];

      foreach(string file in files)
      {
         string fullPath = Path.Combine(fontDir, file);
         if(File.Exists(fullPath) && NativeWin32.AddFontResourceEx(fullPath, NativeWin32.FrPrivate, PrivateFontReservedArg) > 0)
         {
            loaded.Add(fullPath);
         }
      }

      return loaded;
   }

   /// <summary>
   /// Unregisters all privately loaded fonts on application teardown.
   /// </summary>
   private static void UnregisterPrivateFonts(IReadOnlyList<string> paths)
   {
      foreach(string path in paths)
      {
         NativeWin32.RemoveFontResourceEx(path, NativeWin32.FrPrivate, PrivateFontReservedArg);
      }
   }
}
