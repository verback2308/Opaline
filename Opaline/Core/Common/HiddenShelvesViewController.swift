import UIKit

/// The shelves hidden from Home. Tapping one brings it back.
///
/// A pushed list rather than a sheet: the list grows without bound, and
/// several shelves can be restored in one visit.
final class HiddenShelvesViewController: UITableViewController {
    private var titles = HiddenShelves.titles

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "settings.row.hiddenShelves".localized
        tableView.tableFooterView = UIView()
        applyTheme()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applyTheme),
            name: ThemeManager.didChangeNotification,
            object: nil
        )
    }

    override func tableView(
        _ tableView: UITableView,
        numberOfRowsInSection section: Int
    ) -> Int {
        titles.count
    }

    override func tableView(
        _ tableView: UITableView,
        titleForFooterInSection section: Int
    ) -> String? {
        "settings.hiddenShelves.hint".localized
    }

    override func tableView(
        _ tableView: UITableView,
        cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        let theme = ThemeManager.shared
        cell.textLabel?.text = titles[indexPath.row]
        cell.textLabel?.textColor = theme.primaryText
        cell.backgroundColor = theme.surface
        return cell
    }

    override func tableView(
        _ tableView: UITableView,
        didSelectRowAt indexPath: IndexPath
    ) {
        HiddenShelves.show(titles.remove(at: indexPath.row))
        tableView.deleteRows(at: [indexPath], with: .automatic)
        if titles.isEmpty {
            navigationController?.popViewController(animated: true)
        }
    }

    @objc
    private func applyTheme() {
        let theme = ThemeManager.shared
        view.backgroundColor = theme.background
        tableView.backgroundColor = theme.background
        tableView.separatorColor = theme.separator
        tableView.reloadData()
    }
}
