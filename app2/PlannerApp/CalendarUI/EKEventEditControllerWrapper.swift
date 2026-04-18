#if canImport(UIKit) && canImport(EventKitUI) && canImport(EventKit) && canImport(SwiftUI)
import EventKit
import EventKitUI
import SwiftUI
import UIKit

struct EKEventEditControllerWrapper: UIViewControllerRepresentable {
    let eventStore: EKEventStore
    let event: EKEvent
    let onSave: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSave: onSave, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        controller.eventStore = eventStore
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        private let onSave: () -> Void
        private let onCancel: () -> Void

        init(onSave: @escaping () -> Void, onCancel: @escaping () -> Void) {
            self.onSave = onSave
            self.onCancel = onCancel
        }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            defer {
                controller.dismiss(animated: true)
            }

            switch action {
            case .saved:
                onSave()
            case .canceled, .deleted:
                onCancel()
            @unknown default:
                onCancel()
            }
        }
    }
}
#endif
