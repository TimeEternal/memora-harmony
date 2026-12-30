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
  static readonly INK_MUTED: string = '#676C77';
  static readonly INK_DISABLED: string = '#676C77';
  static readonly INK_ON_DARK: string = '#FFFFFF';
  static readonly BG_DISABLED: string = '#E5E7EB';

  // Semantic Typography Scale (vp)
  static readonly FONT_CAPTION: number = 12;
  static readonly FONT_BODY_SM: number = 13;
  static readonly FONT_BODY: number = 14;
  static readonly FONT_TITLE_SM: number = 15;
  static readonly FONT_TITLE: number = 17;
  static readonly FONT_HERO: number = 22;
  static readonly LINE_HEIGHT_CAPTION: number = 17;
  static readonly LINE_HEIGHT_BODY: number = 21;

  // Signature Micro-Accents (Used with strict restraint)
  static readonly ACCENT_CORAL: string = '#F43F5E';
  static readonly ACCENT_CORAL_SOFT: string = '#FFF1F2';
  static readonly ACCENT_MINT: string = '#0D9488';
  static readonly MINT_TEXT: string = '#0F766E';
  static readonly CORAL_TEXT: string = '#BE123C';
  static readonly ACCENT_MINT_SOFT: string = '#E6F7F5';
  static readonly ACCENT_AMBER: string = '#D97706';
  static readonly ACCENT_AMBER_SOFT: string = '#FEF3C7';
  static readonly ACCENT_VIOLET: string = '#7C3AED';
  static readonly ACCENT_VIOLET_SOFT: string = '#F3EEFF';
  static readonly ACCENT_BLUE: string = '#2563EB';
  static readonly ACCENT_BLUE_SOFT: string = '#EFF6FF';

  // Radar and voice overlay
  static readonly BORDER_FROST: string = '#F0FFFFFF';
  static readonly BG_VOICE_GLASS: string = '#CCFFFFFF';
  static readonly INK_MUTED_ON_DARK: string = '#A1A6B3';
  static readonly CORAL_ON_DARK: string = '#FF6B81';
  static readonly MINT_ON_DARK: string = '#5EEAD4';
  static readonly BG_STAT_ON_DARK: string = '#1FFFFFFF';
  static readonly RADAR_START: string = '#121420';
  static readonly RADAR_MIDDLE: string = '#1D1930';
  static readonly RADAR_END: string = '#122226';
  static readonly BORDER_ON_DARK: string = '#26FFFFFF';
  static readonly SHADOW_RADAR: string = '#2B12131A';
  static readonly ACTION_HEIGHT: number = 44;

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
