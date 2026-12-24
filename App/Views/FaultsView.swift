// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

struct FaultsView: View {
    @Environment(OBDManager.self) private var obd
    @AppStorage(AppDefaults.proMode) private var proMode = false
    @State private var confirmClear = false
    @State private var clearResult: OBDManager.ClearResult?

    var body: some View {
        Screen(title: "Faults") {
            if !obd.state.isConnected {
                Label("Connect an adapter or start Demo Mode on the Dashboard to read fault codes.", systemImage: "info.circle")
                    .foregroundStyle(.secondary)
                    .glassCard()
            }
            section("Active codes", subtitle: "Stored emissions faults, the kind that turn on the engine warning light.", codes: obd.activeCodes.filter { !$0.extended }, id: "activeSection")
            section("Pending codes", subtitle: "Seen once. They become active if they happen again.", codes: obd.pendingCodes.filter { !$0.extended }, id: "pendingSection")
            let unitMemory = (obd.activeCodes + obd.pendingCodes).filter(\.extended)
            if !unitMemory.isEmpty {
                section("In the units' own memory", subtitle: "Stored by the engine or gearbox unit itself. These do not always light the engine warning light.", codes: unitMemory, id: "unitMemorySection")
            }
            if !obd.permanentCodes.isEmpty {
                section("Permanent codes", subtitle: "Kept by the car until it confirms the repair on a drive. Clearing does not remove them.", codes: obd.permanentCodes, id: "permanentSection")
            }
            if obd.state.isConnected { CoverageCard(scan: obd.codeScan, reading: obd.isReadingCodes) }

            if let clearResult {
                Label(clearResult.message, systemImage: clearResult.isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(clearResult.isSuccess ? Aegean.good : Aegean.caution)
                    .glassCard()
                    .accessibilityIdentifier("clearResult")
            }

            Button(role: .destructive) { confirmClear = true } label: {
                Label("Clear Codes", systemImage: "trash")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Aegean.critical.opacity(0.8))
            .disabled(!obd.state.isConnected || (obd.activeCodes.isEmpty && obd.pendingCodes.isEmpty))
            .accessibilityIdentifier("clearCodesButton")

            Text("Clearing erases the codes and their freeze-frame data and resets the readiness monitors. Record the codes first and fix the cause, or the code comes back. Clear with the engine off and the ignition on.")
                .font(.footnote).foregroundStyle(.secondary)
            Text("It only reaches the units listed under What was checked. ABS, airbag, lamp, brake-light and driver-assist messages on your dashboard cannot be cleared from here.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .toolbar {
            Button("Read again", systemImage: "arrow.clockwise") { Task { await obd.readCodes() } }
                .disabled(!obd.state.isConnected || obd.isReadingCodes)
                .accessibilityIdentifier("readCodesButton")
        }
        .alert("Clear all fault codes?", isPresented: $confirmClear) {
            Button("Clear Codes", role: .destructive) {
                Task {
                    clearResult = await obd.clearCodes()
                }
            }
            .accessibilityIdentifier("confirmClearButton")
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Do this only with the engine off and the ignition on, after the fault is repaired. The warning light turns off, freeze-frame data is erased and the car may fail an MOT or emissions test until its readiness monitors complete again.")
        }
    }

    @ViewBuilder
    private func section(_ title: String, subtitle: String, codes: [DTC], id: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Badge(text: "\(codes.count)", color: codes.isEmpty ? Aegean.good : Aegean.caution)
            }
            Text(subtitle).font(.footnote).foregroundStyle(.secondary)
            if codes.isEmpty {
                if obd.codeScan == nil {
                    Label(obd.isReadingCodes ? "Reading…" : "Not read yet", systemImage: "questionmark.circle").foregroundStyle(.secondary)
                } else {
                    Label("None", systemImage: "checkmark.circle").foregroundStyle(Aegean.good)
                }
            }
            ForEach(codes) { dtc in DTCRow(dtc: dtc, pro: proMode) }
        }
        .glassCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}

struct DTCRow: View {
    let dtc: DTC
    let pro: Bool
    @State private var expanded = false

    var body: some View {
        let info = dtc.info
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) {
                Text(DTCLibrary.systemName(for: dtc.code) + (dtc.module.map { " · from \($0)" } ?? ""))
                    .font(.caption).foregroundStyle(Aegean.foam.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if dtc.extended {
                    Text("Found in the unit's own fault memory, not by a generic OBD-II request.")
                        .font(.caption).foregroundStyle(Aegean.foam.opacity(0.75))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Label {
                    Text(info.guidance)
                } icon: {
                    Image(systemName: "wrench.adjustable")
                }
                .font(.subheadline)
                if pro, let bytes = DTCDecoder.encode(dtc.code) {
                    Text(String(format: "Raw bytes: %02X %02X · mode %@", bytes.0, bytes.1, dtc.extended ? "19 02" : dtc.status == .active ? "03" : dtc.status == .pending ? "07" : "0A"))
                        .font(.caption.monospaced()).foregroundStyle(.secondary)
                }
            }
            .padding(.top, 6)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Text(dtc.code).font(.body.monospaced().weight(.bold)).foregroundStyle(Aegean.foam)
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.title).font(.subheadline).foregroundStyle(.primary).multilineTextAlignment(.leading)
                    Badge(text: "\(info.severity.label) severity", color: info.severity.health.color, symbol: info.severity.health.symbol)
                }
            }
        }
        .padding(12)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityIdentifier("dtc.\(dtc.code)")
    }
}

/// Says what the fault check covered, so an empty list is never read as "the whole car is fine".
struct CoverageCard: View {
    let scan: CodeScan?
    let reading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What was checked").font(.headline)
            if let scan {
                if scan.modules.isEmpty {
                    Label("No control unit answered the code requests.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Aegean.caution)
                } else {
                    Label("Answered: " + scan.modules.joined(separator: ", "), systemImage: "cpu")
                }
                if let mil = scan.milOn {
                    Label(mil ? "Engine warning light: on" : "Engine warning light: off",
                          systemImage: mil ? "exclamationmark.triangle.fill" : "checkmark.circle")
                        .foregroundStyle(mil ? Aegean.caution : Aegean.good)
                }
                if !scan.extendedModules.isEmpty {
                    Label("Own fault memory also read: " + scan.extendedModules.joined(separator: ", "), systemImage: "memorychip")
                }
                ForEach(scan.problems, id: \.self) { problem in
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Aegean.caution)
                }
                Text("Generic OBD-II reaches the engine and emissions units. ABS and stability control, airbags, lights, seat belts and driver-assist systems keep their faults in their own units, which need the maker's diagnostic protocol. If your dashboard shows a warning that is not listed here, trust the dashboard and have it checked.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text(reading ? "Reading the car…" : "Not read yet. Tap Read again.").foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .glassCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coverageCard")
    }
}
