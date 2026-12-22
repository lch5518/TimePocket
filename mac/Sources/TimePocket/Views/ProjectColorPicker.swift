import SwiftUI

struct ProjectColorPicker: View {
    @Binding var selection: ProjectColor
    let language: AppLanguage

    var body: some View {
        HStack(spacing: 8) {
            ForEach(ProjectColor.allCases) { item in
                let isSelected = selection == item
                Button {
                    selection = item
                } label: {
                    ZStack {
                        Circle()
                            .fill(item.color)
                            .frame(width: 20, height: 20)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                        }
                    }
                    .padding(3)
                    .overlay {
                        if isSelected {
                            Circle()
                                .strokeBorder(item.color, lineWidth: 1.75)
                        }
                    }
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(item.label(in: language))
                .accessibilityLabel(item.label(in: language))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.projectColor)
    }
}
