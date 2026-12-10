using System.Runtime.InteropServices;

namespace Vigilia.Windows;

internal static partial class NativeWin32
{
   public const int GwlStyle = -16;
   public const nint WsChild = 0x40000000;
   public const uint FrPrivate = 0x10;

   [StructLayout(LayoutKind.Sequential)]
   public struct NativeRect
   {
      public int Left;
      public int Top;
      public int Right;
      public int Bottom;

      public readonly int Width => Math.Max(1, Right - Left);

      public readonly int Height => Math.Max(1, Bottom - Top);
   }

   [LibraryImport("user32.dll", SetLastError = true)]
   public static partial nint SetParent(nint hWndChild, nint hWndNewParent);

   [LibraryImport("user32.dll", SetLastError = true)]
   [return: MarshalAs(UnmanagedType.Bool)]
   public static partial bool GetClientRect(nint hWnd, out NativeRect lpRect);

   [LibraryImport("user32.dll", EntryPoint = "GetWindowLongPtrW", SetLastError = true)]
   public static partial nint GetWindowLongPtr(nint hWnd, int nIndex);

   [LibraryImport("user32.dll", EntryPoint = "SetWindowLongPtrW", SetLastError = true)]
   public static partial nint SetWindowLongPtr(nint hWnd, int nIndex, nint dwNewLong);

   [LibraryImport("gdi32.dll", EntryPoint = "AddFontResourceExW", SetLastError = true, StringMarshalling = StringMarshalling.Utf16)]
   public static partial int AddFontResourceEx(string name, uint fl, nint res);

   [LibraryImport("gdi32.dll", EntryPoint = "RemoveFontResourceExW", SetLastError = true, StringMarshalling = StringMarshalling.Utf16)]
   [return: MarshalAs(UnmanagedType.Bool)]
   public static partial bool RemoveFontResourceEx(string name, uint fl, nint res);
}
