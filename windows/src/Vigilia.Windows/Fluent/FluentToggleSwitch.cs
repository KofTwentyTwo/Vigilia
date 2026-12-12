using System.ComponentModel;
using System.Drawing.Drawing2D;

namespace Vigilia.Windows;

/// <summary>
/// Windows 11 Fluent pill toggle switch with keyboard support, accessible On/Off label, and accent highlight.
/// </summary>
internal sealed class FluentToggleSwitch : Control
{
   private const int ControlWidth = 82;
   private const int ControlHeight = 24;
   private const int TrackWidth = 42;
   private const int TrackHeight = 20;
   private const int TrackRadius = 10;
   private const int KnobSize = 12;
   private const int KnobInset = 4;
   private const int LabelGap = 8;

   private readonly Win11ThemePalette _palette;
   private bool _checked;
   private bool _hovered;

   /// <summary>
   /// Initializes a new <see cref="FluentToggleSwitch"/>.
   /// </summary>
   public FluentToggleSwitch(Win11ThemePalette palette, bool initialChecked)
   {
      _palette = palette;
      _checked = initialChecked;
      SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Selectable, true);
      Size = new Size(ControlWidth, ControlHeight);
      BackColor = palette.CardBack;
      Cursor = Cursors.Hand;
      TabStop = true;
   }

   /// <summary>
   /// Gets or sets whether the toggle switch is enabled.
   /// </summary>
   [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
   public bool Checked
   {
      get => _checked;
      set
      {
         if(_checked != value)
         {
            _checked = value;
            Invalidate();
         }
      }
   }

   /// <inheritdoc />
   protected override void OnClick(EventArgs e)
   {
      base.OnClick(e);
      Focus();
      Checked = !Checked;
   }

   /// <inheritdoc />
   protected override void OnKeyDown(KeyEventArgs e)
   {
      base.OnKeyDown(e);
      if(e.KeyCode is Keys.Space or Keys.Enter)
      {
         Checked = !Checked;
         e.Handled = true;
      }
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
   protected override void OnPaint(PaintEventArgs e)
   {
      Graphics g = e.Graphics;
      g.SmoothingMode = SmoothingMode.AntiAlias;
      g.Clear(_palette.CardBack);

      string statusText = _checked ? "On" : "Off";
      var labelRect = new Rectangle(0, 0, Width - TrackWidth - LabelGap, Height);
      TextRenderer.DrawText(
         g,
         statusText,
         Font,
         labelRect,
         _palette.SecondaryText,
         TextFormatFlags.Right | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);

      int trackX = Width - TrackWidth - 1;
      int trackY = (Height - TrackHeight) / 2;
      var trackRect = new Rectangle(trackX, trackY, TrackWidth, TrackHeight);
      using GraphicsPath trackPath = FluentDrawing.CreateRoundedRect(trackRect, TrackRadius);

      if(_checked)
      {
         using var fill = new SolidBrush(_hovered ? _palette.AccentHover : _palette.Accent);
         g.FillPath(fill, trackPath);
         using var knobBrush = new SolidBrush(_palette.AccentText);
         g.FillEllipse(knobBrush, trackX + TrackWidth - KnobSize - KnobInset, trackY + KnobInset, KnobSize, KnobSize);
      }
      else
      {
         using var fill = new SolidBrush(_hovered ? _palette.ControlHoverBack : _palette.ControlBack);
         using var border = new Pen(_palette.ToggleOffBorder, 1.25f);
         g.FillPath(fill, trackPath);
         g.DrawPath(border, trackPath);
         using var knobBrush = new SolidBrush(_palette.ToggleOffKnob);
         g.FillEllipse(knobBrush, trackX + KnobInset, trackY + KnobInset, KnobSize, KnobSize);
      }
   }
}
