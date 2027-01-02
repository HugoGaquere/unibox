import SwiftUI
import UIKit

/// The scrolling message list. It is a flipped table: row 0 is the latest message, at the bottom. That way a chat
/// opens at the latest message, and loading older ones never moves what you are reading, which SwiftUI's own
/// scroll views don't guarantee.
struct MessageTable<RowView: View>: UIViewRepresentable {
    let rows: [ConversationRow]
    /// Differs whenever `rows` does.
    let revision: Int
    /// The row to open at, when it isn't the latest message.
    var focusedRowId: String?
    /// Increase to scroll to the latest message.
    let scrollToLatest: Int
    /// What lies over the list's ends: the title, the message box and the keyboard. Messages scroll behind them.
    let covered: EdgeInsets
    /// Rows that change size for another reason than their message. They are measured again when their value changes.
    let resized: [String: String]
    let onLatestVisible: (Bool) -> Void
    let onReachOldest: () -> Void
    /// Called with the rows still on screen each time one leaves it.
    let onRowHidden: (Set<String>) -> Void
    /// Whether a swipe to the right replies to this row.
    let canReply: (ConversationRow) -> Bool
    let onReply: (ConversationRow) -> Void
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
        view.covered = (covered.top, covered.bottom)
        context.coordinator.update(self, table: view.table)
    }

    @MainActor
    final class Coordinator: NSObject, UITableViewDelegate, UIGestureRecognizerDelegate {
        private var parent: MessageTable
        private var source: UITableViewDiffableDataSource<Int, String>?
        private var revision: Int?
        private var rows: [String: ConversationRow] = [:]
        private var order: [String] = []
        private var resized: [String: String] = [:]
        private var scrollRequest = 0
        private var focusedRowId: String?
        private var reportedLatestVisible: Bool?
        private weak var table: UITableView?
        private let swipe = UIPanGestureRecognizer()
        /// The row under the finger during a swipe to reply.
        private var swiped: (id: String, cell: UITableViewCell, arrow: UIImageView)?
        private let haptic = UIImpactFeedbackGenerator(style: .light)

        init(_ parent: MessageTable) {
            self.parent = parent
            scrollRequest = parent.scrollToLatest
        }

        func attach(to table: UITableView) {
            source = UITableViewDiffableDataSource(tableView: table) { [weak self] table, indexPath, id in
                let cell = table.dequeueReusableCell(withIdentifier: "row", for: indexPath)
                cell.transform = MessageTable.flip
                cell.backgroundColor = .clear
                if self?.swiped?.cell !== cell { cell.contentView.transform = .identity }
                if let self, let row = self.rows[id] {
                    // The system's minimum height would add space around messages of one line.
                    cell.contentConfiguration = UIHostingConfiguration { self.parent.rowView(row) }
                        .margins(.all, 0)
                        .minSize(width: 0, height: 0)
                }
                return cell
            }
            source?.defaultRowAnimation = .fade
            table.delegate = self
            self.table = table
            swipe.delegate = self
            swipe.maximumNumberOfTouches = 1
            swipe.addTarget(self, action: #selector(swipeChanged))
            table.addGestureRecognizer(swipe)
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
            // The keyboard alone gets here for every frame of its movement.
            guard parent.revision != revision || parent.resized != resized else { return }
            revision = parent.revision
            let newOrder = parent.rows.reversed().map(\.id)
            let newRows = Dictionary(parent.rows.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            let changed = newOrder.filter { id in rows[id].map { $0 != newRows[id] || resized[id] != parent.resized[id] } ?? false }
            resized = parent.resized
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

        // MARK: - Swipe to reply

        private static var swipeDistance: CGFloat { 56 }

        private func replyRow(at point: CGPoint) -> (id: String, cell: UITableViewCell)? {
            guard let table, let indexPath = table.indexPathForRow(at: point), let cell = table.cellForRow(at: indexPath),
                  let id = source?.itemIdentifier(for: indexPath), let row = rows[id], parent.canReply(row) else { return nil }
            return (id, cell)
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard recognizer === swipe, let table else { return true }
            let velocity = swipe.velocity(in: table)
            // The edge of the screen belongs to the system's way back.
            guard velocity.x > 0, velocity.x > abs(velocity.y) * 1.3, swipe.location(in: nil).x > 30 else { return false }
            return replyRow(at: swipe.location(in: table)) != nil
        }

        /// Scrolling and, since iOS 26, the way back from anywhere on the screen wait until this isn't a reply.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard recognizer === swipe, let table else { return false }
            if other === table.panGestureRecognizer { return true }
            if #available(iOS 26, *) { return other === navigationController?.interactiveContentPopGestureRecognizer }
            return false
        }

        private var navigationController: UINavigationController? {
            var responder: UIResponder? = table
            while let current = responder {
                if let controller = current as? UIViewController { return controller.navigationController }
                responder = current.next
            }
            return nil
        }

        @objc private func swipeChanged() {
            switch swipe.state {
            case .began:
                guard let table, let row = replyRow(at: swipe.location(in: table)) else { return }
                endSwipe()
                let arrow = UIImageView(image: UIImage(systemName: "arrowshape.turn.up.left"))
                arrow.tintColor = UIColor(Theme.action)
                arrow.contentMode = .center
                arrow.frame = CGRect(x: 14, y: row.cell.bounds.midY - 16, width: 32, height: 32)
                arrow.alpha = 0
                row.cell.addSubview(arrow)
                swiped = (row.id, row.cell, arrow)
                haptic.prepare()
                move()
            case .changed:
                move()
            case .ended:
                let isReply = isFarEnough
                let row = swiped.flatMap { rows[$0.id] }
                endSwipe()
                if isReply, let row { parent.onReply(row) }
            default:
                endSwipe()
            }
        }

        private var isFarEnough: Bool { swipe.translation(in: nil).x >= Self.swipeDistance }

        private func move() {
            guard let swiped else { return }
            let distance = max(0, swipe.translation(in: nil).x)
            let limit = Self.swipeDistance
            // Past the point where it counts, the bubble follows less and less.
            let offset = distance <= limit ? distance : limit + min((distance - limit) * 0.2, 24)
            swiped.cell.contentView.transform = CGAffineTransform(translationX: offset, y: 0)
            let wasReady = swiped.arrow.alpha == 1
            swiped.arrow.alpha = isFarEnough ? 1 : distance / limit * 0.7
            if isFarEnough, !wasReady { haptic.impactOccurred() }
        }

        private func endSwipe() {
            guard let (_, cell, arrow) = swiped else { return }
            swiped = nil
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25, delay: 0, options: .curveEaseOut) {
                cell.contentView.transform = .identity
                arrow.alpha = 0
            } completion: { _ in
                arrow.removeFromSuperview()
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard let table = scrollView as? UITableView else { return }
            report(table)
        }

        func tableView(_ tableView: UITableView, willDisplay cell: UITableViewCell, forRowAt indexPath: IndexPath) {
            if indexPath.row >= order.count - 8 { Task { self.parent.onReachOldest() } }
        }

        func tableView(_ tableView: UITableView, didEndDisplaying cell: UITableViewCell, forRowAt indexPath: IndexPath) {
            // Afterwards, because the list may be in the middle of a change, and the row only got another cell.
            Task {
                let visible = tableView.indexPathsForVisibleRows?.compactMap { self.source?.itemIdentifier(for: $0) } ?? []
                self.parent.onRowHidden(Set(visible))
            }
        }
    }
}

/// The table, whose messages fade out as they pass under the title and the message box.
///
/// iOS 26 has an effect for this, but on a flipped table it covers every message, and takes their taps.
final class MessageTableView: UIView {
    let table = UITableView(frame: .zero, style: .plain)
    private let fade = CAGradientLayer()
    /// The heights of the title and of the message box with the keyboard.
    var covered: (top: CGFloat, bottom: CGFloat) = (0, 0) {
        didSet { if covered != oldValue { setNeedsLayout() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(table)
        if #available(iOS 26, *) {
            for effect in [table.topEdgeEffect, table.bottomEdgeEffect] { effect.isHidden = true }
        }
        // What passes under the title stays faintly visible, without getting in the way of the name.
        fade.colors = [0, 0.15, 1, 1, 0].map { UIColor(white: 0, alpha: $0).cgColor }
        layer.mask = fade
    }

    required init?(coder: NSCoder) { fatalError("Not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Setting the frame of a transformed view isn't defined.
        table.bounds.size = bounds.size
        table.center = CGPoint(x: bounds.midX, y: bounds.midY)
        guard bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        // Nothing shows behind the clock. Behind the message box, which is glass, messages stay visible for a while.
        let boxTop = bounds.height - covered.bottom
        fade.locations = [covered.top * 0.4, max(0, covered.top - 12), covered.top + 8, boxTop, max(boxTop, min(boxTop + 110, bounds.height))]
            .map { NSNumber(value: Double($0 / bounds.height)) }
        CATransaction.commit()
    }
}
