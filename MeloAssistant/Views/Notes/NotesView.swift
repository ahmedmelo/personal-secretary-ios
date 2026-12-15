import SwiftUI
import SwiftData

struct NotesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Note.updatedAt, order: .reverse) private var notes: [Note]
    @State private var search = ""
    @State private var tagFilter: String?
    @State private var editing: Note?
    @State private var showNew = false

    private var tags: [String] {
        Array(Set(notes.map { $0.tag }.filter { !$0.isEmpty })).sorted()
    }

    private var filtered: [Note] {
        var list = notes
        if let t = tagFilter { list = list.filter { $0.tag == t } }
        if !search.isEmpty {
            list = list.filter { $0.title.localizedCaseInsensitiveContains(search) || $0.body.localizedCaseInsensitiveContains(search) }
        }
        return list.sorted { a, b in a.pinned != b.pinned ? a.pinned : a.updatedAt > b.updatedAt }
    }

    var body: some View {
        List {
            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Button { tagFilter = nil } label: { Chip(text: "الكل", selected: tagFilter == nil) }.buttonStyle(.plain)
                        ForEach(tags, id: \.self) { t in
                            Button { tagFilter = t } label: { Chip(text: t, selected: tagFilter == t) }.buttonStyle(.plain)
                        }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if filtered.isEmpty {
                EmptyStateView(icon: "note.text", title: "المفكرة فاضية",
                               subtitle: "اكتب أفكارك وملاحظاتك هنا، وتقدر تدوّر فيها وترجعلها أي وقت.")
                    .listRowBackground(Color.clear)
            }
            ForEach(filtered) { n in
                Button { editing = n } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if n.pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(.orange) }
                            if n.isIdea { Image(systemName: "lightbulb.fill").font(.caption).foregroundStyle(.yellow) }
                            Text(n.title.isEmpty ? "بدون عنوان" : n.title).font(.headline).foregroundStyle(.primary)
                        }
                        if !n.body.isEmpty {
                            Text(n.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                        HStack {
                            if !n.tag.isEmpty { Chip(text: n.tag) }
                            Text(DateFormatting.dayAndTime(n.updatedAt)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .swipeActions(edge: .leading) {
                    Button { n.pinned.toggle(); try? context.save() } label: {
                        Label(n.pinned ? "فك التثبيت" : "تثبيت", systemImage: "pin")
                    }.tint(.orange)
                    Button {
                        context.insert(TaskItem(title: n.title.isEmpty ? String(n.body.prefix(60)) : n.title, notes: n.body,
                                                category: n.isIdea ? .idea : .personal))
                        try? context.save()
                        Haptics.success()
                    } label: { Label("مهمة", systemImage: "checklist") }.tint(.blue)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { context.delete(n); try? context.save() } label: { Label("حذف", systemImage: "trash") }
                }
            }
        }
        .navigationTitle("المفكرة")
        .searchable(text: $search, prompt: "دوّر في الملاحظات")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showNew = true } label: { Image(systemName: "square.and.pencil") }
            }
        }
        .sheet(item: $editing) { n in NoteEditorView(note: n) }
        .sheet(isPresented: $showNew) { NoteEditorView(note: nil) }
    }
}

struct NoteEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let note: Note?

    @State private var title = ""
    @State private var bodyText = ""
    @State private var tag = ""
    @State private var isIdea = false
    @FocusState private var bodyFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                TextField("العنوان", text: $title).font(.title2.bold())
                HStack {
                    TextField("تصنيف (شغل، أفكار، كتب...)", text: $tag).font(.subheadline)
                    Toggle(isOn: $isIdea) { Label("فكرة", systemImage: "lightbulb") }
                        .toggleStyle(.button)
                        .font(.caption)
                }
                Divider()
                TextEditor(text: $bodyText)
                    .focused($bodyFocused)
                    .scrollContentBackground(.hidden)
            }
            .padding()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("حفظ", action: save).bold() }
            }
            .onAppear {
                if let n = note {
                    title = n.title; bodyText = n.body; tag = n.tag; isIdea = n.isIdea
                } else {
                    bodyFocused = true
                }
            }
        }
    }

    private func save() {
        guard !(title.isEmpty && bodyText.isEmpty) else { dismiss(); return }
        let n = note ?? Note()
        n.title = title
        n.body = bodyText
        n.tag = tag.trimmingCharacters(in: .whitespaces)
        n.isIdea = isIdea
        n.updatedAt = Date()
        if note == nil { context.insert(n) }
        try? context.save()
        dismiss()
    }
}
