# Sideband

A self-contained iPhone app that reads a WHOOP band's Bluetooth heart-rate
broadcast directly on the phone (no laptop, no subscription) and logs it locally.

SwiftUI + CoreBluetooth + SQLite. It reads the standard BLE Heart Rate Service
(0x180D / 0x2A37) and Battery Service (0x180F). It is HR-only by design: the
band's broadcast R-R intervals are too noisy for HRV, so Sideband does live HR,
HR history, workout tagging, and a resting-HR estimate.

## What's here

```
project.yml                 XcodeGen spec (the .xcodeproj is generated, not committed)
Sources/
  SidebandApp.swift         @main entry
  Models/HRParser.swift     parses the 0x2A37 characteristic
  Store/Database.swift      local SQLite (samples + workouts)
  BLE/BandManager.swift     CoreBluetooth central, connect + notifications
  Views/                    Live, History (Swift Charts), Workouts
.github/workflows/build.yml CI: builds an unsigned .ipa on a macOS runner
```

## Build without a Mac (GitHub Actions)

1. Push this project to a GitHub repo.
2. The `build` workflow runs on every push (or trigger it manually under the
   Actions tab). It installs XcodeGen, generates the Xcode project, builds the
   app unsigned, and uploads `Sideband-unsigned.ipa` as a workflow artifact.
3. Download that artifact from the workflow run.

## Install on your iPhone (SideStore)

SideStore re-signs the app with your own Apple ID and refreshes the 7-day
certificate over Wi-Fi, so you never need a Mac after setup.

1. Set up SideStore on your iPhone (one-time, follow sidestore.io).
2. Open the downloaded `Sideband-unsigned.ipa` in SideStore and install it.
3. Launch Sideband, allow Bluetooth, and make sure the band's HR broadcast is on.

A paid Apple Developer account ($99/year) gives 1-year certs instead of the
7-day refresh, but it is not required.

## Notes

- Bundle id is `com.rohanmatta.sideband` (change it in `project.yml` if you like).
- Background capture uses the `bluetooth-central` background mode and
  CoreBluetooth state restoration, so iOS keeps the connection alive and
  relaunches the app for Bluetooth events. iOS still throttles background work,
  so overnight capture is good but not guaranteed perfect.
- Deployment target is iOS 16 (for Swift Charts).
- This is a v0 scaffold meant to grow: trends ranges, zones, resting-HR
  baseline/alerts, and export can be ported from the web version next.
