// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// The in-app guide. Honest, brand-neutral advice: no affiliate links, no sponsored picks.

import Foundation

struct GuideItem: Identifiable, Hashable, Sendable {
    var id: String { title }
    let title: String
    let detail: String
    var tag: String? = nil
    var warning = false
}

struct GuideSection: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let symbol: String
    let summary: String
    let groups: [(String, [GuideItem])]

    static func == (lhs: GuideSection, rhs: GuideSection) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum GuideContent {
    static let sections: [GuideSection] = [hardware, services, kit, locations, practices, theory, privacy]

    static let hardware = GuideSection(
        id: "hardware", title: "Top hardware choices", symbol: "cable.connector",
        summary: "Which OBD-II adapters work with iPhone, and which to avoid.",
        groups: [
            ("Recommended Bluetooth LE adapters", [
                GuideItem(title: "Vgate iCar Pro BLE 4.0 (V2.3)", detail: "The adapter MeltemiOBD is tuned for. Bluetooth LE, works with iPhone without system pairing, low standby drain with auto-sleep, and an honest ELM327 v2.x command set. The best value choice.", tag: "Best value"),
                GuideItem(title: "Veepeak OBDCheck BLE / BLE+", detail: "Reliable BLE ELM327-compatible adapters, widely available. The BLE+ version adds better standby power management.", tag: "Reliable"),
                GuideItem(title: "OBDLink CX", detail: "Premium Bluetooth 5 LE adapter with a fast, genuine STN chip and very low sleep current. Costs more; worth it if you use it often.", tag: "Pro pick"),
                GuideItem(title: "What to look for", detail: "\"Bluetooth 4.0\", \"BLE\" or \"Bluetooth 5\" and \"works with iPhone/iOS\" on the box. A power switch or automatic sleep. Reputable seller with returns."),
            ]),
            ("Avoid", [
                GuideItem(title: "Classic Bluetooth 2.1 / 3.0 clones", detail: "Cheap blue \"ELM327 v2.1\" adapters use classic Bluetooth (SPP). iPhones and iPads cannot use classic Bluetooth serial adapters at all, so they will never connect to an iOS app. Many also have fake firmware that skips commands.", warning: true),
                GuideItem(title: "MFi-only adapters with other apps", detail: "Some adapters (for example OBDLink MX+) talk to iPhone over Apple's MFi accessory protocol, which only approved apps can use. Pick a BLE model for MeltemiOBD.", warning: true),
                GuideItem(title: "Wi-Fi adapters", detail: "They work with some apps but take over your Wi-Fi connection. MeltemiOBD uses Bluetooth LE only, which needs no network permission.", warning: true),
            ]),
        ]
    )

    static let services = GuideSection(
        id: "services", title: "When to call a pro", symbol: "person.badge.shield.checkmark",
        summary: "Which jobs suit an app and a dongle, and which need a garage.",
        groups: [
            ("Good DIY jobs", [
                GuideItem(title: "Reading and recording codes", detail: "Read, note and research codes before you visit a garage, so you know what to expect."),
                GuideItem(title: "Checking a fix worked", detail: "Clear codes after a repair and confirm they do not return after a few drives."),
                GuideItem(title: "Live health checks", detail: "Watch coolant temperature, battery voltage and idle speed before a long trip."),
            ]),
            ("Go to a professional", [
                GuideItem(title: "Airbag, ABS and module coding", detail: "These need manufacturer-level tools. An independent specialist for your make, or a main dealer, is the right place.", warning: true),
                GuideItem(title: "Flashing engine light", detail: "A flashing check-engine light means a severe misfire. Drive gently to a garage, or call roadside assistance.", warning: true),
                GuideItem(title: "Brakes, steering and fuel leaks", detail: "Safety-critical systems: always have them checked by a qualified mechanic.", warning: true),
                GuideItem(title: "Auto-electrician", detail: "For battery drain, charging faults and wiring problems that come and go."),
                GuideItem(title: "Roadside assistance cover", detail: "Membership with a breakdown service is worth more than any tool when you are stuck."),
            ]),
        ]
    )

    static let kit = GuideSection(
        id: "kit", title: "Kit & companion kit", symbol: "wrench.and.screwdriver",
        summary: "A sensible toolkit for the driveway and the boot.",
        groups: [
            ("Driveway kit", [
                GuideItem(title: "Nitrile gloves & safety glasses", detail: "Engine fluids are hot, toxic and slippery. Protect skin and eyes first."),
                GuideItem(title: "Torque wrench & socket set", detail: "A 3/8\" drive click-type torque wrench (about 10–80 Nm) and metric sockets 8–19 mm cover most jobs. Wheel nuts need a 1/2\" wrench to the maker's figure."),
                GuideItem(title: "Head torch", detail: "Hands-free light for finding the OBD port and looking under the bonnet."),
                GuideItem(title: "Digital multimeter", detail: "Confirms battery voltage, fuses and sensor wiring. Auto-ranging models are easiest."),
                GuideItem(title: "Smart battery maintainer", detail: "Keeps a stored car's battery healthy and makes diagnosis sessions safe for the battery."),
                GuideItem(title: "Wheel chocks & axle stands", detail: "Never work under a car held only by a jack."),
            ]),
            ("Companion kit for the car", [
                GuideItem(title: "Lithium jump starter", detail: "Restarts a flat battery without a second car. Charge it every few months."),
                GuideItem(title: "Fire extinguisher", detail: "A 1 kg dry powder or foam extinguisher, mounted securely, not loose in the boot."),
                GuideItem(title: "Tyre pressure gauge & inflator", detail: "Correct pressures save fuel and tyres. Check them cold."),
                GuideItem(title: "OBD-II extension cable", detail: "Moves the adapter somewhere easier to reach and safer from your knees."),
                GuideItem(title: "Warning triangle & hi-vis vest", detail: "Required or recommended in many countries."),
            ]),
        ]
    )

    static let locations = GuideSection(
        id: "locations", title: "Locations & conditions", symbol: "car.side",
        summary: "Finding the port and the right conditions for a reliable reading.",
        groups: [
            ("Finding the OBD-II port", [
                GuideItem(title: "Under the dashboard, driver's side", detail: "Usually within 60 cm of the steering wheel, above the pedals or near the bonnet release. It is a 16-pin trapezoid socket."),
                GuideItem(title: "Other common places", detail: "Behind a small cover or the fuse panel, in the centre console, under the ashtray, or on the passenger side in some imports."),
                GuideItem(title: "Fit it carefully", detail: "Push the adapter straight in until it seats. If it sits where your knee can knock it, use an extension cable."),
            ]),
            ("Ignition and engine", [
                GuideItem(title: "Ignition on, engine off", detail: "Best for reading and clearing codes and for checking the resting battery voltage (about 12.4–12.7 V when healthy)."),
                GuideItem(title: "Engine running", detail: "Needed for live data. A charging system should show about 13.7–14.7 V."),
                GuideItem(title: "Never use the app while driving", detail: "Let a passenger watch the screen, or record a drive and look later when parked.", warning: true),
            ]),
            ("Hybrids, EVs and sleep", [
                GuideItem(title: "Auto-sleep", detail: "Hybrids and EVs often put the 12 V system to sleep within minutes. Keep the car in \"ready\" mode or reopen a door to wake it before connecting."),
                GuideItem(title: "Battery drain", detail: "Unplug the adapter if the car will be parked for more than a few days, even with auto-sleep.", warning: true),
            ]),
            ("Safe place to work", [
                GuideItem(title: "Ventilation", detail: "Never run the engine in a closed garage. Exhaust carbon monoxide is odourless and deadly.", warning: true),
                GuideItem(title: "Level ground", detail: "Parking brake on, Park or neutral, wheels chocked."),
                GuideItem(title: "Hot engines", detail: "Never open the coolant cap on a hot engine. Wait until it is cool to the touch.", warning: true),
                GuideItem(title: "Weather", detail: "Cold mornings lower battery voltage readings; heat raises intake temperatures. Compare readings in similar conditions."),
            ]),
        ]
    )

    static let practices = GuideSection(
        id: "practices", title: "Best practices", symbol: "checklist",
        summary: "How to diagnose like a pro, whatever your level.",
        groups: [
            ("Before you clear anything", [
                GuideItem(title: "Record the codes", detail: "Export a report or screenshot the Faults tab first. Cleared codes, and their freeze-frame data, are gone for good."),
                GuideItem(title: "Fix the cause, not the light", detail: "Clearing a code does not repair anything. The light will come back if the fault remains."),
                GuideItem(title: "Readiness monitors reset", detail: "After clearing, the car must re-run its self-tests over several drives. Do not clear just before an MOT or inspection.", warning: true),
            ]),
            ("Reading codes well", [
                GuideItem(title: "Start with the first code", detail: "One fault can cause others. A low voltage code, for example, can trigger communication codes."),
                GuideItem(title: "Check the battery first", detail: "A weak battery causes strange faults. Look at the voltage on the dashboard."),
                GuideItem(title: "Pending codes are early warnings", detail: "A pending code has been seen once. If it shows up again it becomes active and lights the warning lamp."),
                GuideItem(title: "Research make-specific causes", detail: "The same code can have a different common cause on different cars. Owner forums and workshop manuals help."),
            ]),
        ]
    )

    static let theory = GuideSection(
        id: "theory", title: "OBD-II theory", symbol: "book",
        summary: "How on-board diagnostics works, from the plug to the bytes.",
        groups: [
            ("The standard", [
                GuideItem(title: "What OBD-II is", detail: "A standard diagnostic socket and language for emissions-related data. Required on US cars from 1996, and as EOBD on EU petrol cars from 2001 and diesels from 2004."),
                GuideItem(title: "The J1962 connector", detail: "16 pins. Pin 16 is battery +12 V, pins 4 and 5 are ground, pins 6 and 14 are CAN high and low. Other pins carry older protocols."),
                GuideItem(title: "Protocols", detail: "ISO 15765-4 CAN (almost all cars since 2008), ISO 14230 KWP2000, ISO 9141-2, and SAE J1850 PWM/VPW on older US cars. The adapter finds the right one with ATSP0."),
            ]),
            ("Services (modes)", [
                GuideItem(title: "01 Live data", detail: "Current values such as RPM (PID 0C) and coolant temperature (PID 05)."),
                GuideItem(title: "02 Freeze frame", detail: "A snapshot of live data taken when a fault was stored."),
                GuideItem(title: "03 Stored codes", detail: "Confirmed faults that turn on the warning lamp."),
                GuideItem(title: "04 Clear codes", detail: "Erases codes and freeze frames and resets readiness monitors."),
                GuideItem(title: "07 Pending codes", detail: "Faults seen once in the current or last drive cycle."),
                GuideItem(title: "09 Vehicle information", detail: "VIN and calibration IDs."),
            ]),
            ("Decoding", [
                GuideItem(title: "PID formulas", detail: "RPM = ((A×256)+B)/4. Speed = A km/h. Coolant = A−40 °C. Throttle and load = A×100/255 %. Turn on Pro mode to see the raw bytes."),
                GuideItem(title: "Trouble code anatomy", detail: "P0301: P = powertrain (C chassis, B body, U network); 0 = generic (1 = manufacturer); 3 = ignition sub-system; 01 = cylinder 1."),
                GuideItem(title: "The ELM327", detail: "Most adapters use an ELM327-compatible chip. It takes text commands: AT commands set it up (ATZ reset, ATE0 echo off, ATSP0 auto protocol, ATRV voltage), hex commands go to the car."),
            ]),
        ]
    )

    static let privacy = GuideSection(
        id: "privacy", title: "Privacy & GPLv3", symbol: "lock.shield",
        summary: "No tracking, no data collection, free software.",
        groups: [
            ("Zero telemetry", [
                GuideItem(title: "Offline by design", detail: "MeltemiOBD makes no network connections. It talks only to your OBD adapter over Bluetooth LE and to your own Apple Watch."),
                GuideItem(title: "No accounts, ads or analytics", detail: "There are no third-party SDKs, trackers, advertising or crash reporters."),
                GuideItem(title: "Your data stays with you", detail: "Reminders and settings are stored on this device only. A report leaves the device only when you share it yourself."),
            ]),
            ("GNU GPL version 3", [
                GuideItem(title: "Free software", detail: "MeltemiOBD is licensed under the GNU General Public License v3 or later. You may run, study, share and modify it."),
                GuideItem(title: "Copyleft", detail: "If you distribute a modified version, you must release its source under the same licence."),
                GuideItem(title: "No warranty", detail: "The program is provided without warranty of any kind. Always confirm a diagnosis before repairs. Full text in Settings › Licence."),
            ]),
        ]
    )
}
