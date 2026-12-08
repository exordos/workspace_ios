import Foundation

enum MessengerRowOrder {
    static func sorted<Row>(
        _ rows: [Row],
        unreadFirst: Bool,
        unreadCount: KeyPath<Row, Int>,
        lastMessageDate: (Row) -> Date?
    ) -> [Row] {
        let entries = rows.map { row in
            (row: row, hasUnread: unreadFirst && row[keyPath: unreadCount] > 0, date: lastMessageDate(row))
        }
        return entries.sorted { first, second in
            if first.hasUnread != second.hasUnread {
                return first.hasUnread
            }
            guard let firstDate = first.date else { return false }
            guard let secondDate = second.date else { return true }
            return firstDate > secondDate
        }.map { $0.row }
    }
}
