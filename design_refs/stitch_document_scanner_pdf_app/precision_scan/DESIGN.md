---
name: Precision Scan
colors:
  surface: '#f8f9fa'
  surface-dim: '#d9dadb'
  surface-bright: '#f8f9fa'
  surface-container-lowest: '#ffffff'
  surface-container-low: '#f3f4f5'
  surface-container: '#edeeef'
  surface-container-high: '#e7e8e9'
  surface-container-highest: '#e1e3e4'
  on-surface: '#191c1d'
  on-surface-variant: '#434655'
  inverse-surface: '#2e3132'
  inverse-on-surface: '#f0f1f2'
  outline: '#737686'
  outline-variant: '#c3c6d7'
  surface-tint: '#0053db'
  primary: '#004ac6'
  on-primary: '#ffffff'
  primary-container: '#2563eb'
  on-primary-container: '#eeefff'
  inverse-primary: '#b4c5ff'
  secondary: '#00687a'
  on-secondary: '#ffffff'
  secondary-container: '#57dffe'
  on-secondary-container: '#006172'
  tertiary: '#943700'
  on-tertiary: '#ffffff'
  tertiary-container: '#bc4800'
  on-tertiary-container: '#ffede6'
  error: '#ba1a1a'
  on-error: '#ffffff'
  error-container: '#ffdad6'
  on-error-container: '#93000a'
  primary-fixed: '#dbe1ff'
  primary-fixed-dim: '#b4c5ff'
  on-primary-fixed: '#00174b'
  on-primary-fixed-variant: '#003ea8'
  secondary-fixed: '#acedff'
  secondary-fixed-dim: '#4cd7f6'
  on-secondary-fixed: '#001f26'
  on-secondary-fixed-variant: '#004e5c'
  tertiary-fixed: '#ffdbcd'
  tertiary-fixed-dim: '#ffb596'
  on-tertiary-fixed: '#360f00'
  on-tertiary-fixed-variant: '#7d2d00'
  background: '#f8f9fa'
  on-background: '#191c1d'
  surface-variant: '#e1e3e4'
typography:
  display-sm:
    fontFamily: Inter
    fontSize: 36px
    fontWeight: '700'
    lineHeight: 44px
    letterSpacing: -0.02em
  display-sm-mobile:
    fontFamily: Inter
    fontSize: 28px
    fontWeight: '700'
    lineHeight: 36px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: '600'
    lineHeight: 32px
    letterSpacing: -0.015em
  headline-md:
    fontFamily: Inter
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 28px
    letterSpacing: -0.01em
  headline-sm:
    fontFamily: Inter
    fontSize: 18px
    fontWeight: '600'
    lineHeight: 24px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Inter
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
    letterSpacing: 0em
  body-md:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
    letterSpacing: 0em
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
    letterSpacing: 0.01em
  label-lg:
    fontFamily: Inter
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 20px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: 0.02em
  label-sm:
    fontFamily: Inter
    fontSize: 11px
    fontWeight: '500'
    lineHeight: 14px
    letterSpacing: 0.03em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  gutter: 1rem
  margin: 1rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 1rem
  space-lg: 1.5rem
  space-xl: 2rem
---

## Brand & Style

This design system powers an Android document scanner and PDF utility application built for professionals, students, and mobile-first teams who require fast, accurate digitization and document management. The interface evokes trust, precision, and effortless efficiency—borrowing the crisp, high-contrast clarity of modern fintech products and combining it with Material 3's tactile, responsive ergonomics.

The visual language is **Corporate / Modern**, characterized by generous breathing room, pure white elevated surfaces resting on a soft off-white canvas, and disciplined use of color. Primary actions are anchored by a confident royal blue, while active scanning states, OCR highlights, and edge-detection guides are punctuated by vibrant cyan. For the camera viewfinder and document capture flow, the system transitions into a distraction-free dark mode to maximize contrast against physical paper and eliminate visual noise.

## Colors

The palette is anchored in high-contrast clarity for reading, organizing, and editing documents:

- **Primary (`#2563EB`)**: Deep Royal Blue reserved for primary CTAs (e.g., "Scan Document", "Export PDF"), active navigation indicators, and key interactive states.
- **Secondary (`#06B6D4`)**: Vibrant Cyan used sparingly for real-time edge-detection bounding boxes, OCR text-selection highlights, progress indicators, and smart-action badges.
- **Neutral Canvas (`#F8F9FA`)**: Soft off-white background that reduces eye strain while allowing pure white (`#FFFFFF`) document cards and sheets to stand out cleanly.
- **Text & Ink**: Deep slate (`#0F172A`) for primary headings and body copy, muted slate (`#475569`) for metadata and timestamps, and subtle borders (`#E2E8F0`) for dividers.
- **Scanner Dark Mode**: The camera viewfinder and crop-adjustment screens override the light canvas with a deep charcoal-black (`#090D16`) surface, pure white (`#FFFFFF`) control icons, and `#06B6D4` edge-detection guides for maximum legibility in any lighting condition.

## Typography

