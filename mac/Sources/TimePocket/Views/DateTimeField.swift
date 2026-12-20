import SwiftUI
import AppKit

struct DateTimeField: View {
    let label: String
    @Binding var selection: Date
    init(_ label: String, selection: Binding<Date>) { self.label = label; _selection = selection }
    var body: some View {
        LabeledContent(label) { TimeInput(date:$selection).fixedSize() }
    }

    private struct TimeInput: NSViewRepresentable {
        @Binding var date: Date
        final class Coordinator: NSObject {
            var binding: Binding<Date>
            init(_ date: Binding<Date>) { binding = date }
            @objc func commit(_ sender: NSDatePicker) { binding.wrappedValue = sender.dateValue }
        }
        func makeCoordinator() -> Coordinator { Coordinator($date) }
        func makeNSView(context: Context) -> NSDatePicker {
            let picker = NSDatePicker()
            picker.datePickerStyle = .textFieldAndStepper
            picker.datePickerElements = [.yearMonthDay,.hourMinuteSecond]
            picker.locale = context.environment.locale
            picker.dateValue = date
            picker.target = context.coordinator
            picker.action = #selector(Coordinator.commit(_:))
            return picker
        }
        func updateNSView(_ picker: NSDatePicker, context: Context) {
            context.coordinator.binding = $date
            if picker.locale != context.environment.locale { picker.locale = context.environment.locale }
            if picker.dateValue != date, picker.currentEditor() == nil { picker.dateValue = date }
        }
    }
}
