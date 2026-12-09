import Combine
import CoreBluetooth
import Foundation

@MainActor
public final class BeltBLEBridge: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    public enum ConnectionState: Equatable { case unavailable, scanning, connecting, linked, stale }
    public static let serviceUUID = CBUUID(string: "8B3F0001-6D2A-4C9E-9F31-6A8D2B7C4100")
    private static let stateUUID = CBUUID(string: "8B3F0002-6D2A-4C9E-9F31-6A8D2B7C4100")
    private static let buttonUUID = CBUUID(string: "8B3F0003-6D2A-4C9E-9F31-6A8D2B7C4100")
    private static let heartbeatUUID = CBUUID(string: "8B3F0004-6D2A-4C9E-9F31-6A8D2B7C4100")
    @Published public private(set) var connectionState: ConnectionState = .unavailable
    @Published public private(set) var lastState: BeltWireState?
    @Published public private(set) var linkAge: TimeInterval?
    public var onFindObject: (() -> Void)?
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var parser = BeltBLEParser()
    private var timer: Timer?
    public override init() { super.init(); central = CBCentralManager(delegate: self, queue: .main) }
    public func start() { if central.state == .poweredOn { connectionState = .scanning; central.scanForPeripherals(withServices: [Self.serviceUUID]) } }
    public func stop() { timer?.invalidate(); central.stopScan(); if let peripheral { central.cancelPeripheralConnection(peripheral) } }
    public func centralManagerDidUpdateState(_ central: CBCentralManager) { if central.state == .poweredOn { start() } else { connectionState = .unavailable } }
    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) { self.peripheral = peripheral; connectionState = .connecting; central.stopScan(); peripheral.delegate = self; central.connect(peripheral) }
    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) { peripheral.discoverServices([Self.serviceUUID]); connectionState = .linked; SessionLog.shared.event("ble_connected"); timer?.invalidate(); timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in Task { @MainActor in self?.refreshAge() } } }
    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) { connectionState = .stale; SessionLog.shared.event("ble_disconnected"); self.peripheral = nil; start() }
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) { peripheral.services?.filter { $0.uuid == Self.serviceUUID }.forEach { peripheral.discoverCharacteristics([Self.stateUUID, Self.buttonUUID, Self.heartbeatUUID], for: $0) } }
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) { service.characteristics?.forEach { peripheral.setNotifyValue(true, for: $0) } }
    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value else { return }
        if characteristic.uuid == Self.stateUUID, case let .state(state)? = parser.parseState(data) { lastState = state; SessionLog.shared.event("ble_state", ["value": Int(state.rawValue)]) }
        if characteristic.uuid == Self.buttonUUID, case .button(.findObject)? = parser.parseButton(data) { SessionLog.shared.event("ble_find_object"); onFindObject?() }
        if characteristic.uuid == Self.heartbeatUUID { _ = parser.parseHeartbeat(data, receivedAt: ProcessInfo.processInfo.systemUptime); refreshAge() }
    }
    private func refreshAge() { linkAge = parser.age(now: ProcessInfo.processInfo.systemUptime); if parser.checkStale(now: ProcessInfo.processInfo.systemUptime) != nil { connectionState = .stale; SessionLog.shared.event("ble_stale") } }
}
