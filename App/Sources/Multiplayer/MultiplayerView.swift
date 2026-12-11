import AzaharCore
import SwiftUI

/// Clean multiplayer browser (LAN, lobby, direct connect, host) and live room.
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

    var body: some View {
        Group {
            if mp.isConnected {
                RoomView()
            } else {
                browser
            }
        }
        .navigationTitle(mp.isConnected ? (mp.roomName.isEmpty ? "방" : mp.roomName) : "멀티플레이")
        .navigationBarTitleDisplayMode(.inline)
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
        }
        .onDisappear { lan.stopBrowsing() }
    }

    private var browser: some View {
        ThemedForm {
            Section {
                Picker("연결 방식", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                LabeledContent("닉네임") {
                    TextField("4–20자", text: $settings.nickname)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            } footer: {
                Text("로컬 무선 통신을 에뮬레이트합니다. 참가자 모두 같은 게임과 같은 버전이 필요합니다.")
            }

            switch tab {
            case .lan: lanSection
            case .lobby: lobbySection
            case .direct: directSection
            case .host: hostSection
            }
        }
        .disabled(mp.isBusy)
        .overlay {
            if mp.isBusy {
                ProgressView("연결 중…")
                    .padding(20)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    @ViewBuilder private var lanSection: some View {
        Section {
            if !settings.lanDiscovery {
                Text("설정 › 멀티플레이에서 LAN 자동 검색이 꺼져 있습니다.")
                    .foregroundStyle(Theme.secondaryText)
            } else if lan.rooms.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("같은 Wi-Fi의 방을 찾는 중…").foregroundStyle(Theme.secondaryText)
                }
            }
            ForEach(lan.rooms) { room in
                Button {
                    join(room.bestAddress, room.port, needsPassword: room.hasPassword)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(room.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                            Text("\(room.host) · \(room.game.isEmpty ? "모든 게임" : room.game)")
                                .font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                        Spacer()
                        if room.hasPassword {
                            Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.secondaryText)
                        }
                        Text("\(room.players)/\(room.maxPlayers)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
        } footer: {
            Text("같은 Wi-Fi 또는 핫스팟에 연결되어 있으면 자동으로 검색됩니다.")
        }
    }

    @ViewBuilder private var lobbySection: some View {
        Section {
            if let err = mp.lobbyError {
                Text(err).foregroundStyle(Theme.secondaryText)
            } else if mp.lobbyRooms.isEmpty {
                Text("열린 공개 방이 없습니다.").foregroundStyle(Theme.secondaryText)
            }
            ForEach(mp.lobbyRooms) { room in
                Button {
                    join(room.address, room.port, needsPassword: room.has_password)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(room.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                            Text(room.preferred_game.isEmpty ? "모든 게임" : room.preferred_game)
                                .font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                        Spacer()
                        Text("\(room.members.count)/\(room.max_players)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                .disabled(!room.compatible)
            }
        } header: {
            HStack {
                Text(settings.lobbyURL.isEmpty ? "공개 로비" : settings.lobbyURL)
                Spacer()
                Button { mp.refreshLobby() } label: { Image(systemName: "arrow.clockwise") }
            }
        } footer: {
            Text("설정 › 멀티플레이에서 로비 서버 주소를 입력할 수 있습니다.")
        }
    }

    @ViewBuilder private var directSection: some View {
        Section {
            TextField("방 주소 (IP 또는 도메인)", text: $directAddress)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("포트", text: $directPort).keyboardType(.numberPad)
            SecureField("비밀번호 (선택)", text: $password)
            Button("방 참가") {
                mp.join(address: directAddress.trimmingCharacters(in: .whitespaces),
                        port: UInt16(directPort) ?? az_mp_default_port(), password: password)
            }
            .disabled(directAddress.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    @ViewBuilder private var hostSection: some View {
        Section {
            TextField("방 이름 (3–20자)", text: $hostName)
            TextField("포트", text: $hostPort).keyboardType(.numberPad)
            SecureField("비밀번호 (선택)", text: $hostPassword)
            Stepper("최대 \(hostMax)명", value: $hostMax, in: 2...16)
            Toggle("로비에 공개", isOn: $hostPublic).disabled(settings.lobbyURL.isEmpty)
            Button("방 만들고 참가") {
                mp.host(name: hostName, port: UInt16(hostPort) ?? az_mp_default_port(), password: hostPassword,
                        maxPlayers: hostMax, isPublic: hostPublic, preferredGame: inGame)
            }
        } footer: {
            Text("같은 Wi-Fi에서는 자동으로 발견됩니다. 외부 접속은 UDP \(hostPort) 포트포워딩이 필요합니다.")
        }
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

struct RoomView: View {
    @ObservedObject private var mp = MultiplayerManager.shared
    @State private var message = ""

    var body: some View {
        VStack(spacing: 0) {
            ThemedForm {
                Section("참가자 \(mp.members.count)명") {
                    ForEach(mp.members) { m in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.nickname)
                                Text(m.game.isEmpty ? "게임 중 아님" : m.game)
                                    .font(.caption).foregroundStyle(Theme.secondaryText)
                            }
                            Spacer()
                            if mp.isModerator && m.nickname != AppSettings.shared.nickname {
                                Menu {
                                    Button("추방") { mp.kick(m) }
                                    Button("차단", role: .destructive) { mp.ban(m) }
                                } label: { Image(systemName: "ellipsis.circle") }
                            }
                        }
                    }
                }
                Section("채팅") {
                    ForEach(mp.chat) { line in
                        if line.isSystem {
                            Text(line.text).font(.caption).foregroundStyle(Theme.secondaryText)
                        } else {
                            (Text(line.nickname).bold() + Text(": " + line.text)).font(.callout)
                        }
                    }
                }
                Section {
                    Button(mp.isHosting ? "방 닫기" : "방 나가기", role: .destructive) { mp.leave() }
                }
            }
            HStack(spacing: 8) {
                TextField("메시지 입력", text: $message)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(send)
                Button("보내기", action: send).disabled(message.isEmpty)
            }
            .padding(12)
            .background(Theme.surface)
        }
    }

    private func send() {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        mp.send(trimmed)
        message = ""
    }
}
