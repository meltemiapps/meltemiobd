# Release report: MeltemiOBD 1.0.0 (2)

21 December 2026, Mac mini, Xcode 27.2, Swift 6 (strict concurrency, warnings as errors).

## Tests
| Check | Result |
| --- | --- |
| Unit tests (ELM327 parsing, PID formulas, DTC decoding, reminders, JSON export, privacy manifest, demo session) | 36 of 36 on iPhone 17 Pro and iPad Pro 13" |
| UI tests (live demo data, Pro console, clear codes with confirmation, reminders, guide and export) | 5 of 5 on iPhone and iPad |
| iOS and watchOS builds | Succeeded, zero warnings |
| Release archive | `build/MeltemiOBD.xcarchive`, signed by team 6Q7HCLY6C6, watch app embedded |

Rounds: 1) 3 failures (accessibility container hid the protocol badge, reminder dates lost sub-second precision, duplicate alert button match); 2) iPhone green, one iPad-only test step; 3) all green.

## TestFlight
Bundle ID `uk.co.meltemiapps.meltemiobd` registered; App Store Connect record "MeltemiOBD" created (Apple ID 6850050093, SKU `meltemiobd`, English (U.K.)).
Build 1.0.0 (2) uploaded on 21 December 2026; Apple then processes it. Nothing was submitted to App Review.

## Left in App Store Connect
- Add the build to the internal TestFlight group once processing finishes.
- App Privacy: "Data Not Collected". Age rating, screenshots, description, support URL.
- Export compliance is answered in Info.plist (no non-exempt encryption).
- Publish the source before the app is public, as the GPL requires.
