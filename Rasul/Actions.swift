import SwiftUI

@MainActor
enum Actions {
    static let apps: [(names: [String], title: String, url: String)] = [
        (["яндекс го", "яндекс такси", "такси", "yandex go", "yandex taxi"], "Яндекс Go", "yandextaxi://"),
        (["яндекс карты", "yandex maps"], "Яндекс Карты", "yandexmaps://"),
        (["яндекс музыка"], "Яндекс Музыка", "yandexmusic://"),
        (["яндекс браузер"], "Яндекс Браузер", "yandexbrowser://"),
        (["телеграм", "telegram"], "Telegram", "tg://"),
        (["ватсап", "whatsapp"], "WhatsApp", "whatsapp://"),
        (["вк", "вконтакте", "vk"], "VK", "vk://"),
        (["ютуб", "youtube"], "YouTube", "youtube://"),
        (["спотифай", "spotify"], "Spotify", "spotify://"),
        (["инстаграм", "instagram"], "Instagram", "instagram://"),
        (["гитхаб", "github"], "GitHub", "github://"),
        (["сайдстор", "sidestore"], "SideStore", "sidestore://"),
        (["карты", "apple maps"], "Карты", "maps://"),
        (["команды", "shortcuts"], "Команды", "shortcuts://"),
        (["файлы", "files"], "Файлы", "shareddocuments://"),
        (["телефон", "позвонить"], "Телефон", "tel://"),
        (["сообщения", "смс", "sms"], "Сообщения", "sms://"),
        (["почта", "mail"], "Почта", "mailto:"),
        (["настройки", "settings"], "Настройки", "App-Prefs:")
    ]

    static let declarations: [[String: Any]] = [
        [
            "name": "open_app",
            "description": "Открыть приложение на iPhone пользователя, когда он просит открыть или запустить приложение, вызвать такси, позвонить и подобное.",
            "parameters": [
                "type": "OBJECT",
                "properties": [
                    "app": [
                        "type": "STRING",
                        "description": "Название приложения по-русски, например: Яндекс Go, Telegram, YouTube, Карты"
                    ]
                ],
                "required": ["app"]
            ]
        ],
        [
            "name": "open_url",
            "description": "Открыть сайт или ссылку в браузере.",
            "parameters": [
                "type": "OBJECT",
                "properties": [
                    "url": [
                        "type": "STRING",
                        "description": "Полная ссылка, начинается с https://"
                    ]
                ],
                "required": ["url"]
            ]
        ]
    ]

    static func run(_ call: [String: Any]) -> String {
        let name = call["name"] as? String ?? ""
        let args = call["args"] as? [String: Any] ?? [:]
        switch name {
        case "open_app":
            let q = (args["app"] as? String ?? "")
                .lowercased()
                .trimmingCharacters(in: .whitespaces)
            let hit = apps.first { entry in
                entry.names.contains { q == $0 || ($0.count > 3 && q.contains($0)) }
            }
            guard let hit, let url = URL(string: hit.url) else {
                return "Не знаю такого приложения: \(q). Скажи, как его открыть, и я добавлю."
            }
            UIApplication.shared.open(url)
            return "Открываю: \(hit.title)"
        case "open_url":
            guard let s = args["url"] as? String,
                  let url = URL(string: s),
                  ["http", "https"].contains(url.scheme) else {
                return "Не удалось открыть ссылку"
            }
            UIApplication.shared.open(url)
            return "Открываю ссылку"
        default:
            return "Не умею: \(name)"
        }
    }
}
