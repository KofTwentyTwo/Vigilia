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

   private const int MinRectDimension = 1;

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
}
