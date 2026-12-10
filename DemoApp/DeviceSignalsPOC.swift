//
//  DeviceSignalsPOC.swift
//  DemoApp
//

import Combine
import CoreLocation
import Foundation
import LocalAuthentication
import Network
import NetworkExtension
import PassKit
import UIKit

struct DeviceSignalItem: Identifiable {
    let id = UUID()
    let key: String
    let value: String
    let consentNote: String
}

struct DeviceSignalSection: Identifiable {
    let id = UUID()
    let title: String
    let items: [DeviceSignalItem]
}

@MainActor
final class DeviceSignalsCollector: ObservableObject {
    @Published private(set) var sections: [DeviceSignalSection] = []
    @Published private(set) var formattedReport: String = ""
    @Published private(set) var copied: Bool = false

    private var pathMonitor: NWPathMonitor?
    private var latestPath: Network.NWPath?
    private var latestSSID: String = "Checking..."

    func collectAndPrint() {
        print("hello")
        print("feature_2")
        print("feature_3")
        startNetworkMonitorIfNeeded()
        fetchCurrentSSID()
        rebuildSections()
        printReport()
    }

    func refreshAndPrint() {
        copied = false
        fetchCurrentSSID()
        rebuildSections()
        printReport()
    }

    func copyReport() {
        UIPasteboard.general.string = formattedReport
        copied = true
    }

