import Foundation

/// Every word Starboard shows, in Turkish and English.
public enum Strings {
    /// The app declares Turkish and English, so these lists are already in the user's preferred order.
    public static let prefersTurkish: Bool = {
        let languages = Locale.preferredLanguages + Bundle.main.preferredLocalizations
        return languages.first { $0.hasPrefix("tr") || $0.hasPrefix("en") }?.hasPrefix("tr") == true
    }()

    private static func pick(_ turkish: String, _ english: String) -> String {
        prefersTurkish ? turkish : english
    }

    // Panel states

    public static var noRepos: String { pick("Herkese açık depo yok.", "No public repos.") }

    public static var staleLabel: String { pick("Sayılar eski, GitHub'a ulaşılamadı", "Numbers are stale, GitHub was unreachable") }

    public static func updatedLabel(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        return pick("Güncellendi: \(time)", "Updated \(time)")
    }

    public static func repoCount(_ count: Int) -> String {
        pick("\(count.formatted()) depo", count == 1 ? "1 repo" : "\(count.formatted()) repos")
    }

    public static func summary(repoCount: Int, forks: Int) -> String {
        pick(
            "\(repoCount.formatted()) depo · \(forks.formatted()) fork",
            "\(repoCount.formatted()) \(repoCount == 1 ? "repo" : "repos") · \(forks.formatted()) \(forks == 1 ? "fork" : "forks")"
        )
    }

    public static func failure(_ failure: Failure) -> String {
        switch failure.reason {
        case .invalidUsername:
            return pick("Bu bir GitHub kullanıcı adı değil.", "This isn't a GitHub username.")
        case .notFound:
            return pick("Bu GitHub hesabı bulunamadı.", "That GitHub account wasn't found.")
        case .rateLimited:
            guard let retryAt = failure.retryAt else {
                return pick("GitHub'ın istek sınırı doldu.", "GitHub's request limit is reached.")
            }
            let time = retryAt.formatted(date: .omitted, time: .shortened)
            return pick(
                "GitHub'ın istek sınırı doldu, \(time)'da yenilenecek.",
                "GitHub's request limit is reached, refreshing at \(time)."
            )
        case .offline:
            return pick("GitHub'a ulaşılamıyor.", "GitHub can't be reached.")
        case .badResponse:
            return pick("GitHub'dan beklenmeyen bir yanıt geldi.", "GitHub sent an unexpected response.")
        }
    }

    // Glass panel. macOS gives a widget a background of its own, so an account is shown in a panel
    // instead, which sits on real glass all the time.

    public static var panelEditHint: String {
        pick(
            "Sağ tıkla → Düzenle… → GitHub kullanıcı adı gir.",
            "Right-click → Edit… → enter a GitHub username."
        )
    }

    public static func panelSize(_ size: PanelSettings.Size) -> String {
        switch size {
        case .small: pick("Küçük", "Small")
        case .medium: pick("Orta", "Medium")
        case .large: pick("Büyük", "Large")
        }
    }

    public static var menuEdit: String { pick("Düzenle…", "Edit…") }
    public static var menuSize: String { pick("Boyut", "Size") }
    public static var menuMove: String { pick("Taşı", "Move") }
    public static var menuRefresh: String { pick("Yenile", "Refresh") }
    public static var menuRefreshAll: String { pick("Tüm Panelleri Yenile", "Refresh All Panels") }
    public static var menuNewPanel: String { pick("Yeni Panel", "New Panel") }
    public static var menuRemovePanel: String { pick("Paneli Kaldır", "Remove Panel") }
    public static var menuOpenAtLogin: String { pick("Girişte Aç", "Open at Login") }
    public static var menuCheckForUpdates: String { pick("Güncellemeleri Denetle…", "Check for Updates…") }
    public static var menuQuit: String { pick("Starboard'dan Çık", "Quit Starboard") }

    public static var menuLockPosition: String { pick("Konumu Kilitle", "Lock Position") }
    public static var menuUnlockPosition: String { pick("Kilidi Aç", "Unlock Position") }
    public static var menuShowForks: String { pick("Fork'ları Göster", "Show Forks") }
    public static var menuSortBy: String { pick("Sıralama", "Sort by") }
    public static var menuHideRepo: String { pick("Depoyu Gizle", "Hide Repo") }
    public static var menuRestoreHidden: String { pick("Gizli Depoları Göster", "Show Hidden Repos") }

