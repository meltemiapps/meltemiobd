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

## Store setup (21 December 2026)
- Source public at https://github.com/meltemiapps/meltemiobd (GPLv3).
- Web pages live: https://meltemiapps.co.uk/meltemiobd/ with privacy and support pages, plus a card on the home page.
- Build 1.0.0 (3) uploaded and processed. TestFlight group "Internal" (automatic distribution) with developer@meltemiapps.co.uk, builds 2 and 3.
- App Privacy: "Data Not Collected", published, privacy policy URL set.
- Age rating 4+. Categories Utilities and Reference. Subtitle set. No third-party content.
- Free, 174 countries (no China mainland), not on Mac or Vision Pro, manual release.
- Version 1.0.0: description, keywords, promo text, support and marketing URLs, copyright, review notes and contact, build 3 attached.
- Screenshots: iPhone 6.3" (docs/appstore/screenshots/iphone-6.3), iPad 13", Apple Watch.
- Nothing submitted to App Review.
