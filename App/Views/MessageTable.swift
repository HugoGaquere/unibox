import SwiftUI
import UIKit

/// The scrolling message list. It is a flipped table: row 0 is the latest message, at the bottom. That way a chat
/// opens at the latest message, and loading older ones never moves what you are reading, which SwiftUI's own
/// scroll views don't guarantee.
struct MessageTable<RowView: View>: UIViewRepresentable {
    let rows: [ConversationRow]
    /// The row to open at, when it isn't the latest message.
    var focusedRowId: String?
    /// Increase to scroll to the latest message.
    let scrollToLatest: Int
    let onLatestVisible: (Bool) -> Void
    let onReachOldest: () -> Void
    @ViewBuilder let rowView: (ConversationRow) -> RowView

    private static var flip: CGAffineTransform { CGAffineTransform(scaleX: 1, y: -1) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITableView {
        let table = UITableView(frame: .zero, style: .plain)
        table.transform = Self.flip
        table.separatorStyle = .none
        table.backgroundColor = .clear
        table.allowsSelection = false
        table.keyboardDismissMode = .interactive
        table.estimatedRowHeight = 60
        table.contentInsetAdjustmentBehavior = .never
        table.contentInset = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        table.scrollsToTop = false
        table.showsVerticalScrollIndicator = false
        table.accessibilityIdentifier = "messages"
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        context.coordinator.attach(to: table)
        return table
    }

    func updateUIView(_ table: UITableView, context: Context) {
        context.coordinator.update(self, table: table)
    }

    @MainActor
    final class Coordinator: NSObject, UITableViewDelegate {
        private var parent: MessageTable
        private var source: UITableViewDiffableDataSource<Int, String>?
        private var rows: [String: ConversationRow] = [:]
        private var order: [String] = []
        private var scrollRequest = 0
        private var focusedRowId: String?
        private var reportedLatestVisible: Bool?

        init(_ parent: MessageTable) {
            self.parent = parent
            scrollRequest = parent.scrollToLatest
        }

        func attach(to table: UITableView) {
            source = UITableViewDiffableDataSource(tableView: table) { [weak self] table, indexPath, id in
                let cell = table.dequeueReusableCell(withIdentifier: "row", for: indexPath)
                cell.transform = MessageTable.flip
                cell.backgroundColor = .clear
                if let self, let row = self.rows[id] {
                    cell.contentConfiguration = UIHostingConfiguration { self.parent.rowView(row) }.margins(.all, 0)
                }
                return cell
            }
            source?.defaultRowAnimation = .fade
            table.delegate = self
        }

        func update(_ parent: MessageTable, table: UITableView) {
            self.parent = parent
            defer {
                if parent.scrollToLatest != scrollRequest {
                    scrollRequest = parent.scrollToLatest
                    table.setContentOffset(CGPoint(x: 0, y: -table.contentInset.top), animated: true)
                }
            }
            let newOrder = parent.rows.reversed().map(\.id)
            let newRows = Dictionary(parent.rows.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            guard newOrder != order || newRows != rows else { return }

            let changed = newOrder.filter { id in rows[id].map { $0 != newRows[id] } ?? false }
            let isFirstLoad = order.isEmpty && !newOrder.isEmpty
            let isFocusing = parent.focusedRowId != nil && parent.focusedRowId != focusedRowId
            focusedRowId = parent.focusedRowId
            rows = newRows
            order = newOrder

            var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
            snapshot.appendSections([0])
            snapshot.appendItems(newOrder)
            snapshot.reconfigureItems(changed)

            if isFocusing, let index = newOrder.firstIndex(where: { $0 == focusedRowId }) {
                source?.apply(snapshot, animatingDifferences: false)
                table.layoutIfNeeded()
                table.scrollToRow(at: IndexPath(row: index, section: 0), at: .middle, animated: false)
            } else if isFirstLoad {
                source?.apply(snapshot, animatingDifferences: false)
                if let index = newOrder.firstIndex(where: { if case .unread? = newRows[$0] { true } else { false } }) {
                    table.layoutIfNeeded()
                    table.scrollToRow(at: IndexPath(row: index, section: 0), at: .bottom, animated: false)
                }
            } else if isAtLatest(table), focusedRowId == nil {
                source?.apply(snapshot, animatingDifferences: !UIAccessibility.isReduceMotionEnabled)
            } else {
                keepingPosition(in: table) { source?.apply(snapshot, animatingDifferences: false) }
            }
            report(table)
        }

        /// New messages are added below while you read older ones, so hold the visible rows still.
        private func keepingPosition(in table: UITableView, _ change: () -> Void) {
            guard let indexPath = table.indexPathsForVisibleRows?.first,
                  let id = source?.itemIdentifier(for: indexPath) else { return change() }
            let offset = table.rectForRow(at: indexPath).minY - table.contentOffset.y
            change()
            table.layoutIfNeeded()
            if let moved = source?.indexPath(for: id) {
                table.contentOffset.y = table.rectForRow(at: moved).minY - offset
            }
        }

        private func isAtLatest(_ table: UITableView) -> Bool { table.contentOffset.y <= 40 }

        private func report(_ table: UITableView) {
            let isVisible = isAtLatest(table)
            guard isVisible != reportedLatestVisible, !rows.isEmpty else { return }
            reportedLatestVisible = isVisible
            // SwiftUI state can't change while it is updating this view.
            Task { self.parent.onLatestVisible(isVisible) }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard let table = scrollView as? UITableView else { return }
            report(table)
        }

        func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
            if indexPath.row >= order.count - 8 { Task { self.parent.onReachOldest() } }
        }
    }
}
