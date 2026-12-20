import SwiftUI

struct Message: Identifiable {
    let id = UUID()
    let text: String
    let isUser: Bool
}

struct ContentView: View {
    @State private var messages = [
        Message(text: "Привет! Я Rasul. Чем помочь?", isUser: false)
    ]
    @State private var input = ""

    var body: some View {
        VStack(spacing: 0) {
            Text("Rasul")
                .font(.headline)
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
    }

    func send() {
        let text = input.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        messages.append(Message(text: text, isUser: true))
        input = ""
        messages.append(Message(text: "Пока я учусь отвечать 🙂", isUser: false))
    }
}
