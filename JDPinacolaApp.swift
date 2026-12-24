import SwiftUI

@main
struct JDPinacolaApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

private enum Ink {
    static let felt = Color(red: 0.035, green: 0.19, blue: 0.135)
    static let feltLight = Color(red: 0.055, green: 0.25, blue: 0.17)
    static let paper = Color(red: 0.96, green: 0.925, blue: 0.85)
    static let gold = Color(red: 0.78, green: 0.60, blue: 0.28)
    static let muted = Color(red: 0.72, green: 0.75, blue: 0.68)
}

private enum Suit: String, CaseIterable, Codable {
    case hearts = "♥", diamonds = "♦", clubs = "♣", spades = "♠"
    var red: Bool { self == .hearts || self == .diamonds }
}

private struct PlayingCard: Identifiable, Hashable {
    let id: UUID
    let rank: Int
    let suit: Suit
    let copy: Int
    var joker = false
    init(rank: Int, suit: Suit = .spades, copy: Int = 0, joker: Bool = false) {
        id = UUID(); self.rank = rank; self.suit = suit; self.copy = copy; self.joker = joker
    }
    var label: String {
        if joker { return "JOLLY" }
        switch rank { case 1: return "A"; case 11: return "J"; case 12: return "Q"; case 13: return "K"; default: return "\(rank)" }
    }
    var points: Int { joker ? 30 : (rank == 1 ? 15 : (rank <= 5 ? 5 : 10)) }
}

private struct Meld: Identifiable {
    let id = UUID()
    var cards: [PlayingCard]
    var owner: String
}

@MainActor
private final class Game: ObservableObject {
    @Published var hand: [PlayingCard] = []
    @Published var melds: [Meld] = []
    @Published var discard: [PlayingCard] = []
    @Published var stock: [PlayingCard] = []
    @Published var selected = Set<UUID>()
    @Published var message = "Pesca dal mazzo o scegli una carta del pozzo."
    @Published var drawn = false
    @Published var score = 0
    @Published var cpuScore = 0
    @Published var started = false
    @Published var round = 1

    init() { newGame() }
    func newGame() {
        var deck = (0..<2).flatMap { copy in Suit.allCases.flatMap { suit in (1...13).map { PlayingCard(rank: $0, suit: suit, copy: copy) } } }
        deck += (0..<4).map { PlayingCard(rank: 0, copy: $0, joker: true) }
        deck.shuffle(); hand = Array(deck.prefix(13)); stock = Array(deck.dropFirst(26)); discard = [deck[25]]
        melds = []; selected = []; drawn = false; score = 0; cpuScore = 0; message = "Pesca dal mazzo o scegli una carta del pozzo."; started = true
    }
    func drawStock() {
        guard !drawn, let card = stock.popLast() else { return }
        hand.append(card); drawn = true; message = "Seleziona le carte da calare o una carta da scartare."
    }
    func takeDiscard(at index: Int) {
        guard !drawn, index >= 0, index < discard.count else { return }
        let picked = Array(discard[index...]); hand += picked; discard.removeSubrange(index...); drawn = true
        message = "La prima carta pescata dal pozzo va giocata in una combinazione."
    }
    func toggle(_ card: PlayingCard) { if selected.contains(card.id) { selected.remove(card.id) } else { selected.insert(card.id) } }
    func layDown() {
        let cards = hand.filter { selected.contains($0.id) }
        guard cards.count >= 3, Self.isMeld(cards) else { message = "Servono almeno 3 carte valide: scala dello stesso seme o tris/poker."; return }
        melds.append(Meld(cards: cards, owner: "Tu")); score += cards.reduce(0) { $0 + $1.points }; hand.removeAll { selected.contains($0.id) }; selected.removeAll(); message = "Combinazione calata. Ora puoi scartare o continuare."
    }
    func discardSelected() {
        guard drawn, selected.count == 1, let card = hand.first(where: { selected.contains($0.id) }) else { message = "Seleziona una carta da scartare."; return }
        hand.removeAll { $0.id == card.id }; discard.append(card); selected.removeAll(); drawn = false
        if hand.isEmpty { score += 100; message = "Hai chiuso la smazzata! Bonus chiusura: 100 punti." }
        else { message = "Il computer sta giocando…"; computerTurn() }
    }
    func undoTurn() {
        guard drawn else { message = "Puoi annullare prima di terminare il turno."; return }
        if let card = hand.last { hand.removeLast(); stock.append(card) }; selected.removeAll(); drawn = false; message = "Turno annullato. Pesca di nuovo."
    }
    private func computerTurn() {
        guard let card = stock.popLast() else { message = "Mazzo esaurito."; return }
        if !stock.isEmpty { discard.append(stock.removeLast()) }; cpuScore += card.points / 2
        round += 1; message = "È il tuo turno. Pesca dal mazzo o dal pozzo."
    }
    static func isMeld(_ cards: [PlayingCard]) -> Bool {
        let naturals = cards.filter { !$0.joker }
        guard cards.count >= 3, cards.filter(\.joker).count <= 1, naturals.count >= 2 else { return false }
        if Set(naturals.map(\.rank)).count == 1, Set(naturals.map(\.suit)).count == naturals.count { return true }
        guard Set(naturals.map(\.suit)).count == 1 else { return false }
        let ranks = naturals.map(\.rank).sorted()
        let gaps = zip(ranks, ranks.dropFirst()).reduce(0) { $0 + max(0, $1.1 - $1.0 - 1) }
        return ranks.count == Set(ranks).count && gaps <= cards.filter(\.joker).count && (ranks.last! - ranks.first! <= 12)
    }
}

