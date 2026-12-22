import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct Attachment: Identifiable {
    let id = UUID()
    let name: String
    let mime: String
    let data: Data
    var text: String? = nil
    var image: UIImage? = nil
}

struct Message: Identifiable, Codable {
    var id = UUID()
    var text: String
    var isUser: Bool
    var attachments: [Attachment] = []

    enum CodingKeys: String, CodingKey { case id, text, isUser }
}

struct Conversation: Identifiable, Codable {
    var id = UUID()
    var title: String
    var messages: [Message]
    var updated = Date()
}

@MainActor
final class ChatStore: ObservableObject {
    private let fileURL: URL
    let greeting: String
    let baseTitle: String

    @Published var conversations: [Conversation] {
        didSet { save() }
    }
    @Published var currentID: UUID

    init(key: String, baseTitle: String, greeting: String) {
        self.greeting = greeting
        self.baseTitle = baseTitle
        let url = URL.documentsDirectory.appending(path: "chats-\(key).json")
        self.fileURL = url
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([Conversation].self, from: data),
           !saved.isEmpty {
            self.conversations = saved
            self.currentID = saved[0].id
        } else {
            let c = Conversation(title: baseTitle, messages: [Message(text: greeting, isUser: false)])
            self.conversations = [c]
            self.currentID = c.id
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(conversations) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func idx(_ id: UUID) -> Int? {
        conversations.firstIndex { $0.id == id }
    }

    var current: Conversation {
        conversations.first { $0.id == currentID } ?? conversations[0]
    }

    var messages: [Message] { current.messages }

    func messages(of id: UUID) -> [Message] {
        guard let i = idx(id) else { return [] }
        return conversations[i].messages
    }

    func newChat() {
        let c = Conversation(title: baseTitle, messages: [Message(text: greeting, isUser: false)])
        conversations.insert(c, at: 0)
        currentID = c.id
    }

    func select(_ id: UUID) { currentID = id }

    func delete(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        if conversations.isEmpty {
            newChat()
        } else if !conversations.contains(where: { $0.id == currentID }) {
            currentID = conversations[0].id
        }
    }

    func rename(_ title: String) {
        guard let i = idx(currentID) else { return }
        conversations[i].title = title
    }

    func append(_ m: Message, in id: UUID) {
        guard let i = idx(id) else { return }
        conversations[i].messages.append(m)
        conversations[i].updated = Date()
        if m.isUser && conversations[i].title == baseTitle {
            let t = m.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { conversations[i].title = String(t.prefix(30)) }
        }
    }

    func setLast(_ text: String, in id: UUID) {
        guard let i = idx(id), !conversations[i].messages.isEmpty else { return }
        conversations[i].messages[conversations[i].messages.count - 1].text = text
    }
}

struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Чат", systemImage: "bubble.left.and.bubble.right.fill") {
                ChatView(
                    storeKey: "main",
                    name: "Rasul",
                    greeting: "Привет! Я Rasul. Чем помочь?",
                    systemPrompt: "Ты Rasul — дружелюбный ИИ-помощник. Отвечай на языке пользователя, коротко и по делу. Если пользователь просит открыть приложение, вызвать такси или открыть сайт, вызывай соответствующую функцию.",
                    mono: false
                )
            }
            Tab("Code", systemImage: "chevron.left.forwardslash.chevron.right") {
                ChatView(
                    storeKey: "code",
                    name: "Rasul Code",
                    greeting: "Привет! Я Rasul Code. Напиши, какой код нужен.",
                    systemPrompt: "Ты Rasul Code — помощник программиста. Пиши рабочий код, объясняй кратко, на языке пользователя.",
                    mono: true
                )
            }
            Tab("Ии", systemImage: "iphone") {
                PhoneTab()
            }
            Tab("Настройки", systemImage: "gearshape.fill") {
                SettingsTab()
            }
        }
        .tint(.orange)
    }
}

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

struct ChatView: View {
    let greeting: String
    let systemPrompt: String
    let mono: Bool

    @StateObject private var store: ChatStore

    @AppStorage("geminiKey") private var apiKey = ""
    @AppStorage("geminiModel") private var model = "gemini-3.5-flash-lite"
    @AppStorage("rasulEnabled") private var rasulEnabled = true
    @AppStorage("speakReplies") private var speak = false

    @State private var input = ""
    @State private var loading = false
    @State private var showKey = false
    @State private var showSidebar = false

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

    init(storeKey: String, name: String, greeting: String, systemPrompt: String, mono: Bool) {
        self.greeting = greeting
        self.systemPrompt = systemPrompt
        self.mono = mono
        _store = StateObject(wrappedValue: ChatStore(key: storeKey, baseTitle: name, greeting: greeting))
    }

    var effectiveKey: String { apiKey.isEmpty ? builtInKey : apiKey }

    var shown: [Message] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if !searching || q.isEmpty { return store.messages }
        return store.messages.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    var transcript: String {
        store.messages.map { ($0.isUser ? "Я: " : "Rasul: ") + $0.text }
            .joined(separator: "\n\n")
    }

    var canSend: Bool {
        let hasText = !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return !loading && (hasText || !attachments.isEmpty)
    }

    var waitingForFirstWord: Bool {
        loading && (store.messages.last?.text.isEmpty ?? false)
    }

