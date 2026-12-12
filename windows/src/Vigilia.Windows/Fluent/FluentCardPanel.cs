using System.Drawing.Drawing2D;

namespace Vigilia.Windows;

/// <summary>
/// Grouped Windows 11 Settings card container featuring anti-aliased rounded corners, subtle border, and row hairlines.
/// </summary>
internal sealed class FluentCardPanel : Panel
{
   private const int CornerRadius = 8;
   private const int DividerInsetX = 16;

   private readonly Win11ThemePalette _palette;
   private readonly List<int> _dividerYs = [];

   /// <summary>
   /// Initializes a new <see cref="FluentCardPanel"/> styled with <paramref name="palette"/>.
   /// </summary>
   public FluentCardPanel(Win11ThemePalette palette)
   {
      _palette = palette;
      DoubleBuffered = true;
      BackColor = palette.WindowBack;
   }

   /// <summary>
   /// Registers a horizontal hairline divider at the given vertical pixel offset inside the card.
   /// </summary>
   public void AddRowDivider(int y)
   {
      _dividerYs.Add(y);
      Invalidate();
   }

   /// <inheritdoc />
   protected override void OnPaint(PaintEventArgs e)
   {
      Graphics g = e.Graphics;
      g.SmoothingMode = SmoothingMode.AntiAlias;

      var rect = new Rectangle(0, 0, Width - 1, Height - 1);
      using GraphicsPath path = FluentDrawing.CreateRoundedRect(rect, CornerRadius);
      using var fill = new SolidBrush(_palette.CardBack);
      using var border = new Pen(_palette.CardBorder, 1f);
      g.FillPath(fill, path);
      g.DrawPath(border, path);

      using var dividerPen = new Pen(_palette.Divider, 1f);
      foreach(int y in _dividerYs)
      {
         g.DrawLine(dividerPen, DividerInsetX, y, Width - DividerInsetX, y);
      }
   }
}
