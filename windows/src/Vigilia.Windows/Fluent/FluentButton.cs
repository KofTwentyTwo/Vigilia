using System.Drawing.Drawing2D;

namespace Vigilia.Windows;

/// <summary>
/// Windows 11 Fluent rounded button supporting both primary accent and secondary neutral styles.
/// </summary>
internal sealed class FluentButton : Button
{
   private const int CornerRadius = 6;

   private readonly Win11ThemePalette _palette;
   private readonly bool _isPrimary;
   private bool _hovered;

   /// <summary>
   /// Initializes a new <see cref="FluentButton"/>.
   /// </summary>
   public FluentButton(Win11ThemePalette palette, bool isPrimary)
   {
      _palette = palette;
      _isPrimary = isPrimary;
      FlatStyle = FlatStyle.Flat;
      FlatAppearance.BorderSize = 0;
      Cursor = Cursors.Hand;
      BackColor = palette.WindowBack;
   }

   /// <inheritdoc />
   protected override void OnMouseEnter(EventArgs e)
   {
      base.OnMouseEnter(e);
      _hovered = true;
      Invalidate();
   }

   /// <inheritdoc />
   protected override void OnMouseLeave(EventArgs e)
   {
      base.OnMouseLeave(e);
      _hovered = false;
      Invalidate();
   }

   /// <inheritdoc />
   protected override void OnPaint(PaintEventArgs pevent)
   {
      Graphics g = pevent.Graphics;
      g.SmoothingMode = SmoothingMode.AntiAlias;
      g.Clear(Parent?.BackColor ?? _palette.WindowBack);

      var rect = new Rectangle(0, 0, Width - 1, Height - 1);
      using GraphicsPath path = FluentDrawing.CreateRoundedRect(rect, CornerRadius);

      Color fillCol = _isPrimary
         ? (_hovered ? _palette.AccentHover : _palette.Accent)
         : (_hovered ? _palette.ControlHoverBack : _palette.ControlBack);
      Color textCol = _isPrimary ? _palette.AccentText : _palette.PrimaryText;

      using var fill = new SolidBrush(fillCol);
      g.FillPath(fill, path);

      if(!_isPrimary)
      {
         using var border = new Pen(_palette.ControlBorder, 1f);
         g.DrawPath(border, path);
      }

      TextRenderer.DrawText(
         g,
         Text,
         Font,
         rect,
         Enabled ? textCol : _palette.SecondaryText,
         TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
   }
}
