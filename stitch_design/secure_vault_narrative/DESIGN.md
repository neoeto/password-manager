---
name: Secure Vault Narrative
colors:
  surface: '#031427'
  surface-dim: '#031427'
  surface-bright: '#2a3a4f'
  surface-container-lowest: '#000f21'
  surface-container-low: '#0b1c30'
  surface-container: '#102034'
  surface-container-high: '#1b2b3f'
  surface-container-highest: '#26364a'
  on-surface: '#d3e4fe'
  on-surface-variant: '#bcc9c6'
  inverse-surface: '#d3e4fe'
  inverse-on-surface: '#213145'
  outline: '#879391'
  outline-variant: '#3d4947'
  surface-tint: '#6bd8cb'
  primary: '#6bd8cb'
  on-primary: '#003732'
  primary-container: '#29a195'
  on-primary-container: '#00302b'
  inverse-primary: '#006a61'
  secondary: '#bcc7de'
  on-secondary: '#263143'
  secondary-container: '#3e495d'
  on-secondary-container: '#aeb9d0'
  tertiary: '#7bd0ff'
  on-tertiary: '#00354a'
  tertiary-container: '#009bd1'
  on-tertiary-container: '#002d40'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#89f5e7'
  primary-fixed-dim: '#6bd8cb'
  on-primary-fixed: '#00201d'
  on-primary-fixed-variant: '#005049'
  secondary-fixed: '#d8e3fb'
  secondary-fixed-dim: '#bcc7de'
  on-secondary-fixed: '#111c2d'
  on-secondary-fixed-variant: '#3c475a'
  tertiary-fixed: '#c4e7ff'
  tertiary-fixed-dim: '#7bd0ff'
  on-tertiary-fixed: '#001e2c'
  on-tertiary-fixed-variant: '#004c69'
  background: '#031427'
  on-background: '#d3e4fe'
  surface-variant: '#26364a'
typography:
  headline-lg:
    fontFamily: Manrope
    fontSize: 32px
    fontWeight: '700'
    lineHeight: 40px
    letterSpacing: -0.02em
  headline-md:
    fontFamily: Manrope
    fontSize: 24px
    fontWeight: '600'
    lineHeight: 32px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Manrope
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
    letterSpacing: '0'
  body-sm:
    fontFamily: Manrope
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
    letterSpacing: '0'
  label-caps:
    fontFamily: Manrope
    fontSize: 12px
    fontWeight: '700'
    lineHeight: 16px
    letterSpacing: 0.05em
  mono-password:
    fontFamily: Space Grotesk
    fontSize: 18px
    fontWeight: '500'
    lineHeight: 24px
    letterSpacing: 0.1em
rounded:
  sm: 0.25rem
  DEFAULT: 0.5rem
  md: 0.75rem
  lg: 1rem
  xl: 1.5rem
  full: 9999px
spacing:
  base: 8px
  xs: 4px
  sm: 12px
  md: 16px
  lg: 24px
  xl: 32px
  margin-mobile: 20px
  gutter: 16px
---

## Brand & Style

The brand personality of this design system is **Impenetrable, Intelligent, and Streamlined**. It aims to evoke a sense of absolute digital safety while maintaining a frictionless user experience. The target audience includes privacy-conscious professionals and tech-savvy individuals who prioritize security without sacrificing modern aesthetics.

The design style follows a **Corporate Modern** approach with subtle **Glassmorphism** accents. This combination leverages the reliability of structured layouts with the futuristic, premium feel of translucent surfaces. The UI should feel like a high-end digital vault—clean, focused, and high-performance.

## Colors

The color palette is anchored in **Deep Teals and Slate Blues** to communicate institutional trust and stability. 

- **Primary (Teal):** Used for primary actions and success states, representing a "go" signal within a secure environment.
- **Secondary (Slate):** Used for surface backgrounds and containers to create a layered, multi-dimensional depth.
- **Tertiary (Sky):** Reserved for information cues and secondary interactive elements like visibility toggles.
- **Background:** A near-black navy ensures maximum contrast for readability and a sophisticated "night mode" aesthetic that reduces eye strain during sensitive tasks.

## Typography

**Manrope** is selected for its refined, geometric qualities that feel both human and technical. It provides exceptional legibility at small sizes, which is critical for viewing complex login credentials.

For password display, **Space Grotesk** is introduced as a secondary monospaced font. This ensures that ambiguous characters (like 'i', 'L', '1', and '0', 'O') are easily distinguishable, reducing user error during manual entry. A clear hierarchy is maintained by using uppercase labels for metadata and bold weights for primary navigation headers.

## Layout & Spacing

This design system utilizes a **8px soft grid** to ensure mathematical harmony across all components. For mobile layouts, a **fluid grid** is employed with 20px side margins and 16px gutters between cards.

Spacing should be used to group related information; for instance, the gap between a form label and its input field is 8px (base), while the gap between separate form sections is 32px (xl). This generous use of vertical whitespace prevents the interface from feeling cluttered, reinforcing a sense of calm and control.

## Elevation & Depth

Visual hierarchy is achieved through **Tonal Layers** supplemented by **Backdrop Blurs**. Rather than traditional heavy shadows, depth is communicated by slightly lightening the surface color of elements as they "rise" closer to the user.

- **Level 0 (Background):** Deepest navy (#020617).
- **Level 1 (Cards/Inputs):** Subtle slate (#0F172A) with a 1px inner border of #1E293B.
- **Level 2 (Modals/Popovers):** Slate (#1E293B) with a soft ambient shadow (0px 8px 24px rgba(0,0,0,0.5)) and a 20px backdrop blur to maintain context of the layer beneath.

This "vault layering" approach makes the UI feel structural and physically secure.

## Shapes

The shape language uses **Rounded (Level 2)** corners to soften the professional tone, making the app feel approachable yet precise. 

- **Standard Components (Inputs, Buttons):** 0.5rem (8px) radius.
- **Containers (Cards, Bottom Sheets):** 1rem (16px) radius for a more pronounced "pod" look.
- **Status Pills:** Fully rounded (pill-shaped) to distinguish them from interactive buttons.

Edges are always crisp, and borders should never exceed 1.5px in width to maintain a high-density, modern feel.

## Components

### Buttons
Primary buttons use a solid Teal fill with white text. Secondary buttons use an outlined style with a 1px Slate border. All buttons have a minimum height of 48px to ensure touch-target accessibility.

### Form Inputs
Inputs are the core of the experience. They feature a dark background slightly lighter than the main UI. 
- **Visibility Toggle:** An "eye" icon is placed in the trailing edge of password fields, using the Tertiary Sky color when active.
- **Focus State:** When an input is active, the border transitions to the Primary Teal with a subtle outer glow.

### Cards
Cards for individual password entries should feature a 3-dot "more" menu and a prominent brand icon (e.g., Google, GitHub). The background should be Level 1 Slate with high-contrast white text for the account name and neutral slate for the username.

### Secure Icons
Icons must use a **Duotone** style or a consistent 2px stroke weight with rounded caps. Symbols like locks, shields, and keys should have a "thick" appearance to suggest sturdiness and protection.

### Strength Meter
A dynamic 4-segment bar positioned immediately below new password inputs. It transitions from Red (Weak) to Orange, Yellow, and finally Primary Teal (Secure), providing instant visual feedback.