struct ContentView: View {
    @StateObject private var game = Game()
    @State private var showRules = false
    var body: some View {
        ZStack {
            Ink.felt.ignoresSafeArea()
            if game.started { table } else { home }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showRules) { rules }
    }

    private var home: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("JD").font(.system(size: 18, weight: .semibold, design: .serif)).foregroundStyle(Ink.gold).padding(13).overlay(Circle().stroke(Ink.gold, lineWidth: 1.5))
            Text("pinacola.").font(.system(size: 49, weight: .bold, design: .serif)).foregroundStyle(Ink.paper)
            HStack(spacing: -18) { ForEach(Array(["K♥", "Q♠", "J♦", "A♣"].enumerated()), id: \.offset) { i, c in CardFace(text: c, red: c.contains("♥") || c.contains("♦"), compact: false).rotationEffect(.degrees(Double(i - 1) * 9)).offset(y: i == 1 || i == 2 ? -7 : 6) } }
                .padding(.vertical, 16)
            Text("Una bella mano.\nLa combinazione giusta.").font(.system(size: 29, weight: .bold, design: .serif)).multilineTextAlignment(.center).foregroundStyle(Ink.paper)
            Spacer()
            Button { game.newGame() } label: { Text("Gioca").font(.system(size: 23, weight: .bold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 16).background(LinearGradient(colors: [Color(red: 0.92, green: 0.76, blue: 0.4), Ink.gold], startPoint: .top, endPoint: .bottom)).foregroundStyle(Ink.felt).clipShape(Capsule()) }
            Button { showRules = true } label: { Text("Come si gioca").font(.system(size: 17, weight: .semibold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 14).overlay(Capsule().stroke(Ink.paper.opacity(0.7), lineWidth: 1.3)).foregroundStyle(Ink.paper) }
            Text("PINACOLA · TU CONTRO IL COMPUTER").font(.system(size: 10, weight: .semibold, design: .rounded)).tracking(1.5).foregroundStyle(Ink.muted).padding(.top, 8)
        }.padding(.horizontal, 28).padding(.top, 18).padding(.bottom, 22)
    }

