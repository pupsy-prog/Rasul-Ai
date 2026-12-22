import SwiftUI
import AVFoundation

final class Speaker {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()

    static var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("ru") }
    }

    func speak(_ text: String) {
        let d = UserDefaults.standard
        let rate = d.object(forKey: "voiceRate") == nil ? 0.5 : d.double(forKey: "voiceRate")
        let pitch = d.object(forKey: "voicePitch") == nil ? 1.0 : d.double(forKey: "voicePitch")
        let id = d.string(forKey: "voiceID") ?? ""
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(identifier: id) ?? AVSpeechSynthesisVoice(language: "ru-RU")
        u.rate = Float(rate)
        u.pitchMultiplier = Float(pitch)
        synth.speak(u)
    }

    func stop() {
        synth.stopSpeaking(at: .immediate)
    }
}

struct SettingsTab: View {
    @AppStorage("geminiKey") private var apiKey = ""
    @AppStorage("geminiModel") private var model = "gemini-3.5-flash-lite"
    @AppStorage("speakReplies") private var speak = false
    @AppStorage("voiceID") private var voiceID = ""
    @AppStorage("voiceRate") private var rate = 0.5
    @AppStorage("voicePitch") private var pitch = 1.0

    var body: some View {
        NavigationStack {
            Form {
                Section("Голос Rasul") {
                    Toggle("Озвучивать ответы", isOn: $speak)
                    Picker("Голос", selection: $voiceID) {
                        Text("Системный").tag("")
                        ForEach(Speaker.voices, id: \.identifier) { v in
                            Text(v.name).tag(v.identifier)
                        }
                    }
                    VStack(alignment: .leading) {
                        Text("Скорость")
                        Slider(value: $rate, in: 0.3...0.6)
                    }
                    VStack(alignment: .leading) {
                        Text("Высота голоса")
                        Slider(value: $pitch, in: 0.7...1.5)
                    }
                    Button("Проверить голос") {
                        Speaker.shared.speak("Привет! Я Rasul. Так я звучу.")
                    }
                }

                Section("Gemini") {
                    SecureField("Свой API-ключ (необязательно)", text: $apiKey)
                    Text(builtInKey.isEmpty
                         ? "Встроенного ключа нет: вставь свой."
                         : "Встроенный ключ есть: свой вставлять не нужно.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Дополнительно") {
                    TextField("Модель", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("О приложении") {
                    LabeledContent("Версия", value: "1.0")
                }
            }
            .navigationTitle("Настройки")
        }
    }
}
