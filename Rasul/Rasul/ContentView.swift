import SwiftUI

struct Message: Identifiable {
    let id = UUID()
    let text: String
    let isUser: Bool
}

struct ContentView: View {
    @AppStorage("geminiKey") private var apiKey = ""
    @State private var messages = [
        Message(text: "Привет! Я Rasul. Чем помочь?", isUser: false)
    ]
    @State private var input = ""
    @State private var loading = false
    @State private var showKey = false

    let model = "gemini-3.5-flash"
    let systemPrompt = "Ты Rasul — дружелюбный ИИ-помощник. Отвечай на языке пользователя, коротко и по делу."

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Text("Rasul").font(.headline)
                Spacer()
                Button("🔑") { showKey = true }
            }
            .padding()

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(messages) { m in
                        HStack {
                            if m.isUser { Spacer() }
                            Text(m.text)
                                .padding(12)
                                .background(m.isUser ? Color.orange : Color(.systemGray5))
                                .foregroundColor(m.isUser ? .white : .primary)
                                .cornerRadius(16)
                            if !m.isUser { Spacer() }
                        }
                    }
                    if loading {
                        HStack { ProgressView(); Spacer() }
                    }
                }
                .padding()
            }

            HStack {
                TextField("Напиши сообщение...", text: $input)
                    .textFieldStyle(.roundedBorder)
                Button("Отправить") { send() }
            }
            .padding()
        }
        .sheet(isPresented: $showKey) {
            VStack(spacing: 16) {
                Text("API-ключ Gemini").font(.headline)
                SecureField("Вставь ключ сюда", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                Button("Готово") { showKey = false }
            }
            .padding()
        }
    }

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
