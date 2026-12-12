using System.Runtime.InteropServices;

namespace Vigilia.Windows;

/// <summary>
/// Provides P/Invoke declarations and Win32 constants used for screen saver preview hosting and private font loading.
/// </summary>
internal static partial class NativeWin32
{
   /// <summary>
   /// Window style index passed to <see cref="GetWindowLongPtr"/> and <see cref="SetWindowLongPtr"/>.
   /// </summary>
   public const int GwlStyle = -16;

   /// <summary>
   /// Window style flag designating a child window embedded in a parent HWND.
   /// </summary>
   public const nint WsChild = 0x40000000;

   /// <summary>
   /// GDI font loading flag registering a font privately to the current process.
   /// </summary>
   public const uint FrPrivate = 0x10;

   /// <summary>
   /// DWM attribute enabling Windows 11 immersive dark-mode window chrome.
   /// </summary>
   public const int DwmwaUseImmersiveDarkMode = 20;

   /// <summary>
   /// DWM attribute configuring rounded window corners on Windows 11.
   /// </summary>
   public const int DwmwaWindowCornerPreference = 33;

   /// <summary>
   /// DWM attribute overriding the title bar caption surface color on Windows 11.
   /// </summary>
   public const int DwmwaCaptionColor = 35;

   /// <summary>
   /// DWM attribute selecting the Windows 11 system backdrop material (Mica / Acrylic).
   /// </summary>
   public const int DwmwaSystemBackdropType = 38;

   /// <summary>
   /// DWM corner preference value requesting standard Windows 11 rounded corners.
   /// </summary>
   public const int DwmwcpRound = 2;

   /// <summary>
   /// DWM system backdrop value requesting Windows 11 Mica material.
   /// </summary>
   public const int DwmsbtMainWindow = 2;

   private const int MinRectDimension = 1;
   private const int ColorShiftGreen = 8;
   private const int ColorShiftBlue = 16;

   /// <summary>
   /// Represents a Win32 <c>RECT</c> structure in device pixels.
   /// </summary>
   [StructLayout(LayoutKind.Sequential)]
   public struct NativeRect
   {
      /// <summary>
      /// X-coordinate of the upper-left corner.
      /// </summary>
      public int Left;

      /// <summary>
      /// Y-coordinate of the upper-left corner.
      /// </summary>
      public int Top;

      /// <summary>
      /// X-coordinate of the lower-right corner.
      /// </summary>
      public int Right;

      /// <summary>
      /// Y-coordinate of the lower-right corner.
      /// </summary>
      public int Bottom;

      /// <summary>
      /// Gets the clamped horizontal extent of the rectangle, guaranteed to be at least one pixel.
      /// </summary>
      public readonly int Width => Math.Max(MinRectDimension, Right - Left);

      /// <summary>
      /// Gets the clamped vertical extent of the rectangle, guaranteed to be at least one pixel.
      /// </summary>
      public readonly int Height => Math.Max(MinRectDimension, Bottom - Top);
   }

   /// <summary>
   /// Reparents a child window into the specified parent window handle.
   /// </summary>
   [LibraryImport("user32.dll", SetLastError = true)]
   public static partial nint SetParent(nint hWndChild, nint hWndNewParent);

   /// <summary>
   /// Retrieves the client-area coordinates of the specified window.
   /// </summary>
   [LibraryImport("user32.dll", SetLastError = true)]
   [return: MarshalAs(UnmanagedType.Bool)]
   public static partial bool GetClientRect(nint hWnd, out NativeRect lpRect);

   /// <summary>
   /// Reads a pointer-sized attribute from the specified window.
   /// </summary>
   [LibraryImport("user32.dll", EntryPoint = "GetWindowLongPtrW", SetLastError = true)]
   public static partial nint GetWindowLongPtr(nint hWnd, int nIndex);

   /// <summary>
   /// Writes a pointer-sized attribute to the specified window.
   /// </summary>
   [LibraryImport("user32.dll", EntryPoint = "SetWindowLongPtrW", SetLastError = true)]
   public static partial nint SetWindowLongPtr(nint hWnd, int nIndex, nint dwNewLong);

   /// <summary>
   /// Loads a font file into the GDI font table with the specified visibility flags.
   /// </summary>
   [LibraryImport("gdi32.dll", EntryPoint = "AddFontResourceExW", SetLastError = true, StringMarshalling = StringMarshalling.Utf16)]
   public static partial int AddFontResourceEx(string name, uint fl, nint res);

   /// <summary>
   /// Removes a previously registered font file from the GDI font table.
   /// </summary>
   [LibraryImport("gdi32.dll", EntryPoint = "RemoveFontResourceExW", SetLastError = true, StringMarshalling = StringMarshalling.Utf16)]
   [return: MarshalAs(UnmanagedType.Bool)]
   public static partial bool RemoveFontResourceEx(string name, uint fl, nint res);

   /// <summary>
   /// Sets a Desktop Window Manager (DWM) rendering attribute on the specified window handle.
   /// </summary>
   [LibraryImport("dwmapi.dll")]
   public static partial int DwmSetWindowAttribute(nint hwnd, int dwAttribute, ref int pvAttribute, int cbAttribute);

   /// <summary>
   /// Applies Windows 11 immersive dark/light title bar, rounded corners, caption tint, and Mica backdrop when supported.
   /// </summary>
   public static void ApplyWindows11Chrome(nint hwnd, bool useDarkMode, Color captionColor)
   {
      if(hwnd == nint.Zero)
      {
         return;
      }

      int darkValue = useDarkMode ? 1 : 0;
      _ = DwmSetWindowAttribute(hwnd, DwmwaUseImmersiveDarkMode, ref darkValue, sizeof(int));

      int cornerPref = DwmwcpRound;
      _ = DwmSetWindowAttribute(hwnd, DwmwaWindowCornerPreference, ref cornerPref, sizeof(int));

      int colorRef = captionColor.R | (captionColor.G << ColorShiftGreen) | (captionColor.B << ColorShiftBlue);
      _ = DwmSetWindowAttribute(hwnd, DwmwaCaptionColor, ref colorRef, sizeof(int));

      int backdrop = DwmsbtMainWindow;
      _ = DwmSetWindowAttribute(hwnd, DwmwaSystemBackdropType, ref backdrop, sizeof(int));
   }

   /// <summary>
   /// Reads the Windows 11 user preference indicating whether apps use Light mode.
   /// </summary>
   /// <returns><see langword="true"/> when Windows Apps Light mode is active; otherwise <see langword="false"/>.</returns>
   public static bool IsSystemLightTheme()
   {
      try
      {
         using Microsoft.Win32.RegistryKey? key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(
            @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
         object? raw = key?.GetValue("AppsUseLightTheme");
         return raw is int value && value != 0;
      }
      catch
      {
         return false;
      }
   }
}
