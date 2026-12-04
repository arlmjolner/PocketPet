import SwiftUI
import SwiftData
import OrielModel
import OrielDesign
import OrielIntelligence

/// Ask (UX spec 3.8): questions about your own things, answered on this iPhone.
struct AskView: View {
    @Environment(\.modelContext) private var context
    @Environment(AIStatus.self) private var ai
    @State private var service: AskService?
    @State private var exchanges: [Exchange] = []
    @State private var question = ""
    @State private var asking = false
    @FocusState private var fieldFocused: Bool

    struct Exchange: Identifiable {
        let id = UUID()
        let question: String
        var answer: String = ""
        var failed = false
    }

    private let starters = [String(localized: "What’s due this week?"), String(localized: "When is my essay due?"), String(localized: "What bills do I have?")]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if exchanges.isEmpty { startersList.padding(.top, 24) }
                    ForEach(exchanges) { exchange in
                        exchangeView(exchange).id(exchange.id).padding(.top, 28)
                    }
                }
                .padding(.horizontal, OrielSpace.margin)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Color.orielWall)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: exchanges.last?.answer) { _, _ in
                if let id = exchanges.last?.id { proxy.scrollTo(id, anchor: .bottom) }
            }
        }
        .safeAreaInset(edge: .bottom) { inputBar }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { fieldFocused = false }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 16) {
            OrielWindow(sky: ai.state.isAvailable ? .current() : .fogged, width: 56) {
                CompanionView(mood: asking ? .thinking : .idle).frame(width: 20, height: 18)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("About the things you gave me").font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text("Ask me.").font(.orielHeadline(32))
            }
        }
    }

    private var startersList: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupRule()
            ForEach(Array(starters.enumerated()), id: \.offset) { index, starter in
                Button { send(starter) } label: {
                    HStack {
                        Text(starter).font(.orielBody).foregroundStyle(Color.orielInk)
                        Spacer()
                        Image(systemName: "arrow.up.left").font(.footnote).foregroundStyle(Color.orielInkSecondary)
                    }
                    .padding(.vertical, OrielSpace.row)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!ai.state.isAvailable)
                if index < starters.count - 1 { Divider().overlay(Color.orielRule) }
            }
            GroupRule()
            if !ai.state.isAvailable {
                Text("Ask needs Apple Intelligence. \(ai.state.reason)")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary).padding(.top, 12)
            }
        }
    }

    private func exchangeView(_ exchange: Exchange) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(exchange.question).font(.orielBodyStrong)
            if exchange.failed {
                Text("I couldn’t answer that. Try asking it another way.")
                    .font(.orielBody).foregroundStyle(Color.orielInkSecondary)
            } else if exchange.answer.isEmpty {
                Capsule().fill(Color.orielRule).frame(width: 140, height: 10).accessibilityLabel("Thinking")
            } else {
                Text(exchange.answer).font(.orielBody)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Ask about your things", text: $question, axis: .vertical)
                .lineLimit(1...4)
                .font(.orielBody)
                .focused($fieldFocused)
                .submitLabel(.send)
                .onSubmit { send(question) }
            Button { send(question) } label: {
                Image(systemName: "arrow.up").font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.orielWall)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.orielInk))
            }
            .accessibilityLabel("Ask")
            .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || asking || !ai.state.isAvailable)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
        .padding(.horizontal, OrielSpace.margin)
        .padding(.vertical, 8)
        .background(Color.orielWall)
    }

    private func send(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !asking, ai.state.isAvailable else { return }
        question = ""
        fieldFocused = false
        exchanges.append(Exchange(question: q))
        let index = exchanges.count - 1
        let service = self.service ?? AskService(container: context.container)
        self.service = service
        asking = true
        Task {
            defer { asking = false }
            do {
                for try await partial in service.ask(q) { exchanges[index].answer = partial }
            } catch ReadingFailure.tooLong {
                // The session was reset; one retry with a fresh conversation.
                do { for try await partial in service.ask(q) { exchanges[index].answer = partial } }
                catch { exchanges[index].failed = true }
            } catch {
                exchanges[index].failed = true
            }
        }
    }
}
