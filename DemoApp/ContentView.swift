//
//  ContentView.swift
//  DemoApp
//

import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var collector = DeviceSignalsCollector()

    var body: some View {
        NavigationStack {
            List {
                ForEach(collector.sections) { section in
                    Section(section.title) {
                        ForEach(section.items) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(item.key)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(item.consentNote)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(item.value)
                                    .font(.callout.monospaced())
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("Device Signals POC")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(collector.copied ? "Copied" : "Copy") {
                        collector.copyReport()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Refresh & Print") {
                        collector.refreshAndPrint()
                    }
                }
            }
            .onAppear {
                collector.collectAndPrint()
            }
        }
    }
}
