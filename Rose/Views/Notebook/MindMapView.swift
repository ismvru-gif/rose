import SwiftUI

enum MindPalette {
    static var colors: [Color] { [
        .rose,
        Color(red: 0.72, green: 0.42, blue: 1.0),   // lilas
        Color(red: 1.0, green: 0.55, blue: 0.62),   // corail
        Color(red: 0.45, green: 0.75, blue: 1.0),   // bleu ciel
        Color(red: 0.55, green: 0.9, blue: 0.75),   // menthe
        Color(red: 1.0, green: 0.82, blue: 0.45),   // miel
    ] }
    static func color(_ i: Int) -> Color { colors[((i % colors.count) + colors.count) % colors.count] }
}

struct MindMapView: View {
    @Environment(NotebookStore.self) private var store
    let id: UUID

    @State private var selected: UUID?
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var dragStart: [UUID: CGPoint] = [:]
    @State private var editingID: UUID?
    @State private var editText = ""
    @State private var showEdit = false

    private let canvas: CGFloat = 4000
    private var half: CGFloat { canvas / 2 }

    private var map: MindMap? { store.maps.first { $0.id == id } }

    var body: some View {
        if let map {
            GeometryReader { geo in
                ZStack {
                    ZStack {
                        links(map)
                        ForEach(map.nodes) { node in
                            NodeBubble(node: node, isRoot: node.parent == nil, isSelected: selected == node.id)
                                .onTapGesture { tap(node) }
                                .gesture(drag(node, in: map))
                                .position(x: node.x + half, y: node.y + half)
                        }
                    }
                    .frame(width: canvas, height: canvas)
                    .coordinateSpace(name: "mindmap")
                    .scaleEffect(scale)
                    .offset(offset)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(.rect)
                .clipped()
                .onTapGesture { withAnimation(.snappy) { selected = nil } }
                .gesture(pan.simultaneously(with: zoom))
            }
            .background(RoseBackground())
            .navigationTitle(map.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Recentrer", systemImage: "scope") {
                        withAnimation(.smooth) { offset = .zero; lastOffset = .zero; scale = 1; lastScale = 1 }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let sel = selected, let node = map.nodes.first(where: { $0.id == sel }) {
                    actionBar(node, map: map)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    Text("Touche une bulle pour la modifier · pince pour zoomer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 8)
                }
            }
            .alert("Texte de la bulle", isPresented: $showEdit) {
                TextField("Idée", text: $editText)
                Button("OK") { commitEdit() }
                Button("Annuler", role: .cancel) {}
            }
        } else {
            ContentUnavailableView("Carte supprimée", systemImage: "trash")
        }
    }

    // MARK: Dessin des liens

    private func links(_ map: MindMap) -> some View {
        let byID = Dictionary(uniqueKeysWithValues: map.nodes.map { ($0.id, $0) })
        return Canvas { ctx, _ in
            for node in map.nodes {
                guard let parent = node.parent.flatMap({ byID[$0] }) else { continue }
                let a = CGPoint(x: parent.x + half, y: parent.y + half)
                let b = CGPoint(x: node.x + half, y: node.y + half)
                var path = Path()
                path.move(to: a)
                let midX = (a.x + b.x) / 2
                path.addCurve(to: b, control1: CGPoint(x: midX, y: a.y), control2: CGPoint(x: midX, y: b.y))
                ctx.stroke(path, with: .color(MindPalette.color(node.colorIndex).opacity(0.75)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: Barre d'actions

    private func actionBar(_ node: MindNode, map: MindMap) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                barButton("Ajouter", "plus.bubble.fill", prominent: true) { addChild(to: node, in: map) }
                barButton("Texte", "character.cursor.ibeam") { startEdit(node) }
                if node.parent != nil {
                    barButton("Couleur", "paintpalette.fill") { cycleColor(node, in: map) }
                    barButton("Suppr.", "trash.fill") { remove(node, in: map) }
                }
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private func barButton(_ title: String, _ icon: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.snappy) { action() }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.body.weight(.semibold))
                Text(title).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .tint(prominent ? Color.rose : nil)
        .buttonStyle(.glass)
    }

    // MARK: Gestes

    private var pan: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { v in
                offset = CGSize(width: lastOffset.width + v.translation.width,
                                height: lastOffset.height + v.translation.height)
            }
            .onEnded { _ in lastOffset = offset }
    }

    private var zoom: some Gesture {
        MagnifyGesture()
            .onChanged { v in scale = min(max(lastScale * v.magnification, 0.3), 2.5) }
            .onEnded { _ in lastScale = scale }
    }

    /// Déplace une bulle avec toutes ses sous-bulles.
    private func drag(_ node: MindNode, in map: MindMap) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("mindmap"))
            .onChanged { v in
                if dragStart.isEmpty {
                    let ids = descendants(of: node.id, in: map) + [node.id]
                    for n in map.nodes where ids.contains(n.id) {
                        dragStart[n.id] = CGPoint(x: n.x, y: n.y)
                    }
                    selected = node.id
                }
                let starts = dragStart
                store.updateMap(id) { m in
                    for i in m.nodes.indices {
                        if let s = starts[m.nodes[i].id] {
                            m.nodes[i].x = s.x + v.translation.width
                            m.nodes[i].y = s.y + v.translation.height
                        }
                    }
                }
            }
            .onEnded { _ in dragStart = [:] }
    }

    private func tap(_ node: MindNode) {
        Haptics.tap()
        if selected == node.id {
            startEdit(node)
        } else {
            withAnimation(.snappy) { selected = node.id }
        }
    }

    // MARK: Modifications

    private func descendants(of id: UUID, in map: MindMap) -> [UUID] {
        let children = map.nodes.filter { $0.parent == id }.map(\.id)
        return children + children.flatMap { descendants(of: $0, in: map) }
    }

    private func addChild(to parent: MindNode, in map: MindMap) {
        let siblings = map.nodes.filter { $0.parent == parent.id }.count
        let distance: Double = 190
        let angle: Double
        if let gpID = parent.parent, let gp = map.nodes.first(where: { $0.id == gpID }) {
            // On continue vers l'extérieur, en éventail
            let base = atan2(parent.y - gp.y, parent.x - gp.x)
            let spread = Double((siblings + 1) / 2) * 0.6 * (siblings % 2 == 0 ? 1 : -1)
            angle = base + spread
        } else {
            // Autour de la bulle centrale
            angle = -Double.pi / 2 + Double(siblings) * (Double.pi / 3) + (siblings >= 6 ? Double.pi / 6 : 0)
        }
        let color = parent.parent == nil ? siblings : parent.colorIndex
        let child = MindNode(text: "Idée", x: parent.x + cos(angle) * distance,
                             y: parent.y + sin(angle) * distance, parent: parent.id, colorIndex: color)
        store.updateMap(id) { $0.nodes.append(child) }
        selected = child.id
        startEdit(child)
    }

    private func cycleColor(_ node: MindNode, in map: MindMap) {
        let ids = Set(descendants(of: node.id, in: map) + [node.id])
        let newColor = (node.colorIndex + 1) % MindPalette.colors.count
        store.updateMap(id) { m in
            for i in m.nodes.indices where ids.contains(m.nodes[i].id) { m.nodes[i].colorIndex = newColor }
        }
    }

    private func remove(_ node: MindNode, in map: MindMap) {
        let ids = Set(descendants(of: node.id, in: map) + [node.id])
        store.updateMap(id) { $0.nodes.removeAll { ids.contains($0.id) } }
        selected = nil
    }

    private func startEdit(_ node: MindNode) {
        editingID = node.id
        editText = node.text == "Idée" ? "" : node.text
        showEdit = true
    }

    private func commitEdit() {
        guard let nodeID = editingID else { return }
        let text = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.updateMap(id) { m in
            guard let i = m.nodes.firstIndex(where: { $0.id == nodeID }) else { return }
            m.nodes[i].text = text
            if m.nodes[i].parent == nil { m.title = text }
        }
    }
}

private struct NodeBubble: View {
    let node: MindNode
    let isRoot: Bool
    let isSelected: Bool

    var body: some View {
        let color = MindPalette.color(node.colorIndex)
        Group {
            if isRoot {
                label
                    .foregroundStyle(Color.onRose)
                    .background(Color.rose, in: .capsule)
                    .shadow(color: .rose.opacity(0.6), radius: 18)
            } else {
                label
                    .foregroundStyle(.primary)
                    .glassEffect(.regular.tint(color.opacity(0.45)).interactive(), in: .capsule)
            }
        }
        .overlay {
            if isSelected {
                Capsule().strokeBorder(Color.primary, lineWidth: 2)
            }
        }
        .scaleEffect(isSelected ? 1.06 : 1)
        .animation(.snappy, value: isSelected)
    }

    private var label: some View {
        Text(node.text)
            .font(isRoot ? .headline.weight(.bold) : .subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .frame(maxWidth: isRoot ? 220 : 170)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, isRoot ? 22 : 14)
            .padding(.vertical, isRoot ? 14 : 10)
    }
}
