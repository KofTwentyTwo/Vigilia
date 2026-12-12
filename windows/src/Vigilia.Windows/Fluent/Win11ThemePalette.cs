namespace Vigilia.Windows;

/// <summary>
/// Windows 11 Fluent 2 light and dark color tokens shared across settings and about dialogs.
/// </summary>
internal sealed record Win11ThemePalette(
   bool IsDark,
   Color WindowBack,
   Color CardBack,
   Color CardBorder,
   Color Divider,
   Color PrimaryText,
   Color SecondaryText,
   Color ControlBack,
   Color ControlHoverBack,
   Color ControlBorder,
   Color Accent,
   Color AccentHover,
   Color AccentText,
   Color ToggleOffBorder,
   Color ToggleOffKnob)
{
   /// <summary>
   /// Resolves the active Windows 11 Fluent palette from the OS theme preference or an optional explicit override.
   /// </summary>
   /// <param name="forceDarkOverride">Optional override forcing Dark (<see langword="true"/>) or Light (<see langword="false"/>) mode.</param>
   /// <returns>The resolved <see cref="Win11ThemePalette"/>.</returns>
   public static Win11ThemePalette Resolve(bool? forceDarkOverride = null)
   {
      bool isDark = forceDarkOverride ?? !NativeWin32.IsSystemLightTheme();
      return isDark ? Dark : Light;
   }

   /// <summary>
   /// Gets the Windows 11 Fluent 2 dark theme palette.
   /// </summary>
   public static Win11ThemePalette Dark { get; } = new(
      IsDark: true,
      WindowBack: Color.FromArgb(32, 32, 32),
      CardBack: Color.FromArgb(43, 43, 43),
      CardBorder: Color.FromArgb(58, 58, 58),
      Divider: Color.FromArgb(54, 54, 54),
      PrimaryText: Color.FromArgb(255, 255, 255),
      SecondaryText: Color.FromArgb(196, 196, 196),
      ControlBack: Color.FromArgb(53, 53, 53),
      ControlHoverBack: Color.FromArgb(64, 64, 64),
      ControlBorder: Color.FromArgb(78, 78, 78),
      Accent: Color.FromArgb(96, 205, 255),
      AccentHover: Color.FromArgb(124, 216, 255),
      AccentText: Color.FromArgb(0, 26, 38),
      ToggleOffBorder: Color.FromArgb(156, 156, 156),
      ToggleOffKnob: Color.FromArgb(206, 206, 206));

   /// <summary>
   /// Gets the Windows 11 Fluent 2 light theme palette.
   /// </summary>
   public static Win11ThemePalette Light { get; } = new(
      IsDark: false,
      WindowBack: Color.FromArgb(243, 243, 243),
      CardBack: Color.FromArgb(255, 255, 255),
      CardBorder: Color.FromArgb(229, 229, 229),
      Divider: Color.FromArgb(234, 234, 234),
      PrimaryText: Color.FromArgb(27, 27, 27),
      SecondaryText: Color.FromArgb(94, 94, 94),
      ControlBack: Color.FromArgb(251, 251, 251),
      ControlHoverBack: Color.FromArgb(245, 245, 245),
      ControlBorder: Color.FromArgb(209, 209, 209),
      Accent: Color.FromArgb(0, 103, 192),
      AccentHover: Color.FromArgb(25, 117, 197),
      AccentText: Color.FromArgb(255, 255, 255),
      ToggleOffBorder: Color.FromArgb(118, 118, 118),
      ToggleOffKnob: Color.FromArgb(92, 92, 92));
}
