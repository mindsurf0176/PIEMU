import SwiftUI

struct PerformancePresetView: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var performance = PerformanceManager.shared

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                section("기기 상태", footer: performance.thermalRecommendation) {
                    deviceSummaryGrid
                }

                section("프리셋 선택") {
                    VStack(spacing: 10) {
                        ForEach(PerformancePreset.allCases) { preset in
                            presetCard(preset)
                        }
                    }
                }

                section("보호",
                        footer: performance.statusMessage ??
                            "게임 중 기기 온도가 높거나 메모리가 부족하면 현재 세션의 내부 해상도만 일시적으로 낮춥니다.") {
                    Toggle("자동 발열·메모리 보호", isOn: $settings.autoThermalProtection)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .bentoSurface(radius: Theme.tileRadius + 4)
                }

                section("성능 진단") {
                    VStack(spacing: 0) {
                        diagRow("최근 30초 끊김", "\(performance.recentHitchCount)회")
                        Divider().overlay(Theme.separator).padding(.leading, 16)
                        diagRow("최대 끊김 시간",
                                performance.recentHitchCount == 0 ? "—" :
                                    "\(performance.lastHitchMs.formatted(.number.precision(.fractionLength(0)))) ms")
                        Divider().overlay(Theme.separator).padding(.leading, 16)
                        diagRow("메모리 경고", "\(performance.memoryWarningCount)회")
                    }
                    .bentoSurface(radius: Theme.tileRadius + 4)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .tint(Theme.accent)
        .background(SpatialCanvas())
        .navigationTitle("성능 프리셋")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<C: View>(_ title: String, footer: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.secondaryText)
                .padding(.leading, 4)
            content()
            if let footer, !footer.isEmpty {
                Text(footer)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func diagRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.subheadline.weight(.medium))
            Spacer()
            Text(value).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondaryText).monospacedDigit()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private var deviceSummaryGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: cols, spacing: 10) {
            statTile("발열 상태", value: thermalLabel.0, dot: thermalLabel.1)
            statTile("권장 프리셋", value: performance.recommendedPresetForDevice.title, dot: Theme.accent)
            statTile("메모리 등급", value: PerformancePreset.isMemoryConstrained ? "4GB 이하" : "4GB 초과", dot: nil)
            statTile("저전력 모드", value: performance.isLowPowerMode ? "켜짐" : "꺼짐", dot: performance.isLowPowerMode ? Theme.led : Theme.positive)
        }
    }

    private func statTile(_ title: String, value: String, dot: Color?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(Theme.secondaryText)
            HStack(spacing: 6) {
                if let dot { StatusLight(color: dot) }
                Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .bentoSurface(radius: Theme.tileRadius + 2)
    }

    private func presetCard(_ preset: PerformancePreset) -> some View {
        let selected = settings.performancePreset == preset
        let recommended = performance.recommendedPresetForDevice == preset
        return Button {
            Haptics.select()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
                performance.apply(preset: preset)
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(preset.title).font(.system(.subheadline, design: .rounded, weight: .bold))
                        if recommended {
                            PIEMUBadge(title: "권장", tint: Theme.accent)
                        }
                    }
                    Text(presetSummary(preset))
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Theme.accent : Theme.tertiaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
            .bentoSurface(radius: Theme.tileRadius + 4, highlighted: selected)
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.98))
        .accessibilityAddTraits(selected ? .isSelected : [])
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
