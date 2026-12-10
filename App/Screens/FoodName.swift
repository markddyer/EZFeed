import EZFeedRules
import SwiftUI

/// A food's name as a page shows it. A scanned food has a pencil beside it (owner, 10 December 2026: the pack's name
/// is sometimes not descriptive); a tap on the name or the pencil opens "Edit name".
struct FoodName: View {
    @Environment(AppModel.self) private var model
    let food: Food
    let role: TextRole
    @State private var editing = false

    var body: some View {
        let record = model.savedFood(for: food.id)
        if let record, record.canRename {
            HStack(spacing: 4) {
                Text(record.shownName)
                    .textRole(role)
                    .foregroundStyle(Palette.ink)
                    .onTapGesture { editing = true }
                Button(ScreenLines.editName, systemImage: "pencil") { editing = true }
                    .labelStyle(.iconOnly)
                    .textRole(.headline)
                    .foregroundStyle(Palette.action)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .sheet(isPresented: $editing) { EditNameSheet(record: record) }
        } else {
            Text(food.name).textRole(role).foregroundStyle(Palette.ink)
        }
    }
}

/// "Edit name": one field and Save. A food that was renamed also offers the pack's name back.
struct EditNameSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let record: FoodRecord
    @State private var name = ""
    @FocusState private var typing: Bool

    private var isEmpty: Bool { name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        TextField("Name", text: $name)
                            .focused($typing)
                            .submitLabel(.done)
                            .onSubmit { if !isEmpty { save(name) } }
                            .textRole(.body)
                        if !name.isEmpty {
                            Button("Clear", systemImage: "xmark.circle.fill") { name = "" }
                                .labelStyle(.iconOnly)
                                .foregroundStyle(Palette.secondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 50)
                    .background(Palette.surface, in: .rect(cornerRadius: 14))
                    Button("Save") { save(name) }
                        .buttonStyle(FilledButtonStyle())
                        .disabled(isEmpty)
                    if !record.ownName.isEmpty {
                        Button(ScreenLines.usePackName) { save("") }
                            .buttonStyle(OutlinedButtonStyle())
                        Text(record.name).textRole(.detail).foregroundStyle(Palette.secondary)
                    }
                }
                .padding(16)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Palette.background)
            .navigationTitle(ScreenLines.editName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Palette.background)
        .onAppear {
            name = record.shownName
            typing = true
        }
    }

    private func save(_ name: String) {
        model.rename(record, to: name)
        dismiss()
    }
}
