import SwiftUI
import OrielDesign

/// The four companions, each sitting in a small window so its black silhouette shows
/// in dark mode too (seen on device: black on black in the old tiles).
struct CompanionPicker: View {
    @Binding var selection: String
    var hasLifetime: Bool
    var onLocked: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ForEach(CompanionShape.allCases, id: \.self) { option in
                let locked = !option.isFree && !hasLifetime
                let selected = option.rawValue == selection
                Button {
                    if locked { onLocked() } else { selection = option.rawValue }
                } label: {
                    VStack(spacing: 6) {
                        OrielWindow(sky: .current(), width: 52) {
                            CompanionView(shape: option)
                                .frame(width: 24, height: 22)
                                .allowsHitTesting(false)
                        }
                        .opacity(locked ? 0.45 : 1)
                        .overlay(alignment: .topTrailing) {
                            if locked {
                                Image(systemName: "lock.fill").font(.caption2)
                                    .padding(4)
                                    .background(Circle().fill(Color.orielWall))
                                    .offset(x: 6, y: -4)
                            }
                        }
                        Text(option.displayName).font(.orielCaption)
                            .foregroundStyle(selected ? Color.orielInk : Color.orielInkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .overlay(RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.orielInk, lineWidth: selected ? 1.5 : 0))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(option.displayName))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint(locked ? Text("Comes with lifetime") : Text(""))
            }
        }
    }
}

extension CompanionShape {
    var displayName: String {
        switch self {
        case .blob: String(localized: "Blob")
        case .pebble: String(localized: "Pebble")
        case .drop: String(localized: "Drop")
        case .cloud: String(localized: "Cloud")
        }
    }
}
