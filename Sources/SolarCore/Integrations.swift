// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Values read from the battery system, whatever the protocol.
public struct LiveReading: Codable, Hashable, Sendable {
    public var batteryVolts: Double
    public var batteryAmps: Double
    public var batteryWatts: Double
    public var soc: Double
    public var pvWatts: Double
    public var loadWatts: Double
}

// MARK: Modbus

public enum Modbus {
    /// CRC-16/MODBUS, sent low byte first.
    public static func crc(_ bytes: [UInt8]) -> UInt16 {
        var c: UInt16 = 0xFFFF
        for b in bytes { c ^= UInt16(b); for _ in 0..<8 { c = c & 1 == 1 ? (c >> 1) ^ 0xA001 : c >> 1 } }
        return c
    }
    /// "Read holding registers" for a serial (RTU) line.
    public static func rtuRead(unit: UInt8, address: UInt16, count: UInt16) -> [UInt8] {
        let body: [UInt8] = [unit, 3, UInt8(address >> 8), UInt8(address & 255), UInt8(count >> 8), UInt8(count & 255)], c = crc(body)
        return body + [UInt8(c & 255), UInt8(c >> 8)]
    }
    /// The same request for Modbus TCP.
    public static func tcpRead(transaction: UInt16, unit: UInt8, address: UInt16, count: UInt16) -> [UInt8] {
        [UInt8(transaction >> 8), UInt8(transaction & 255), 0, 0, 0, 6, unit, 3, UInt8(address >> 8), UInt8(address & 255), UInt8(count >> 8), UInt8(count & 255)]
    }
    public enum Failure: Error, Equatable { case malformed, exception(UInt8) }
    /// Registers from a Modbus TCP answer to a read of `count` registers.
    public static func tcpRegisters(_ frame: [UInt8], transaction: UInt16, count: Int) throws -> [UInt16] {
        guard frame.count >= 9, frame[0] == UInt8(transaction >> 8), frame[1] == UInt8(transaction & 255), frame[2] == 0, frame[3] == 0 else { throw Failure.malformed }
        if frame[7] == 0x83 { throw Failure.exception(frame[8]) }
        guard frame[7] == 3, Int(frame[8]) == count * 2, frame.count >= 9 + count * 2 else { throw Failure.malformed }
        return (0..<count).map { UInt16(frame[9 + $0 * 2]) << 8 | UInt16(frame[10 + $0 * 2]) }
    }
}

/// Registers of the "system" device (unit ID 100) on a Victron GX, from Victron's published dbus_modbustcp list.
public enum VictronGX {
    public static let unit: UInt8 = 100
    public static let port: UInt16 = 502
    public struct Register: Sendable { public var address: Int, key: String, name: String, unit: String, type: String, divisor: Double, deviceClass: String }
    public static let registers = [
        Register(address: 840, key: "battery_voltage", name: "Battery voltage", unit: "V", type: "uint16", divisor: 10, deviceClass: "voltage"),
        Register(address: 841, key: "battery_current", name: "Battery current", unit: "A", type: "int16", divisor: 10, deviceClass: "current"),
        Register(address: 842, key: "battery_power", name: "Battery power", unit: "W", type: "int16", divisor: 1, deviceClass: "power"),
        Register(address: 843, key: "battery_soc", name: "Battery charge", unit: "%", type: "uint16", divisor: 1, deviceClass: "battery"),
        Register(address: 850, key: "pv_power", name: "Solar power", unit: "W", type: "uint16", divisor: 1, deviceClass: "power"),
        Register(address: 817, key: "load_power", name: "House power", unit: "W", type: "uint16", divisor: 1, deviceClass: "power"),
    ]
    /// `battery` holds registers 840 to 843, `pv` holds 850, `load` holds 817 to 819.
    public static func reading(battery: [UInt16], pv: [UInt16], load: [UInt16]) -> LiveReading? {
        guard battery.count == 4, pv.count == 1, !load.isEmpty else { return nil }
        func signed(_ r: UInt16) -> Double { Double(Int16(bitPattern: r)) }
        return LiveReading(batteryVolts: Double(battery[0]) / 10, batteryAmps: signed(battery[1]) / 10, batteryWatts: signed(battery[2]), soc: Double(battery[3]),
                           pvWatts: Double(pv[0]), loadWatts: load.reduce(0) { $0 + Double($1) })
    }
}

// MARK: VE.Direct

