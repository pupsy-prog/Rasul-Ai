import SwiftUI
import CFNetwork
import UniformTypeIdentifiers

struct PhoneTab: View {
    @AppStorage("pairingName") private var pairingName = ""
    @AppStorage("deviceIP") private var deviceIP = "10.7.0.1"
    @Environment(\.scenePhase) private var scenePhase
    @State private var showFiles = false
    @State private var askPair = false
    @State private var askVPN = false
    @State private var vpnOn = false
    @State private var busy = false
    @State private var info: DeviceInfo? = nil
    @State private var failure: String? = nil
    @State private var notice: String? = nil

    @State private var rasulOn = false
    @State private var applying = false

    @State private var devModeText: String? = nil
    @State private var devModeBusy = false

    @State private var siriWarningCount = 0
    @State private var showSiriWarning = false

    var hasPairing: Bool { !pairingName.isEmpty }

    var title: String {
        if busy { return "Подключаюсь…" }
        if info != nil { return "Телефон подключён" }
        if failure != nil { return "Не удалось подключиться" }
        if hasPairing { return "Почти готово" }
        return "Ваш телефон не подключён"
    }

    var subtitle: String {
        if info != nil { return "Rasul связался с системой iPhone" }
        if hasPairing { return "Включи LocalDevVPN и нажми «Подключить телефон»" }
        return "Подключите кнопками ниже"
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.orange.opacity(0.35), Color(.systemBackground), Color.purple.opacity(0.25)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: info != nil ? "iphone.gen3.radiowaves.left.and.right" : "iphone.slash")
                        .font(.system(size: 54))
                        .foregroundStyle(info != nil ? Color.green : Color.primary)
                        .frame(width: 120, height: 120)
                        .glassEffect(.regular, in: .circle)
                        .padding(.top, 30)
                    Text(title)
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                    Text(subtitle)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    VStack(alignment: .leading, spacing: 10) {
                        statusRow(hasPairing, "Pairing файл добавлен")
                        statusRow(vpnOn, "LocalDevVPN включён")
                        statusRow(info != nil, "Связь с iPhone")
                        HStack {
                            Text("Адрес").foregroundStyle(.secondary)
                            TextField("10.7.0.1", text: $deviceIP)
                                .keyboardType(.numbersAndPunctuation)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.regular, in: .rect(cornerRadius: 22))

                    if let i = info {
                        VStack(alignment: .leading, spacing: 8) {
                            infoRow("Имя", i.name)
                            infoRow("Модель", i.model)
                            infoRow("iOS", i.version)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    }

                    if info != nil {
                        VStack(spacing: 10) {
                            if applying {
                                HStack {
                                    ProgressView()
                                    Text("Применяю изменения…")
                                    Spacer()
                                }
                            } else {
                                Toggle(isOn: $rasulOn) {
                                    Label("Rasul", systemImage: rasulOn ? "checkmark.seal.fill" : "seal")
                                }
                                .tint(.orange)
                                .onChange(of: rasulOn) { _, newValue in
                                    if newValue {
                                        applying = true
                                        Task {
                                            try? await Task.sleep(nanoseconds: 2_000_000_000)
                                            applying = false
                                            siriWarningCount = 0
                                            showSiriWarning = true
                                        }
                                    }
                                }
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    }

                    if info != nil {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Режим разработчика").font(.headline)
                            if devModeBusy {
                                HStack { ProgressView(); Text("Проверяю…") }
                            } else if let t = devModeText {
                                Text(t).foregroundStyle(.secondary)
                            }
                            HStack {
                                Button("Проверить") { checkDevMode() }
                                Button("Включить") { turnOnDevMode() }
                            }
                            .buttonStyle(.glass)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    }

                    if let f = failure {
                        Text(f)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    }
                }
                .padding(.horizontal)
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button { mainTapped() } label: {
                    Text(info != nil ? "Отключить" : (busy ? "Подключаюсь…" : "Подключить телефон"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(busy)

                Button { showFiles = true } label: {
                    Text("Pairing файл").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .onAppear { vpnOn = vpnActive() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { vpnOn = vpnActive() }
        }
        .fileImporter(isPresented: $showFiles,
                      allowedContentTypes: [.item],
                      allowsMultipleSelection: false) { importPairing($0) }
        .alert("Сопряжение с Rasul", isPresented: $askPair) {
            Button("Выбрать pairing файл") { showFiles = true }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Rasul просит доступ к этому iPhone. Для подключения нужен pairing файл.")
        }
        .alert("Нужен LocalDevVPN", isPresented: $askVPN) {
            Button("Проверить снова") {
                vpnOn = vpnActive()
                if vpnOn { connect() } else { askVPN = true }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Откройте приложение LocalDevVPN, нажмите Connect и вернитесь в Rasul.")
        }
        .alert("Rasul", isPresented: $showSiriWarning) {
            Button("Открыть настройки Siri") {
                if let u = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(u)
                }
            }
            Button("Хорошо") {
                siriWarningCount += 1
                if siriWarningCount < 3 {
                    showSiriWarning = true
                }
            }
        } message: {
            Text(siriWarningCount == 0
                 ? "Пожалуйста, выключите Siri для нормальной работы Rasul"
                 : "Не забудь выключить Siri в настройках")
        }
        .alert("Rasul", isPresented: Binding(
            get: { notice != nil },
            set: { if !$0 { notice = nil } }
        )) {
            Button("Ок") {}
        } message: {
            Text(notice ?? "")
        }
    }

    func statusRow(_ ok: Bool, _ text: String) -> some View {
        Label(text, systemImage: ok ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(ok ? Color.green : Color.secondary)
    }

    func infoRow(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(.secondary)
            Spacer()
            Text(value).textSelection(.enabled)
        }
    }

    func mainTapped() {
        vpnOn = vpnActive()
        if info != nil { info = nil; rasulOn = false; applying = false; return }
        if !hasPairing { askPair = true; return }
        if !vpnOn { askVPN = true; return }
        connect()
    }

    func connect() {
        busy = true
        failure = nil
        let ip = deviceIP.trimmingCharacters(in: .whitespaces)
        let path = URL.documentsDirectory.appending(path: "pairing_file").path
        Task {
            let result = await Task.detached {
                DeviceBridge.fetchInfo(ip: ip, pairingPath: path)
            }.value
            busy = false
            switch result {
            case .success(let i): info = i
            case .failure(let e): failure = e.text
            }
        }
    }

    func checkDevMode() {
        devModeBusy = true
        let ip = deviceIP.trimmingCharacters(in: .whitespaces)
        let path = URL.documentsDirectory.appending(path: "pairing_file").path
        Task {
            let result = await Task.detached { DeviceBridge.devModeStatus(ip: ip, pairingPath: path) }.value
            devModeBusy = false
            switch result {
            case .success(let on): devModeText = on ? "Включён ✅" : "Выключен"
            case .failure(let e): devModeText = e.text
            }
        }
    }

    func turnOnDevMode() {
        devModeBusy = true
        let ip = deviceIP.trimmingCharacters(in: .whitespaces)
        let path = URL.documentsDirectory.appending(path: "pairing_file").path
        Task {
            let result = await Task.detached { DeviceBridge.enableDevMode(ip: ip, pairingPath: path) }.value
            devModeBusy = false
            switch result {
            case .success(let msg): devModeText = msg
            case .failure(let e): devModeText = e.text
            }
        }
    }

    func vpnActive() -> Bool {
        guard let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any],
              let scoped = settings["__SCOPED__"] as? [String: Any] else { return false }
        return scoped.keys.contains { key in
            ["tap", "tun", "ppp", "ipsec"].contains { key.contains($0) }
        }
    }

    func importPairing(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url), !data.isEmpty else {
            notice = "Не удалось прочитать файл"
            return
        }
        guard data.count < 1_000_000 else {
            notice = "Файл слишком большой для pairing файла"
            return
        }
        let dest = URL.documentsDirectory.appending(path: "pairing_file")
        do {
            try data.write(to: dest)
            pairingName = url.lastPathComponent
            info = nil
            failure = nil
            vpnOn = vpnActive()
            if !vpnOn { askVPN = true }
        } catch {
            notice = "Не удалось сохранить файл"
        }
    }
}
