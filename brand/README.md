# Brand assets

## App icon (current)

The R gauge: an R whose leg is a red tach needle, sitting just before the redline.

- `revlog-icon.svg`: the full icon (background included), source for the Swift app's `AppIcon` and sign-in `Logo` in `ios/Revlog/Assets.xcassets`, the Expo `mobile/assets/images/icon.png` and `favicon.png`, and `src/app/apple-icon.png`.
- `revlog-mark.svg`: the mark on transparent, for the Android adaptive foreground and the splash.
- `revlog-mark-mono.svg`: flat white mark, for the Android monochrome (themed) icon.

To regenerate the PNGs after editing an SVG, run from the repo root:

```
node brand/render-icons.mjs
```

The browser tab icon (`src/app/icon.svg`) stays the simple gauge on purpose: it reads better at 16px.

## Previous app icon

`legacy-gauge-icon/` holds the gauge icon exactly as it shipped before the R gauge: the mobile PNGs, the tab `icon.svg`, and the old `apple-icon.tsx` (saved as `.txt` so Next doesn't route it). Its `ios/` folder has the Swift app's old `AppIcon.png` and `Logo.png`: copy them back over `ios/Revlog/Assets.xcassets/AppIcon.appiconset/icon.png` and `Logo.imageset/logo.png`. For the Expo app, copy the PNGs into `mobile/assets/images/`, rename `apple-icon.tsx.txt` to `src/app/apple-icon.tsx` and delete `src/app/apple-icon.png`.
