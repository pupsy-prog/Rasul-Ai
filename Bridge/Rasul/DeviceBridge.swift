import Foundation

struct DeviceInfo: Sendable {
    let name: String
    let version: String
    let model: String
}

struct BridgeError: Error, Sendable {
    let text: String
}

enum DeviceBridge {
    private static func describe(_ err: UnsafeMutablePointer<IdeviceFfiError>) -> String {
        let msg = err.pointee.message.map { String(cString: $0) } ?? "без описания"
        let text = "\(msg) (код \(err.pointee.code))"
        idevice_error_free(err)
        return text
    }

    private static func makeProvider(ip: String, pairingPath: String) -> Result<OpaquePointer?, BridgeError> {
        var pairing: OpaquePointer? = nil
        if let e = idevice_pairing_file_read(pairingPath, &pairing) {
            return .failure(BridgeError(text: "Pairing файл: " + describe(e)))
        }
        var sin = sockaddr_in()
        sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        sin.sin_family = sa_family_t(AF_INET)
        sin.sin_port = UInt16(62078).bigEndian
        guard inet_pton(AF_INET, ip, &sin.sin_addr) == 1 else {
            return .failure(BridgeError(text: "Неверный адрес: \(ip)"))
        }
        var provider: OpaquePointer? = nil
        let perr: UnsafeMutablePointer<IdeviceFfiError>? = withUnsafePointer(to: &sin) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sp in
                idevice_tcp_provider_new(sp, pairing, "Rasul", &provider)
            }
        }
        if let e = perr {
            return .failure(BridgeError(text: "Провайдер: " + describe(e)))
        }
        return .success(provider)
    }

    static func fetchInfo(ip: String, pairingPath: String) -> Result<DeviceInfo, BridgeError> {
        var pairing: OpaquePointer? = nil
        if let e = idevice_pairing_file_read(pairingPath, &pairing) {
            return .failure(BridgeError(text: "Pairing файл: " + describe(e)))
        }

        var sin = sockaddr_in()
        sin.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        sin.sin_family = sa_family_t(AF_INET)
        sin.sin_port = UInt16(62078).bigEndian
        guard inet_pton(AF_INET, ip, &sin.sin_addr) == 1 else {
            return .failure(BridgeError(text: "Неверный адрес: \(ip)"))
        }

        var provider: OpaquePointer? = nil
        let perr: UnsafeMutablePointer<IdeviceFfiError>? = withUnsafePointer(to: &sin) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sp in
                idevice_tcp_provider_new(sp, pairing, "Rasul", &provider)
            }
        }
        if let e = perr {
            return .failure(BridgeError(text: "Провайдер: " + describe(e)))
        }
        defer { idevice_provider_free(provider) }

        var client: OpaquePointer? = nil
        if let e = lockdownd_connect(provider, &client) {
            return .failure(BridgeError(text: "Подключение: " + describe(e)))
        }
        defer { lockdownd_client_free(client) }

        var pairing2: OpaquePointer? = nil
        if let e = idevice_provider_get_pairing_file(provider, &pairing2) {
            return .failure(BridgeError(text: "Pairing файл (2): " + describe(e)))
        }
        if let e = lockdownd_start_session(client, pairing2) {
            return .failure(BridgeError(text: "Сессия: " + describe(e)))
        }

        func value(_ key: String) -> String {
            var plist: plist_t? = nil
            if let e = lockdownd_get_value(client, key, nil, &plist) {
                idevice_error_free(e)
                return "—"
            }
            defer { plist_free(plist) }
            var cstr: UnsafeMutablePointer<CChar>? = nil
            plist_get_string_val(plist, &cstr)
            guard let c = cstr else { return "—" }
            let s = String(cString: c)
            free(c)
            return s
        }

        return .success(DeviceInfo(
            name: value("DeviceName"),
            version: value("ProductVersion"),
            model: value("ProductType")
        ))
    }

    static func devModeStatus(ip: String, pairingPath: String) -> Result<Bool, BridgeError> {
        let providerResult = makeProvider(ip: ip, pairingPath: pairingPath)
        guard case .success(let provider) = providerResult else {
            if case .failure(let e) = providerResult { return .failure(e) }
            return .failure(BridgeError(text: "Неизвестная ошибка"))
        }
        defer { idevice_provider_free(provider) }

        var mounter: OpaquePointer? = nil
        if let e = image_mounter_connect(provider, &mounter) {
            return .failure(BridgeError(text: "ImageMounter: " + describe(e)))
        }
        defer { image_mounter_free(mounter) }

        var status: Int32 = 0
        if let e = image_mounter_query_developer_mode_status(mounter, &status) {
            return .failure(BridgeError(text: "Статус: " + describe(e)))
        }
        return .success(status != 0)
    }

    static func enableDevMode(ip: String, pairingPath: String) -> Result<String, BridgeError> {
        let providerResult = makeProvider(ip: ip, pairingPath: pairingPath)
        guard case .success(let provider) = providerResult else {
            if case .failure(let e) = providerResult { return .failure(e) }
            return .failure(BridgeError(text: "Неизвестная ошибка"))
        }
        defer { idevice_provider_free(provider) }

        var amfi: OpaquePointer? = nil
        if let e = amfi_connect(provider, &amfi) {
            return .failure(BridgeError(text: "AMFI: " + describe(e)))
        }
        defer { amfi_client_free(amfi) }

        if let e = amfi_enable_developer_mode(amfi) {
            return .failure(BridgeError(text: "Включение: " + describe(e)))
        }
        if let e = amfi_accept_developer_mode(amfi) {
            idevice_error_free(e)
            return .success("Включено. Если телефон перезагрузится — подожди и подключись заново.")
        }
        return .success("Режим разработчика включён.")
    }
}
