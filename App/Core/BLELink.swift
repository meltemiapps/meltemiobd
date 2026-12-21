// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.
//
// Bluetooth LE link to an ELM327 adapter, straight through CoreBluetooth: no iOS pairing needed.
// Tuned for the Vgate iCar Pro BLE 4.0 (V2.3) and generic ELM327 BLE dongles.

import CoreBluetooth
import Foundation

struct DiscoveredAdapter: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    var rssi: Int
    let likelyOBD: Bool
}

enum BLEEvent: Sendable {
    case state(String, poweredOn: Bool)
    case discovered(DiscoveredAdapter)
    case connected(String)
    case ready(String)
    case failed(String)
    case disconnected(String?)
}

@MainActor
enum BLEGATT {
    /// Services ELM327 BLE adapters advertise or expose.
    static let services: [CBUUID] = ["FFF0", "18F0", "FFE0", "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2"].map { CBUUID(string: $0) }
    /// Characteristics that carry replies (notify), best first.
    static let notify: [CBUUID] = ["FFF1", "2AF0", "FFE1", "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"].map { CBUUID(string: $0) }
    /// Characteristics that take commands (write), best first.
    static let write: [CBUUID] = ["FFF2", "2AF1", "FFE1", "BEF8D6C9-9C21-4C9E-B632-BD58C1009F9F"].map { CBUUID(string: $0) }

    static let nameHints = ["OBD", "ELM", "VLINK", "V-LINK", "VGATE", "ICAR", "VEEPEAK", "KONNWEI", "VIECAR", "CARISTA", "ANDROID-VLINK", "IOS-VLINK"]

    static func looksLikeOBD(name: String, services: [CBUUID]) -> Bool {
        let upper = name.uppercased()
        return nameHints.contains { upper.contains($0) } || services.contains { Self.services.contains($0) }
    }
}

@MainActor
final class BLELink: NSObject, OBDTransport {
    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var target: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var notifyCharacteristic: CBCharacteristic?
    private var buffer = ""
    private var pending: CheckedContinuation<String, Error>?
    private var pendingToken = 0
    private var wantsScan = false
    var onEvent: (BLEEvent) -> Void = { _ in }
    private(set) var displayName = "Adapter"

    /// Creating the central manager is what shows the Bluetooth permission prompt, so it waits until the user asks to scan.
    func startScan() {
        wantsScan = true
        if let central {
            if central.state == .poweredOn { beginScan(central) }
        } else {
            central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: true])
        }
    }

    func stopScan() {
        wantsScan = false
        central?.stopScan()
    }

    private func beginScan(_ central: CBCentralManager) {
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func connect(_ id: UUID) {
        guard let central, let peripheral = peripherals[id] else { return }
        stopScan()
        target = peripheral
        displayName = peripheral.name ?? "Adapter"
        peripheral.delegate = self
        central.connect(peripheral)
    }

    func disconnect() {
        if let target { central?.cancelPeripheralConnection(target) }
        failPending(ELM327.ReplyError.stopped)
        target = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
    }

    func send(_ command: String, timeout: Duration) async throws -> String {
        guard let peripheral = target, let characteristic = writeCharacteristic else {
            throw ELM327.ReplyError.unableToConnect
        }
        failPending(ELM327.ReplyError.stopped)
        buffer = ""
        pendingToken += 1
        let token = pendingToken
        let data = Data((command + "\r").utf8)
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        return try await withCheckedThrowingContinuation { continuation in
            pending = continuation
            peripheral.writeValue(data, for: characteristic, type: type)
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                self?.timeOut(token)
            }
        }
    }

    private func timeOut(_ token: Int) {
        guard token == pendingToken else { return }
        failPending(ELM327.ReplyError.timeout)
    }

    private func failPending(_ error: Error) {
        pending?.resume(throwing: error)
        pending = nil
    }

    private func receive(_ data: Data) {
        buffer += String(decoding: data, as: UTF8.self)
        if buffer.contains(">") {
            let reply = buffer
            buffer = ""
            pending?.resume(returning: reply)
            pending = nil
        }
    }

    private func chooseCharacteristics(_ characteristics: [CBCharacteristic], on peripheral: CBPeripheral) {
        func pick(_ preferred: [CBUUID], _ test: (CBCharacteristicProperties) -> Bool) -> CBCharacteristic? {
            for uuid in preferred {
                if let match = characteristics.first(where: { $0.uuid == uuid && test($0.properties) }) { return match }
            }
            return nil
        }
        let canNotify: (CBCharacteristicProperties) -> Bool = { $0.contains(.notify) || $0.contains(.indicate) }
        let canWrite: (CBCharacteristicProperties) -> Bool = { $0.contains(.write) || $0.contains(.writeWithoutResponse) }
        if notifyCharacteristic == nil {
            notifyCharacteristic = pick(BLEGATT.notify, canNotify) ?? characteristics.first { canNotify($0.properties) }
            if let notifyCharacteristic { peripheral.setNotifyValue(true, for: notifyCharacteristic) }
        }
        if writeCharacteristic == nil {
            writeCharacteristic = pick(BLEGATT.write, canWrite) ?? characteristics.first { canWrite($0.properties) }
        }
        if notifyCharacteristic != nil, writeCharacteristic != nil {
            onEvent(.ready(displayName))
        }
    }

    private static func describe(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: "Bluetooth on"
        case .poweredOff: "Bluetooth is off"
        case .unauthorized: "Bluetooth permission needed (Settings › MeltemiOBD)"
        case .unsupported: "Bluetooth LE not supported on this device"
        case .resetting: "Bluetooth resetting"
        default: "Bluetooth starting"
        }
    }
}

// The central manager reports on the main queue, so the delegate conformances are main-actor isolated.
extension BLELink: @MainActor CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        onEvent(.state(Self.describe(central.state), poweredOn: central.state == .poweredOn))
        if central.state == .poweredOn, wantsScan { beginScan(central) }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard let name = advertisedName ?? peripheral.name, !name.isEmpty else { return }
        peripherals[peripheral.identifier] = peripheral
        onEvent(.discovered(DiscoveredAdapter(id: peripheral.identifier, name: name, rssi: RSSI.intValue, likelyOBD: BLEGATT.looksLikeOBD(name: name, services: services))))
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        onEvent(.connected(displayName))
        peripheral.discoverServices(nil)    // some clones expose the ELM service under a non-standard UUID
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        onEvent(.failed(error?.localizedDescription ?? "Could not connect"))
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        failPending(ELM327.ReplyError.stopped)
        writeCharacteristic = nil
        notifyCharacteristic = nil
        onEvent(.disconnected(error?.localizedDescription))
    }
}

extension BLELink: @MainActor CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let services = peripheral.services ?? []
        if services.isEmpty { onEvent(.failed("No services found on this adapter")) }
        // Known ELM services first, so their characteristics win.
        let ordered = services.sorted { BLEGATT.services.contains($0.uuid) && !BLEGATT.services.contains($1.uuid) }
        for service in ordered { peripheral.discoverCharacteristics(nil, for: service) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let isKnown = BLEGATT.services.contains(service.uuid)
        // Generic fallbacks are only taken from unknown services if no known service supplied them.
        if isKnown || !(peripheral.services ?? []).contains(where: { BLEGATT.services.contains($0.uuid) }) {
            chooseCharacteristics(service.characteristics ?? [], on: peripheral)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        receive(data)
    }
}
