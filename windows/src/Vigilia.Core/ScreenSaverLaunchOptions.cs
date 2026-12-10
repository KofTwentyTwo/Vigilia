using System.Globalization;

namespace Vigilia.Core;

public sealed record ScreenSaverLaunchOptions(
   LaunchMode Mode,
   nint PreviewParentHwnd,
   bool ForceDemo,
   bool ForceRedacted,
   string? PaletteOverride,
   MonitorRole WindowedRole,
   string? CapturePath = null,
   MetropolisCameraMode? CameraOverride = null,
   int? CaptureWidth = null,
   int? CaptureHeight = null)
{
   public static ScreenSaverLaunchOptions Parse(IReadOnlyList<string> args)
   {
      var state = new ParseState();
      for(int i = 0; i < args.Count; i++)
      {
         string raw = args[i].Trim();
         if(!string.IsNullOrEmpty(raw))
         {
            ApplyToken(raw, args, ref i, ref state);
         }
      }

      return new ScreenSaverLaunchOptions(
         state.Mode,
         state.PreviewHwnd,
         state.ForceDemo,
         state.ForceRedacted,
         state.Palette,
         state.Role,
         state.CapturePath,
         state.CameraOverride,
         state.CaptureWidth,
         state.CaptureHeight);
   }

   private static void ApplyToken(string raw, IReadOnlyList<string> args, ref int i, ref ParseState state)
   {
      string lower = raw.ToLowerInvariant();
      if(string.Equals(lower, "/s", StringComparison.Ordinal) || string.Equals(lower, "-s", StringComparison.Ordinal))
      {
         state.Mode = LaunchMode.Fullscreen;
      }
      else if(lower.StartsWith("/c", StringComparison.Ordinal) || lower.StartsWith("-c", StringComparison.Ordinal))
      {
         state.Mode = LaunchMode.Configure;
      }
      else if(lower.StartsWith("/p", StringComparison.Ordinal) || lower.StartsWith("-p", StringComparison.Ordinal))
      {
         state.Mode = LaunchMode.Preview;
         state.PreviewHwnd = ParsePreviewHwnd(raw, args, ref i);
      }
      else if(string.Equals(lower, "--windowed", StringComparison.Ordinal))
      {
         state.Mode = LaunchMode.Windowed;
      }
      else if(string.Equals(lower, "--demo", StringComparison.Ordinal))
      {
         state.ForceDemo = true;
      }
      else if(string.Equals(lower, "--redacted", StringComparison.Ordinal))
      {
         state.ForceRedacted = true;
      }
      else if(string.Equals(lower, "--palette", StringComparison.Ordinal) && i + 1 < args.Count)
      {
         state.Palette = args[++i];
      }
      else if(string.Equals(lower, "--role", StringComparison.Ordinal) && i + 1 < args.Count)
      {
         state.Role = string.Equals(args[++i], "secondary", StringComparison.OrdinalIgnoreCase)
            ? MonitorRole.Secondary
            : MonitorRole.Primary;
      }
      else if(string.Equals(lower, "--capture", StringComparison.Ordinal) && i + 1 < args.Count)
      {
         state.CapturePath = args[++i];
      }
      else if(string.Equals(lower, "--camera", StringComparison.Ordinal) && i + 1 < args.Count)
      {
         state.CameraOverride = ParseCameraMode(args[++i]);
      }
      else if(string.Equals(lower, "--width", StringComparison.Ordinal) && i + 1 < args.Count)
      {
         if(int.TryParse(args[++i], NumberStyles.Integer, CultureInfo.InvariantCulture, out int w) && w > 0)
         {
            state.CaptureWidth = w;
         }
      }
      else if(string.Equals(lower, "--height", StringComparison.Ordinal) && i + 1 < args.Count)
      {
         if(int.TryParse(args[++i], NumberStyles.Integer, CultureInfo.InvariantCulture, out int h) && h > 0)
         {
            state.CaptureHeight = h;
         }
      }
   }

   private struct ParseState
   {
      public LaunchMode Mode;
      public nint PreviewHwnd;
      public bool ForceDemo;
      public bool ForceRedacted;
      public string? Palette;
      public MonitorRole Role;
      public string? CapturePath;
      public MetropolisCameraMode? CameraOverride;
      public int? CaptureWidth;
      public int? CaptureHeight;

      public ParseState()
      {
         Mode = LaunchMode.Fullscreen;
         Role = MonitorRole.Primary;
      }
   }

   private static MetropolisCameraMode? ParseCameraMode(string token)
   {
      if(string.Equals(token, "aerial", StringComparison.OrdinalIgnoreCase)
         || string.Equals(token, "grandaerial", StringComparison.OrdinalIgnoreCase))
      {
         return MetropolisCameraMode.GrandAerial;
      }

      if(string.Equals(token, "canyon", StringComparison.OrdinalIgnoreCase)
         || string.Equals(token, "canyondive", StringComparison.OrdinalIgnoreCase))
      {
         return MetropolisCameraMode.CanyonDive;
      }

      if(string.Equals(token, "flythrough", StringComparison.OrdinalIgnoreCase))
      {
         return MetropolisCameraMode.Flythrough;
      }

      return null;
   }

   private static nint ParsePreviewHwnd(string raw, IReadOnlyList<string> args, ref int index)
   {
      string? inlineHwnd = ExtractAfterColon(raw);
      if(!string.IsNullOrEmpty(inlineHwnd) && long.TryParse(inlineHwnd, NumberStyles.Integer, CultureInfo.InvariantCulture, out long inlineVal))
      {
         return (nint)inlineVal;
      }

      if(index + 1 < args.Count && long.TryParse(args[index + 1], NumberStyles.Integer, CultureInfo.InvariantCulture, out long nextVal))
      {
         index++;
         return (nint)nextVal;
      }

      return 0;
   }

   private static string? ExtractAfterColon(string token)
   {
      int idx = token.IndexOf(':', StringComparison.Ordinal);
      return idx >= 0 && idx + 1 < token.Length ? token[(idx + 1)..] : null;
   }
}
