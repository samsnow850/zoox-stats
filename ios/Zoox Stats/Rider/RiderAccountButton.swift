import SwiftUI

struct RiderAccountButton: View {
  enum Action: String {
    case logout = "Log out"
    case delete = "Delete account"
  }

  let action: Action
  @State private var showing = false

  var body: some View {
    Button {
      showing = true
    } label: {
      Text(action.rawValue)
        .foregroundStyle(action == .delete ? Palette.danger : Palette.ink)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .contentShape(.rect)
    }
    .bottomPanel(isPresented: $showing, style: .confirmation) {
      RiderAccountConfirmation(action: action)
    }
  }
}

private struct RiderAccountConfirmation: View {
  let action: RiderAccountButton.Action
  @Environment(\.closePanel) private var close
  @State private var acknowledged = false

  private var deleting: Bool { action == .delete }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if !deleting {
        warning.frame(maxWidth: .infinity).padding(.bottom, 20)
      }
      Text(deleting ? "Are you sure you want to delete your account?" : "Are you sure you want to log out?")
        .font(.rider(24)).fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)

      if deleting { acknowledgement }

      // Both actions dismiss the preview. This view has no access to the account store.
      Button { close() } label: {
        Text(action.rawValue).font(.rider(18, true))
          .frame(maxWidth: .infinity, minHeight: 56)
          .foregroundStyle(deleting ? Color.white : Palette.canvas)
          .riderTile(deleting ? Palette.danger : Palette.ink, 21)
      }
      .disabled(deleting && !acknowledged)

      Button { close() } label: {
        Text("Cancel").font(.rider(18, true))
          .frame(maxWidth: .infinity, minHeight: 56)
          .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(Palette.ink.opacity(0.5), lineWidth: 2))
          .contentShape(.rect)
      }
    }
    .padding(.horizontal, 20).padding(.top, deleting ? 24 : 32).padding(.bottom, 12)
    .foregroundStyle(Palette.ink).buttonStyle(.plain)
    .background {
      GeometryReader { geo in
        Color.clear.preference(key: PanelSummaryHeight.self, value: geo.size.height)
      }
    }
  }

  private var warning: some View {
    RoundedRectangle(cornerRadius: 32).strokeBorder(lineWidth: 8)
      .frame(width: 80, height: 80)
      .overlay {
        VStack(spacing: 6) {
          RoundedRectangle(cornerRadius: 2).frame(width: 8, height: 26)
          RoundedRectangle(cornerRadius: 2).frame(width: 8, height: 8)
        }
      }
      .accessibilityHidden(true)
  }

  private var acknowledgement: some View {
    Button { acknowledged.toggle() } label: {
      HStack(alignment: .top, spacing: 8) {
        RoundedRectangle(cornerRadius: 6).strokeBorder(lineWidth: 2)
          .frame(width: 20, height: 20).padding(.horizontal, 2)
          .overlay {
            if acknowledged { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)) }
          }
        Text("I understand that deleting my account is a permanent and irreversible action. Any linked information will be lost and unrecoverable.")
          .font(.rider(14)).lineSpacing(2).foregroundStyle(Palette.zooxDim)
          .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
      }.contentShape(.rect)
    }
    .accessibilityValue(acknowledged ? "Checked" : "Unchecked")
    .accessibilityAddTraits(acknowledged ? .isSelected : [])
  }
}