    private var table: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                header.padding(.horizontal, 15).padding(.top, 5)
                opponent.padding(.top, 12)
                tableCenter.frame(maxHeight: .infinity)
                Text(game.message).font(.system(size: 13, weight: .medium, design: .rounded)).multilineTextAlignment(.center).foregroundStyle(Ink.paper).padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity).background(Ink.feltLight.opacity(0.8), in: Capsule()).padding(.horizontal, 18)
                handView(width: geo.size.width).padding(.top, 7)
                actions.padding(.horizontal, 16).padding(.top, 7).padding(.bottom, 8)
                footer
            }
        }
    }
    private var header: some View {
        HStack {
            Button { showRules = true } label: { Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.felt).frame(width: 38, height: 38).background(Ink.paper, in: Circle()) }
            Spacer()
            HStack(spacing: 11) { Text("TU  \(game.score)"); Circle().fill(Ink.gold).frame(width: 4, height: 4); Text("CPU  \(game.cpuScore)") }.font(.system(size: 14, weight: .bold, design: .serif)).foregroundStyle(Ink.felt).padding(.horizontal, 16).padding(.vertical, 10).background(Ink.paper, in: Capsule())
            Spacer()
            Button { game.newGame() } label: { Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).foregroundStyle(Ink.felt).frame(width: 38, height: 38).background(Ink.paper, in: Circle()) }
        }
    }
    private var opponent: some View {
        HStack {
            Text("JD").font(.system(size: 13, weight: .bold, design: .serif)).foregroundStyle(Ink.felt).frame(width: 31, height: 31).background(Ink.paper, in: Circle())
            VStack(alignment: .leading, spacing: 2) { Text("Computer").font(.system(size: 14, weight: .semibold, design: .serif)).foregroundStyle(Ink.paper); Text("\(13 + game.melds.filter { $0.owner == "Computer" }.count) carte").font(.system(size: 11, design: .rounded)).foregroundStyle(Ink.muted) }
            Spacer(); Text("SMAZZATA  \(String(format: "%02d", game.round))").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1).foregroundStyle(Ink.muted)
        }.padding(.horizontal, 22)
    }
    private var tableCenter: some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                Button { game.drawStock() } label: {
                    VStack(spacing: 5) { CardBack().frame(width: 50, height: 70); Text("MAZZO  \(game.stock.count)").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(Ink.muted) }
                }.disabled(game.drawn)
                Button { if !game.discard.isEmpty { game.takeDiscard(at: max(0, game.discard.count - 1)) } } label: {
                    VStack(spacing: 5) { ZStack { if game.discard.count > 1 { CardFace(card: game.discard[game.discard.count - 2], compact: true).rotationEffect(.degrees(-7)).offset(x: -5) }; if let c = game.discard.last { CardFace(card: c, compact: true) } else { RoundedRectangle(cornerRadius: 7).fill(Ink.paper.opacity(0.1)).frame(width: 50, height: 70) } }.frame(width: 58, height: 70); Text("POZZO  \(game.discard.count)").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(Ink.muted) }
                }.disabled(game.drawn || game.discard.isEmpty)
            }
            if !game.melds.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) { HStack(alignment: .top, spacing: 9) { ForEach(game.melds) { meld in VStack(alignment: .leading, spacing: 3) { Text(meld.owner.uppercased()).font(.system(size: 8, weight: .bold, design: .rounded)).foregroundStyle(Ink.muted); HStack(spacing: -7) { ForEach(meld.cards) { CardFace(card: $0, compact: true) } } } } }.padding(.horizontal, 12) }
            } else {
                VStack(spacing: 3) { Image(systemName: "suit.club.fill").font(.system(size: 19)).foregroundStyle(Ink.gold.opacity(0.8)); Text("IL TAVOLO ASPETTA LE TUE CARTE").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1).foregroundStyle(Ink.muted) }.padding(.top, 4)
            }
        }
    }
    private func handView(width: CGFloat) -> some View {
        VStack(spacing: 5) {
            HStack { Text("TU").font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.2); Spacer(); Text("\(game.hand.count) carte").font(.system(size: 10, weight: .medium, design: .rounded)); Button("Ordina") { game.hand.sort { $0.suit.rawValue < $1.suit.rawValue } }.font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(Ink.gold) }.foregroundStyle(Ink.muted).padding(.horizontal, 17)
            GeometryReader { g in
                let count = max(game.hand.count, 1)
                let cardW = min(43.0, max(28.0, (g.size.width - 30) / CGFloat(count)))
                let step = count > 1 ? min(cardW * 0.64, (g.size.width - cardW - 18) / CGFloat(count - 1)) : 0
                ZStack(alignment: .leading) {
                    ForEach(Array(game.hand.enumerated()), id: \.element.id) { idx, card in
                        CardFace(card: card, compact: true, selected: game.selected.contains(card.id))
                            .frame(width: cardW, height: 60)
                            .offset(x: 9 + CGFloat(idx) * step, y: game.selected.contains(card.id) ? 0 : 7)
                            .zIndex(game.selected.contains(card.id) ? 2 : Double(idx) / 100)
                            .onTapGesture { game.toggle(card) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 65).padding(.horizontal, 7)
        }
    }
    private var actions: some View {
        HStack(spacing: 9) {
            Button { game.layDown() } label: { Label("Cala", systemImage: "rectangle.stack.fill").font(.system(size: 14, weight: .bold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 13).background(Ink.gold, in: Capsule()).foregroundStyle(Ink.felt) }
            Button { game.discardSelected() } label: { Label("Scarta", systemImage: "arrow.up.right").font(.system(size: 14, weight: .bold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 13).overlay(Capsule().stroke(Ink.paper.opacity(0.7), lineWidth: 1.2)).foregroundStyle(Ink.paper) }
        }
    }
    private var footer: some View {
        HStack { Button { game.undoTurn() } label: { Label("Annulla", systemImage: "arrow.uturn.backward").font(.system(size: 10, weight: .medium, design: .rounded)) }; Spacer(); Text("PARTITA SALVATA").font(.system(size: 8, weight: .bold, design: .rounded)).tracking(1.1); Spacer(); Button { game.newGame() } label: { Label("Nuova", systemImage: "arrow.clockwise").font(.system(size: 10, weight: .medium, design: .rounded)) } }.foregroundStyle(Ink.muted).padding(.horizontal, 19).padding(.bottom, 3)
    }
    private var rules: some View {
        ZStack { Ink.paper.ignoresSafeArea(); ScrollView { VStack(alignment: .leading, spacing: 17) {
            HStack { Button("Chiudi") { showRules = false }.foregroundStyle(Ink.felt); Spacer(); Text("JD PINACOLA").font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.4).foregroundStyle(Ink.felt.opacity(0.6)) }
            Text("Una bella mano.\nLa combinazione giusta.").font(.system(size: 30, weight: .bold, design: .serif)).foregroundStyle(Ink.felt)
            Text("13 carte a testa, due mazzi francesi con quattro jolly. Vince chi raggiunge per primo 1000 punti.").font(.system(size: 16, design: .rounded)).foregroundStyle(Ink.felt.opacity(0.8))
            ruleRow("1", "Pesca una carta", "Dal mazzo coperto oppure dal pozzo degli scarti. Se scegli una carta del pozzo, raccogli anche tutte quelle successive; la prima va giocata subito.")
            ruleRow("2", "Costruisci le combinazioni", "Scale dello stesso seme, tris o poker dello stesso valore con semi diversi. Servono almeno tre carte; nessuna soglia minima per aprire.")
            ruleRow("3", "Scarta per passare", "Seleziona una carta e scartala. Se termini le carte calando o attaccando, chiudi subito.")
            Text("Punteggi").font(.system(size: 22, weight: .bold, design: .serif)).foregroundStyle(Ink.felt)
            Text("2–5: 5 punti · 6–Re: 10 · Asso: 15 · Jolly: 30. Poker naturali e scale pulite di almeno 7 carte raddoppiano. Chiusura: +100. Le carte rimaste in mano si sottraggono.").font(.system(size: 14, design: .rounded)).foregroundStyle(Ink.felt.opacity(0.8))
            Button { showRules = false; game.newGame() } label: { Text("Nuova partita").font(.system(size: 18, weight: .bold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 15).background(Ink.gold, in: Capsule()).foregroundStyle(Ink.felt) }
        }.padding(24) } }
    }
    private func ruleRow(_ n: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 13) { Text(n).font(.system(size: 14, weight: .bold, design: .serif)).foregroundStyle(Ink.paper).frame(width: 29, height: 29).background(Ink.gold, in: Circle()); VStack(alignment: .leading, spacing: 4) { Text(title).font(.system(size: 17, weight: .bold, design: .serif)).foregroundStyle(Ink.felt); Text(text).font(.system(size: 13, design: .rounded)).foregroundStyle(Ink.felt.opacity(0.78)) } }
    }
}

private struct CardFace: View {
    var text: String? = nil
    var red = false
    var compact = true
    var selected = false
    var card: PlayingCard? = nil
    var body: some View {
        let value = card?.joker == true ? "★" : (text ?? card?.label ?? "A")
        let suit = card?.suit.rawValue ?? (text.map { String($0.suffix(1)) } ?? "♠")
        let isRed = card?.suit.red ?? red
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: compact ? 6 : 12).fill(Ink.paper).shadow(color: .black.opacity(0.18), radius: 3, y: 2)
            VStack(alignment: .leading, spacing: -2) {
                Text(value).font(.system(size: compact ? 11 : 27, weight: .bold, design: .serif))
                Text(card?.joker == true ? "✦" : suit).font(.system(size: compact ? 9 : 22, weight: .bold))
            }.foregroundStyle(card?.joker == true ? Ink.gold : (isRed ? Color(red: 0.72, green: 0.15, blue: 0.13) : Ink.felt)).padding(compact ? 4 : 9)
            if selected { RoundedRectangle(cornerRadius: compact ? 6 : 12).stroke(Ink.gold, lineWidth: 2.5).shadow(color: Ink.gold.opacity(0.6), radius: 5) }
        }.frame(width: compact ? 43 : 82, height: compact ? 60 : 116).overlay(alignment: .bottomTrailing) { if !compact { Text(card?.joker == true ? "✦" : suit).font(.system(size: 19)).foregroundStyle(isRed ? .red : Ink.felt).padding(8) } }
    }
}

private struct CardBack: View {
    var body: some View { RoundedRectangle(cornerRadius: 8).fill(Ink.paper).overlay(RoundedRectangle(cornerRadius: 6).stroke(Ink.gold.opacity(0.65), lineWidth: 1).padding(4)).overlay(Image(systemName: "suit.club.fill").font(.system(size: 17)).foregroundStyle(Ink.gold)).shadow(color: .black.opacity(0.25), radius: 5, y: 3) }
}
