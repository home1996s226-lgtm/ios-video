import Foundation

/// Video server (parvati_video_api.py) madhla ek video.
struct VideoItem: Identifiable, Hashable, Decodable {
    let id: String
    let title: String
    let folder: String
    let url: String

    enum CodingKeys: String, CodingKey { case id, title, name, folder, url }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let s = try? c.decode(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decode(Int.self, forKey: .id) {
            id = String(n)
        } else {
            id = UUID().uuidString
        }
        let t = (try? c.decode(String.self, forKey: .title)) ?? (try? c.decode(String.self, forKey: .name))
        title = t ?? id
        folder = (try? c.decode(String.self, forKey: .folder)) ?? ""
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
    }
}

enum ApiError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let m): return m }
    }
}

enum Api {
    /// Login NokiaBox music server var (token tithun milto).
    static let musicBase = "https://nokia.parvatijewellers.in"
    /// Video list ani stream.
    static let videoBase = "https://videos.parvatijewellers.in"

    static var token: String? {
        get { UserDefaults.standard.string(forKey: "token") }
        set { UserDefaults.standard.set(newValue, forKey: "token") }
    }

    static func login(user: String, pass: String) async throws {
        guard let u = URL(string: musicBase + "/api/login") else { throw ApiError.message("URL chuk") }
        var req = URLRequest(url: u)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["username": user, "password": pass])
        let (data, _) = try await URLSession.shared.data(for: req)
        let obj = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
        if let t = obj["token"] as? String, !t.isEmpty {
            token = t
            return
        }
        throw ApiError.message((obj["error"] as? String) ?? "Login fail")
    }

    static func videos() async throws -> [VideoItem] {
        guard let t = token, let u = URL(string: videoBase + "/api/videos") else {
            throw ApiError.message("Adhi phone var login kar")
        }
        var req = URLRequest(url: u)
        req.setValue("Bearer " + t, forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if (resp as? HTTPURLResponse)?.statusCode == 401 {
            throw ApiError.message("Server ne login nakarla (401). Logout karun parat login kar.")
        }
        let dec = JSONDecoder()
        if let arr = try? dec.decode([VideoItem].self, from: data) { return arr }
        struct Wrap: Decodable { let videos: [VideoItem]?; let items: [VideoItem]? }
        if let w = try? dec.decode(Wrap.self, from: data), let a = w.videos ?? w.items { return a }
        throw ApiError.message("Video list samajli nahi")
    }

    /// AVPlayer header lavu shakat nahi, mhanun token ?t= madhe.
    static func streamURL(_ v: VideoItem) -> URL? {
        var s = v.url
        if s.isEmpty {
            let id = v.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? v.id
            s = "/api/video/" + id
        }
        if !s.hasPrefix("http") {
            s = videoBase + (s.hasPrefix("/") ? s : "/" + s)
        }
        if !s.contains("t=") {
            let t = token ?? ""
            let enc = t.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? t
            s += (s.contains("?") ? "&" : "?") + "t=" + enc
        }
        return URL(string: s)
    }

    /// Folder kramane sorted list (phone ani car donhi sathi same queue).
    static func ordered(_ vids: [VideoItem]) -> (folders: [String], list: [VideoItem]) {
        let folders = Array(Set(vids.map { $0.folder })).sorted()
        let list = folders.flatMap { f in vids.filter { $0.folder == f } }
        return (folders, list)
    }
}
