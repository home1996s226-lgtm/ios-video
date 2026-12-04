import CarPlay
import Combine
import UIKit

/// CarPlay: "navigation app" mhanun chalto, mhanje car screen var
/// aapla swatahcha view (CPWindow) milto. Tyat video dakhavto.
/// Entitlement (carplay-maps) TrollStore mule chalto.
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var ic: CPInterfaceController?
    private var carWindow: CPWindow?
    private let map = CPMapTemplate()

    private var listLimit: Int { min(CPListTemplate.maximumItemCount, 200) }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController,
                                  to window: CPWindow) {
        ic = interfaceController
        carWindow = window
        window.rootViewController = CarVideoController()
        PlayerManager.shared.carConnected = true
        buildMap()
        interfaceController.setRootTemplate(map, animated: false, completion: nil)
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didDisconnect interfaceController: CPInterfaceController,
                                  from window: CPWindow) {
        PlayerManager.shared.carConnected = false
        ic = nil
        carWindow = nil
    }

    private func buildMap() {
        map.automaticallyHidesNavigationBar = false
        map.leadingNavigationBarButtons = [
            CPBarButton(title: "Videos") { [weak self] _ in self?.showFolders() }
        ]
        map.trailingNavigationBarButtons = [
            CPBarButton(title: "Prev") { _ in PlayerManager.shared.prev() },
            CPBarButton(title: "Next") { _ in PlayerManager.shared.next() }
        ]
        map.mapButtons = [
            mapButton("gobackward.10") { PlayerManager.shared.seek(by: -10) },
            mapButton("playpause.fill") { PlayerManager.shared.toggle() },
            mapButton("goforward.30") { PlayerManager.shared.seek(by: 30) }
        ]
    }

    private func mapButton(_ symbol: String, _ action: @escaping () -> Void) -> CPMapButton {
        let b = CPMapButton { _ in action() }
        b.image = UIImage(systemName: symbol)
        return b
    }

    private func showFolders() {
        Task { @MainActor in
            var items: [CPListItem] = []
            do {
                let vids = try await Api.videos()
                let o = Api.ordered(vids)
                for f in o.folders {
                    let count = vids.filter { $0.folder == f }.count
                    let it = CPListItem(text: f.isEmpty ? "Videos" : f, detailText: "\(count) videos")
                    it.accessoryType = .disclosureIndicator
                    it.handler = { [weak self] _, done in
                        self?.showVideos(folder: f, all: o.list)
                        done()
                    }
                    items.append(it)
                }
                if items.isEmpty { items.append(CPListItem(text: "Videos nahit", detailText: nil)) }
            } catch {
                items = [CPListItem(text: error.localizedDescription, detailText: nil)]
            }
            let t = CPListTemplate(title: "Folders", sections: [CPListSection(items: Array(items.prefix(self.listLimit)))])
            self.ic?.pushTemplate(t, animated: true, completion: nil)
        }
    }

    private func showVideos(folder: String, all: [VideoItem]) {
        let list = all.filter { $0.folder == folder }
        var items: [CPListItem] = []
        for v in list.prefix(listLimit) {
            let it = CPListItem(text: v.title, detailText: nil)
            it.handler = { [weak self] _, done in
                if let i = all.firstIndex(of: v) { PlayerManager.shared.play(all, at: i) }
                self?.ic?.popToRootTemplate(animated: true, completion: nil)
                done()
            }
            items.append(it)
        }
        let t = CPListTemplate(title: folder.isEmpty ? "Videos" : folder, sections: [CPListSection(items: items)])
        ic?.pushTemplate(t, animated: true, completion: nil)
    }
}

/// Car screen varcha video view.
final class CarVideoController: UIViewController {
    private let pv = PlayerLayerView(player: PlayerManager.shared.player)
    private let hint = UILabel()
    private var bag = Set<AnyCancellable>()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        pv.frame = view.bounds
        pv.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pv)

        hint.text = "Hrishi Video\n\"Videos\" dabun video nivda"
        hint.textColor = UIColor(red: 0.85, green: 0.68, blue: 0.30, alpha: 1)
        hint.font = .boldSystemFont(ofSize: 20)
        hint.textAlignment = .center
        hint.numberOfLines = 0
        hint.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hint)
        NSLayoutConstraint.activate([
            hint.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hint.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            hint.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, multiplier: 0.8)
        ])

        PlayerManager.shared.$index
            .receive(on: DispatchQueue.main)
            .sink { [weak self] i in self?.hint.isHidden = i >= 0 }
            .store(in: &bag)
    }
}