    private func startNetworkMonitorIfNeeded() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                self.latestPath = path
                self.rebuildSections()
            }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor
        latestPath = monitor.currentPath
    }

    private func fetchCurrentSSID() {
        let authStatusText = Self.describeLocationStatus(CLLocationManager().authorizationStatus)
        NEHotspotNetwork.fetchCurrent { [weak self] network in
            let ssidDescription: String
            if let network {
                ssidDescription = "\(network.ssid) (BSSID: \(network.bssid))"
            } else {
                ssidDescription = "Unavailable (requires Location permission [\(authStatusText)] + Access WiFi Information entitlement)"
            }

            Task { @MainActor in
                guard let self else { return }
                self.latestSSID = ssidDescription
                self.rebuildSections()
            }
        }
    }

    private func rebuildSections() {
        let powerSection = buildPowerSection()
        let displaySection = buildDisplayAndZoomSection()
        let accessibilitySection = buildAccessibilitySection()
        let networkSection = buildNetworkSection()
        let appSchemeSection = buildAppSchemeSection()
        let ecommerceSection = buildEcommerceContextSection()

        sections = [
            powerSection,
            displaySection,
            accessibilitySection,
            networkSection,
            appSchemeSection,
            ecommerceSection
        ]

        formattedReport = Self.formatReport(sections: sections)
    }

    func printReport() {
        print("================ DEVICE SIGNALS POC ================")
        print(formattedReport)
        print("====================================================")
    }

    // MARK: - Signal Builders

    private func buildPowerSection() -> DeviceSignalSection {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true

        let levelString: String
        if device.batteryLevel < 0 {
            levelString = "Unknown (-1, typical on Simulator)"
        } else {
            levelString = "\(Int((device.batteryLevel * 100).rounded()))%"
        }

        let stateString: String
        switch device.batteryState {
        case .unknown: stateString = "Unknown"
        case .unplugged: stateString = "Unplugged"
        case .charging: stateString = "Charging"
        case .full: stateString = "Full"
        @unknown default: stateString = "Other"
        }

        let processInfo = ProcessInfo.processInfo
        let thermalString: String
        switch processInfo.thermalState {
        case .nominal: thermalString = "Nominal"
        case .fair: thermalString = "Fair"
        case .serious: thermalString = "Serious"
        case .critical: thermalString = "Critical"
        @unknown default: thermalString = "Unknown"
        }

        return DeviceSignalSection(
            title: "Power & Thermal",
            items: [
                DeviceSignalItem(key: "Battery Level", value: levelString, consentNote: "No prompt"),
                DeviceSignalItem(key: "Battery State", value: stateString, consentNote: "No prompt"),
                DeviceSignalItem(key: "Low Power Mode", value: "\(processInfo.isLowPowerModeEnabled)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Thermal State", value: thermalString, consentNote: "No prompt")
            ]
        )
    }

    private func buildDisplayAndZoomSection() -> DeviceSignalSection {
        let app = UIApplication.shared
        let category = app.preferredContentSizeCategory.rawValue
        let baseFontSize: CGFloat = 16.0
        let scaledFontSize = UIFontMetrics.default.scaledValue(for: baseFontSize)
        let fontScaleRatio = scaledFontSize / baseFontSize

        let windowScene = app.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let screen = windowScene?.screen

        let scaleText: String
        let zoomText: String
        let boundsText: String
        if let screen {
            scaleText = String(format: "scale: %.2f, nativeScale: %.2f", screen.scale, screen.nativeScale)
            let isZoomed = abs(screen.nativeScale - screen.scale) > 0.01
            zoomText = isZoomed ? "Zoomed (or scaled display)" : "Standard"
            boundsText = String(
                format: "logical: %.0fx%.0f, nativePx: %.0fx%.0f",
                screen.bounds.width,
                screen.bounds.height,
                screen.nativeBounds.width,
                screen.nativeBounds.height
            )
        } else {
            scaleText = "Unavailable"
            zoomText = "Unavailable"
            boundsText = "Unavailable"
        }

        let styleString: String
        switch windowScene?.traitCollection.userInterfaceStyle ?? .unspecified {
        case .light: styleString = "Light"
        case .dark: styleString = "Dark"
        case .unspecified: styleString = "Unspecified"
        @unknown default: styleString = "Unknown"
        }

        return DeviceSignalSection(
            title: "Font Scale, Display Zoom & Appearance",
            items: [
                DeviceSignalItem(key: "Content Size Category", value: category, consentNote: "No prompt"),
                DeviceSignalItem(
                    key: "Effective Font Scale (16pt base)",
                    value: String(format: "%.2fx (%.1fpt)", fontScaleRatio, scaledFontSize),
                    consentNote: "No prompt"
                ),
                DeviceSignalItem(key: "Display Zoom Estimate", value: zoomText, consentNote: "No prompt"),
                DeviceSignalItem(key: "Screen Scale Factors", value: scaleText, consentNote: "No prompt"),
                DeviceSignalItem(key: "Screen Resolution", value: boundsText, consentNote: "No prompt"),
                DeviceSignalItem(key: "Interface Style", value: styleString, consentNote: "No prompt")
            ]
        )
    }

    private func buildAccessibilitySection() -> DeviceSignalSection {
        DeviceSignalSection(
            title: "Accessibility & Screen Reader",
            items: [
                DeviceSignalItem(key: "VoiceOver Running", value: "\(UIAccessibility.isVoiceOverRunning)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Switch Control Running", value: "\(UIAccessibility.isSwitchControlRunning)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Reduce Motion", value: "\(UIAccessibility.isReduceMotionEnabled)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Bold Text", value: "\(UIAccessibility.isBoldTextEnabled)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Darker System Colors", value: "\(UIAccessibility.isDarkerSystemColorsEnabled)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Invert Colors", value: "\(UIAccessibility.isInvertColorsEnabled)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Closed Captioning", value: "\(UIAccessibility.isClosedCaptioningEnabled)", consentNote: "No prompt")
            ]
        )
    }

    private func buildNetworkSection() -> DeviceSignalSection {
        let statusText: String
        let interfacesText: String
        let expensiveText: String
        let constrainedText: String

        if let path = latestPath {
            switch path.status {
            case .satisfied: statusText = "Connected (Satisfied)"
            case .unsatisfied: statusText = "Disconnected (Unsatisfied)"
            case .requiresConnection: statusText = "Requires Connection"
            @unknown default: statusText = "Unknown"
            }

            let activeTypes = path.availableInterfaces
                .filter { path.usesInterfaceType($0.type) }
                .map { Self.describeInterfaceType($0.type) }
            interfacesText = activeTypes.isEmpty ? "None" : activeTypes.joined(separator: ", ")
            expensiveText = "\(path.isExpensive)"
            constrainedText = "\(path.isConstrained)"
        } else {
            statusText = "Pending..."
            interfacesText = "Pending..."
            expensiveText = "Pending..."
            constrainedText = "Pending..."
        }

        let locationStatus = Self.describeLocationStatus(CLLocationManager().authorizationStatus)

        return DeviceSignalSection(
            title: "Network & Wi-Fi",
            items: [
                DeviceSignalItem(key: "Network Status", value: statusText, consentNote: "No prompt"),
                DeviceSignalItem(key: "Active Interfaces", value: interfacesText, consentNote: "No prompt"),
                DeviceSignalItem(key: "Expensive (Cellular/Hotspot)", value: expensiveText, consentNote: "No prompt"),
                DeviceSignalItem(key: "Constrained (Low Data Mode)", value: constrainedText, consentNote: "No prompt"),
                DeviceSignalItem(key: "Location Auth Status", value: locationStatus, consentNote: "Checked without prompt"),
                DeviceSignalItem(key: "Wi-Fi SSID", value: latestSSID, consentNote: "Requires Location + Entitlement")
            ]
        )
    }

    private func buildAppSchemeSection() -> DeviceSignalSection {
        let declaredSchemes = (Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String]) ?? []
        var items: [DeviceSignalItem] = [
            DeviceSignalItem(
                key: "Full Installed App List",
                value: "Blocked by iOS sandbox (not accessible)",
                consentNote: "OS restriction"
            )
        ]

        if declaredSchemes.isEmpty {
            items.append(
                DeviceSignalItem(
                    key: "LSApplicationQueriesSchemes",
                    value: "None declared in Info.plist",
                    consentNote: "Info.plist allowlist (max 50)"
                )
            )
        } else {
            for scheme in declaredSchemes {
                let canOpen: Bool
                if let url = URL(string: "\(scheme)://") {
                    canOpen = UIApplication.shared.canOpenURL(url)
                } else {
                    canOpen = false
                }
                items.append(
                    DeviceSignalItem(
                        key: "canOpenURL(\(scheme)://)",
                        value: "\(canOpen)",
                        consentNote: "Declared in Info.plist"
                    )
                )
            }
        }

        return DeviceSignalSection(
            title: "Installed Apps / URL Schemes",
            items: items
        )
    }

    private func buildEcommerceContextSection() -> DeviceSignalSection {
        let canMakeApplePay = PKPaymentAuthorizationController.canMakePayments()
        let canPayWithMajorCards = PKPaymentAuthorizationController.canMakePayments(
            usingNetworks: [.visa, .masterCard, .amex]
        )

        let authContext = LAContext()
        var authError: NSError?
        let biometricsReady = authContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError)
        let biometryName: String
        switch authContext.biometryType {
        case .none: biometryName = "None"
        case .touchID: biometryName = "Touch ID"
        case .faceID: biometryName = "Face ID"
        case .opticID: biometryName = "Optic ID"
        @unknown default: biometryName = "Unknown"
        }

        let locale = Locale.current
        let device = UIDevice.current

        return DeviceSignalSection(
            title: "E-Commerce Useful Context",
            items: [
                DeviceSignalItem(key: "Apple Pay Supported", value: "\(canMakeApplePay)", consentNote: "No prompt"),
                DeviceSignalItem(key: "Apple Pay Cards Ready", value: "\(canPayWithMajorCards)", consentNote: "No prompt"),
                DeviceSignalItem(
                    key: "Biometrics Available",
                    value: "\(biometricsReady) (\(biometryName))",
                    consentNote: "No prompt to check capability"
                ),
                DeviceSignalItem(key: "Locale", value: locale.identifier, consentNote: "No prompt"),
                DeviceSignalItem(
                    key: "Region / Currency",
                    value: "\(locale.region?.identifier ?? "-") / \(locale.currency?.identifier ?? "-")",
                    consentNote: "No prompt"
                ),
                DeviceSignalItem(
                    key: "Measurement System",
                    value: locale.measurementSystem.identifier,
                    consentNote: "No prompt"
                ),
                DeviceSignalItem(key: "Time Zone", value: TimeZone.current.identifier, consentNote: "No prompt"),
                DeviceSignalItem(
                    key: "Device / OS",
                    value: "\(device.model) — \(device.systemName) \(device.systemVersion)",
                    consentNote: "No prompt"
                )
            ]
        )
    }

    // MARK: - Helpers

    private static func describeInterfaceType(_ type: NWInterface.InterfaceType) -> String {
        switch type {
        case .wifi: return "Wi-Fi"
        case .cellular: return "Cellular"
        case .wiredEthernet: return "Wired Ethernet"
        case .loopback: return "Loopback"
        case .other: return "Other"
        @unknown default: return "Unknown"
        }
    }

    private static func describeLocationStatus(_ status: CLAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "Not Determined"
        case .restricted: return "Restricted"
        case .denied: return "Denied"
        case .authorizedAlways: return "Authorized Always"
        case .authorizedWhenInUse: return "Authorized When In Use"
        @unknown default: return "Unknown"
        }
    }

    private static func formatReport(sections: [DeviceSignalSection]) -> String {
        sections.map { section in
            let rows = section.items.map { item in
                "  - \(item.key): \(item.value) [\(item.consentNote)]"
            }.joined(separator: "\n")
            return "[\(section.title)]\n\(rows)"
        }.joined(separator: "\n\n")
    }
}
