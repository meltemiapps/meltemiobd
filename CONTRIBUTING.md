# Contributing to MeltemiOBD

Thank you for helping. MeltemiOBD is free software under the GNU GPL version 3 or later, with the App Store permission in `COPYING.APPSTORE.md`.
By sending a contribution you agree that it is licensed under those terms.

## Good first contributions

- **Trouble codes.** Add plain-English entries to `DTCLibrary.known` in `App/Core/DTC.swift`: a title, a severity (`low`, `moderate`, `high`) and practical guidance. Only add what you can back with a workshop manual or the SAE J2012 text, in your own words.
- **Adapters.** If your Bluetooth LE adapter uses other GATT service or characteristic UUIDs, add them to `BLEGATT` in `App/Core/BLELink.swift`, and say which adapter and firmware you tested.
- **PIDs.** New mode 01 PIDs go in `App/Core/PID.swift` with their J1979 formula, a test in `Tests/PIDTests.swift`, and a reply in `DemoELM327`.
- **Guide.** `App/Core/GuideContent.swift`. Keep it honest and brand-neutral: no affiliate links and no paid placement.

## Rules

- No analytics, advertising, crash reporting, accounts, third-party packages or network calls. The app talks only to the OBD adapter and the user's own Apple Watch.
- Swift 6 with strict concurrency; warnings are errors.
- Every change keeps `bash scripts/test.sh` green on iPhone and iPad.
