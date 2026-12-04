import SwiftUI
import UIKit

let gold = Color(red: 0.85, green: 0.68, blue: 0.30)

struct RootView: View {
    @State private var loggedIn = Api.token != nil

    var body: some View {
        if loggedIn {
            VideoListView(onLogout: {
                Api.token = nil
                PlayerManager.shared.player.pause()
                loggedIn = false
            })
        } else {
            LoginView(done: { loggedIn = true })
        }
    }
}

struct LoginView: View {
    var done: () -> Void
    @State private var user = ""
    @State private var pass = ""
    @State private var err = ""
    @State private var busy = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "play.tv.fill").font(.system(size: 54)).foregroundColor(gold)
            Text("Hrishi Video").font(.largeTitle.bold()).foregroundColor(gold)
            TextField("Username", text: $user)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding().background(Color.white.opacity(0.08)).cornerRadius(10)
            SecureField("Password", text: $pass)
                .padding().background(Color.white.opacity(0.08)).cornerRadius(10)
            Button {
                Task { await doLogin() }
            } label: {
                Text(busy ? "..." : "Login").bold()
                    .frame(maxWidth: .infinity).padding()
                    .background(gold).foregroundColor(.black).cornerRadius(10)
            }
            .disabled(busy || user.isEmpty || pass.isEmpty)
            if !err.isEmpty { Text(err).foregroundColor(.red).multilineTextAlignment(.center) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
    }

    @MainActor private func doLogin() async {
        busy = true
        defer { busy = false }
        do {
            try await Api.login(user: user, pass: pass)
            done()
        } catch {
            err = error.localizedDescription
        }
    }
}

struct VideoListView: View {
    var onLogout: () -> Void
    @ObservedObject private var pm = PlayerManager.shared
    @State private var videos: [VideoItem] = []
    @State private var err = ""
    @State private var showPlayer = false

    var body: some View {
        let o = Api.ordered(videos)
        NavigationView {
            List {
                if !err.isEmpty { Text(err).foregroundColor(.red) }
                if pm.carConnected {
                    Label("CarPlay connected: video car screen var disel", systemImage: "car.fill")
                        .foregroundColor(gold)
                }
                ForEach(o.folders, id: \.self) { f in
                    Section(header: Text(f.isEmpty ? "Videos" : f)) {
                        ForEach(videos.filter { $0.folder == f }) { v in
                            Button {
                                start(v, list: o.list)
                            } label: {
                                HStack {
                                    Image(systemName: pm.current?.id == v.id ? "play.circle.fill" : "film")
                                        .foregroundColor(gold)
                                    Text(v.title).lineLimit(2).foregroundColor(.primary)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Hrishi Video")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Logout", action: onLogout)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showPlayer = true } label: { Image(systemName: "play.rectangle.fill") }
                        .disabled(pm.current == nil)
                }
            }
            .refreshable { await load() }
            .task { await load() }
        }
        .navigationViewStyle(.stack)
        .fullScreenCover(isPresented: $showPlayer) { PlayerScreen() }
    }

    private func start(_ v: VideoItem, list: [VideoItem]) {
        if let i = list.firstIndex(of: v) { pm.play(list, at: i) }
        if !pm.carConnected { showPlayer = true }
    }

    @MainActor private func load() async {
        do {
            videos = try await Api.videos()
            err = ""
        } catch {
            err = error.localizedDescription
        }
    }
}

struct PlayerScreen: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var pm = PlayerManager.shared

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if pm.carConnected {
                Text("CarPlay var chalu aahe").foregroundColor(.white)
            } else {
                PlayerRep().ignoresSafeArea()
            }
            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down").font(.title2).padding()
                    }
                    Spacer()
                    Text(pm.current?.title ?? "").lineLimit(1).padding(.trailing)
                }
                .foregroundColor(.white)
                Spacer()
                HStack(spacing: 28) {
                    btn("backward.end.fill") { pm.prev() }
                    btn("gobackward.10") { pm.seek(by: -10) }
                    btn(pm.isPlaying ? "pause.fill" : "play.fill") { pm.toggle() }
                    btn("goforward.30") { pm.seek(by: 30) }
                    btn("forward.end.fill") { pm.next() }
                }
                .padding()
                .background(Color.black.opacity(0.55))
                .cornerRadius(16)
                .padding(.bottom, 24)
            }
        }
    }

    private func btn(_ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.title).foregroundColor(gold)
        }
    }
}

struct PlayerRep: UIViewRepresentable {
    func makeUIView(context: Context) -> PlayerLayerView {
        PlayerLayerView(player: PlayerManager.shared.player)
    }
    func updateUIView(_ uiView: PlayerLayerView, context: Context) {}
}