    var body: some View {
        ZStack(alignment: .leading) {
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

            if showSidebar {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .onTapGesture { showSidebar = false }
                    .transition(.opacity)
                sidebar
                    .padding(8)
                    .transition(.move(edge: .leading))
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { v in
                    let dx = v.translation.width
                    let dy = abs(v.translation.height)
                    if dx > 80 && dy < 60 {
                        showSidebar = true
                    } else if dx < -80 && dy < 60 {
                        showSidebar = false
                    }
                }
        )
        .animation(.easeInOut(duration: 0.25), value: showSidebar)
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
                if !t.isEmpty { store.rename(t) }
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
                store.delete(store.currentID)
                attachments = []
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    // MARK: - Боковая панель со списком чатов

    var sidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Чаты").font(.title2.bold())
                Spacer()
                Button {
                    store.newChat()
                    showSidebar = false
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.title3)
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
            }

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(store.conversations) { c in
                        Button {
                            store.select(c.id)
                            showSidebar = false
                        } label: {
                            HStack {
                                Text(c.title).lineLimit(1)
                                Spacer()
                            }
                            .padding(12)
                            .background(
                                c.id == store.currentID ? Color.orange.opacity(0.25) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                        }
                        .foregroundStyle(.primary)
                        .contextMenu {
                            Button(role: .destructive) {
                                store.delete(c.id)
                            } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 300)
        .frame(maxHeight: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    // MARK: - Верхняя панель

    var topBar: some View {
        HStack {
            Button { showSidebar = true } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .glassEffect(.regular.interactive(), in: .circle)
            }
            Spacer()
            HStack(spacing: 4) {
                if pinned { Image(systemName: "pin.fill").font(.caption) }
                Text(store.current.title).font(.headline).lineLimit(1)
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
                Button { newTitle = store.current.title; renaming = true } label: {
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
                    ForEach(shown) { m in
                        if !(m.text.isEmpty && m.attachments.isEmpty) {
                            bubble(m)
                        }
                    }
                    if waitingForFirstWord {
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
            .onChange(of: store.messages.count) {
                withAnimation { proxy.scrollTo("bottom") }
            }
            .onChange(of: store.messages.last?.text) {
                proxy.scrollTo("bottom")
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
            List(store.messages.filter { $0.isUser }) { m in
                Text(m.text.isEmpty ? "Вложение" : m.text).lineLimit(2)
            }
            .overlay {
                if !store.messages.contains(where: { $0.isUser }) {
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

    // MARK: - Gemini (ответ идёт потоком, умеет открывать приложения)

    func send() {
        guard canSend else { return }
        guard rasulEnabled else {
            notice = "Rasul отключён в Настройках iPhone. Включи его там (Настройки → Rasul → Rasul AI), чтобы продолжить."
            return
        }
        guard !effectiveKey.isEmpty else { showKey = true; return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let cid = store.currentID
        store.append(Message(text: text, isUser: true, attachments: attachments), in: cid)
        store.append(Message(text: "", isUser: false), in: cid)
        input = ""
        attachments = []
        loading = true
        Speaker.shared.stop()
        Task {
            await stream(in: cid)
            loading = false
            if speak, let last = store.messages(of: cid).last, !last.text.isEmpty {
                Speaker.shared.speak(last.text)
            }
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

    func stream(in cid: UUID) async {
        let trimmed = model.trimmingCharacters(in: .whitespaces)
        let name = trimmed.isEmpty ? "gemini-3.5-flash-lite" : trimmed
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(name):streamGenerateContent?alt=sse") else {
            store.setLast("Ошибка адреса", in: cid)
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(effectiveKey, forHTTPHeaderField: "x-goog-api-key")

        let all = store.messages(of: cid)
        let history = Array(all.dropLast().drop(while: { !$0.isUser }))
        let contents: [[String: Any]] = history.map {
            ["role": $0.isUser ? "user" : "model",
             "parts": parts(for: $0)]
        }
        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": systemPrompt]]],
            "contents": contents,
            "tools": [["function_declarations": Actions.declarations]]
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (bytes, response) = try await URLSession.shared.bytes(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status != 200 {
                var raw = ""
                for try await line in bytes.lines { raw += line + "\n" }
                var msg = "Ошибка \(status)"
                if let d = raw.data(using: .utf8),
                   let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                   let e = j["error"] as? [String: Any],
                   let m = e["message"] as? String {
                    msg += ": " + m
                }
                store.setLast(msg, in: cid)
                return
            }
            var full = ""
            for try await line in bytes.lines {
                guard line.hasPrefix("data:") else { continue }
                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                guard let d = payload.data(using: .utf8),
                      let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let c = (j["candidates"] as? [[String: Any]])?.first,
                      let content = c["content"] as? [String: Any],
                      let ps = content["parts"] as? [[String: Any]] else { continue }
                if let call = ps.compactMap({ $0["functionCall"] as? [String: Any] }).first {
                    let note = Actions.run(call)
                    full += (full.isEmpty ? "" : "\n") + note
                    store.setLast(full, in: cid)
                }
                let piece = ps.compactMap { $0["text"] as? String }.joined()
                if !piece.isEmpty {
                    full += piece
                    store.setLast(full, in: cid)
                }
            }
            if full.isEmpty { store.setLast("Пустой ответ", in: cid) }
        } catch {
            store.setLast("Нет связи: \(error.localizedDescription)", in: cid)
        }
    }
}
