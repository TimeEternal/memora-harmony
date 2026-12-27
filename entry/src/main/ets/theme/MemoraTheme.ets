/**
 * Memora (拾忆) Flagship Design Tokens
 * Aesthetic: Xiaohongshu 2-column masonry x Dewu crisp monochrome x Zhihu scannable clarity.
 */
export class MemoraTheme {
  // Surfaces
  static readonly BG_CANVAS: string = '#F5F6F8';
  static readonly BG_CARD: string = '#FFFFFF';
  static readonly BG_SUBTLE: string = '#F0F1F4';
  static readonly BG_OVERLAY_FROST: string = '#E6FFFFFF';
  static readonly BG_DARK_GLASS: string = '#88141414';

  // Borders & Dividers
  static readonly BORDER_HAIRLINE: string = '#ECEEF2';
  static readonly BORDER_STRONG: string = '#E2E4EA';

  // Ink Typography
  static readonly INK_PRIMARY: string = '#141414';
  static readonly INK_SECONDARY: string = '#5C606B';
  static readonly INK_MUTED: string = '#8C909C';
  static readonly INK_ON_DARK: string = '#FFFFFF';

  // Signature Micro-Accents (Used with strict restraint)
  static readonly ACCENT_CORAL: string = '#FF3B5C';
  static readonly ACCENT_CORAL_SOFT: string = '#FFF0F3';
  static readonly ACCENT_MINT: string = '#00B8A9';
  static readonly ACCENT_MINT_SOFT: string = '#E8F8F6';
  static readonly ACCENT_AMBER: string = '#D97706';
  static readonly ACCENT_AMBER_SOFT: string = '#FEF3C7';
  static readonly ACCENT_VIOLET: string = '#6D28D9';
  static readonly ACCENT_VIOLET_SOFT: string = '#EDE9FE';
  static readonly ACCENT_BLUE: string = '#2563EB';
  static readonly ACCENT_BLUE_SOFT: string = '#EFF6FF';

  // Radii
  static readonly RADIUS_CARD: number = 14;
  static readonly RADIUS_SHEET: number = 26;
  static readonly RADIUS_PILL: number = 999;
  static readonly RADIUS_SMALL: number = 8;

  // Spacing
  static readonly PAGE_PADDING: number = 14;
  static readonly GRID_GAP: number = 10;
}