    public static func sortOrder(_ order: RepoSortOrder) -> String {
        switch order {
        case .stars: pick("Yıldız", "Stars")
        case .forks: pick("Fork", "Forks")
        case .name: pick("İsim", "Name")
        }
    }

    public static var updateUpToDateTitle: String { pick("Starboard güncel", "Starboard is up to date") }
    public static func updateUpToDateBody(_ version: String) -> String {
        pick("En güncel sürüm yüklü (\(version)).", "You have the latest version (\(version)).")
    }
    public static var updateNoneYetTitle: String { pick("Henüz sürüm yok", "No releases yet") }
    public static var updateNoneYetBody: String {
        pick("GitHub'da henüz yayınlanmış bir Starboard sürümü bulunmuyor.", "There is no published Starboard release on GitHub yet.")
    }
    public static func updateAvailableTitle(_ tag: String) -> String {
        pick("Yeni sürüm var: \(tag)", "Update available: \(tag)")
    }
    public static func updateAvailableBody(current: String, latest: String) -> String {
        pick("Yüklü sürüm: \(current). İndirmek için sürüm sayfasını açabilirsin.", "Installed version: \(current). Open the release page to download \(latest).")
    }
    public static var updateOpenRelease: String { pick("Sürüm Sayfasını Aç", "Open Release Page") }
    public static var updateFailedTitle: String { pick("Güncelleme kontrolü başarısız", "Update check failed") }
    public static var ok: String { pick("Tamam", "OK") }
    public static var cancel: String { pick("Vazgeç", "Cancel") }

    public static var menuAbout: String { pick("Starboard Hakkında", "About Starboard") }
    public static var menuHide: String { pick("Starboard'ı Gizle", "Hide Starboard") }
    public static var menuEditTitle: String { pick("Düzen", "Edit") }
    public static var menuUndo: String { pick("Geri Al", "Undo") }
    public static var menuRedo: String { pick("Yinele", "Redo") }
    public static var menuCut: String { pick("Kes", "Cut") }
    public static var menuCopy: String { pick("Kopyala", "Copy") }
    public static var menuPaste: String { pick("Yapıştır", "Paste") }
    public static var menuSelectAll: String { pick("Tümünü Seç", "Select All") }

    public static var menuMoveUp: String { pick("Yukarı", "Up") }
    public static var menuMoveDown: String { pick("Aşağı", "Down") }
    public static var menuMoveLeft: String { pick("Sola", "Left") }
    public static var menuMoveRight: String { pick("Sağa", "Right") }

    // Panel settings

    public static var settingsTitle: String { pick("Starboard Paneli", "Starboard Panel") }
    public static var settingsAccount: String { pick("Hesap", "Account") }
    public static var settingsUsername: String { pick("GitHub kullanıcı adı", "GitHub username") }
    public static var settingsRepos: String { pick("Depolar", "Repositories") }
    public static var settingsPanel: String { pick("Panel", "Panel") }
    public static func settingsHiddenRepos(_ count: Int) -> String {
        pick("Gizli depo: \(count.formatted())", "Hidden repos: \(count.formatted())")
    }

    public static func settingsRepoLimit(_ limit: Int) -> String {
        pick("Gösterilecek depo: \(limit.formatted())", "Repos to show: \(limit.formatted())")
    }

    public static var settingsNote: String {
        pick(
            "Panel masaüstünde cam bir kart olarak durur. Taşımak için boş bir yerinden sürükleyin; başka eklemek için menü çubuğundaki yıldıza tıklayıp Yeni Panel'i seçin. Yalnızca herkese açık depolar sayılır ve sayılar 15 dakikada bir yenilenir.",
            "The panel sits on the desktop as a glass card. Drag an empty part of it to move it; to add another, click the star in the menu bar and choose New Panel. Only public repositories are counted, and the numbers refresh every 15 minutes."
        )
    }
}