/// Text protocol on the VE.Direct port of Victron controllers and battery monitors: 19200 baud, 8N1, one block a second.
public enum VEDirect {
    /// Fields of the first complete block whose checksum is right. All bytes of a block, checksum included, add up to 0 modulo 256.
    public static func parse(_ bytes: [UInt8]) -> [String: String]? {
        let mark = Array("\r\nChecksum\t".utf8)
        var start = 0, i = 0
        while i + mark.count < bytes.count {
            guard Array(bytes[i..<i + mark.count]) == mark else { i += 1; continue }
            let end = i + mark.count, block = bytes[start...end]
            if block.reduce(UInt8(0), &+) == 0 {
                var out: [String: String] = [:]
                for line in String(decoding: bytes[start..<i], as: UTF8.self).components(separatedBy: "\r\n") {
                    let p = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
                    if p.count == 2 { out[String(p[0])] = String(p[1]) }
                }
                return out
            }
            start = end + 1; i = start
        }
        return nil
    }
    /// V and VS are in mV, I in mA, PPV in W, SOC in 0.1 %.
    public static func reading(_ f: [String: String]) -> LiveReading? {
        guard let mv = f["V"].flatMap(Double.init) else { return nil }
        let amps = (f["I"].flatMap(Double.init) ?? 0) / 1000
        return LiveReading(batteryVolts: mv / 1000, batteryAmps: amps, batteryWatts: mv / 1000 * amps, soc: (f["SOC"].flatMap(Double.init) ?? 0) / 10,
                           pvWatts: f["PPV"].flatMap(Double.init) ?? 0, loadWatts: 0)
    }
}

// MARK: BMS

public struct BMSProfile: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var port: String
    public var protocolName: String
    /// Request for the main readings, as hexadecimal bytes.
    public var request: String
    public var esphome: String

    public static let all: [BMSProfile] = Bundled.json("bms")
}

public enum JBD {
    /// Read command. The checksum is 0x10000 minus the sum of command and length.
    public static func request(_ command: UInt8) -> [UInt8] {
        let c = UInt16(truncatingIfNeeded: 0x10000 - Int(command)); return [0xDD, 0xA5, command, 0, UInt8(c >> 8), UInt8(c & 255), 0x77]
    }
}
public enum Daly {
    /// Read command from a computer (address 0x40). The last byte is the sum of all others.
    public static func request(_ command: UInt8) -> [UInt8] {
        let b: [UInt8] = [0xA5, 0x40, command, 8] + [UInt8](repeating: 0, count: 8); return b + [b.reduce(0, &+)]
    }
}
public enum JK {
    /// "Read all data". The last four bytes are the sum of all others.
    public static var request: [UInt8] {
        let b: [UInt8] = [0x4E, 0x57, 0, 0x13, 0, 0, 0, 0, 6, 3, 0, 0, 0, 0, 0, 0, 0x68], s = b.reduce(0) { $0 + Int($1) }
        return b + [0, 0, UInt8(s >> 8), UInt8(s & 255)]
    }
}

/// Starting points for the charger and BMS settings. The battery maker's own values always come first.
public struct ChargeSettings: Codable, Hashable, Sendable {
    public var cells: Int
    public var absorb: Double
    public var float: Double
    public var inverterCutoff: Double
    public var bmsHigh: Double
    public var bmsLow: Double

    public init(_ chemistry: Chemistry, system: Int) {
        let li = chemistry == .lifepo4
        let n = li ? system / 3 : system / 2
        func v(_ x: Double) -> Double { (x * Double(n) * 10).rounded() / 10 }
        cells = n
        absorb = v(li ? 3.50 : chemistry == .agm ? 2.40 : 2.45)
        float = v(li ? 3.375 : 2.25)
        inverterCutoff = v(li ? 3.0 : 1.9)
        bmsHigh = li ? 3.65 : 0; bmsLow = li ? 2.5 : 0
    }
}

// MARK: Home Assistant

public enum HomeAssistant {
    public enum Source: String, CaseIterable, Codable, Sendable, Identifiable {
        case victron, tcp, rtu, sensors
        public var id: String { rawValue }
        public var name: String {
            switch self { case .victron: "Victron GX (Modbus TCP)"; case .tcp: "Other inverter (Modbus TCP)"; case .rtu: "Serial inverter (Modbus RTU)"; case .sensors: "Sensors I already have" }
        }
    }

