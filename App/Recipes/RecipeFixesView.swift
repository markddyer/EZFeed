import SwiftUI

/// DR-25, Design T11: each fix the check made, with its before and after values, its reason and its own Undo. An
/// Undo restores the page's value and the recipe is worked out again; an undone fix can be put back.
struct RecipeFixesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: UUID

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(ScreenLines.fixes).textRole(.sectionTitle).foregroundStyle(Palette.ink)
                    if let record = model.recipe(id) {
                        RowList(items: record.fixes) { fix in
                            row(fix, record: record)
                        }
                    }
                }
                .padding(16)
            }
            .background(Palette.background)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Palette.background)
    }

    private func row(_ fix: RecipeFix, record: RecipeRecord) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let nutrient = fix.nutrient { Text(Words.name(nutrient)).textRole(.headline) }
                if fix.kind == .servings { Text("Servings").textRole(.headline) }
                if !fix.before.isEmpty {
                    Text(fix.before)
                        .textRole(.body)
                        .strikethrough(!fix.undone)
                        .foregroundStyle(fix.undone ? Palette.ink : Palette.secondary)
                }
                Text(fix.after)
                    .textRole(.body)
                    .strikethrough(fix.undone)
                    .foregroundStyle(fix.undone ? Palette.secondary : Palette.ink)
                Text(fix.reason).textRole(.detail).foregroundStyle(Palette.secondary)
            }
            .foregroundStyle(Palette.ink)
            Spacer(minLength: 8)
            Button(fix.undone ? "Put back" : "Undo") { model.toggleFix(record, fix.id) }
                .buttonStyle(CapsuleButtonStyle())
                .fixedSize()
        }
        .padding(.vertical, 8)
    }
}
