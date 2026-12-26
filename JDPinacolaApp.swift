import SwiftUI
import UIKit

@main
struct JDPinacolaApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

private enum Ink {
    static let felt = Color(red: 0.149, green: 0.239, blue: 0.208)
    static let feltLight = Color(red: 0.12, green: 0.32, blue: 0.25)
    static let paper = Color(red: 0.953, green: 0.941, blue: 0.906)
    static let gold = Color(red: 0.85, green: 0.71, blue: 0.40)
    static let muted = Color(red: 0.72, green: 0.75, blue: 0.68)
    static let red = Color(red: 0.671, green: 0.282, blue: 0.220)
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
    @Published var hintText: String?
    @Published var lastComputerDraw = ""
    @Published var lastComputerMelds: [[PlayingCard]] = []
    @Published var lastComputerDiscard: PlayingCard?

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-test-full-match") {
            Self.runRuleChecks()
            runAttachmentChecks()
            runFullMatchCheck()
            newGame()
        } else if arguments.contains("--ui-test-turn") {
            Self.runRuleChecks()
            runAttachmentChecks()
            newGame()
            let initialHandCount = hand.count
            drawStock()
            guard let drawnCard = hand.last else { preconditionFailure("La pesca iniziale non ha distribuito una carta") }
            selected = [drawnCard.id]
            discardSelected()
            precondition(hand.count == initialHandCount, "Il turno del giocatore non ha ripristinato il numero di carte")
            precondition(!drawn, "Il turno del computer non ha restituito il controllo")
            precondition(!lastComputerDraw.isEmpty, "Il computer non ha completato la risposta")
        } else if arguments.contains("--ui-test-game") {
            newGame()
        } else if arguments.contains("--ui-test-hint") {
            newGame()
            requestHint()
        } else if arguments.contains("--ui-test-rules") {
            newGame()
        } else {
            restoreSavedGame()
        }
    }
    private func runAttachmentChecks() {
        let computerRun = (2...6).map { PlayingCard(rank: $0, suit: .hearts) }
        let seven = PlayingCard(rank: 7, suit: .hearts)
        let eight = PlayingCard(rank: 8, suit: .hearts)
        melds = [Meld(cards: computerRun, owner: "Computer")]
        computerHand = []
        discard = [seven, eight]
        cpuScore = Self.meldPoints(computerRun)
        guard let pickup = bestDiscardPickup(), pickup.index == 0 else {
            preconditionFailure("Il computer non ha riconosciuto una carta che estende la propria scala")
        }
        let taken = Array(discard[pickup.index...])
        computerHand += taken
        discard.removeSubrange(pickup.index...)
        precondition(attachComputerCard(withID: seven.id), "Il computer non ha attaccato la prima carta raccolta")
        while attachComputerCard() {}
        precondition(melds[0].cards.count == 7 && cpuScore == 100, "L’attacco del computer non ha aggiornato correttamente il raddoppio")

        let playerRun = (3...5).map { PlayingCard(rank: $0, suit: .clubs) }
        let playerCard = PlayingCard(rank: 6, suit: .clubs)
        let spareCard = PlayingCard(rank: 11, suit: .spades)
        let playerMeld = Meld(cards: playerRun, owner: "Tu")
        melds = [playerMeld]
        hand = [playerCard, spareCard]
        selected = [playerCard.id]
        targetMeldID = playerMeld.id
        score = Self.meldPoints(playerRun)
        drawn = true
        requiredCardID = nil
        gameOver = false
        roundEnded = false
        layDown()
        precondition(melds[0].cards.count == 4 && score == 25, "L’attacco del giocatore non ha aggiornato la combinazione e il punteggio")
    }

    private func runFullMatchCheck() {
        newGame()
        var completedTurns = 0
        while !gameOver && completedTurns < 3000 {
            if roundEnded {
                nextRound()
                continue
            }
            if !drawn {
                if stock.isEmpty {
                    finishRound(playerClosed: false)
                    continue
                }
                drawStock()
            }
            guard drawn else { preconditionFailure("La partita automatica non è riuscita a pescare") }
            while drawn && !roundEnded && !gameOver {
                if let requiredCardID {
                    guard let meld = Self.bestMeld(in: hand, containing: requiredCardID) else {
                        preconditionFailure("La partita automatica non ha giocato la carta obbligatoria")
                    }
                    selected = Set(meld.map(\.id))
                    layDown()
                    continue
                }
                if let meld = Self.bestMeld(in: hand) {
                    selected = Set(meld.map(\.id))
                    layDown()
                    continue
                }
                if let attachment = bestPlayerAttachment() {
                    selected = [attachment.card.id]
                    targetMeldID = attachment.meldID
                    layDown()
                    continue
                }
                break
            }
            if roundEnded || gameOver { continue }
            guard drawn, let card = suggestedDiscard() else {
                preconditionFailure("La partita automatica non ha trovato una carta da scartare")
            }
            selected = [card.id]
            discardSelected()
            completedTurns += 1
        }
        precondition(gameOver, "La partita automatica non ha raggiunto una conclusione in 3000 turni")
        precondition(score >= 1000 || cpuScore >= 1000, "La partita è terminata senza raggiungere la soglia")
        let marker = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("jd-pinacola-full-match-passed.txt")
        do {
            try Data("OK \(score) \(cpuScore) \(completedTurns)".utf8).write(to: marker, options: .atomic)
        } catch {
            preconditionFailure("Impossibile scrivere il risultato del test di partita completa")
        }
    }

    private func bestPlayerAttachment() -> (card: PlayingCard, meldID: UUID)? {
        for meld in melds where meld.owner == "Tu" {
            if let card = hand.first(where: { Self.isMeld(meld.cards + [$0]) }) {
                return (card, meld.id)
            }
        }
        return nil
    }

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
        hintText = nil; lastComputerDraw = ""; lastComputerMelds = []; lastComputerDiscard = nil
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
        hintText = nil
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
            let alreadyDoubled = Self.isDoubled(oldCards)
            melds[index].cards = combined
            score += cards.reduce(0) { $0 + $1.points } * (alreadyDoubled ? 2 : 1)
            if !alreadyDoubled && Self.isDoubled(combined) { score += combined.reduce(0) { $0 + $1.points } }
            message = "Carte aggiunte alla combinazione."
        } else {
            melds.append(Meld(cards: cards, owner: "Tu")); score += Self.meldPoints(cards)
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
        lastComputerMelds = []; lastComputerDiscard = nil
        if stock.isEmpty { finishRound(playerClosed: false); return }
        var requiredCardID: UUID?
        if let pickup = bestDiscardPickup() {
            let taken = Array(discard[pickup.index...])
            computerHand += taken
            discard.removeSubrange(pickup.index...)
            requiredCardID = taken.first?.id
            lastComputerDraw = "Ha raccolto \(taken.count) \(taken.count == 1 ? "carta" : "carte") dal pozzo"
        } else {
            computerHand.append(stock.removeLast())
            lastComputerDraw = "Ha pescato dal mazzo"
        }
        if let candidate = Self.bestMeld(in: computerHand, containing: requiredCardID) {
            lastComputerMelds.append(candidate)
            melds.append(Meld(cards: candidate, owner: "Computer"))
            cpuScore += Self.meldPoints(candidate)
            let ids = Set(candidate.map(\.id)); computerHand.removeAll { ids.contains($0.id) }
        } else if let requiredCardID, !attachComputerCard(withID: requiredCardID) {
            // The pickup evaluator only accepts a top card that can be used in a meld or attachment.
            preconditionFailure("La carta obbligatoria raccolta dal pozzo non è giocabile")
        }
        while let candidate = Self.bestMeld(in: computerHand) {
            lastComputerMelds.append(candidate)
            melds.append(Meld(cards: candidate, owner: "Computer"))
            cpuScore += Self.meldPoints(candidate)
            let ids = Set(candidate.map(\.id)); computerHand.removeAll { ids.contains($0.id) }
        }
        while attachComputerCard() {}
        if let toss = computerHand.min(by: { $0.points < $1.points }) {
            lastComputerDiscard = toss
            computerHand.removeAll { $0.id == toss.id }; discard.append(toss)
        }
        if computerHand.isEmpty { cpuScore += 100; finishRound(playerClosed: false); return }
        if stock.isEmpty { finishRound(playerClosed: false); return }
        message = "È il tuo turno. Pesca dal mazzo o dal pozzo."; saveGame()
    }

    private func attachComputerCard(withID requiredID: UUID? = nil) -> Bool {
        let candidates = computerHand.filter { requiredID == nil || $0.id == requiredID }
        for card in candidates {
            for index in melds.indices where melds[index].owner == "Computer" {
                let oldCards = melds[index].cards
                let combined = oldCards + [card]
                guard Self.isMeld(combined) else { continue }
                let wasDoubled = Self.isDoubled(oldCards)
                let oldValue = oldCards.reduce(0) { $0 + $1.points }
                melds[index].cards = combined
                cpuScore += card.points * (wasDoubled ? 2 : 1)
                if !wasDoubled && Self.isDoubled(combined) { cpuScore += oldValue + card.points }
                computerHand.removeAll { $0.id == card.id }
                lastComputerMelds.append(combined)
                return true
            }
        }
        return false
    }
    func requestHint() {
        selected.removeAll(); targetMeldID = nil
        guard !gameOver, !roundEnded else { hintText = "La smazzata è terminata."; return }
        if !drawn {
            if let pickup = bestPlayerDiscardPickup() {
                hintText = "Suggerimento: raccogli \(pickup) \(pickup == 1 ? "carta" : "carte") dal pozzo. La prima completa una combinazione."
            } else {
                hintText = "Suggerimento: pesca dal mazzo. Poi cerca una scala dello stesso seme o un tris."
            }
            return
        }
        if let requiredCardID {
            if let meld = Self.bestMeld(in: hand, containing: requiredCardID) {
                selected = Set(meld.map(\.id)); hintText = "Suggerimento: cala la combinazione che include la carta presa dal pozzo."; return
            }
            hintText = "La carta presa dal pozzo deve entrare in una combinazione prima di poter scartare."; return
        }
        for meld in melds where meld.owner == "Tu" {
            if let card = hand.first(where: { Self.isMeld(meld.cards + [$0]) }) {
                selected = [card.id]; targetMeldID = meld.id
                hintText = "Suggerimento: aggiungi \(card.label) \(card.suit.rawValue) alla combinazione evidenziata."; return
            }
        }
        if let candidate = Self.bestMeld(in: hand) {
            selected = Set(candidate.map(\.id)); hintText = "Suggerimento: cala \(candidate.map { "\($0.label)\($0.suit.rawValue)" }.joined(separator: " · "))."; return
        }
        if let card = suggestedDiscard() {
            selected = [card.id]; hintText = "Suggerimento: scarta \(card.label) \(card.suit.rawValue), così conservi le carte più vicine a una combinazione."
        } else { hintText = "Seleziona una carta e tocca Scarta." }
    }
    private func bestPlayerDiscardPickup() -> Int? {
        for index in discard.indices.reversed() {
            let suffix = Array(discard[index...])
            guard let first = suffix.first else { continue }
            if Self.bestMeld(in: hand + suffix, containing: first.id) != nil { return suffix.count }
        }
        return nil
    }
    private func suggestedDiscard() -> PlayingCard? {
        hand.min { a, b in discardCost(a) < discardCost(b) }
    }
    private func discardCost(_ card: PlayingCard) -> Int {
        var cost = card.points * 10
        if card.joker { cost += 10_000 }
        for other in hand where other.id != card.id && !other.joker {
            if other.rank == card.rank { cost += 32 }
            if other.suit == card.suit && abs(other.rank - card.rank) == 1 { cost += 24 }
            if other.suit == card.suit && abs(other.rank - card.rank) == 2 { cost += 10 }
        }
        return cost
    }
    private func bestDiscardPickup() -> (index: Int, value: Int)? {
        guard !discard.isEmpty else { return nil }
        var best: (index: Int, value: Int)?
        for index in discard.indices.reversed() {
            let suffix = Array(discard[index...])
            guard let first = suffix.first else { continue }
            let possibleHand = computerHand + suffix
            let newMeld = Self.bestMeld(in: possibleHand, containing: first.id)
            let canAttach = melds.contains { meld in
                meld.owner == "Computer" && Self.isMeld(meld.cards + [first])
            }
            guard newMeld != nil || canAttach else { continue }
            let meldValue = newMeld?.reduce(0) { $0 + $1.points } ?? first.points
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
    private static func runRuleChecks() {
        let lowRun = [PlayingCard(rank: 1, suit: .hearts), PlayingCard(rank: 2, suit: .hearts), PlayingCard(rank: 3, suit: .hearts)]
        precondition(isMeld(lowRun), "La scala Asso-2-3 deve essere valida")
        precondition(!isMeld([lowRun[0], PlayingCard(rank: 2, suit: .clubs), lowRun[2]]), "Una scala non può cambiare seme")
        let set = [PlayingCard(rank: 8, suit: .hearts), PlayingCard(rank: 8, suit: .diamonds), PlayingCard(rank: 8, suit: .clubs)]
        precondition(isMeld(set), "Il tris di semi diversi deve essere valido")
        precondition(!isMeld([PlayingCard(rank: 8, suit: .hearts), PlayingCard(rank: 8, suit: .hearts, copy: 1), set[2]]), "Un tris non può ripetere un seme")
        let jokerRun = [PlayingCard(rank: 4, suit: .spades), PlayingCard(rank: 5, suit: .spades), PlayingCard(rank: 7, suit: .spades), PlayingCard(rank: 0, joker: true)]
        precondition(isMeld(jokerRun), "Il jolly deve poter completare una scala")
        let poker = Suit.allCases.map { PlayingCard(rank: 9, suit: $0) }
        precondition(isMeld(poker) && isDoubled(poker), "Il poker naturale deve essere valido e raddoppiare")
        precondition(meldPoints(poker) == 80, "Il punteggio del poker naturale non è corretto")
        let cleanRun = (2...8).map { PlayingCard(rank: $0, suit: .clubs) }
        precondition(isMeld(cleanRun) && isDoubled(cleanRun), "La scala naturale lunga deve raddoppiare")
        precondition(meldPoints(cleanRun) == 100, "Il punteggio della scala naturale lunga non è corretto")
        let jokerRunNotDouble = [PlayingCard(rank: 2, suit: .diamonds), PlayingCard(rank: 3, suit: .diamonds), PlayingCard(rank: 4, suit: .diamonds), PlayingCard(rank: 5, suit: .diamonds), PlayingCard(rank: 6, suit: .diamonds), PlayingCard(rank: 7, suit: .diamonds), PlayingCard(rank: 0, joker: true)]
        precondition(isMeld(jokerRunNotDouble) && !isDoubled(jokerRunNotDouble), "Una scala con jolly non deve raddoppiare")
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
    private static func meldPoints(_ cards: [PlayingCard]) -> Int {
        let value = cards.reduce(0) { $0 + $1.points }
        return isDoubled(cards) ? value * 2 : value
    }
    private static func isDoubled(_ cards: [PlayingCard]) -> Bool {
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
    @State private var showRules = ProcessInfo.processInfo.arguments.contains("--ui-test-rules")
    var body: some View {
        ZStack {
            Ink.felt.ignoresSafeArea()
            RadialGradient(colors: [Ink.feltLight.opacity(0.62), Ink.felt.opacity(0.08), Ink.felt], center: .center, startRadius: 20, endRadius: 520).ignoresSafeArea()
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
                opponent.padding(.top, 9)
                computerMove.padding(.horizontal, 18).padding(.top, 3)
                Spacer(minLength: 10)
                meldArea
                    .frame(height: game.melds.isEmpty ? 72 : min(112, max(92, geo.size.height * 0.13)))
                    .padding(.horizontal, 14).padding(.top, 5)
                tableCenter
                    .frame(height: min(112, max(96, geo.size.height * 0.14)))
                    .padding(.horizontal, 14).padding(.top, 5)
                Spacer(minLength: 10)
                Text(game.message)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Ink.paper)
                    .lineLimit(2).minimumScaleFactor(0.82)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(Ink.feltLight.opacity(0.9), in: Capsule())
                    .overlay(Capsule().stroke(Ink.paper.opacity(0.08), lineWidth: 1))
                    .padding(.horizontal, 18)
                if let hint = game.hintText {
                    Label(hint, systemImage: "lightbulb.fill")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(Ink.felt)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Ink.gold, in: RoundedRectangle(cornerRadius: 13))
                        .padding(.horizontal, 18).padding(.top, 5)
                }
                handView(width: geo.size.width).padding(.top, 6)
                Spacer(minLength: 10)
                actions.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 4)
                if game.roundEnded {
                    Button { game.gameOver ? game.newGame() : game.nextRound() } label: {
                        Label(game.gameOver ? "Nuova partita" : "Prossima smazzata", systemImage: "arrow.clockwise")
                            .font(.system(size: 14, weight: .bold, design: .serif))
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Ink.gold, in: Capsule()).foregroundStyle(Ink.felt)
                    }.padding(.horizontal, 18).padding(.bottom, 5)
                }
                footer.padding(.top, 1)
            }
        }
    }
    private var header: some View {
        HStack {
            Button { showRules = true } label: { Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.felt).frame(width: 38, height: 38).background(Ink.paper, in: Circle()) }
            Spacer()
            HStack(spacing: 11) { Text("TU  \(game.score)"); Circle().fill(Ink.gold).frame(width: 4, height: 4); Text("CPU  \(game.cpuScore)") }.font(.system(size: 14, weight: .bold, design: .serif)).foregroundStyle(Ink.felt).padding(.horizontal, 16).padding(.vertical, 10).background(Ink.paper, in: Capsule())
            Spacer()
            Button { game.requestHint() } label: { Image(systemName: "lightbulb.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.felt).frame(width: 38, height: 38).background(Ink.gold, in: Circle()) }.accessibilityLabel("Suggerimento")
        }
    }
    private var opponent: some View {
        HStack {
            Text("JD").font(.system(size: 13, weight: .bold, design: .serif)).foregroundStyle(Ink.felt).frame(width: 31, height: 31).background(Ink.paper, in: Circle())
            VStack(alignment: .leading, spacing: 2) { Text("Computer").font(.system(size: 14, weight: .semibold, design: .serif)).foregroundStyle(Ink.paper); Text("\(game.computerHand.count) carte").font(.system(size: 11, design: .rounded)).foregroundStyle(Ink.muted) }
            HStack(spacing: -10) { ForEach(0..<min(5, game.computerHand.count), id: \.self) { _ in CardBack().frame(width: 27, height: 42) } }
                .accessibilityLabel("Carte coperte del computer")
            Spacer(minLength: 3); Text("SMAZZATA  \(String(format: "%02d", game.round))").font(.system(size: 8, weight: .bold, design: .rounded)).tracking(0.7).foregroundStyle(Ink.muted)
        }.padding(.horizontal, 22)
    }
    private var computerMove: some View {
        HStack(spacing: 6) {
            Image(systemName: "desktopcomputer")
            Text("ULTIMA MOSSA")
                .tracking(0.5)
            Text(computerMoveSummary)
                .fontWeight(.medium)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
        .font(.system(size: 8, weight: .bold, design: .rounded))
        .foregroundStyle(Ink.gold)
        .frame(height: 17, alignment: .leading)
        .opacity(game.lastComputerDraw.isEmpty ? 0 : 1)
        .accessibilityHidden(game.lastComputerDraw.isEmpty)
    }
    private var computerMoveSummary: String {
        if !game.lastComputerMelds.isEmpty {
            let count = game.lastComputerMelds.count
            return "ha calato \(count) \(count == 1 ? "combinazione" : "combinazioni")"
        }
        if let card = game.lastComputerDiscard { return "ha scartato \(card.label) \(card.suit.rawValue)" }
        return game.lastComputerDraw
    }
    private var meldArea: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("COMBINAZIONI SUL TAVOLO")
                    .font(.system(size: 8, weight: .bold, design: .rounded)).tracking(0.8)
                Spacer()
                Text("\(game.melds.count)")
                    .font(.system(size: 10, weight: .bold, design: .serif))
            }
            .foregroundStyle(Ink.muted)
            if game.melds.isEmpty {
                Text("Le combinazioni calate appariranno qui.")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Ink.paper.opacity(0.72))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(game.melds) { meld in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(meld.owner.uppercased())
                                    .font(.system(size: 7, weight: .bold, design: .rounded))
                                    .tracking(0.5)
                                    .foregroundStyle(game.targetMeldID == meld.id ? Ink.gold : Ink.muted)
                                HStack(spacing: 2) {
                                    ForEach(orderedMeldCards(meld.cards)) { card in
                                        CardFace(compact: true, card: card, cardWidth: 31, cardHeight: 48.4)
                                    }
                                }
                            }
                            .padding(5)
                            .background(game.targetMeldID == meld.id ? Ink.gold.opacity(0.16) : Ink.paper.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
                            .contentShape(RoundedRectangle(cornerRadius: 9))
                            .onTapGesture { game.chooseMeld(meld.id) }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Ink.feltLight.opacity(0.58), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.paper.opacity(0.08), lineWidth: 1))
    }
    private var tableCenter: some View {
        HStack(spacing: 16) {
            Button { game.drawStock() } label: {
                VStack(spacing: 3) {
                    CardBack().frame(width: 42, height: 65.5)
                    Text("MAZZO · \(game.stock.count)").font(.system(size: 8, weight: .bold, design: .rounded)).foregroundStyle(Ink.muted)
                }
            }.disabled(game.drawn || game.gameOver || game.roundEnded || game.stock.isEmpty)
            Button { if !game.discard.isEmpty { game.takeDiscard(at: max(0, game.discard.count - 1)) } } label: {
                VStack(spacing: 3) {
                    ZStack {
                        if game.discard.count > 1 { CardFace(compact: true, card: game.discard[game.discard.count - 2], cardWidth: 42, cardHeight: 65.5).rotationEffect(.degrees(-7)).offset(x: -4) }
                        if let c = game.discard.last { CardFace(compact: true, card: c, cardWidth: 42, cardHeight: 65.5) }
                        else { RoundedRectangle(cornerRadius: 6).fill(Ink.paper.opacity(0.1)).frame(width: 42, height: 65.5) }
                    }.frame(width: 52, height: 66)
                    Text("POZZO · \(game.discard.count)").font(.system(size: 8, weight: .bold, design: .rounded)).foregroundStyle(Ink.muted)
                }
            }.disabled(game.drawn || game.gameOver || game.roundEnded || game.discard.isEmpty)
            VStack(alignment: .leading, spacing: 4) {
                Text("IL TUO TURNO").font(.system(size: 8, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(Ink.gold)
                Text(game.drawn ? "Gioca o scarta una carta." : "Pesca dal mazzo o dal pozzo.")
                    .font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(Ink.paper).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Ink.felt.opacity(0.36), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.paper.opacity(0.07), lineWidth: 1))
    }
    private func orderedHandCards(_ cards: [PlayingCard]) -> [PlayingCard] {
        let suitOrder = Dictionary(uniqueKeysWithValues: Suit.allCases.enumerated().map { ($0.element, $0.offset) })
        return cards.sorted {
            let leftSuit = suitOrder[$0.suit, default: 0]
            let rightSuit = suitOrder[$1.suit, default: 0]
            if leftSuit != rightSuit { return leftSuit < rightSuit }
            let leftRank = $0.joker ? 15 : $0.rank
            let rightRank = $1.joker ? 15 : $1.rank
            if leftRank != rightRank { return leftRank < rightRank }
            return $0.copy < $1.copy
        }
    }

    private func orderedMeldCards(_ cards: [PlayingCard]) -> [PlayingCard] {
        let naturals = cards.filter { !$0.joker }
        let jokers = cards.filter(\.joker)
        guard !naturals.isEmpty else { return cards }
        let rankSet = Set(naturals.map(\.rank))
        if rankSet.count == 1 {
            let suitOrder = Dictionary(uniqueKeysWithValues: Suit.allCases.enumerated().map { ($0.element, $0.offset) })
            return naturals.sorted { suitOrder[$0.suit, default: 0] < suitOrder[$1.suit, default: 0] } + jokers
        }

        let aceHigh = naturals.contains { $0.rank == 1 } && naturals.contains { $0.rank >= 11 }
        func sequenceRank(_ card: PlayingCard) -> Int {
            card.rank == 1 && aceHigh ? 14 : card.rank
        }
        let sortedNaturals = naturals.sorted { sequenceRank($0) < sequenceRank($1) }
        guard !jokers.isEmpty else { return sortedNaturals }

        let ranks = sortedNaturals.map(sequenceRank)
        var jokerRank = ranks[0] - 1
        for (lower, upper) in zip(ranks, ranks.dropFirst()) where upper - lower > 1 {
            jokerRank = lower + 1
            break
        }
        if jokerRank < 1 { jokerRank = ranks.last! + 1 }
        return (sortedNaturals + jokers).sorted {
            let leftRank = $0.joker ? jokerRank : sequenceRank($0)
            let rightRank = $1.joker ? jokerRank : sequenceRank($1)
            return leftRank < rightRank
        }
    }

    private func handView(width: CGFloat) -> some View {
        let columns = max(1, (game.hand.count + 1) / 2)
        let cardW = min(54, max(32, (width - 34 - CGFloat(max(0, columns - 1) * 4)) / CGFloat(columns)))
        let cardH = cardW * 1.56
        return VStack(spacing: 5) {
            HStack {
                Text("LA TUA MANO").tracking(1.0)
                Spacer()
                Text("\(game.hand.count) carte")
                Button("Ordina") { game.hand = orderedHandCards(game.hand) }.foregroundStyle(Ink.gold)
            }
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .foregroundStyle(Ink.muted)
            .padding(.horizontal, 17)
            let orderedHand = orderedHandCards(game.hand)
            let firstRow = Array(orderedHand.prefix(columns))
            let secondRow = Array(orderedHand.dropFirst(columns))
            HStack(spacing: 4) {
                ForEach(firstRow) { card in handCard(card, width: cardW, height: cardH) }
            }
            .frame(maxWidth: .infinity)
            if !secondRow.isEmpty {
                HStack(spacing: 4) {
                    ForEach(secondRow) { card in handCard(card, width: cardW, height: cardH) }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
    private func handCard(_ card: PlayingCard, width: CGFloat, height: CGFloat) -> some View {
        CardFace(compact: true, selected: game.selected.contains(card.id), card: card, cardWidth: width, cardHeight: height)
            .offset(y: game.selected.contains(card.id) ? -3 : 0)
            .zIndex(game.selected.contains(card.id) ? 1 : 0)
            .contentShape(Rectangle())
            .onTapGesture { game.toggle(card) }
            .accessibilityLabel("\(card.label) \(card.suit.rawValue)\(game.selected.contains(card.id) ? ", selezionata" : "")")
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

private enum WebCardArtwork {
    private static let atlasImage = UIImage(named: "CardArtworkAtlas")
    private static let cache = NSCache<NSString, UIImage>()

    static func image(for card: PlayingCard) -> UIImage? {
        if card.joker { return crop(column: 13, row: card.copy % 2) }
        let row: Int
        switch card.suit {
        case .hearts: row = 0
        case .diamonds: row = 1
        case .clubs: row = 2
        case .spades: row = 3
        }
        return crop(column: min(12, max(0, card.rank - 1)), row: row)
    }

    static func back() -> UIImage? { crop(column: 13, row: 2) }

    private static func crop(column: Int, row: Int) -> UIImage? {
        let key = "\(column)-\(row)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let source = atlasImage, let atlas = source.cgImage else { return nil }
        let scale = source.scale
        let rect = CGRect(x: CGFloat(column * 100) * scale, y: CGFloat(row * 156) * scale, width: 100 * scale, height: 156 * scale)
        guard let cropped = atlas.cropping(to: rect) else { return nil }
        let image = UIImage(cgImage: cropped, scale: scale, orientation: .up)
        cache.setObject(image, forKey: key)
        return image
    }
}

private struct CardFace: View {
    var text: String? = nil
    var red = false
    var compact = true
    var selected = false
    var card: PlayingCard? = nil
    var cardWidth: CGFloat? = nil
    var cardHeight: CGFloat? = nil

    private var resolvedCard: PlayingCard? {
        if let card { return card }
        guard let text, text.count >= 2 else { return nil }
        let rankText = String(text.dropLast())
        let rank = rankText == "A" ? 1 : (rankText == "J" ? 11 : (rankText == "Q" ? 12 : (rankText == "K" ? 13 : (Int(rankText) ?? 1))))
        guard let suit = Suit(rawValue: String(text.suffix(1))) else { return nil }
        return PlayingCard(rank: rank, suit: suit)
    }

    var body: some View {
        let width = cardWidth ?? (compact ? 48 : 82)
        let height = cardHeight ?? width * 1.56
        Group {
            if let resolvedCard, let image = WebCardArtwork.image(for: resolvedCard) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: width * 0.06)
                                .stroke(Ink.gold, lineWidth: max(1.5, width * 0.045))
                                .shadow(color: Ink.gold.opacity(0.55), radius: 3)
                                .padding(0.5)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: width * 0.06))
                    .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
            } else {
                RoundedRectangle(cornerRadius: width * 0.06)
                    .fill(Ink.paper)
                    .overlay(Text(text ?? card?.label ?? "A♠").font(.system(size: width * 0.22, weight: .bold, design: .serif)).foregroundStyle(red ? Ink.red : Ink.felt))
            }
        }
        .frame(width: width, height: height)
    }
}

private struct CardBack: View {
    var body: some View {
        Group {
            if let image = WebCardArtwork.back() {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 5).fill(Ink.feltLight)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Ink.gold, lineWidth: 1).padding(3))
            }
        }
        .accessibilityHidden(true)
    }
}
