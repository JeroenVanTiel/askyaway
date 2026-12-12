import SwiftUI
import PhotosUI
import SkyAwayKit

/// "People" in Settings (REQ-PLC-005, REQ-SET-001): every place in display order, swipe to delete,
/// drag to reorder, tap for that place's own settings.
struct PeopleSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            ForEach(model.places, id: \.id) { place in
                NavigationLink(value: place.id) {
                    PlaceRow(place: place, locked: model.isLocked(place))
                }
                .accessibilityIdentifier("set.place.row")
                // Not `onDelete` or a destructive role: both remove the row before the confirmation
                // is answered, so a cancel would leave it missing from the list.
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        model.requestDeletion(of: place)
                    } label: {
                        Label {
                            Text(verbatim: Copy.text("set.place.delete"))
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                    .tint(.red)
                    .accessibilityIdentifier("set.place.swipe.delete")
                }
            }
            .onMove { source, destination in
                try? model.move(fromOffsets: source, toOffset: destination)
            }
        } header: {
            Text(verbatim: Copy.text("set.places"))
        } footer: {
            if model.places.count > 1 {
                Text(verbatim: Copy.text("set.place.reorder_hint"))
            }
        }
    }
}

/// Name and city, with the lock on free tier for places that are not live (REQ-PLC-003).
private struct PlaceRow: View {
    var place: Place
    var locked: Bool

    var body: some View {
        HStack(spacing: 12) {
            PlacePhotoThumbnail(photo: place.photo, diameter: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: place.name).foregroundStyle(Theme.ink)
                Text(verbatim: place.cityName).font(.footnote).foregroundStyle(Theme.inkSecondary)
            }
            Spacer(minLength: 0)
            if locked {
                Image(systemName: "lock.fill").foregroundStyle(Theme.inkSecondary).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One place's settings: name, waking hours, awake reminder, photo, linked contact and "Delete {name}".
struct PlaceSettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var placeID: UUID
    @State private var name = ""

    var body: some View {
        Group {
            if let place = model.place(id: placeID) {
                form(place)
            }
        }
        .onChange(of: model.place(id: placeID) == nil) { _, gone in
            if gone { dismiss() }
        }
    }

    private func form(_ place: Place) -> some View {
        Form {
            Section {
                TextField(text: $name) { Text(verbatim: Copy.text("onb.name_label")) }
                    .textContentType(.name)
                    .submitLabel(.done)
                    .onSubmit { commitName(place) }
                    .accessibilityIdentifier("set.place.name")
            } header: {
                Text(verbatim: Copy.text("onb.name_label"))
            }

            Section {
                WakingWindowRow(title: nil,
                                window: Binding(get: { place.wakingWindow(default: model.defaultWakingWindow) },
                                                set: { try? model.setWakingWindow($0, for: place) }))
                    .accessibilityIdentifier("set.waking.place")
                Toggle(isOn: Binding(get: { place.awakeReminder },
                                     set: { try? model.setAwakeReminder($0, for: place) })) {
                    Text(verbatim: Copy.optional(Copy.Keys.awakeToggle, ["name": place.name])
                         ?? "\(place.name): \(Copy.text("badge.good_time"))")
                        .singleLine()
                }
                .accessibilityIdentifier("set.awake.place")
            } header: {
                Text(verbatim: Copy.text("set.waking_window"))
            }

            PlacePhotoSection(place: place)

            PlaceContactSection(place: place)

            Section {
                Button(role: .destructive) {
                    commitName(place)
                    model.requestDeletion(of: place)
                } label: {
                    Text(verbatim: Copy.text("set.place.delete_named", ["name": place.name]))
                }
                .accessibilityIdentifier("set.place.delete")
            }
        }
        .navigationTitle(Text(verbatim: place.name))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { name = place.name }
        .onDisappear { commitName(place) }
    }

    /// Saves a changed, non-empty name; an empty field goes back to the current name.
    private func commitName(_ place: Place) {
        guard model.place(id: placeID) != nil else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            name = place.name
        } else if trimmed != place.name {
            try? model.rename(place, to: trimmed)
        }
    }
}

/// The confirmation for every delete (REQ-PLC-005): "Delete {name}?" with the consequences, a
/// destructive "Delete {name}" and "Cancel". Attached once, to the Settings navigation stack.
struct DeletePlaceConfirmation: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let pending = model.pendingDeletion
        content.confirmationDialog(
            Text(verbatim: pending.map { Copy.text("set.place.delete_title", ["name": $0.name]) } ?? ""),
            isPresented: Binding(get: { model.pendingDeletion != nil },
                                 set: { if !$0 { model.cancelDeletion() } }),
            titleVisibility: .visible,
            presenting: pending
        ) { place in
            Button(role: .destructive) {
                try? model.confirmDeletion()
            } label: {
                Text(verbatim: Copy.text("set.place.delete_named", ["name": place.name]))
            }
            .accessibilityIdentifier("set.place.delete.confirm")
            Button(role: .cancel) {
                model.cancelDeletion()
            } label: {
                Text(verbatim: Copy.text("set.cancel"))
            }
            .accessibilityIdentifier("set.place.delete.cancel")
        } message: { place in
            Text(verbatim: Copy.text("set.place.delete_body", ["name": place.name]))
        }
    }
}

