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

private struct PlayingCard: Identifiable, Hashable, Codable {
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

private struct Meld: Identifiable, Codable {
    let id: UUID
    var cards: [PlayingCard]
    var owner: String
    init(id: UUID = UUID(), cards: [PlayingCard], owner: String) { self.id = id; self.cards = cards; self.owner = owner }
}

private struct GameSave: Codable {
    var hand: [PlayingCard]
    var computerHand: [PlayingCard]
    var melds: [Meld]
    var discard: [PlayingCard]
    var stock: [PlayingCard]
    var score: Int
    var cpuScore: Int
    var round: Int
    var gameOver: Bool
    var roundEnded: Bool
    var drawn: Bool
    var requiredCardID: UUID?
    var turnStartHand: [PlayingCard]
    var turnStartStock: [PlayingCard]
    var turnStartDiscard: [PlayingCard]
    var turnStartMelds: [Meld]
    var turnStartScore: Int
    var turnStartRequiredCardID: UUID?
}

@MainActor
private final class Game: ObservableObject {
    @Published var hand: [PlayingCard] = []
    @Published var computerHand: [PlayingCard] = []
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
    @Published var gameOver = false
    @Published var roundEnded = false
    @Published var turnStartHand: [PlayingCard] = []
    @Published var turnStartStock: [PlayingCard] = []
    @Published var turnStartDiscard: [PlayingCard] = []
    @Published var turnStartMelds: [Meld] = []
    @Published var turnStartScore = 0
    @Published var turnStartRequiredCardID: UUID?
    @Published var requiredCardID: UUID?
    @Published var targetMeldID: UUID?

