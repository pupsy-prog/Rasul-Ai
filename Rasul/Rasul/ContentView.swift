import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import CFNetwork

struct Attachment: Identifiable {
    let id = UUID()
    let name: String
    let mime: String
    let data: Data
    var text: String? = nil
    var image: UIImage? = nil
}

struct Message: Identifiable {
    let id = UUID()
    let text: String
    let isUser: Bool
    var attachments: [Attachment] = []
}

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Чат", systemImage: "bubble.left.and.bubble.right.fill") {
                ChatView(
                    name: "Rasul",
                    greeting: "Привет! Я Rasul. Чем помочь?",
                    systemPrompt: "Ты Rasul — дружелюбный ИИ-помощник. Отвечай на языке пользователя, коротко и по делу.",
                    mono: false
                )
            }
            Tab("Code", systemImage: "chevron.left.forwardslash.chevron.right") {
                ChatView(
                    name: "Rasul Code",
                    greeting: "Привет! Я Rasul Code. Напиши, какой код нужен.",
                    systemPrompt: "Ты Rasul Code — помощник программиста. Пиши рабочий код, объясняй кратко, на языке пользователя.",
                    mono: true
                )
            }
            Tab("Ии", systemImage: "iphone") {
                PhoneView()
            }
        }
        .tint(.orange)
    }
}

// MARK: - Вкладка «Ии»

struct PhoneView: View {
    @AppStorage("pairingName") private var pairingName = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var showFiles = false
    @State private var askPair = false
    @State private var askVPN = false
    @State private var vpnOn = false
    @State private var notice: String? = nil

    var hasPairing: Bool { !pairingName.isEmpty }
    var connected: Bool { hasPairing && vpnOn }

    var title: String {
        if connected { return "Телефон подключён" }
        if hasPairing { return "Почти готово" }
        return "Ваш телефон не подключён"
    }

    var subtitle: String {
        if connected { return "Pairing файл: \(pairingName)" }
        if hasPairing { return "Осталось включить LocalDevVPN" }
        return "Подключите кнопками ниже"
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.orange.opacity(0.35), Color(.systemBackground), Color.purple.opacity(0.25)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 16) {
                Spacer()
                Image(systemName: connected ? "iphone.gen3.radiowaves.left.and.right" : "iphone.slash")
                    .font(.system(size: 54))
                    .foregroundStyle(connected ? Color.green : Color.primary)
                    .frame(width: 120, height: 120)
                    .glassEffect(.regular, in: .circle)
                Text(title)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 10) {
                    statusRow(hasPairing, "Pairing файл добавлен")
                    statusRow(vpnOn, "LocalDevVPN включён")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))

                Spacer()

                VStack(spacing: 12) {
                    Button { mainTapped() } label: {
                        Text(connected ? "Отключить" : "Подключить телефон")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)

                    Button { showFiles = true } label: {
                        Text("Pairing файл")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .padding()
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
            Button("Открыть настройки") {
                if let u = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(u)
                }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Rasul просит доступ к этому iPhone. Для подключения нужен pairing файл.")
        }
        .alert("Нужен LocalDevVPN", isPresented: $askVPN) {
            Button("Проверить снова") {
                vpnOn = vpnActive()
                if !vpnOn { askVPN = true }
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Откройте приложение LocalDevVPN, нажмите Connect и вернитесь в Rasul.")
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

    func mainTapped() {
        vpnOn = vpnActive()
        if connected {
            disconnect()
        } else if !hasPairing {
            askPair = true
        } else if !vpnOn {
            askVPN = true
        }
    }

    // Показывает, включён ли какой-нибудь VPN на телефоне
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
            vpnOn = vpnActive()
            if !vpnOn { askVPN = true }
        } catch {
            notice = "Не удалось сохранить файл"
        }
    }

    func disconnect() {
        let dest = URL.documentsDirectory.appending(path: "pairing_file")
        try? FileManager.default.removeItem(at: dest)
        pairingName = ""
    }
}

// MARK: - Камера

struct CameraView: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ p: CameraView) { parent = p }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Чат

struct ChatView: View {
    let greeting: String
    let systemPrompt: String
    let mono: Bool

    @AppStorage("geminiKey") private var apiKey = ""
    @State private var messages: [Message]
    @State private var title: String
    @State private var input = ""
    @State private var loading = false
    @State private var showKey = false

    @State private var pinned = false
    @State private var searching = false
    @State private var query = ""
    @State private var showStructure = false
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var confirmDelete = false

    @State private var attachments: [Attachment] = []
    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var notice: String? = nil

    let model = "gemini-3.5-flash"

