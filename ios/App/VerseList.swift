import UIKit

extension Reading {
    func excerpt(_ verse: Verse) -> String {
        let next = verses.first(where: { $0.offset > verse.offset })?.offset ?? text.utf16.count
        return excerpt(verse, in: text as NSString, until: next)
    }

    fileprivate func excerpt(_ verse: Verse, in body: NSString, until next: Int) -> String {
        let digits = String(verse.number).utf16.count
        guard verse.offset >= 0, verse.offset < body.length, next <= body.length,
              next > verse.offset, next - verse.offset > digits else { return "" }
        let start = verse.offset + digits
        let preview = NSRange(location: start, length: min(120, next - start))
        let footer = body.range(of: "\n\nŹródło:", options: [], range: preview)
        let length = footer.location == NSNotFound ? preview.length : footer.location - start
        let range = body.rangeOfComposedCharacterSequences(for: NSRange(location: start, length: length))
        return body.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

final class VerseList: UITableViewController {
    private let reading: Reading
    // Jedna konwersja całej księgi zamiast kopii i szukania od początku przy każdym wierszu.
    private let body: NSString
    var select: ((Reading.Verse) -> Void)?
    init(reading: Reading) {
        self.reading = reading
        body = reading.text as NSString
        super.init(style: .insetGrouped)
        title = "Wersety"
    }
    required init?(coder: NSCoder) { nil }
    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = BookStyle.paper
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 82
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "werset")
    }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { reading.verses.count }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "werset", for: indexPath)
        let verse = reading.verses[indexPath.row]
        var content = cell.defaultContentConfiguration()
        content.text = verse.label
        content.textProperties.font = .preferredFont(forTextStyle: .headline)
        content.textProperties.numberOfLines = 0
        let next = indexPath.row + 1
        let end = next < reading.verses.count ? reading.verses[next].offset : body.length
        content.secondaryText = reading.excerpt(verse, in: body, until: end)
        content.secondaryTextProperties.numberOfLines = 0
        content.secondaryTextProperties.color = BookStyle.ink
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        cell.accessibilityTraits.insert(.button)
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        select?(reading.verses[indexPath.row])
        navigationController?.popViewController(animated: !UIAccessibility.isReduceMotionEnabled)
    }
}
