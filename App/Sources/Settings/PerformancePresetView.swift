import SwiftUI

struct PerformancePresetView: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var performance = PerformanceManager.shared

    var body: some View {
        List {
            Section {
                LabeledContent("기기 등급", value: PerformancePreset.isMemoryConstrained ? "메모리 4GB 이하" : "메모리 4GB 초과")
                    .listRowBackground(Theme.surface)
                LabeledContent("기기 권장", value: performance.recommendedPresetForDevice.title)
                    .listRowBackground(Theme.surface)
                LabeledContent {
                    thermalPill
                } label: {
                    Text("발열 상태")
                }
                .listRowBackground(Theme.surface)
                LabeledContent("저전력 모드", value: performance.isLowPowerMode ? "켜짐" : "꺼짐")
                    .listRowBackground(Theme.surface)
            } header: {
                Text("기기 상태")
            } footer: {
                if let advice = performance.thermalRecommendation {
                    Text(advice).foregroundStyle(Theme.secondaryText)
                }
            }

            Section("프리셋") {
                ForEach(PerformancePreset.allCases) { preset in
                    presetCard(preset)
                        .listRowInsets(EdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }

            Section {
                Toggle("자동 발열 보호", isOn: $settings.autoThermalProtection)
                    .listRowBackground(Theme.surface)
            } header: {
                Text("보호")
            } footer: {
                Text(performance.statusMessage ??
                     "게임 중 기기 온도가 높거나 메모리가 부족하면 내부 해상도를 낮춥니다.")
                    .foregroundStyle(Theme.secondaryText)
            }

            Section("성능 진단") {
                LabeledContent("최근 30초 끊김", value: "\(performance.recentHitchCount)회")
                    .listRowBackground(Theme.surface)
                LabeledContent("최대 끊김 시간",
                               value: performance.recentHitchCount == 0 ? "—" :
                                   "\(performance.lastHitchMs.formatted(.number.precision(.fractionLength(0)))) ms")
                    .listRowBackground(Theme.surface)
                LabeledContent("메모리 경고", value: "\(performance.memoryWarningCount)회")
                    .listRowBackground(Theme.surface)
            }
        }
        .tint(Theme.accent)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("성능 프리셋")
    }

    private func presetCard(_ preset: PerformancePreset) -> some View {
        let selected = settings.performancePreset == preset
        return Button {
            performance.apply(preset: preset)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(preset.title).font(.body.weight(.semibold))
                    Text(presetSummary(preset))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.accent : Theme.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.tileRadius))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func presetSummary(_ preset: PerformancePreset) -> String {
        guard let resolution = preset.resolutionFactor, let clock = preset.cpuClock else {
            return "현재 수동 설정 유지"
        }
        let clockLabel = preset == .balanced ? "자동 클럭 \(clock)%" : "CPU 클럭 \(clock)%"
        return "해상도 \(resolution)× · \(clockLabel)"
    }

    private var thermalPill: some View {
        let (title, color): (String, Color)
        switch performance.thermalState {
        case .nominal: (title, color) = ("정상", Theme.led)
        case .fair: (title, color) = ("약간 높음", Theme.accent)
        case .serious: (title, color) = ("높음", Theme.danger)
        case .critical: (title, color) = ("매우 높음", Theme.danger)
        @unknown default: (title, color) = ("확인 불가", Theme.secondaryText)
        }
        return HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(title).font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Theme.raised, in: Capsule())
    }
}
