import SwiftUI

struct Message: Identifiable {
    let id = UUID()
    let text: String
    let isUser: Bool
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
        }
        .tint(.orange)
    }
}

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
        .alert("Переименовать", isPresented: $renaming) {
            TextField("Название", text: $newTitle)
            Button("Отмена", role: .cancel) {}
            Button("Готово") {
                let t = newTitle.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty { title = t }
            }
        }
        .confirmationDialog("Удалить чат?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                messages = [Message(text: greeting, isUser: false)]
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
        return HStack {
            if m.isUser { Spacer(minLength: 50) }
            Text(m.text)
                .font(mono ? .system(.callout, design: .monospaced) : .body)
                .foregroundStyle(m.isUser ? Color.white : Color.primary)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(glass, in: .rect(cornerRadius: 22))
                .textSelection(.enabled)
            if !m.isUser { Spacer(minLength: 50) }
        }
    }

    var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Напиши сообщение...", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
            Button { send() } label: {
                Image(systemName: "arrow.up")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .disabled(loading)
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    var structureSheet: some View {
        NavigationStack {
            List(messages.filter { $0.isUser }) { m in
                Text(m.text).lineLimit(2)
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

    // MARK: - Gemini

    func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !loading else { return }
        guard !apiKey.isEmpty else { showKey = true; return }
        messages.append(Message(text: text, isUser: true))
        input = ""
        loading = true
        Task {
            let reply = await askGemini()
            messages.append(Message(text: reply, isUser: false))
            loading = false
        }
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
             "parts": [["text": $0.text]]]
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