    init() { restoreSavedGame() }
    func newGame() {
        score = 0; cpuScore = 0; round = 1
        dealRound()
    }
    func nextRound() {
        guard roundEnded, !gameOver else { return }
        round += 1
        dealRound()
    }
    private func dealRound() {
        var deck = (0..<2).flatMap { copy in Suit.allCases.flatMap { suit in (1...13).map { PlayingCard(rank: $0, suit: suit, copy: copy) } } }
        deck += (0..<4).map { PlayingCard(rank: 0, copy: $0, joker: true) }
        deck.shuffle()
        hand = Array(deck.prefix(13)); computerHand = Array(deck.dropFirst(13).prefix(13))
        stock = Array(deck.dropFirst(27)); discard = [deck[26]]
        melds = []; selected = []; drawn = false
        gameOver = false; roundEnded = false; requiredCardID = nil; targetMeldID = nil
        message = "Pesca dal mazzo o scegli una carta del pozzo."; started = true
        saveGame()
    }
    func drawStock() {
        guard !drawn, !gameOver, !roundEnded, !stock.isEmpty else { return }
        beginTurnIfNeeded()
        guard let card = stock.popLast() else { return }
        hand.append(card); drawn = true; message = "Seleziona le carte da calare o una carta da scartare."; saveGame()
    }
    func takeDiscard(at index: Int) {
        guard !drawn, !gameOver, !roundEnded, index >= 0, index < discard.count else { return }
        beginTurnIfNeeded()
        let picked = Array(discard[index...]); hand += picked; discard.removeSubrange(index...); drawn = true
        requiredCardID = picked.first?.id
        message = "La carta scelta dal pozzo deve entrare in una combinazione questo turno."; saveGame()
    }
    private func beginTurnIfNeeded() {
        turnStartHand = hand; turnStartStock = stock; turnStartDiscard = discard
        turnStartMelds = melds; turnStartScore = score
        turnStartRequiredCardID = requiredCardID
    }
    func toggle(_ card: PlayingCard) {
        guard !gameOver, !roundEnded else { return }
        if selected.contains(card.id) { selected.remove(card.id) } else { selected.insert(card.id) }
    }
    func chooseMeld(_ id: UUID) {
        guard drawn, !gameOver, !roundEnded else { return }
        guard melds.first(where: { $0.id == id })?.owner == "Tu" else { return }
        targetMeldID = targetMeldID == id ? nil : id
    }
    func layDown() {
        guard !gameOver, !roundEnded else { return }
        let cards = hand.filter { selected.contains($0.id) }
        guard targetMeldID == nil ? (cards.count >= 3 && Self.isMeld(cards)) : !cards.isEmpty else {
            message = targetMeldID == nil ? "Servono almeno 3 carte valide: scala dello stesso seme o tris/poker." : "Seleziona le carte da aggiungere alla combinazione."; return
        }
        if let requiredCardID, !cards.contains(where: { $0.id == requiredCardID }) {
            message = "La carta presa dal pozzo deve essere inclusa nella combinazione."; return
        }
        if let targetMeldID, let index = melds.firstIndex(where: { $0.id == targetMeldID && $0.owner == "Tu" }) {
            let oldCards = melds[index].cards
            let combined = oldCards + cards
            guard Self.isMeld(combined) else { message = "Queste carte non possono essere aggiunte a quella combinazione."; return }
            let alreadyDoubled = isDoubled(oldCards)
            melds[index].cards = combined
            score += cards.reduce(0) { $0 + $1.points } * (alreadyDoubled ? 2 : 1)
            if !alreadyDoubled && isDoubled(combined) { score += combined.reduce(0) { $0 + $1.points } }
            message = "Carte aggiunte alla combinazione."
        } else {
            melds.append(Meld(cards: cards, owner: "Tu")); score += meldPoints(cards)
            message = "Combinazione calata. Ora puoi scartare o continuare."
        }
        hand.removeAll { selected.contains($0.id) }; selected.removeAll(); targetMeldID = nil
        if cards.contains(where: { $0.id == requiredCardID }) { requiredCardID = nil }
        if hand.isEmpty { score += 100; finishRound(playerClosed: true) }
        else { saveGame() }
    }
    func discardSelected() {
        guard drawn, !gameOver, !roundEnded, selected.count == 1, let card = hand.first(where: { selected.contains($0.id) }) else { message = "Seleziona una carta da scartare."; return }
        if requiredCardID != nil { message = "Prima devi calare una combinazione con la carta presa dal pozzo."; return }
        hand.removeAll { $0.id == card.id }; discard.append(card); selected.removeAll(); drawn = false
        if hand.isEmpty { score += 100; finishRound(playerClosed: true) }
        else { computerTurn() }
    }
    func undoTurn() {
        guard drawn else { message = "Puoi annullare prima di terminare il turno."; return }
        hand = turnStartHand; stock = turnStartStock; discard = turnStartDiscard
        melds = turnStartMelds; score = turnStartScore
        requiredCardID = turnStartRequiredCardID; targetMeldID = nil; selected.removeAll(); drawn = false; message = "Turno annullato. Pesca di nuovo."; saveGame()
    }
    private func computerTurn() {
        guard !gameOver, !roundEnded else { return }
        if stock.isEmpty { finishRound(playerClosed: false); return }
        var requiredCardID: UUID?
        if let pickup = bestDiscardPickup() {
            let taken = Array(discard[pickup.index...])
            computerHand += taken
            discard.removeSubrange(pickup.index...)
            requiredCardID = taken.first?.id
        } else {
            computerHand.append(stock.removeLast())
        }
        if let candidate = Self.bestMeld(in: computerHand, containing: requiredCardID) {
            melds.append(Meld(cards: candidate, owner: "Computer"))
            cpuScore += meldPoints(candidate)
            let ids = Set(candidate.map(\.id)); computerHand.removeAll { ids.contains($0.id) }
        }
        while let candidate = Self.bestMeld(in: computerHand) {
            melds.append(Meld(cards: candidate, owner: "Computer"))
            cpuScore += meldPoints(candidate)
            let ids = Set(candidate.map(\.id)); computerHand.removeAll { ids.contains($0.id) }
        }
        if let toss = computerHand.min(by: { $0.points < $1.points }) {
            computerHand.removeAll { $0.id == toss.id }; discard.append(toss)
        }
        if computerHand.isEmpty { cpuScore += 100; finishRound(playerClosed: false); return }
        if stock.isEmpty { finishRound(playerClosed: false); return }
        message = "È il tuo turno. Pesca dal mazzo o dal pozzo."; saveGame()
    }
    private func bestDiscardPickup() -> (index: Int, value: Int)? {
        guard !discard.isEmpty else { return nil }
        var best: (index: Int, value: Int)?
        for index in discard.indices.reversed() {
            let suffix = Array(discard[index...])
            guard let first = suffix.first else { continue }
            let possibleHand = computerHand + suffix
            guard let meld = Self.bestMeld(in: possibleHand, containing: first.id) else { continue }
            let meldValue = meld.reduce(0) { $0 + $1.points }
            let pickupCost = suffix.dropFirst().reduce(0) { $0 + $1.points }
            let value = meldValue - pickupCost
            if best == nil || value > best!.value { best = (index, value) }
        }
        return best
    }
    private func finishRound(playerClosed: Bool) {
        score -= hand.reduce(0) { $0 + $1.points }
        cpuScore -= computerHand.reduce(0) { $0 + $1.points }
        roundEnded = true; drawn = false; selected.removeAll()
        if score >= 1000 || cpuScore >= 1000 {
            gameOver = true
            message = score > cpuScore ? "Hai vinto la partita!" : (score == cpuScore ? "La partita è pari." : "Il computer vince la partita.")
        } else {
            message = playerClosed ? "Hai chiuso la smazzata! Bonus +100." : "Smazzata terminata. Tocca per iniziare la prossima."
        }
        saveGame()
    }
    private static func bestMeld(in cards: [PlayingCard], containing id: UUID? = nil) -> [PlayingCard]? {
        meldCandidates(in: cards).filter { id == nil || $0.contains(where: { $0.id == id }) }
            .max { a, b in a.reduce(0) { $0 + $1.points } < b.reduce(0) { $0 + $1.points } }
    }
    private static func meldCandidates(in cards: [PlayingCard]) -> [[PlayingCard]] {
        let natural = cards.filter { !$0.joker }
        let joker = cards.first(where: \.joker)
        var candidates: [[PlayingCard]] = []
        for rank in 1...13 {
            let group = Suit.allCases.compactMap { suit in natural.first { $0.rank == rank && $0.suit == suit } }
            candidates += combinations(group, count: 3).filter(isMeld)
            candidates += combinations(group, count: 4).filter(isMeld)
            if let joker { candidates += combinations(group, count: 2).map { $0 + [joker] }.filter(isMeld) }
        }
        for suit in Suit.allCases {
            var cardsByRank: [Int: PlayingCard] = [:]
            let suitCards = natural.filter { $0.suit == suit }
            for rank in 2...13 { cardsByRank[rank] = suitCards.first { $0.rank == rank } }
            let aces = suitCards.filter { $0.rank == 1 }
            cardsByRank[1] = aces.first
            cardsByRank[14] = aces.count > 1 ? aces.dropFirst().first : aces.first
            for low in 1...12 {
                for high in (low + 2)...14 where high >= low + 2 {
                    let length = high - low + 1
                    let sequence = (low...high).compactMap { cardsByRank[$0] }
                    let missing = length - sequence.count
                    guard sequence.count >= 2, missing <= (joker == nil ? 0 : 1) else { continue }
                    var meld = sequence
                    if missing == 1, let joker { meld.append(joker) }
                    if isMeld(meld) { candidates.append(meld) }
                }
            }
        }
        return candidates
    }
    private static func combinations(_ cards: [PlayingCard], count: Int) -> [[PlayingCard]] {
        guard count > 0, cards.count >= count else { return [] }
        if count == 1 { return cards.map { [$0] } }
        var result: [[PlayingCard]] = []
        for index in 0...(cards.count - count) {
            for tail in combinations(Array(cards.dropFirst(index + 1)), count: count - 1) {
                result.append([cards[index]] + tail)
            }
        }
        return result
    }
    static func isMeld(_ cards: [PlayingCard]) -> Bool {
        guard Set(cards.map(\.id)).count == cards.count else { return false }
        let naturals = cards.filter { !$0.joker }
        guard cards.count >= 3, cards.filter(\.joker).count <= 1, naturals.count >= 2 else { return false }
        if Set(naturals.map(\.rank)).count == 1, Set(naturals.map(\.suit)).count == naturals.count { return true }
        guard Set(naturals.map(\.suit)).count == 1 else { return false }
        if cards.count == 14, cards.allSatisfy({ !$0.joker }), naturals.filter({ $0.rank == 1 }).count == 2 {
            let nonAces = naturals.filter { $0.rank != 1 }.map(\.rank)
            if Set(nonAces) == Set(2...13) && nonAces.count == 12 && Set(naturals.filter({ $0.rank == 1 }).map(\.id)).count == 2 { return true }
        }
        var ranks = naturals.map(\.rank)
        if ranks.contains(1), ranks.contains(where: { $0 >= 11 }) { ranks = ranks.map { $0 == 1 ? 14 : $0 } }
        ranks.sort()
        let gaps = zip(ranks, ranks.dropFirst()).reduce(0) { $0 + max(0, $1.1 - $1.0 - 1) }
        return ranks.count == Set(ranks).count && gaps <= cards.filter(\.joker).count && (ranks.last! - ranks.first! <= 12)
    }
    private func meldPoints(_ cards: [PlayingCard]) -> Int {
        let value = cards.reduce(0) { $0 + $1.points }
        return isDoubled(cards) ? value * 2 : value
    }
    private func isDoubled(_ cards: [PlayingCard]) -> Bool {
        let naturalPoker = cards.count == 4 && cards.allSatisfy { !$0.joker } && Set(cards.map(\.rank)).count == 1
        let cleanLongRun = cards.count >= 7 && cards.allSatisfy { !$0.joker }
        return naturalPoker || cleanLongRun
    }
    private func saveGame() {
        let state = GameSave(hand: hand, computerHand: computerHand, melds: melds, discard: discard, stock: stock,
                             score: score, cpuScore: cpuScore, round: round, gameOver: gameOver, roundEnded: roundEnded, drawn: drawn,
                             requiredCardID: requiredCardID, turnStartHand: turnStartHand, turnStartStock: turnStartStock,
                             turnStartDiscard: turnStartDiscard, turnStartMelds: turnStartMelds,
                             turnStartScore: turnStartScore, turnStartRequiredCardID: turnStartRequiredCardID)
        guard let data = try? JSONEncoder().encode(state) else { return }
        UserDefaults.standard.set(data, forKey: "jd-pinacola-game-v1")
    }
    private func restoreSavedGame() {
        guard let data = UserDefaults.standard.data(forKey: "jd-pinacola-game-v1"),
              let state = try? JSONDecoder().decode(GameSave.self, from: data),
              state.hand.count <= 20, state.computerHand.count <= 20, state.stock.count <= 108 else { return }
        hand = state.hand; computerHand = state.computerHand; melds = state.melds
        discard = state.discard; stock = state.stock; score = state.score
        cpuScore = state.cpuScore; round = state.round; gameOver = state.gameOver; roundEnded = state.roundEnded
        drawn = state.drawn; selected.removeAll(); requiredCardID = state.requiredCardID; targetMeldID = nil
        turnStartHand = state.turnStartHand; turnStartStock = state.turnStartStock
        turnStartDiscard = state.turnStartDiscard; turnStartMelds = state.turnStartMelds
        turnStartScore = state.turnStartScore; turnStartRequiredCardID = state.turnStartRequiredCardID
        started = true
        message = state.gameOver ? "Partita terminata. Puoi iniziarne una nuova." : (state.roundEnded ? "Smazzata terminata. Puoi continuare la partita." : (state.drawn ? "Turno ripreso. Completa la mossa." : "Partita ripresa. È il tuo turno."))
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
                if game.roundEnded {
                    Button { game.gameOver ? game.newGame() : game.nextRound() } label: { Label(game.gameOver ? "Nuova partita" : "Prossima smazzata", systemImage: "arrow.clockwise").font(.system(size: 15, weight: .bold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 12).background(Ink.gold, in: Capsule()).foregroundStyle(Ink.felt) }.padding(.horizontal, 18).padding(.bottom, 8)
                }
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
            VStack(alignment: .leading, spacing: 2) { Text("Computer").font(.system(size: 14, weight: .semibold, design: .serif)).foregroundStyle(Ink.paper); Text("\(game.computerHand.count) carte").font(.system(size: 11, design: .rounded)).foregroundStyle(Ink.muted) }
            Spacer(); Text("SMAZZATA  \(String(format: "%02d", game.round))").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(1).foregroundStyle(Ink.muted)
        }.padding(.horizontal, 22)
    }
    private var tableCenter: some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                Button { game.drawStock() } label: {
                    VStack(spacing: 5) { CardBack().frame(width: 50, height: 70); Text("MAZZO  \(game.stock.count)").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(Ink.muted) }
                }.disabled(game.drawn || game.gameOver || game.roundEnded || game.stock.isEmpty)
                Button { if !game.discard.isEmpty { game.takeDiscard(at: max(0, game.discard.count - 1)) } } label: {
                    VStack(spacing: 5) { ZStack { if game.discard.count > 1 { CardFace(compact: true, card: game.discard[game.discard.count - 2]).rotationEffect(.degrees(-7)).offset(x: -5) }; if let c = game.discard.last { CardFace(compact: true, card: c) } else { RoundedRectangle(cornerRadius: 7).fill(Ink.paper.opacity(0.1)).frame(width: 50, height: 70) } }.frame(width: 58, height: 70); Text("POZZO  \(game.discard.count)").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(Ink.muted) }
                }.disabled(game.drawn || game.gameOver || game.roundEnded || game.discard.isEmpty)
            }
            if !game.melds.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) { HStack(alignment: .top, spacing: 9) { ForEach(game.melds) { meld in VStack(alignment: .leading, spacing: 3) { Text(meld.owner.uppercased()).font(.system(size: 8, weight: .bold, design: .rounded)).foregroundStyle(game.targetMeldID == meld.id ? Ink.gold : Ink.muted); HStack(spacing: -7) { ForEach(meld.cards) { CardFace(compact: true, card: $0) } } }.padding(3).background(game.targetMeldID == meld.id ? Ink.gold.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 8)).onTapGesture { game.chooseMeld(meld.id) } } }.padding(.horizontal, 12) }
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
                        CardFace(compact: true, selected: game.selected.contains(card.id), card: card)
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
            Button { game.layDown() } label: { Label(game.targetMeldID == nil ? "Cala" : "Attacca", systemImage: "rectangle.stack.fill").font(.system(size: 14, weight: .bold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 13).background(Ink.gold, in: Capsule()).foregroundStyle(Ink.felt) }.disabled(game.gameOver || game.roundEnded || !game.drawn)
            Button { game.discardSelected() } label: { Label("Scarta", systemImage: "arrow.up.right").font(.system(size: 14, weight: .bold, design: .serif)).frame(maxWidth: .infinity).padding(.vertical, 13).overlay(Capsule().stroke(Ink.paper.opacity(0.7), lineWidth: 1.2)).foregroundStyle(Ink.paper) }.disabled(game.gameOver || game.roundEnded || !game.drawn)
        }
    }
    private var footer: some View {
        HStack { Button { game.undoTurn() } label: { Label("Annulla", systemImage: "arrow.uturn.backward").font(.system(size: 10, weight: .medium, design: .rounded)) }.disabled(!game.drawn || game.roundEnded || game.gameOver); Spacer(); Text("PARTITA SALVATA").font(.system(size: 8, weight: .bold, design: .rounded)).tracking(1.1); Spacer(); Button { game.newGame() } label: { Label("Nuova", systemImage: "arrow.clockwise").font(.system(size: 10, weight: .medium, design: .rounded)) } }.foregroundStyle(Ink.muted).padding(.horizontal, 19).padding(.bottom, 3)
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
        let value = card?.joker == true ? "★" : (text.map { String($0.dropLast()) } ?? card?.label ?? "A")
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