/// Photo for one place (REQ-PLC-006): the system photo picker (no photo-library permission) to add or
/// replace it, and "Remove photo" behind a confirmation. Shows the window as it will look in the sky.
struct PlacePhotoSection: View {
    @Environment(AppModel.self) private var model
    var place: Place
    @State private var selection: PhotosPickerItem?
    @State private var confirmRemove = false
    @State private var loading = false

    var body: some View {
        Section {
            HStack(spacing: 16) {
                PlacePhotoThumbnail(photo: place.photo, diameter: 64)
                    .overlay { if place.photo != nil { Circle().strokeBorder(Color.white, lineWidth: 3) } }
                    .shadow(color: .black.opacity(place.photo == nil ? 0 : 0.2), radius: 3, y: 1)
                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(selection: $selection, matching: .images, photoLibrary: .shared()) {
                        Text(verbatim: Copy.text(place.photo == nil ? "set.photo_add" : "set.photo_change"))
                    }
                    .disabled(loading)
                    .accessibilityIdentifier("set.photo.pick")
                    if place.photo != nil {
                        Button(role: .destructive) {
                            confirmRemove = true
                        } label: {
                            Text(verbatim: Copy.text("set.photo_remove"))
                        }
                        .accessibilityIdentifier("set.photo.remove")
                    }
                }
                .buttonStyle(.borderless)
                Spacer(minLength: 0)
                if loading { ProgressView() }
            }
            .padding(.vertical, 4)
        } header: {
            Text(verbatim: Copy.text("set.photo"))
        } footer: {
            Text(verbatim: Copy.text("set.photo_hint"))
        }
        .onChange(of: selection) { _, item in
            guard let item else { return }
            loading = true
            Task {
                defer { loading = false; selection = nil }
                if let data = try? await item.loadTransferable(type: Data.self) {
                    try? await model.setPhoto(data, for: place)
                }
            }
        }
        .confirmationDialog(Text(verbatim: Copy.text("set.photo_remove_title", ["name": place.name])),
                            isPresented: $confirmRemove, titleVisibility: .visible) {
            Button(role: .destructive) {
                try? model.removePhoto(for: place)
            } label: {
                Text(verbatim: Copy.text("set.photo_remove"))
            }
            .accessibilityIdentifier("set.photo.remove.confirm")
            Button(role: .cancel) {} label: { Text(verbatim: Copy.text("set.cancel")) }
        }
    }
}

/// The number behind Call, FaceTime and WhatsApp on Their day: picked once from Contacts, changed or
/// unlinked here. Only that number is stored.
struct PlaceContactSection: View {
    @Environment(AppModel.self) private var model
    var place: Place

    var body: some View {
        Section {
            if let number = place.callNumber {
                Text(verbatim: number)
                    .foregroundStyle(Theme.ink)
                    .accessibilityIdentifier("set.contact.number")
                Button {
                    pick()
                } label: {
                    Text(verbatim: Copy.text("set.place.contact_change"))
                }
                .accessibilityIdentifier("set.contact.change")
                Button(role: .destructive) {
                    try? model.setCallNumber(nil, for: place)
                } label: {
                    Text(verbatim: Copy.text("set.place.contact_remove"))
                }
                .accessibilityIdentifier("set.contact.remove")
            } else {
                Button {
                    pick()
                } label: {
                    Text(verbatim: Copy.text("set.place.contact_link"))
                }
                .accessibilityIdentifier("set.contact.link")
            }
        } footer: {
            Text(verbatim: Copy.text("set.place.contact_footer"))
        }
    }

    private func pick() {
        ContactPicker.present { try? model.setCallNumber($0, for: place) }
    }
}
