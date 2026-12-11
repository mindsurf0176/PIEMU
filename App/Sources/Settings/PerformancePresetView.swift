import SwiftUI

struct PerformancePresetView: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var performance = PerformanceManager.shared

    var body: some View {
        List {
            Section {
                ForEach(PerformancePreset.allCases) { preset in
                    let selected = settings.performancePreset == preset
                    let recommended = performance.recommendedPresetForDevice == preset
                    Button {
                        Haptics.select()
                        performance.apply(preset: preset)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(preset.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    if recommended {
                                        PIEMUBadge(title: "권장", tint: Theme.accent)
                                    }
                                }
                                Text(presetSummary(preset))
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                                    .monospacedDigit()
                            }
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .listRowBackground(Theme.surface)
                }
            } header: {
                Text("프리셋")
            }

            Section {
                Toggle("자동 발열·메모리 보호", isOn: $settings.autoThermalProtection)
                    .listRowBackground(Theme.surface)
            } footer: {
                Text(performance.statusMessage ??
                     "발열이 높거나 메모리가 부족하면 현재 세션의 내부 해상도만 일시적으로 낮춥니다.")
            }

            Section("기기 상태") {
                LabeledContent("발열 상태") {
                    HStack(spacing: 6) {
                        StatusLight(color: thermalLabel.1)
                        Text(thermalLabel.0)
                    }
                }
                .listRowBackground(Theme.surface)

                LabeledContent("저전력 모드", value: performance.isLowPowerMode ? "켜짐" : "꺼짐")
                    .listRowBackground(Theme.surface)

                LabeledContent("최근 30초 끊김", value: "\(performance.recentHitchCount)회")
                    .monospacedDigit()
                    .listRowBackground(Theme.surface)

                if performance.recentHitchCount > 0 {
                    LabeledContent("최대 끊김",
                                   value: "\(performance.lastHitchMs.formatted(.number.precision(.fractionLength(0)))) ms")
                        .monospacedDigit()
                        .listRowBackground(Theme.surface)
                }
            }
        }
        .listStyle(.insetGrouped)
        .tint(Theme.accent)
        .themedList()
        .navigationTitle("성능 프리셋")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func presetSummary(_ preset: PerformancePreset) -> String {
        guard let resolution = preset.resolutionFactor, let clock = preset.cpuClock else {
            return "현재 수동 설정 유지"
        }
        let clockLabel = preset == .balanced ? "자동 클럭 \(clock)%" : "CPU 클럭 \(clock)%"
        return "해상도 \(resolution)× · \(clockLabel)"
    }

    private var thermalLabel: (String, Color) {
        switch performance.thermalState {
        case .nominal: return ("정상", Theme.positive)
        case .fair: return ("약간 높음", Theme.accent)
        case .serious: return ("높음", Theme.led)
        case .critical: return ("매우 높음", Theme.danger)
        @unknown default: return ("확인 불가", Theme.secondaryText)
        }
    }
}
