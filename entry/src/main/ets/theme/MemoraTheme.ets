/**
 * Memora (拾忆) Flagship Design Tokens
 * Aesthetic: Warm Alabaster & Obsidian Gallery — crisp editorial clarity with luminous micro-accents.
 */
export class MemoraTheme {
  // Surfaces
  static readonly BG_CANVAS: string = '#F6F5F2';
  static readonly BG_CARD: string = '#FFFFFF';
  static readonly BG_SUBTLE: string = '#EFECE7';
  static readonly BG_OBSIDIAN: string = '#12131A';
  static readonly BG_OBSIDIAN_ELEVATED: string = '#1A1C28';
  static readonly BG_OVERLAY_FROST: string = '#D9FFFFFF';
  static readonly BG_DARK_GLASS: string = '#9912131A';

  // Borders, Dividers & Elevation Shadows
  static readonly BORDER_HAIRLINE: string = '#E8E5DF';
  static readonly BORDER_STRONG: string = '#DDD8CF';
  static readonly SHADOW_CARD: string = '#0F12131A';
  static readonly SHADOW_FLOAT: string = '#2412131A';

  // Ink Typography
  static readonly INK_PRIMARY: string = '#141418';
  static readonly INK_SECONDARY: string = '#575B66';
  static readonly INK_MUTED: string = '#8B8F9A';
  static readonly INK_ON_DARK: string = '#FFFFFF';

  // Signature Micro-Accents (Used with strict restraint)
  static readonly ACCENT_CORAL: string = '#F43F5E';
  static readonly ACCENT_CORAL_SOFT: string = '#FFF1F2';
  static readonly ACCENT_MINT: string = '#0D9488';
  static readonly ACCENT_MINT_SOFT: string = '#E6F7F5';
  static readonly ACCENT_AMBER: string = '#D97706';
  static readonly ACCENT_AMBER_SOFT: string = '#FEF3C7';
  static readonly ACCENT_VIOLET: string = '#7C3AED';
  static readonly ACCENT_VIOLET_SOFT: string = '#F3EEFF';
  static readonly ACCENT_BLUE: string = '#2563EB';
  static readonly ACCENT_BLUE_SOFT: string = '#EFF6FF';

  // Radii
  static readonly RADIUS_CARD: number = 18;
  static readonly RADIUS_SHEET: number = 28;
  static readonly RADIUS_DOCK: number = 32;
  static readonly RADIUS_PILL: number = 999;
  static readonly RADIUS_SMALL: number = 10;

  // Spacing
  static readonly PAGE_PADDING: number = 16;
  static readonly GRID_GAP: number = 12;
  static readonly DOCK_BOTTOM_CLEARANCE: number = 96;
}
