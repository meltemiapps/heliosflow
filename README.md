# HeliosFlow

Design, check and learn to build an off-grid solar system. For iPhone, iPad, Mac and the web. Free, open source, works offline, no tracking.

- **Circuit studio:** a live schematic with animated power flow hour by hour, a step-by-step wiring playback, and a safety view where you can remove a fuse and see what goes wrong.
- **Calculator:** loads, battery bank, array, inverter and surge, MPPT string limits with cold-weather voltage (NEC 690.7), cable size and voltage drop, fuses, and capacitor pre-charge.
- **GPS and sun:** tilt and direction for any place, sun hours by month, local voltage and wiring rules, all from data inside the app.
- **Smart home:** a Home Assistant package with energy totals and an Apple Home bridge, ESPHome files for JK, JBD and Daly batteries, Modbus RTU requests, and live readings from a Victron GX over Modbus TCP (Apple app only).
- **Guides**, plus export as PDF, SVG, CSV and JSON. Design files open in both versions.

Results are planning estimates. Have a qualified electrician check a design against your local rules before you build.

## Parts

| Folder | Contents |
| --- | --- |
| `Sources/SolarCore` | All calculations, and the shared data in `Resources` |
| `App`, `UITests` | SwiftUI app for iOS, iPadOS and macOS 26 or later |
| `web` | Web app without dependencies. `src/core.js` repeats SolarCore in JavaScript |
| `design`, `tools` | Artwork, `generate_assets.sh`, and `build_data.py`, which rebuilds the climate, country and voltage data |

`web/test/vectors.json` holds SolarCore's answers for six systems. The Swift and JavaScript tests both have to match it. After a deliberate change, write it again with `HELIOS_WRITE_VECTORS=1 swift test`.

## Build and test

Needs Xcode 27, XcodeGen and Node 22. The scripts keep every build file on the P310-01 disk; change `scripts/env.sh` for another Mac.

```bash
scripts/test.sh                    # unit tests, web tests and build, app builds
scripts/uitest.sh "Basket iPhone"  # screen tests on one existing simulator
scripts/ship-testflight.sh ios     # archive, check and upload to TestFlight; or mac
cd web && npm start                # the web app on http://localhost:8737
```

`web/dist` is a static site: put it on any HTTPS host. `scripts/publish-web.sh` puts it on GitHub Pages: https://meltemiapps.github.io/heliosflow/

## Data

Sunshine and temperatures: NASA POWER, 2001 to 2025. Country outlines: Natural Earth. Voltages and plugs: IEC World Plugs, through Wikipedia (CC BY-SA 4.0).

## Licence

Source: https://github.com/meltemiapps/heliosflow

GNU General Public License, version 3 or later: see `LICENSE`. `COPYING.APPSTORE.md` adds a permission that lets the app be distributed through app stores. No warranty. See also `PRIVACY.md`.