    init(name: String, greeting: String, systemPrompt: String, mono: Bool) {
        self.greeting = greeting
        self.systemPrompt = systemPrompt
        self.mono = mono
        _messages = State(initialValue: [Message(text: greeting, isUser: false)])
        _title = State(initialValue: name)
    }

    var shown: [Message] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if !searching || q.isEmpty { return messages }
        return messages.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    var transcript: String {
        messages.map { ($0.isUser ? "Я: " : "Rasul: ") + $0.text }
            .joined(separator: "\n\n")
    }

    var canSend: Bool {
        let hasText = !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return !loading && (hasText || !attachments.isEmpty)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.orange.opacity(0.35), Color(.systemBackground), Color.purple.opacity(0.25)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                if searching { searchBar }
                chatList
                inputBar
            }
        }
        .sheet(isPresented: $showKey) {
            VStack(spacing: 16) {
                Text("API-ключ Gemini").font(.headline)
                SecureField("Вставь ключ сюда", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                Button("Готово") { showKey = false }
            }
            .padding()
            .presentationDetents([.height(220)])
        }
        .sheet(isPresented: $showStructure) { structureSheet }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView { addImage($0) }
                .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showPhotos, selection: $photoItems,
                      maxSelectionCount: 4, matching: .images)
        .onChange(of: photoItems) { loadPhotos() }
        .fileImporter(isPresented: $showFiles,
                      allowedContentTypes: [.pdf, .text, .json, .commaSeparatedText, .sourceCode, .image],
                      allowsMultipleSelection: false) { handleFile($0) }
        .alert("Переименовать", isPresented: $renaming) {
            TextField("Название", text: $newTitle)
            Button("Отмена", role: .cancel) {}
            Button("Готово") {
                let t = newTitle.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { title = t }
            }
        }
        .alert("Ошибка", isPresented: Binding(
            get: { notice != nil },
            set: { if !$0 { notice = nil } }
        )) {
            Button("Ок") {}
        } message: {
            Text(notice ?? "")
        }
        .confirmationDialog("Удалить чат?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                messages = [Message(text: greeting, isUser: false)]
                attachments = []
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    // MARK: - Верхняя панель

    var topBar: some View {
        HStack {
            Button { } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            Spacer()
            HStack(spacing: 4) {
                if pinned { Image(systemName: "pin.fill").font(.caption) }
                Text(title).font(.headline)
            }
            Spacer()
            Menu {
                Button { pinned.toggle() } label: {
                    Label(pinned ? "Открепить" : "Закрепить",
                          systemImage: pinned ? "pin.slash" : "pin")
                }
                Divider()
                Button { searching.toggle(); query = "" } label: {
                    Label("Найти в чате", systemImage: "magnifyingglass")
                }
                Button { showStructure = true } label: {
                    Label("Структура чата", systemImage: "list.bullet")
                }
                ShareLink(item: transcript) {
                    Label("Поделиться", systemImage: "square.and.arrow.up")
                }
                Button { newTitle = title; renaming = true } label: {
                    Label("Переименовать", systemImage: "pencil")
                }
                Button { } label: {
                    Label("Добавить в проект", systemImage: "folder")
                }
                .disabled(true)
                Button { showKey = true } label: {
                    Label("API-ключ", systemImage: "key")
                }
                Divider()
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("Удалить", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
            TextField("Найти в чате", text: $query)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                }
            }
        }
        .padding(12)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    // MARK: - Чат

    var chatList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(shown) { m in bubble(m) }
                    if loading {
                        HStack {
                            ProgressView()
                                .padding(12)
                                .glassEffect(.regular, in: .capsule)
                            Spacer()
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding()
            }
            .onChange(of: messages.count) {
                withAnimation { proxy.scrollTo("bottom") }
            }
        }
    }

    func bubble(_ m: Message) -> some View {
        let glass: Glass = m.isUser ? Glass.regular.tint(.orange) : Glass.regular
        let font: Font = mono ? Font.system(.callout, design: .monospaced) : Font.body
        return HStack {
            if m.isUser { Spacer(minLength: 50) }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(m.attachments) { a in
                    if let img = a.image {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Label(a.name, systemImage: "doc.fill").font(.callout)
                    }
                }
                if !m.text.isEmpty {
                    Text(m.text)
                        .font(font)
                        .textSelection(.enabled)
                }
            }
            .foregroundStyle(m.isUser ? Color.white : Color.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassEffect(glass, in: .rect(cornerRadius: 22))
            if !m.isUser { Spacer(minLength: 50) }
        }
    }

    // MARK: - Поле ввода

    var attachmentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments) { a in
                    HStack(spacing: 6) {
                        if let img = a.image {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 36, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            Image(systemName: "doc.fill")
                        }
                        Text(a.name)
                            .font(.caption)
                            .lineLimit(1)
                            .frame(maxWidth: 110)
                        Button {
                            attachments.removeAll { $0.id == a.id }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(6)
                    .glassEffect(.regular, in: .rect(cornerRadius: 14))
                }
            }
        }
    }

    var inputBar: some View {
        VStack(spacing: 8) {
            if !attachments.isEmpty { attachmentStrip }

            HStack(spacing: 8) {
                Menu {
                    Button { showCamera = true } label: {
                        Label("Камера", systemImage: "camera")
                    }
                    .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                    Button { showPhotos = true } label: {
                        Label("Фото", systemImage: "photo")
                    }
                    Button { showFiles = true } label: {
                        Label("Файлы", systemImage: "doc")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.title3)
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .background(Color.primary.opacity(0.1), in: .circle)
                }

                TextField("Спросите Rasul", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(.horizontal, 4)

                Button { } label: {
                    Image(systemName: "mic")
                        .font(.title3)
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .background(Color.primary.opacity(0.1), in: .circle)
                }

                Button { send() } label: {
                    Image(systemName: "arrow.up")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(Color(.systemBackground))
                        .frame(width: 40, height: 40)
                        .background(Color.primary, in: .circle)
                        .opacity(canSend ? 1 : 0.35)
                }
                .disabled(!canSend)
            }
            .padding(6)
            .glassEffect(.regular, in: .capsule)
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    var structureSheet: some View {
        NavigationStack {
            List(messages.filter { $0.isUser }) { m in
                Text(m.text.isEmpty ? "Вложение" : m.text).lineLimit(2)
            }
            .overlay {
                if !messages.contains(where: { $0.isUser }) {
                    Text("Пока пусто").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Структура чата")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Вложения

    func addImage(_ img: UIImage) {
        let maxSide: CGFloat = 1280
        let scale = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
        if let d = resized.jpegData(compressionQuality: 0.7) {
            attachments.append(Attachment(name: "Фото", mime: "image/jpeg", data: d, image: resized))
        }
    }

    func loadPhotos() {
        let items = photoItems
        photoItems = []
        guard !items.isEmpty else { return }
        Task {
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    addImage(img)
                }
            }
        }
    }

    func handleFile(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else {
            notice = "Не удалось открыть файл"
            return
        }
        guard data.count < 10_000_000 else {
            notice = "Файл слишком большой (максимум 10 МБ)"
            return
        }
        let name = url.lastPathComponent
        let type = UTType(filenameExtension: url.pathExtension)

        if type?.conforms(to: .image) == true, let img = UIImage(data: data) {
            addImage(img)
        } else if type?.conforms(to: .pdf) == true {
            attachments.append(Attachment(name: name, mime: "application/pdf", data: data))
        } else if let s = String(data: data, encoding: .utf8) {
            attachments.append(Attachment(name: name, mime: "text/plain", data: data, text: s))
        } else {
            notice = "Этот тип файла пока не поддерживается"
        }
    }

    // MARK: - Gemini

    func send() {
        guard canSend else { return }
        guard !apiKey.isEmpty else { showKey = true; return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        messages.append(Message(text: text, isUser: true, attachments: attachments))
        input = ""
        attachments = []
        loading = true
        Task {
            let reply = await askGemini()
            messages.append(Message(text: reply, isUser: false))
            loading = false
        }
    }

    func parts(for m: Message) -> [[String: Any]] {
        var p: [[String: Any]] = []
        for a in m.attachments {
            if let t = a.text {
                p.append(["text": "Файл «\(a.name)»:\n\(t)"])
            } else {
                p.append(["inline_data": ["mime_type": a.mime,
                                          "data": a.data.base64EncodedString()]])
            }
        }
        if !m.text.isEmpty { p.append(["text": m.text]) }
        if p.isEmpty { p.append(["text": " "]) }
        return p
    }

    func askGemini() async -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else {
            return "Ошибка адреса"
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let history = Array(messages.drop(while: { !$0.isUser }))
        let contents: [[String: Any]] = history.map {
            ["role": $0.isUser ? "user" : "model",
             "parts": parts(for: $0)]
        }
        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": systemPrompt]]],
            "contents": contents
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return "Не удалось прочитать ответ"
            }
            if let err = json["error"] as? [String: Any],
               let msg = err["message"] as? String {
                return "Ошибка: \(msg)"
            }
            if let c = (json["candidates"] as? [[String: Any]])?.first,
               let content = c["content"] as? [String: Any],
               let parts = content["parts"] as? [[String: Any]] {
                let text = parts.compactMap { $0["text"] as? String }.joined()
                if !text.isEmpty { return text }
            }
            return "Пустой ответ"
        } catch {
            return "Нет связи: \(error.localizedDescription)"
        }
    }
}
