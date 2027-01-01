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
    /// What lies over the list's ends: the title, the message box and the keyboard. Messages scroll behind them.
    let covered: EdgeInsets
    let onLatestVisible: (Bool) -> Void
    let onReachOldest: () -> Void
    @ViewBuilder let rowView: (ConversationRow) -> RowView

    private static var flip: CGAffineTransform { CGAffineTransform(scaleX: 1, y: -1) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MessageTableView {
        let view = MessageTableView()
        let table = view.table
        table.transform = Self.flip
        table.separatorStyle = .none
        table.backgroundColor = .clear
        table.allowsSelection = false
        table.keyboardDismissMode = .interactive
        table.estimatedRowHeight = 60
        // The system would add the insets to the wrong ends of a flipped table.
        table.contentInsetAdjustmentBehavior = .never
        table.scrollsToTop = false
        table.showsVerticalScrollIndicator = false
        table.accessibilityIdentifier = "messages"
        table.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        context.coordinator.attach(to: table)
        return view
    }

    func updateUIView(_ view: MessageTableView, context: Context) {
        view.topBarHeight = covered.top
        context.coordinator.update(self, table: view.table)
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
            updateInsets(of: table)
            defer {
                if parent.scrollToLatest != scrollRequest {
                    scrollRequest = parent.scrollToLatest
                    table.setContentOffset(Self.latest(table), animated: !UIAccessibility.isReduceMotionEnabled)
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
                table.layoutIfNeeded()
                table.contentOffset = Self.latest(table)
                if let index = newOrder.firstIndex(where: { if case .unread? = newRows[$0] { true } else { false } }) {
                    table.scrollToRow(at: IndexPath(row: index, section: 0), at: .bottom, animated: false)
                }
            } else if isAtLatest(table), focusedRowId == nil {
                source?.apply(snapshot, animatingDifferences: !UIAccessibility.isReduceMotionEnabled)
            } else {
                keepingPosition(in: table) { source?.apply(snapshot, animatingDifferences: false) }
            }
            report(table)
        }

        /// Follows the keyboard and the message box. At the latest message the list moves with them; further up, what
        /// you are reading stays where it is.
        private func updateInsets(of table: UITableView) {
            let insets = UIEdgeInsets(top: parent.covered.bottom + 16, left: 0, bottom: parent.covered.top + 10, right: 0)
            guard insets != table.contentInset else { return }
            let follows = isAtLatest(table) && focusedRowId == nil && !table.isTracking
            let isVisible = table.window != nil && !order.isEmpty
            let offset = table.contentOffset
            let change = {
                table.contentInset = insets
                table.contentOffset = follows ? Self.latest(table) : offset
            }
            // While a finger drags the keyboard away, the finger sets the pace.
            if isVisible, !table.isTracking, !UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut],
                               animations: change)
            } else {
                change()
            }
        }

        private static func latest(_ table: UITableView) -> CGPoint { CGPoint(x: 0, y: -table.contentInset.top) }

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

        /// True while the end of the latest message is clear of the message box.
        private func isAtLatest(_ table: UITableView) -> Bool { table.contentOffset.y + table.contentInset.top <= 16 }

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

/// The table, and what tells the system where the title lies over it so that messages fade out before reaching it.
final class MessageTableView: UIView {
    let table = UITableView(frame: .zero, style: .plain)
    private let titleArea = UIView()
    private let titleShape = UILabel()
    var topBarHeight: CGFloat = 0 { didSet { if topBarHeight != oldValue { setNeedsLayout() } } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(table)
        guard #available(iOS 26, *) else { return }
        titleShape.text = " "
        titleShape.isAccessibilityElement = false
        titleArea.isUserInteractionEnabled = false
        titleArea.addSubview(titleShape)
        addSubview(titleArea)
        let interaction = UIScrollEdgeElementContainerInteraction()
        interaction.scrollView = table
        // The table is flipped, so its bottom edge is at the top of the screen.
        interaction.edge = .bottom
        titleArea.addInteraction(interaction)
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Setting the frame of a transformed view isn't defined.
        table.bounds.size = bounds.size
        table.center = CGPoint(x: bounds.midX, y: bounds.midY)
        titleArea.frame = CGRect(x: 0, y: 0, width: bounds.width, height: topBarHeight)
        titleShape.frame = titleArea.bounds
    }
}
