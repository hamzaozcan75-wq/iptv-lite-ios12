import UIKit

/// Shows how much disk space the catalogs, M3U files and logo cache use and
/// lets the user clear one account or everything without touching favorites
/// and watch progress.
final class StorageViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let table = UITableView(frame: .zero, style: .grouped)
    private var accounts: [Account] { Store.shared.accounts }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "dd.MM.yyyy HH:mm"
        return formatter
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Depolama"
        view.backgroundColor = Theme.background

        table.translatesAutoresizingMaskIntoConstraints = false
        table.backgroundColor = Theme.background
        table.separatorColor = Theme.border
        table.dataSource = self
        table.delegate = self
        table.tableFooterView = UIView()
        view.addSubview(table)
        NSLayoutConstraint.activate([
            table.topAnchor.constraint(equalTo: view.topAnchor),
            table.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        table.reloadData()
    }

    // MARK: - Helpers

    private func formatted(_ bytes: Int64) -> String {
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func lastUpdate(for account: Account) -> Date? {
        var latest = account.statsUpdated
        for kind in MediaKind.allCases {
            if let date = Store.shared.catalogCacheDate(accountID: account.id, kind: kind) {
                latest = latest.map { max($0, date) } ?? date
            }
        }
        return latest
    }

    private func clearAllCaches() {
        Store.shared.clearCache()
        ImageLoader.shared.clear()
    }

    private func confirm(title: String,
                         message: String,
                         actionTitle: String,
                         destructive: Bool,
                         handler: @escaping () -> Void) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Vazgeç", style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: actionTitle,
                                      style: destructive ? .destructive : .default) { _ in
            handler()
        })
        present(alert, animated: true, completion: nil)
    }

    // MARK: - Table

    func numberOfSections(in tableView: UITableView) -> Int {
        return 3
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: return 3
        case 1: return max(accounts.count, 1)
        default: return 2
        }
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch section {
        case 0: return "ÖZET"
        case 1: return "HESAPLAR"
        default: return "İŞLEMLER"
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 1, !accounts.isEmpty {
            return "Bir hesabın önbelleğini silmek için satırı sola kaydırın."
        }
        return nil
    }

    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        guard let header = view as? UITableViewHeaderFooterView else { return }
        header.textLabel?.textColor = Theme.textFaint
        header.textLabel?.font = Theme.font(11, weight: .semibold)
        header.contentView.backgroundColor = Theme.background
    }

    func tableView(_ tableView: UITableView, willDisplayFooterView view: UIView, forSection section: Int) {
        guard let footer = view as? UITableViewHeaderFooterView else { return }
        footer.textLabel?.textColor = Theme.textSecondary
        footer.textLabel?.font = Theme.font(11)
        footer.contentView.backgroundColor = Theme.background
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let cell = tableView.dequeueReusableCell(withIdentifier: "valueCell")
                ?? UITableViewCell(style: .value1, reuseIdentifier: "valueCell")
            cell.backgroundColor = Theme.panel
            cell.selectionStyle = .none
            cell.textLabel?.font = Theme.font(14, weight: .medium)
            cell.textLabel?.textColor = Theme.text
            cell.detailTextLabel?.font = Theme.font(12)
            cell.detailTextLabel?.textColor = Theme.textSecondary
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "Liste ve M3U önbelleği"
                cell.detailTextLabel?.text = formatted(Store.shared.cacheBytes())
            case 1:
                cell.textLabel?.text = "Logo önbelleği (disk)"
                cell.detailTextLabel?.text = formatted(ImageLoader.shared.diskCacheBytes)
            default:
                cell.textLabel?.text = "Kitaplık"
                cell.detailTextLabel?.text =
                    "\(accounts.count) hesap · \(Store.shared.favorites.count) favori · \(Store.shared.progress.count) konum"
            }
            return cell
        }

        let cell = tableView.dequeueReusableCell(withIdentifier: "subtitleCell")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "subtitleCell")
        cell.backgroundColor = Theme.panel
        cell.textLabel?.font = Theme.font(14, weight: .medium)
        cell.textLabel?.textColor = Theme.text
        cell.detailTextLabel?.font = Theme.font(11)
        cell.detailTextLabel?.textColor = Theme.textSecondary

        if indexPath.section == 1 {
            if accounts.isEmpty {
                cell.textLabel?.text = "Henüz hesap eklenmedi"
                cell.detailTextLabel?.text = "Hesap ekleyince listeleri burada önbelleğe alınır."
                cell.selectionStyle = .none
                cell.accessoryType = .none
            } else {
                let account = accounts[indexPath.row]
                cell.textLabel?.text = account.name
                let size = formatted(Store.shared.accountCacheBytes(accountID: account.id))
                let updated = lastUpdate(for: account).map {
                    "Son güncelleme: \(StorageViewController.dateFormatter.string(from: $0))"
                } ?? "Henüz güncellenmedi"
                cell.detailTextLabel?.text = "\(account.mode.title) · \(size) · \(updated)"
                cell.selectionStyle = .none
                cell.accessoryType = .none
            }
            return cell
        }

        let selected = UIView()
        selected.backgroundColor = Theme.accentSoft
        cell.selectedBackgroundView = selected
        cell.selectionStyle = .default
        cell.accessoryType = .none
        if indexPath.row == 0 {
            cell.textLabel?.text = "Tüm önbelleği temizle"
            cell.textLabel?.textColor = Theme.danger
            cell.detailTextLabel?.text = "Listeler ve logolar silinir; favoriler ve konumlar korunur."
        } else {
            cell.textLabel?.text = "Tüm hesapları yenile"
            cell.textLabel?.textColor = Theme.accent
            cell.detailTextLabel?.text = "Önbellek silinir; listeler sonraki açılışta yeniden indirilir."
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.section == 2 else { return }
        if indexPath.row == 0 {
            confirm(title: "Tüm önbellek temizlensin mi?",
                    message: "Katalog ve M3U önbellekleri ile logo önbelleği silinir. Favoriler, favori listeleri ve izleme konumları korunur.",
                    actionTitle: "Temizle",
                    destructive: true) { [weak self] in
                self?.clearAllCaches()
                self?.table.reloadData()
            }
        } else {
            confirm(title: "Tüm hesaplar yenilensin mi?",
                    message: "Tüm liste önbellekleri silinir ve hesap sayaçları sıfırlanır. Hesaplarınız ve favorileriniz korunur; listeler bir sonraki açılışta yeniden indirilir.",
                    actionTitle: "Yenile",
                    destructive: false) { [weak self] in
                Store.shared.resetAllCatalogCaches()
                self?.clearAllCaches()
                self?.table.reloadData()
            }
        }
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        guard indexPath.section == 1, !accounts.isEmpty else { return nil }
        let account = accounts[indexPath.row]
        let clear = UIContextualAction(style: .destructive, title: "Temizle") { [weak self] _, _, done in
            Store.shared.resetAccountCache(accountID: account.id)
            self?.table.reloadData()
            done(true)
        }
        return UISwipeActionsConfiguration(actions: [clear])
    }
}