**Inter** is used across all typographic roles to establish a crisp, utilitarian, and fintech-grade hierarchy. Its tall x-height and open apertures ensure that file names, page counts, file sizes, and OCR-extracted text remain legible even at compact mobile sizes.

- **Tabular Numerals**: Enable `tabular-nums` on `label-md` and `body-sm` when displaying file sizes (e.g., `2.4 MB`), page counts (`12 pages`), and timestamps so that document lists align cleanly.
- **Responsive Scaling**: On standard Android phones, `display-sm-mobile` (`28px`) replaces `display-sm` (`36px`) for empty-state headers or onboarding titles.

## Layout & Spacing

The layout uses a **fluid grid** tailored for Android's adaptive window size classes:

- **Compact (Mobile, < 600dp)**: 4-column fluid grid with `16px` (`1rem`) outer margins and `16px` (`1rem`) gutters. Document lists stack vertically, while thumbnail grids use 2 columns.
- **Medium (Tablet / Foldable, 600dp–839dp)**: 8-column fluid grid with `24px` (`1.5rem`) outer margins and `16px` (`1rem`) gutters. Document grids expand to 3–4 columns, and bottom sheets transition to centered modal dialogs.
- **Expanded (Large Tablet / Desktop, >= 840dp)**: 12-column fluid grid with `24px` (`1.5rem`) margins. A persistent navigation rail replaces the bottom navigation bar, and PDF previews support side-by-side page inspection.

All internal component padding and element gaps strictly follow the `4px` (`0.25rem`) base rhythm (`space-xs` through `space-xl`).

## Elevation & Depth

Visual hierarchy is achieved through a combination of **tonal layers** and **ambient shadows**:

- **Surface Separation**: The base canvas uses `#F8F9FA`, while interactive document cards, toolbars, and bottom sheets sit on pure `#FFFFFF` surfaces.
- **Ambient Shadows**: Elevated cards and floating action buttons (FABs) use extra-diffused, low-opacity shadows tinted with deep slate (`rgba(15, 23, 42, 0.06)` with `12px` blur and `4px` Y-offset) rather than harsh gray drop shadows.
- **Subtle Borders**: Where two `#FFFFFF` surfaces meet (such as a sticky header over a scrolled list), a `1px` hairline divider in `#E2E8F0` maintains separation without visual heaviness.
- **Viewfinder Overlay**: In the dark-mode camera scanner, depth is communicated via translucent dark scrims (`rgba(9, 13, 22, 0.72)`) and crisp `2px` `#06B6D4` edge-detection outlines.

## Shapes

The design system uses a **Rounded** shape language (`roundedness: 2`), balancing approachable Material 3 geometry with structured precision:

- **Document Cards & Bottom Sheets (`rounded-lg` / `16px`)**: Primary containers, PDF preview cards, and modal bottom sheets use `16px` (`1rem`) corners.
- **Buttons, Inputs & Chips (`rounded` / `8px`)**: Action buttons, text fields, and filter chips use `8px` (`0.5rem`) corners, except for the primary Floating Action Button (FAB) which uses a `16px` (`1rem`) squircle.
- **Thumbnails & Badges (`rounded-sm` / `4px`)**: Individual page thumbnails inside a multi-page PDF stack use `4px` corners to echo physical paper.

## Components

- **Buttons**:
  - *Primary*: Solid `#2563EB` fill, `#FFFFFF` label (`label-lg`), `48px` minimum touch height, `8px` corner radius.
  - *Secondary / Tonal*: Soft blue tint (`#EFF6FF`) fill with `#2563EB` text.
  - *Scan FAB*: `56px` squircle (`16px` radius) in `#2563EB` with `#FFFFFF` camera icon and ambient shadow.
- **Chips**: Filter chips (e.g., "All Docs", "Receipts", "ID Cards", "Signed") use `8px` radius, `1px` `#E2E8F0` border when unselected, and `#EFF6FF` fill with `#2563EB` text and border when selected.
- **Lists**: Document list items feature a `48x64px` page thumbnail on the left, document title (`body-lg`, `#0F172A`), metadata (`body-sm`, `#475569`, tabular numerals), and a trailing overflow menu icon.
- **Checkboxes & Radio Buttons**: `20px` hit-target visuals within a `48px` touch area; `#2563EB` fill with `#FFFFFF` checkmark when active, `#94A3B8` outline when inactive.
- **Input Fields**: Outlined style with `#FFFFFF` fill, `1px` `#CBD5E1` border (`8px` radius), transitioning to `2px` `#2563EB` border on focus.
- **Cards**: Pure `#FFFFFF` surface on `#F8F9FA` background, `16px` corner radius, `16px` (`space-md`) internal padding, and subtle ambient shadow.
- **Camera Viewfinder & Edge Detection**: Full-bleed dark mode (`#090D16`) with a `#06B6D4` (`2px`) dynamic polygon overlay that snaps to detected document corners, paired with a centered `#FFFFFF` shutter ring and quick-toggle pills for Flash, Auto-Crop, and Batch Mode.