    static func safe(_ s: String) -> String { String(s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || ".-_:/".unicodeScalars.contains($0) }.map(Character.init)) }

    /// A package file: put it in `config/packages/` and restart Home Assistant.
    public static func yaml(_ design: SystemDesign, source: Source, host: String) -> String {
        let report = design.evaluate(), h = safe(host).isEmpty ? "192.168.1.50" : safe(host), p = "heliosflow"
        var y = """
        # HeliosFlow package for Home Assistant.
        # Save as config/packages/heliosflow.yaml, and in configuration.yaml add:
        #   homeassistant:
        #     packages: !include_dir_named packages
        # Designed: \(num(report.arrayWatts / 1000, 2)) kWp, \(num(report.bank.totalWh / 1000)) kWh \(design.chemistry.name), \(design.systemVolts) V

        """
        func modbus(_ connection: String, unit: Int, _ regs: [VictronGX.Register]) {
            y += "\nmodbus:\n  - name: \(p)\n\(connection)    sensors:\n"
            for r in regs {
                y += "      - name: HeliosFlow \(r.name)\n        unique_id: \(p)_\(r.key)\n        device_address: \(unit)\n        address: \(r.address)\n        input_type: holding\n        data_type: \(r.type)\n"
                y += "        scale: \(num(1 / r.divisor, 3))\n        precision: \(r.divisor > 1 ? 1 : 0)\n        scan_interval: 10\n        unit_of_measurement: \"\(r.unit)\"\n        device_class: \(r.deviceClass)\n        state_class: measurement\n"
            }
        }
        // Entity IDs follow from the names above.
        switch source {
        case .victron: modbus("    type: tcp\n    host: \(h)\n    port: 502\n", unit: Int(VictronGX.unit), VictronGX.registers)
        case .tcp, .rtu:
            y += "\n# Example register addresses 0 to 5: replace address, data_type and scale with the values in your inverter's Modbus table.\n"
            modbus(source == .tcp ? "    type: tcp\n    host: \(h)\n    port: 502\n" : "    type: serial\n    method: rtu\n    port: /dev/ttyUSB0\n    baudrate: 9600\n    bytesize: 8\n    parity: N\n    stopbits: 1\n",
                   unit: 1, VictronGX.registers.enumerated().map { i, r in var r = r; r.address = i; return r })
        case .sensors: y += "\n# Uses your own sensors. Rename them, or change the entity IDs below: solar, house and battery power in W, battery charge in %.\n"
        }
        func sensor(_ k: String) -> String { "sensor.\(p)_\(k)" }
        y += """

        template:
          - sensor:
              - name: HeliosFlow Battery charging
                unique_id: \(p)_battery_charging
                unit_of_measurement: "W"
                device_class: power
                state_class: measurement
                state: "{{ [states('\(sensor("battery_power"))') | float(0), 0] | max }}"
              - name: HeliosFlow Battery discharging
                unique_id: \(p)_battery_discharging
                unit_of_measurement: "W"
                device_class: power
                state_class: measurement
                state: "{{ [0 - states('\(sensor("battery_power"))') | float(0), 0] | max }}"
          - binary_sensor:
              - name: HeliosFlow Battery low
                unique_id: \(p)_battery_low
                device_class: occupancy
                availability: "{{ has_value('\(sensor("battery_charge"))') }}"
                state: "{{ states('\(sensor("battery_charge"))') | float(100) < \(num((1 - design.chemistry.depthOfDischarge) * 100 + 10, 0)) }}"
              - name: HeliosFlow Spare solar
                unique_id: \(p)_spare_solar
                device_class: occupancy
                availability: "{{ has_value('\(sensor("battery_charge"))') and has_value('\(sensor("solar_power"))') }}"
                state: "{{ states('\(sensor("battery_charge"))') | float(0) >= 95 and states('\(sensor("solar_power"))') | float(0) > \(num(max(100, report.arrayWatts * 0.1), 0)) }}"

        # Riemann sums turn power (W) into energy (kWh) for the Energy dashboard.
        sensor:

        """
        let sums = [("solar_power", "Solar energy", "solar_energy"), ("house_power", "House energy", "house_energy"),
                    ("battery_charging", "Battery energy in", "battery_energy_in"), ("battery_discharging", "Battery energy out", "battery_energy_out")]
        for (from, name, id) in sums {
            y += "  - platform: integration\n    source: \(sensor(from))\n    name: HeliosFlow \(name)\n    unique_id: \(p)_\(id)\n    unit_prefix: k\n    unit_time: h\n    round: 2\n    method: left\n    max_sub_interval:\n      minutes: 5\n"
        }
        y += "\nutility_meter:\n"
        for (_, _, id) in sums.prefix(2) { y += "  \(p)_\(id)_daily:\n    source: \(sensor(id))\n    name: HeliosFlow \(id == "solar_energy" ? "Solar" : "House") energy today\n    cycle: daily\n" }
        y += """

        # Shares the two switches above with Apple Home as occupancy sensors, so Apple Home automations can react to them.
        # Pair with the code Home Assistant shows under Notifications.
        homekit:
          - name: HeliosFlow Bridge
            port: 21065
            filter:
              include_entities:
                - binary_sensor.\(p)_battery_low
                - binary_sensor.\(p)_spare_solar

        """
        return y
    }
}
