import AzaharCore
import SwiftUI

/// PIEMU 2.0 Wireless Radar Hub: LAN discovery, public lobby, direct connect, host, and live room.
struct MultiplayerView: View {
    var inGame: Game? = nil
    var isTab = false
    @ObservedObject private var mp = MultiplayerManager.shared
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var lan = MultiplayerManager.shared.lan
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable, Identifiable {
        case lan = "로컬 LAN"
        case lobby = "공개 로비"
        case direct = "직접 연결"
        case host = "방 만들기"
        var id: String { rawValue }
    }

    @State private var tab: Tab = .lan
    @State private var directAddress = ""
    @State private var directPort = "24872"
    @State private var password = ""
    @State private var passwordPrompt: (address: String, port: UInt16)?
    @State private var hostName = ""
    @State private var hostPort = "24872"
    @State private var hostPassword = ""
    @State private var hostMax = 4
    @State private var hostPublic = false
    @State private var radarPulse = false

    var body: some View {
        Group {
            if mp.isConnected {
                RoomView(isTab: isTab)
            } else {
                browser
            }
        }
        .navigationTitle(mp.isConnected ? (mp.roomName.isEmpty ? "방" : mp.roomName) : "멀티플레이")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isTab && !mp.isConnected ? .hidden : .visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if !isTab { Button("완료") { dismiss() } }
            }
        }
        .tint(Theme.accent)
        .alert("멀티플레이", isPresented: Binding(get: { mp.lastError != nil }, set: { if !$0 { mp.lastError = nil } })) {
            Button("확인", role: .cancel) {}
        } message: { Text(mp.lastError ?? "") }
        .alert("방 비밀번호", isPresented: Binding(get: { passwordPrompt != nil }, set: { if !$0 { passwordPrompt = nil } })) {
            SecureField("비밀번호", text: $password)
            Button("참가") {
                if let p = passwordPrompt { mp.join(address: p.address, port: p.port, password: password) }
            }
            Button("취소", role: .cancel) {}
        }
        .onAppear {
            if hostName.isEmpty { hostName = String("\(settings.nickname)의 방".prefix(20)) }
            if settings.lanDiscovery { lan.startBrowsing() }
            if !settings.lobbyURL.isEmpty { tab = .lobby; mp.refreshLobby() }
            withAnimation(.easeOut(duration: 2.0).repeatForever(autoreverses: false)) {
                radarPulse = true
            }
        }
        .onDisappear { lan.stopBrowsing() }
    }

    private var browser: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if isTab {
                    editorialHeader
                }

                profileStrip

                PIEMUSegmentedPill(selection: $tab, options: Tab.allCases) { $0.rawValue }

                switch tab {
                case .lan: lanSection
                case .lobby: lobbySection
                case .direct: directSection
                case .host: hostSection
                }

                Text("로컬 무선 통신을 에뮬레이트합니다. 참가자 모두 같은 게임과 같은 버전이 필요하며 호환되는 Azahar 방과도 연결됩니다.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, isTab ? 10 : 14)
            .padding(.bottom, isTab ? Theme.dockClearance + 16 : 32)
        }
        .background(SpatialCanvas())
        .disabled(mp.isBusy)
        .overlay {
            if mp.isBusy {
                VStack(spacing: 12) {
                    ProgressView().tint(Theme.accent)
                    Text("방에 연결하는 중…").font(.subheadline.weight(.semibold))
                }
                .padding(24)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 0.75)
                }
            }
        }
    }

    private var editorialHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("무선 통신")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                Text(settings.lanDiscovery ? "주변 로컬 방을 자동으로 탐색 중" : "직접 연결 또는 방 만들기")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            radarBeacon
        }
    }

    private var radarBeacon: some View {
        let active = settings.lanDiscovery && tab == .lan
        return ZStack {
            if active {
                Circle()
                    .stroke(Theme.accent.opacity(radarPulse ? 0 : 0.45), lineWidth: 1.5)
                    .frame(width: radarPulse ? 48 : 24, height: radarPulse ? 48 : 24)
            }
            Circle()
                .fill(active ? Theme.accent.opacity(0.14) : Theme.raised)
                .frame(width: 40, height: 40)
                .overlay {
                    Circle().strokeBorder(active ? Theme.accent.opacity(0.35) : Theme.hairline, lineWidth: 0.75)
                }
            Image(systemName: active ? "wifi" : "antenna.radiowaves.left.and.right")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? Theme.accent : Theme.secondaryText)
        }
        .frame(width: 48, height: 48)
    }

    private var profileStrip: some View {
        HStack(spacing: 12) {
            IconTile(systemName: "person.fill", color: Theme.accent, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text("플레이어 닉네임")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                TextField("4–20자 입력", text: $settings.nickname)
                    .font(.subheadline.weight(.semibold))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Spacer(minLength: 0)
            PIEMUStatusPill(title: settings.lanDiscovery ? "LAN 켜짐" : "LAN 꺼짐",
                            color: settings.lanDiscovery ? Theme.positive : Theme.secondaryText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .bentoSurface(radius: Theme.tileRadius + 4)
    }

    // MARK: - Sections

    @ViewBuilder private var lanSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !settings.lanDiscovery {
                emptyStateCard(
                    icon: "wifi.slash",
                    title: "LAN 자동 검색 꺼짐",
                    message: "스튜디오 › 멀티플레이 설정에서 같은 Wi-Fi 자동 검색을 켤 수 있습니다."
                )
            } else if lan.rooms.isEmpty {
                scanningCard
            } else {
                ForEach(lan.rooms) { room in
                    roomCard(
                        title: room.name,
                        subtitle: "\(room.host) · \(room.game.isEmpty ? "모든 게임" : room.game)",
                        players: room.players,
                        maxPlayers: room.maxPlayers,
                        locked: room.hasPassword,
                        compatible: true
                    ) {
                        join(room.bestAddress, room.port, needsPassword: room.hasPassword)
                    }
                }
            }
            Text("같은 Wi-Fi 또는 개인용 핫스팟에 연결되어 있으면 IP 입력 없이 자동으로 검색됩니다.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 4)
        }
    }

    private var scanningCard: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Theme.accent.opacity(radarPulse ? 0 : 0.42), lineWidth: 1.5)
                    .frame(width: radarPulse ? 92 : 38, height: radarPulse ? 92 : 38)
                Circle()
                    .stroke(Theme.accent.opacity(0.18), lineWidth: 1)
                    .frame(width: 64, height: 64)
                Circle()
                    .fill(Theme.accent.opacity(0.14))
                    .frame(width: 44, height: 44)
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(height: 94)

            VStack(spacing: 4) {
                Text("주변 Wi-Fi 방을 찾는 중…")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                Text("다른 기기에서 방을 열면 여기에 자동으로 표시됩니다.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 18)
        .bentoSurface()
    }

    @ViewBuilder private var lobbySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("공개 로비")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                    Text(settings.lobbyURL.isEmpty ? "로비 서버 미설정" : settings.lobbyURL)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    Haptics.tap(.light)
                    mp.refreshLobby()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .background(Theme.surface, in: Circle())
                        .overlay { Circle().strokeBorder(Theme.hairline, lineWidth: 0.75) }
                }
                .buttonStyle(TactileCardButtonStyle(pressedScale: 0.90))
                .accessibilityLabel("로비 새로고침")
            }
            .padding(.horizontal, 4)

            if let err = mp.lobbyError {
                emptyStateCard(icon: "exclamationmark.triangle.fill", title: "로비에 연결할 수 없음", message: err)
            } else if mp.lobbyRooms.isEmpty {
                emptyStateCard(
                    icon: "globe",
                    title: "열린 공개 방이 없습니다",
                    message: "스튜디오 › 멀티플레이에서 직접 구축한 로비 서버 주소를 입력하거나 새로고침하세요."
                )
            } else {
                ForEach(mp.lobbyRooms) { room in
                    roomCard(
                        title: room.name,
                        subtitle: room.preferred_game.isEmpty ? "모든 게임" : room.preferred_game,
                        players: room.members.count,
                        maxPlayers: room.max_players,
                        locked: room.has_password,
                        compatible: room.compatible
                    ) {
                        join(room.address, room.port, needsPassword: room.has_password)
                    }
                }
            }
        }
    }

    @ViewBuilder private var directSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                inputRow("방 주소") {
                    TextField("IP 또는 도메인", text: $directAddress)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Divider().overlay(Theme.separator).padding(.leading, 16)
                inputRow("포트") {
                    TextField("24872", text: $directPort)
                        .keyboardType(.numberPad)
                        .monospacedDigit()
                }
                Divider().overlay(Theme.separator).padding(.leading, 16)
                inputRow("비밀번호") {
                    SecureField("선택 사항", text: $password)
                }
            }
            .bentoSurface()

            Button {
                Haptics.tap(.medium)
                mp.join(address: directAddress.trimmingCharacters(in: .whitespaces),
                        port: UInt16(directPort) ?? az_mp_default_port(), password: password)
            } label: {
                Label("방 참가", systemImage: "arrow.right.circle.fill")
            }
            .buttonStyle(PrimaryButtonStyle(height: 50))
            .disabled(directAddress.trimmingCharacters(in: .whitespaces).isEmpty)
            .opacity(directAddress.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)

            Text("PC/Android 플레이어가 연 방이나 VPS에서 실행 중인 azahar-room 전용 서버에도 참가할 수 있습니다.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 4)
        }
    }

    @ViewBuilder private var hostSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                inputRow("방 이름") {
                    TextField("3–20자", text: $hostName)
                }
                Divider().overlay(Theme.separator).padding(.leading, 16)
                inputRow("포트") {
                    TextField("24872", text: $hostPort)
                        .keyboardType(.numberPad)
                        .monospacedDigit()
                }
                Divider().overlay(Theme.separator).padding(.leading, 16)
                inputRow("비밀번호") {
                    SecureField("선택 사항", text: $hostPassword)
                }
                Divider().overlay(Theme.separator).padding(.leading, 16)
                Stepper(value: $hostMax, in: 2...16) {
                    HStack {
                        Text("최대 인원").font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(hostMax)명").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.secondaryText).monospacedDigit()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().overlay(Theme.separator).padding(.leading, 16)
                Toggle("로비에 공개", isOn: $hostPublic)
                    .font(.subheadline.weight(.medium))
                    .disabled(settings.lobbyURL.isEmpty)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
            .bentoSurface()

            Button {
                Haptics.tap(.medium)
                mp.host(name: hostName, port: UInt16(hostPort) ?? az_mp_default_port(), password: hostPassword,
                        maxPlayers: hostMax, isPublic: hostPublic, preferredGame: inGame)
            } label: {
                Label("방 만들고 참가", systemImage: "antenna.radiowaves.left.and.right")
            }
            .buttonStyle(PrimaryButtonStyle(height: 50))

            Text("방은 이 기기에서 실행됩니다. 같은 Wi-Fi에서는 자동으로 발견되며, 외부 접속은 UDP \(hostPort) 포트포워딩이나 VPS 전용 서버를 권장합니다.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - Reusable Cards

    private func roomCard(title: String, subtitle: String, players: Int, maxPlayers: Int,
                          locked: Bool, compatible: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap(.light)
            action()
        } label: {
            HStack(spacing: 14) {
                IconTile(systemName: locked ? "lock.fill" : "wifi",
                         color: compatible ? Theme.accent : Theme.secondaryText, size: 42)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                    if !compatible {
                        Text("프로토콜 버전 호환 불가")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.danger)
                    } else {
                        capacityDots(players: players, maxPlayers: maxPlayers)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    PIEMUBadge(title: "\(players)/\(maxPlayers)", tint: compatible ? Theme.accent : Theme.secondaryText)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(14)
            .bentoSurface(radius: Theme.tileRadius + 4)
        }
        .buttonStyle(TactileCardButtonStyle(pressedScale: 0.975))
        .disabled(!compatible)
        .opacity(compatible ? 1 : 0.6)
    }

    private func capacityDots(players: Int, maxPlayers: Int) -> some View {
        let shown = min(max(maxPlayers, 1), 8)
        return HStack(spacing: 4) {
            ForEach(0..<shown, id: \.self) { idx in
                Circle()
                    .fill(idx < players ? Theme.accent : Theme.raised)
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.top, 2)
    }

    private func inputRow<Field: View>(_ label: String, @ViewBuilder field: () -> Field) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .frame(width: 72, alignment: .leading)
            field()
                .font(.subheadline)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func emptyStateCard(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 10) {
            IconTile(systemName: icon, color: Theme.secondaryText, size: 44)
            Text(title).font(.system(.subheadline, design: .rounded, weight: .bold))
            Text(message)
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 20)
        .bentoSurface()
    }

    private func join(_ address: String, _ port: UInt16, needsPassword: Bool) {
        if needsPassword {
            password = ""
            passwordPrompt = (address, port)
        } else {
            mp.join(address: address, port: port, password: "")
        }
    }
}

/// Live room view with member roster, chat feed, and docked composer.
struct RoomView: View {
    var isTab = false
    @ObservedObject private var mp = MultiplayerManager.shared
    @State private var message = ""

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("참가자 \(mp.members.count)명")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(Theme.secondaryText)
                            Spacer()
                            Button(role: .destructive) {
                                Haptics.tap(.medium)
                                mp.leave()
                            } label: {
                                Label(mp.isHosting ? "방 닫기" : "방 나가기", systemImage: "rectangle.portrait.and.arrow.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.danger)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Theme.danger.opacity(0.12), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(mp.members.enumerated()), id: \.element.id) { idx, member in
                                HStack(spacing: 12) {
                                    IconTile(systemName: "person.fill", color: Theme.accent, size: 34)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(member.nickname).font(.subheadline.weight(.semibold))
                                        Text(member.game.isEmpty ? "게임 중 아님" : member.game)
                                            .font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                                    }
                                    Spacer()
                                    if mp.isModerator && member.nickname != AppSettings.shared.nickname {
                                        Menu {
                                            Button("추방") { mp.kick(member) }
                                            Button("차단", role: .destructive) { mp.ban(member) }
                                        } label: {
                                            Image(systemName: "ellipsis.circle")
                                                .font(.title3)
                                                .foregroundStyle(Theme.secondaryText)
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                if idx < mp.members.count - 1 {
                                    Divider().overlay(Theme.separator).padding(.leading, 58)
                                }
                            }
                        }
                        .bentoSurface()
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("채팅")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(Theme.secondaryText)
                            .padding(.leading, 4)

                        VStack(alignment: .leading, spacing: 8) {
                            if mp.chat.isEmpty {
                                Text("아직 메시지가 없습니다.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .padding(.vertical, 16)
                            } else {
                                ForEach(mp.chat) { line in
                                    if line.isSystem {
                                        Text(line.text)
                                            .font(.caption)
                                            .foregroundStyle(Theme.secondaryText)
                                            .frame(maxWidth: .infinity, alignment: .center)
                                            .padding(.vertical, 2)
                                    } else {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(line.nickname)
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(Theme.accent)
                                            Text(line.text)
                                                .font(.callout)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .bentoSurface()
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }

            HStack(spacing: 10) {
                TextField("메시지 입력", text: $message)
                    .font(.subheadline)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.raised, in: Capsule())
                    .onSubmit(send)
                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 38, height: 38)
                        .background(message.isEmpty ? Theme.raised : Theme.actionFill, in: Circle())
                }
                .disabled(message.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, isTab ? Theme.dockClearance : 14)
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) { Divider().overlay(Theme.separator) }
        }
        .background(SpatialCanvas())
    }

    private func send() {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Haptics.tap(.light)
        mp.send(trimmed)
        message = ""
    }
}
