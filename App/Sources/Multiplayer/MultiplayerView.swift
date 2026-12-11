import AzaharCore
import SwiftUI

/// Lobby / LAN / direct connect / host, and the room screen once connected.
struct MultiplayerView: View {
    var inGame: Game? = nil
    /// Shown as a tab of the app (no "完成" button, large title).
    var isTab = false
    @ObservedObject private var mp = MultiplayerManager.shared
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var lan = MultiplayerManager.shared.lan
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable, Identifiable {
        case lobby = "공개 로비", lan = "로컬 LAN", direct = "직접 연결", host = "방 만들기"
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
        .navigationBarTitleDisplayMode(isTab ? .large : .inline)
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
                Picker("방식", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                LabeledContent("닉네임") {
                    TextField("4–20자", text: $settings.nickname)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
            } footer: {
                Text("멀티플레이는 로컬 무선 통신을 에뮬레이트합니다. 모든 참가자가 같은 게임과 같은 버전을 실행해야 하며, 호환되는 Azahar 방과도 연결할 수 있습니다.")
            }

            switch tab {
            case .lobby: lobbySection
            case .lan: lanSection
            case .direct: directSection
            case .host: hostSection
            }
        }
        .themedList()
        .disabled(mp.isBusy)
        .overlay { if mp.isBusy { ProgressView("연결 중").padding(20).background(Theme.surface, in: RoundedRectangle(cornerRadius: 16)) } }
    }

    // MARK: Sections

    @ViewBuilder private var lobbySection: some View {
        Section {
            if let err = mp.lobbyError {
                Text(err).foregroundStyle(.secondary)
            }
            ForEach(mp.lobbyRooms) { room in
                Button {
                    Haptics.tap(.light)
                    join(room.address, room.port, needsPassword: room.has_password)
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemName: room.has_password ? "lock.fill" : "globe", color: room.compatible ? Theme.accent : Theme.secondaryText)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(room.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text(room.preferred_game.isEmpty ? "모든 게임" : room.preferred_game)
                                .font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                            if !room.compatible {
                                Text("프로토콜 버전이 호환되지 않습니다").font(.caption2).foregroundStyle(Theme.danger)
                            }
                        }
                        Spacer(minLength: 0)
                        PIEMUBadge(title: "\(room.members.count)/\(room.max_players)", tint: room.compatible ? Theme.accent : Theme.secondaryText)
                    }
                    .padding(.vertical, 2)
                }
                .disabled(!room.compatible)
            }
        } header: {
            HStack {
                Text(settings.lobbyURL.isEmpty ? "로비" : settings.lobbyURL)
                Spacer()
                Button { mp.refreshLobby() } label: { Image(systemName: "arrow.clockwise") }
            }
        } footer: {
            Text("설정 › 멀티플레이에서 직접 구축한 로비 서버 주소를 입력하세요 (예: http://your-server:5000). 자세한 내용은 Server/README.md를 참고하세요.")
        }
    }

    @ViewBuilder private var lanSection: some View {
        Section {
            if !settings.lanDiscovery {
                Text("설정에서 LAN 자동 검색이 꺼져 있습니다.").foregroundStyle(.secondary)
            } else if lan.rooms.isEmpty {
                HStack { ProgressView(); Text("같은 Wi-Fi의 방을 찾는 중…").foregroundStyle(.secondary) }
            }
            ForEach(lan.rooms) { room in
                Button {
                    Haptics.tap(.light)
                    join(room.bestAddress, room.port, needsPassword: room.hasPassword)
                } label: {
                    HStack(spacing: 12) {
                        IconTile(systemName: room.hasPassword ? "lock.fill" : "wifi", color: Theme.accent)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(room.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text("\(room.host) · \(room.game.isEmpty ? "모든 게임" : room.game)")
                                .font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        PIEMUBadge(title: "\(room.players)/\(room.maxPlayers)", tint: Theme.accent)
                    }
                    .padding(.vertical, 2)
                }
            }
        } footer: {
            Text("같은 Wi-Fi(또는 방장의 개인용 핫스팟)에 연결되어 있으면 IP 입력 없이 자동으로 검색됩니다. 처음 사용할 때 '로컬 네트워크' 권한을 허용해 주세요.")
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
            .disabled(directAddress.isEmpty)
        } footer: {
            Text("PC/Android 플레이어가 연 방이나 VPS에서 실행 중인 azahar-room 전용 서버 등 모든 Azahar 방에 참가할 수 있습니다.")
        }
    }

    @ViewBuilder private var hostSection: some View {
        Section {
            TextField("방 이름 (3–20자)", text: $hostName)
            TextField("포트", text: $hostPort).keyboardType(.numberPad)
            SecureField("비밀번호 (선택)", text: $hostPassword)
            Stepper("최대 \(hostMax)명", value: $hostMax, in: 2...16)
            Toggle("로비에 공개", isOn: $hostPublic).disabled(settings.lobbyURL.isEmpty)
            Button("만들고 참가") {
                mp.host(name: hostName, port: UInt16(hostPort) ?? az_mp_default_port(), password: hostPassword,
                        maxPlayers: hostMax, isPublic: hostPublic, preferredGame: inGame)
            }
        } footer: {
            Text("방은 이 기기에서 실행됩니다. 같은 Wi-Fi의 플레이어는 자동으로 찾을 수 있으며, 외부 플레이어가 참가하려면 공유기에서 UDP \(hostPort) 포트를 이 기기로 포트포워딩하거나 VPS 전용 서버를 사용하는 것을 권장합니다.")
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

/// Members + chat of the current room.
struct RoomView: View {
    @ObservedObject private var mp = MultiplayerManager.shared
    @State private var message = ""

    var body: some View {
        VStack(spacing: 0) {
            List { Group {
                Section("참가자 \(mp.members.count)") {
                    ForEach(mp.members) { m in
                        HStack {
                            Image(systemName: "person.fill")
                            VStack(alignment: .leading) {
                                Text(m.nickname)
                                Text(m.game.isEmpty ? "게임 중 아님" : m.game).font(.caption).foregroundStyle(.secondary)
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
                            Text(line.text).font(.caption).foregroundStyle(.secondary)
                        } else {
                            (Text(line.nickname).bold() + Text(": " + line.text)).font(.callout)
                        }
                    }
                }
                Section {
                    Button(mp.isHosting ? "방 닫기" : "방 나가기", role: .destructive) { mp.leave() }
                }
            }.listRowBackground(Theme.surface) }
            .themedList()
            HStack {
                TextField("메시지 입력", text: $message).textFieldStyle(.roundedBorder)
                    .onSubmit(send)
                Button("보내기", action: send).disabled(message.isEmpty)
            }
            .padding()
            .background(Theme.surface)
        }
    }

    private func send() {
        mp.send(message)
        message = ""
    }
}
