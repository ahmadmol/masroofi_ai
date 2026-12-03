# نظام تصميم «مصروفي» — Masroofi Design System

Masroofi's design language merges two of the author's apps:

| From **Ihsan (Zad)** — Kotlin/Compose | From **School** — Flutter |
| --- | --- |
| Deep emerald hero `#073028`, gold accents `#C4A568 / #E4C78E` | 1px hairline borders instead of heavy elevation |
| Warm cream canvas `#F7F5EF`, charcoal dark mode `#0F1213 / #181C1E` | 3-stop gradient on hero + primary buttons, brand glow shadow |
| Liquid-glass recipe: white sheen 0.10→0.02 + alpha border | Floating pill bottom navigation with capsule highlight |
| Tinted icon containers (accent @ 0.10 / 0.16 dark) | Soft-fill status badges, heavy (w700) money figures |
| Geometric halo/ring + 8-point star ornament | Cairo font, entrance fade+slide 360ms easeOutCubic, reduce-motion aware |

## Tokens — `lib/core/design_system/tokens/`

- `app_colors.dart` — brand (`brandDeep`, `brand`, `brand400`, `mint`, `gold*`) + light/dark `ColorScheme` with **flat containers** (no seed tint).
- `finance_colors.dart` — `ThemeExtension` → `context.finance`: `income/expense/transfer/warning/gold` + `*Soft`, `textMuted`, `textFaint`, `surfaceMint`, `surfaceWarm`, `heroGradient`, `brandGradient`, `glassFill/glassBorder`, `cardShadow`.
- `app_typography.dart` — Cairo (bundled in `assets/fonts`, OFL), scale 11→44, `moneyHero` (32/w700, tabular), `moneyStat`, `eyebrow`.
- `app_spacing.dart` (4…48), `app_radius.dart` (8/12/16/20/24/28/pill), `app_shadows.dart` (`card`, `raised`, `hero`, `glow(color)`, `navigation`), `app_motion.dart` (`fast 160`, `normal 240`, `slow/entrance 360`, `stagger 45`, `AppMotion.reduced(context)`).

Radii in practice: inputs 12 · cards 20 · hero 28 · sheets 32 · chips pill.

## Components — `lib/core/design_system/components/`

| Component | Use |
| --- | --- |
| `AppCard` | Every content card (surface, 1px border, faint shadow, radius 20, optional `onTap`/`gradient`). |
| `AppBalanceCard` | Emerald hero with pattern, gold eyebrow, big balance, month income/expense split. |
| `GlassSurface` | Frosted overlay (voice card, floating panels). Falls back to opaque when reduce-motion. |
| `AppNavigationBar` + `VoiceOrbButton` | Floating pill nav, central emerald orb with gold ring + pulse. |
| `AppButton.filled/tonal/outlined/text/danger` | `filled` = gradient + glow. |
| `AppIconTile` | Tinted icon box/circle. |
| `AppSectionHeader` | Section title + subtitle + "عرض الكل". |
| `AppStatusBadge(tone:)` | Soft pill badges: neutral/brand/income/expense/transfer/warning/gold. |
| `AppProgressBar` | Budget bars; turns warning ≥85%, expense ≥100%. |
| `FadeSlideIn(index:)` | Staggered entrance for list items. |
| `HeroPatternPainter` | Rings + halo + gold star ornament. |
| `AmountText` | Money with RTL-safe direction and income/expense colouring. |
| `AppEmptyState`, `AppErrorState`, `AppLoadingState`, `AppBottomSheet`, `FinanceMetricCard`, `SettingsTiles` | Standard states & sheets. |

## Rules

1. Never hard-code colours in features — use `Theme.of(context).colorScheme` or `context.finance`.
2. Money: always `AmountText`/`MoneyFormatter`; figures w700, tabular.
3. Depth = border + faint shadow. Gradients only for the hero, primary CTA and voice orb.
4. Icons sit in `AppIconTile`; badges are soft-fill, never solid.
5. Pages: horizontal padding 16, section gap 16–20, bottom padding ≥ 120 (floating nav).
6. Respect `AppMotion.reduced(context)`; entrance animations via `FadeSlideIn`.
7. Arabic first: RTL, letter-spacing 0, `EdgeInsetsDirectional`/`AlignmentDirectional`.
