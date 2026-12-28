# HeliosFlow design reference

Source: the three original images in `source`.

## What is here
- `app-store/AppStoreIcon-1024.png`: App Store icon, square, no transparency. Apple applies the rounded corners.
- `apple/Assets.xcassets`: AppIcon (iOS light, dark, tinted; all Mac sizes), Logo, WallpaperAegean, WallpaperLight, WallpaperDark and a `Colors` namespace. Not yet compiled in Xcode.
- `logo/`: original glass logo as PNG with transparent corners, a redrawn vector version, and a one-colour white mark.
- `wallpaper/`: three moods in iPhone, iPad portrait, iPad landscape and Mac sizes.
- `ui-reference/screens`: every section on iPhone, iPad and Mac. `ui-reference/web`: the same design in HTML, CSS and SVG, with `design-tokens.json`.

## Colours
| Name | Hex | Use |
|---|---|---|
| Sky | #266287 | top of the background |
| Teal | #52A1B3 | background highlight |
| Navy | #123552 | middle of the background |
| Deep | #13263F | bottom of the background |
| Card | #2C4E6B at 72% | glass cards, blurred behind |
| Ink / Soft | #F5FAFD / #BFD3E2 | main text / secondary text |
| Amber | #FFB454 | positive conductor, solar, selected tab icon |
| Cyan | #7FDCF2 | negative conductor |
| Ok / Alert | #5FE08D / #FF8F7A | check passes / needs work |

## Layout
- Five sections: Circuit Studio, Calculator, GPS and Sun, Smart Home, Build Guides.
- iPhone: single column, bottom tab bar. iPad and Mac (900 pt and wider): 224 pt sidebar and two columns.
- Cards: 20 pt corners, 16 pt padding, 14 pt gaps, 1 pt light border. Touch targets at least 44 pt.
- Type: system font (SF Pro). Title 30 to 42 pt bold, card title 18 pt semibold, body 16 pt, smallest 12 pt in the tab bar.
- Put text on cards or on a navy overlay, never straight on the light areas of the wallpaper.
- Stop the moving current when Reduce Motion is on.

## Corrections to the supplied UI picture
- It shows a wire running from the panels straight to the battery. All panel current must pass through the charge controller, so that wire is gone.
- It has no fuse between battery and inverter. One is added.
- It labels every cable 4 AWG. A 5,000 W inverter on 48 V draws about 113 A, so the battery cables need about 1/0 AWG with the usual 25% margin.
- Its figures are illustrative: 15.4 kWh cannot carry an 11.5 kWh daily load for 3.2 days.
- It shows HomeKit as connected. The reference shows "Not connected" until the app really is.
- "Code safe" became "sizing checks pass", because an app cannot certify compliance with an electrical code.

## Notes on the reference
`ui-reference/web/engine.js` holds simplified planning formulas so that the screens show consistent numbers. Treat them as sample logic; SolarCore and its tests are the authority. The logo inside the wallpaper picture differs from the icon file, so the icon file is used everywhere.
