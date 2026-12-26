import SwiftUI
import UIKit

/// UIKit handles the lift, insertion animation and edge scrolling without exporting any URLs.
struct ShortcutStrip: UIViewRepresentable {
    let items: [GameBookmark]
    let currentRoute: String?
    let vertical: Bool
    let slot: CGFloat
    let open: (URL) -> Void
    let move: (Int, Int) -> Void
    @Binding var lifted: String?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UICollectionView {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "shortcut")
        view.backgroundColor = .clear
        view.contentInsetAdjustmentBehavior = .never
        view.showsVerticalScrollIndicator = false
        view.showsHorizontalScrollIndicator = false
        view.dataSource = context.coordinator
        view.delegate = context.coordinator
        view.accessibilityIdentifier = "bookmarkBar"
        let hold = UILongPressGestureRecognizer(target: context.coordinator,
                                                action: #selector(Coordinator.drag(_:)))
        hold.minimumPressDuration = 0.35
        view.addGestureRecognizer(hold)
        return view
    }

    func updateUIView(_ view: UICollectionView, context: Context) {
        let coordinator = context.coordinator
        let old = coordinator.strip
        coordinator.strip = self
        guard !coordinator.moving else { return }
        let direction: UICollectionView.ScrollDirection = vertical ? .vertical : .horizontal
        if let layout = view.collectionViewLayout as? UICollectionViewFlowLayout {
            layout.scrollDirection = direction
        }
        let resized = old.vertical != vertical || old.slot != slot
        if resized { view.collectionViewLayout.invalidateLayout() }
        if !coordinator.configured || old.items != items || old.currentRoute != currentRoute || resized {
            coordinator.configured = true
            view.reloadData()
            if let index = items.firstIndex(where: { $0.route == currentRoute }) {
                view.scrollToItem(at: IndexPath(item: index, section: 0), at: [], animated: false)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
        var strip: ShortcutStrip
        var moving = false
        var configured = false

        init(_ strip: ShortcutStrip) { self.strip = strip }

        func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            strip.items.count
        }

        func collectionView(_ view: UICollectionView, layout: UICollectionViewLayout,
                            sizeForItemAt indexPath: IndexPath) -> CGSize {
            CGSize(width: strip.slot, height: strip.slot)
        }

        func collectionView(_ view: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            let cell = view.dequeueReusableCell(withReuseIdentifier: "shortcut", for: indexPath)
            let item = strip.items[indexPath.item]
            let selected = item.route == strip.currentRoute
            cell.contentConfiguration = UIHostingConfiguration {
                Text(item.shortcut)
                    .font(.headline.weight(selected ? .bold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(selected ? Color.white : .primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if selected { Circle().fill(Color.ocean.gradient).padding(3) }
                    }
                    .allowsHitTesting(false)
            }.margins(.all, 0)
            cell.isAccessibilityElement = true
            cell.accessibilityLabel = item.name
            cell.accessibilityIdentifier = "shortcut.\(item.route)"
            cell.accessibilityTraits = selected ? [.button, .selected] : .button
            cell.accessibilityHint = "长按拖动可排序"
            return cell
        }

        func collectionView(_ view: UICollectionView, didSelectItemAt indexPath: IndexPath) {
            view.deselectItem(at: indexPath, animated: false)
            guard !moving, let url = strip.items[indexPath.item].url else { return }
            strip.open(url)
        }

        func collectionView(_ view: UICollectionView, moveItemAt source: IndexPath, to target: IndexPath) {
            strip.move(source.item, target.item)
        }

        @objc func drag(_ gesture: UILongPressGestureRecognizer) {
            guard let view = gesture.view as? UICollectionView else { return }
            var point = gesture.location(in: view)
            switch gesture.state {
            case .began:
                guard let path = view.indexPathForItem(at: point) else { return }
                moving = view.beginInteractiveMovementForItem(at: path)
                if moving {
                    strip.lifted = strip.items[path.item].name
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            case .changed where moving:
                if strip.vertical { point.x = view.bounds.midX } else { point.y = view.bounds.midY }
                view.updateInteractiveMovementTargetPosition(point)
            case .ended, .cancelled, .failed:
                guard moving else { return }
                if gesture.state == .ended { view.endInteractiveMovement() }
                else { view.cancelInteractiveMovement() }
                moving = false
                strip.lifted = nil
            default: break
            }
        }
    }
}
