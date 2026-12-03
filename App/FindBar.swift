import SwiftUI

/// 查找栏：⌘F 唤起，回车下一个，⇧⌘G 上一个，Esc 关闭
struct FindBar: View {
    @ObservedObject var holder: WebViewHolder
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("查找", text: $holder.query)
                .textFieldStyle(.plain)
                .frame(width: 180)
                .focused($focused)
                .onSubmit { holder.next() }
                .onChange(of: holder.query) { _ in holder.search() }
            Text(status)
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, alignment: .trailing)
            Button { holder.previous() } label: { Image(systemName: "chevron.up") }
                .help("上一个")
            Button { holder.next() } label: { Image(systemName: "chevron.down") }
                .help("下一个")
            Button { holder.endFind() } label: { Image(systemName: "xmark") }
                .help("关闭")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
        .padding(12)
        .onAppear { focused = true }
        .onChange(of: holder.focusToken) { _ in focused = true }
        .onExitCommand { holder.endFind() }
    }

    private var status: String {
        guard !holder.query.isEmpty else { return "" }
        return holder.total == 0 ? "无结果" : "\(holder.index)/\(holder.total)"
    }
}
