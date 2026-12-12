import SwiftUI

@MainActor
final class FormDraft: ObservableObject {
    @Published var text: [String: String] = [:]
    @Published var single: [String: String] = [:]
    @Published var bools: [String: Bool] = [:]
    @Published var multi: [String: Set<String>] = [:]

    init(form: FormInfo) {
        for field in form.fields {
            switch field.type {
            case "boolean":
                bools[field.key] = field.defaultValue?.boolValue ?? false

            case "multiselect":
                let defaults = field.defaultValue?.arrayValue?.compactMap { $0.stringValue } ?? []
                multi[field.key] = Set(defaults)

            case "string":
                let value = field.defaultValue?.stringValue ?? ""
                if field.options?.isEmpty == false {
                    single[field.key] = value
                    if field.custom == true {
                        text[field.key] = value
                    }
                } else {
                    text[field.key] = value
                }

            case "number", "integer":
                if let defaultValue = field.defaultValue {
                    text[field.key] = defaultValue.displayText
                }

            default:
                text[field.key] = field.defaultValue?.stringValue ?? ""
            }
        }
    }

    func buildAnswer(for form: FormInfo) -> (answer: [String: Any]?, error: String?) {
        var answer: [String: Any] = [:]

        for field in form.fields where field.hidden != true {
            let required = field.required == true

            switch field.type {
            case "external":
                continue

            case "string":
                let customText = (text[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let selected = (single[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let value = customText.isEmpty ? selected : customText
                if value.isEmpty {
                    if required {
                        return (nil, "\(field.displayTitle) is required.")
                    }
                    continue
                }
                answer[field.key] = value

            case "number":
                let raw = (text[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty {
                    if required {
                        return (nil, "\(field.displayTitle) is required.")
                    }
                    continue
                }
                guard let value = Double(raw) else {
                    return (nil, "\(field.displayTitle) must be a number.")
                }
                answer[field.key] = value

            case "integer":
                let raw = (text[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty {
                    if required {
                        return (nil, "\(field.displayTitle) is required.")
                    }
                    continue
                }
                guard let value = Int(raw) else {
                    return (nil, "\(field.displayTitle) must be a whole number.")
                }
                answer[field.key] = value

            case "boolean":
                answer[field.key] = bools[field.key] ?? false

            case "multiselect":
                let values = Array(multi[field.key] ?? []).sorted()
                if values.isEmpty {
                    if required {
                        return (nil, "Choose at least one option for \(field.displayTitle).")
                    }
                    continue
                }
                answer[field.key] = values

            default:
                let value = (text[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if value.isEmpty {
                    if required {
                        return (nil, "\(field.displayTitle) is required.")
                    }
                    continue
                }
                answer[field.key] = value
            }
        }

        return (answer, nil)
    }
}

struct FormSheet: View {
    let form: FormInfo
    let onSubmit: ([String: Any]) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var draft: FormDraft
    @State private var submitting = false
    @State private var errorText: String?

    init(form: FormInfo, onSubmit: @escaping ([String: Any]) async throws -> Void) {
        self.form = form
        self.onSubmit = onSubmit
        _draft = StateObject(wrappedValue: FormDraft(form: form))
    }

    private var visibleFields: [FormField] {
        form.fields.filter { $0.hidden != true }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Eyebrow(text: "Question", color: Ink.accent)
                Spacer()
                IconButton(systemName: "xmark", label: "Close question", tint: Ink.body) {
                    dismiss()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Hairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(form.title)
                            .font(Mono.font(16, weight: .medium))
                            .foregroundColor(Ink.heading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("The agent is waiting for your answer.")
                            .font(Sans.font(12))
                            .foregroundColor(Ink.muted)
                    }

                    ForEach(visibleFields) { field in
                        FormFieldView(field: field, draft: draft)
                    }

                    if let errorText = errorText {
                        HStack(alignment: .top, spacing: 8) {
                            Rectangle()
                                .fill(Ink.danger)
                                .frame(width: 2)
                            Text(errorText)
                                .font(Mono.font(10))
                                .foregroundColor(Ink.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Button {
                        submit()
                    } label: {
                        HStack(spacing: 10) {
                            if submitting {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: Ink.bg))
                            }
                            Text(submitting ? "SENDING" : "SUBMIT ANSWER")
                        }
                    }
                    .buttonStyle(InkButtonStyle())
                    .disabled(submitting)
                    .opacity(submitting ? 0.6 : 1)
                }
                .padding(18)
            }
        }
        .background(Ink.bg.ignoresSafeArea())
    }

    private func submit() {
        let result = draft.buildAnswer(for: form)
        guard let answer = result.answer else {
            errorText = result.error
            return
        }

        errorText = nil
        submitting = true

        Task { @MainActor in
            do {
                try await onSubmit(answer)
                dismiss()
            } catch let thrown {
                errorText = (thrown as? APIError)?.localizedDescription ?? thrown.localizedDescription
            }
            submitting = false
        }
    }
}

struct FormFieldView: View {
    let field: FormField
    @ObservedObject var draft: FormDraft

    private var isRequired: Bool {
        field.required == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 4) {
                Text(field.displayTitle)
                    .font(Mono.font(11, weight: .medium))
                    .foregroundColor(Ink.heading)
                if isRequired {
                    Text("*")
                        .font(Mono.font(11, weight: .medium))
                        .foregroundColor(Ink.accent)
                }
            }

            if let description = field.description, !description.isEmpty {
                Text(description)
                    .font(Sans.font(11))
                    .foregroundColor(Ink.muted)
                    .lineSpacing(2)
            }

            fieldInput
        }
    }

    @ViewBuilder
    private var fieldInput: some View {
        switch field.type {
        case "string":
            if let options = field.options, !options.isEmpty {
                VStack(spacing: 4) {
                    ForEach(options) { option in
                        optionRow(option, multiple: false)
                    }
                }
                if field.custom == true {
                    textField(field.placeholder ?? "Other")
                }
            } else {
                textField(field.placeholder ?? "")
            }

        case "number":
            textField(field.placeholder ?? "0")
                .keyboardType(.decimalPad)

        case "integer":
            textField(field.placeholder ?? "0")
                .keyboardType(.numberPad)

        case "boolean":
            Toggle(isOn: boolBinding) {
                Text("Yes")
                    .font(Sans.font(13))
                    .foregroundColor(Ink.body)
            }
            .toggleStyle(SwitchToggleStyle(tint: Ink.accent))
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background(Ink.panel)
            .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))

        case "multiselect":
            VStack(spacing: 4) {
                ForEach(field.options ?? []) { option in
                    optionRow(option, multiple: true)
                }
            }

        case "external":
            if let raw = field.url, let url = URL(string: raw) {
                Link(destination: url) {
                    HStack {
                        Text("OPEN LINK")
                            .font(Mono.font(10, weight: .medium))
                            .tracking(0.8)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10))
                    }
                    .foregroundColor(Ink.accent)
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
                }
            }

        default:
            textField(field.placeholder ?? "")
        }
    }

    private func textField(_ placeholder: String) -> some View {
        TextField(placeholder.isEmpty ? field.displayTitle : placeholder, text: textBinding)
            .font(Sans.font(14))
            .foregroundColor(Ink.heading)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background(Ink.panel)
            .overlay(Rectangle().stroke(Ink.line, lineWidth: 1))
    }

    private func optionRow(_ option: FormOption, multiple: Bool) -> some View {
        let selected = multiple
            ? (draft.multi[field.key]?.contains(option.value) ?? false)
            : (draft.single[field.key] == option.value)

        return Button {
            if multiple {
                var values = draft.multi[field.key] ?? []
                if values.contains(option.value) {
                    values.remove(option.value)
                } else {
                    values.insert(option.value)
                }
                draft.multi[field.key] = values
            } else {
                draft.single[field.key] = option.value
                draft.text[field.key] = ""
            }
        } label: {
            HStack(alignment: .top, spacing: 9) {
                Circle()
                    .stroke(selected ? Ink.accent : Ink.lineStrong, lineWidth: 1)
                    .background(
                        Circle()
                            .fill(selected ? Ink.accent : Color.clear)
                            .padding(3)
                    )
                    .frame(width: 14, height: 14)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label)
                        .font(Sans.font(13))
                        .foregroundColor(Ink.heading)
                        .multilineTextAlignment(.leading)
                    if let description = option.description, !description.isEmpty {
                        Text(description)
                            .font(Sans.font(10))
                            .foregroundColor(Ink.dim)
                            .multilineTextAlignment(.leading)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Ink.panel)
            .overlay(
                Rectangle()
                    .stroke(selected ? Ink.accent.opacity(0.7) : Ink.line, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { draft.text[field.key] ?? "" },
            set: { draft.text[field.key] = $0 }
        )
    }

    private var boolBinding: Binding<Bool> {
        Binding(
            get: { draft.bools[field.key] ?? false },
            set: { draft.bools[field.key] = $0 }
        )
    }
}
