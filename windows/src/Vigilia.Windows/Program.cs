using System.Diagnostics;
using Vigilia.Core;

namespace Vigilia.Windows;

internal static class Program
{
   [STAThread]
   private static int Main(string[] args)
   {
      if(HasFlag(args, "--validate-shaders"))
      {
         int compiled = MetropolisShaders.ValidateAllShaders();
         Console.WriteLine($"Validated {compiled} HLSL shaders cleanly.");
         return 0;
      }

      ApplicationConfiguration.Initialize();

      var options = ScreenSaverLaunchOptions.Parse(args);
      var settings = VigiliaSettings.Load();

      if(!string.IsNullOrWhiteSpace(options.CapturePath))
      {
         RunOffscreenCapture(options, settings);
         return 0;
      }

      if(options.Mode == LaunchMode.Configure)
      {
         RunConfigureDialog(settings);
         return 0;
      }

      RunScreenSaver(options, settings);
      return 0;
   }

   private static void RunOffscreenCapture(ScreenSaverLaunchOptions options, VigiliaSettings settings)
   {
      List<string> registeredFonts = RegisterPrivateFonts();
      try
      {
         string fontFamily = registeredFonts.Count > 0 ? "JetBrains Mono" : "Consolas";
         bool redacted = options.ForceRedacted || settings.RedactedMode;
         var palette = CyberdeckPalette.Resolve(options.PaletteOverride ?? settings.PaletteId);
         MetropolisCameraMode cameraMode = options.CameraOverride ?? MetropolisCameraMode.Flythrough;
         float sampleTime = cameraMode == MetropolisCameraMode.CanyonDive ? 33.5f : 3.5f;
         VigiliaSnapshot? snapshot = options.ForceDemo || settings.DemoMode
            ? DemoSnapshotGenerator.Generate(tick: 18, redacted)
            : null;

         int captureWidth = Math.Clamp(options.CaptureWidth ?? 1920, 320, 7680);
         int captureHeight = Math.Clamp(options.CaptureHeight ?? 1080, 240, 4320);

         using var hostForm = new Form
         {
            FormBorderStyle = FormBorderStyle.None,
            ShowInTaskbar = false,
            StartPosition = FormStartPosition.Manual,
            Location = new Point(-32000, -32000),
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
            showDevHotkeys: true);
      }
      finally
      {
         UnregisterPrivateFonts(registeredFonts);
      }
   }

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

   private static void RunConfigureDialog(VigiliaSettings settings)
   {
      using var dialog = new SettingsForm(settings);
      if(dialog.ShowDialog() == DialogResult.OK)
      {
         VigiliaSettings updated = dialog.BuildUpdatedSettings();
         updated.Save();
      }
   }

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
            System.Drawing.Rectangle.Empty,
            DisplaySpanViewport.SingleScreen(152f, 112f),
            Stopwatch.StartNew(),
            options.PreviewParentHwnd,
            palette,
            redacted,
            settings.NormalizedFps,
            fontFamily,
            requestExit));
         return;
      }

      if(options.Mode == LaunchMode.Windowed)
      {
         var windowedForm = new ScreenSaverForm(
            telemetryClient,
            LaunchMode.Windowed,
            options.WindowedRole,
            System.Drawing.Rectangle.Empty,
            DisplaySpanViewport.SingleScreen(1280f, 720f),
            Stopwatch.StartNew(),
            0,
            palette,
            redacted,
            settings.NormalizedFps,
            fontFamily,
            requestExit,
            options.CameraOverride);
         windowedForm.FormClosed += (_, _) => requestExit();
         forms.Add(windowedForm);
         return;
      }

      AddFullscreenForms(forms, settings, telemetryClient, palette, redacted, fontFamily, requestExit);
   }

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
         DisplaySpanViewport span = settings.IsMirrorMode || allScreens.Length <= 1
            ? DisplaySpanViewport.SingleScreen(currentRect.Width, currentRect.Height)
            : DisplaySpanViewport.FromScreens(displayRects, primaryRect, currentRect);

         var fsForm = new ScreenSaverForm(
            telemetryClient,
            LaunchMode.Fullscreen,
            MonitorRole.Primary,
            screen.Bounds,
            span,
            sharedClock,
            0,
            palette,
            redacted,
            settings.NormalizedFps,
            fontFamily,
            requestExit);
         fsForm.FormClosed += (_, _) => requestExit();
         forms.Add(fsForm);
      }
   }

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

   private static DisplayRect ResolvePrimaryDisplayRect(Screen[] screens, DisplayRect[] rects)
   {
      for(int i = 0; i < screens.Length; i++)
      {
         if(screens[i].Primary)
         {
            return rects[i];
         }
      }

      return rects.Length > 0 ? rects[0] : new DisplayRect(0f, 0f, 1920f, 1080f);
   }

   private static List<string> RegisterPrivateFonts()
   {
      var loaded = new List<string>(3);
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
         if(File.Exists(fullPath) && NativeWin32.AddFontResourceEx(fullPath, NativeWin32.FrPrivate, 0) > 0)
         {
            loaded.Add(fullPath);
         }
      }

      return loaded;
   }

   private static void UnregisterPrivateFonts(IReadOnlyList<string> paths)
   {
      foreach(string path in paths)
      {
         NativeWin32.RemoveFontResourceEx(path, NativeWin32.FrPrivate, 0);
      }
   }
}
