import Foundation
import Testing
@testable import Workspace

struct MessengerRowOrderTests {
    @MainActor
    @Test
    func readsLatestMessageOncePerRowAndPreservesSortOrder() {
        struct Row {
            let id: String
            let unreadCount: Int
            let date: Date?
        }

        let earlier = Date(timeIntervalSince1970: 1_000)
        let later = Date(timeIntervalSince1970: 2_000)
        let rows = [
            Row(id: "read-recent", unreadCount: 0, date: later),
            Row(id: "unread-empty", unreadCount: 2, date: nil),
            Row(id: "unread-old", unreadCount: 1, date: earlier),
            Row(id: "read-empty", unreadCount: 0, date: nil),
            Row(id: "read-tied", unreadCount: 0, date: later),
        ]
        var dateReads: [String: Int] = [:]
        let unreadOrder = MessengerRowOrder.sorted(rows, unreadFirst: true, unreadCount: \.unreadCount) { row in
            dateReads[row.id, default: 0] += 1
            return row.date
        }
        #expect(unreadOrder.map(\.id) == ["unread-old", "unread-empty", "read-recent", "read-tied", "read-empty"])
        #expect(dateReads == Dictionary(uniqueKeysWithValues: rows.map { ($0.id, 1) }))

        let recentOrder = MessengerRowOrder.sorted(rows, unreadFirst: false, unreadCount: \.unreadCount) { $0.date }
        #expect(recentOrder.map(\.id) == ["read-recent", "read-tied", "unread-old", "unread-empty", "read-empty"])
    }
}
