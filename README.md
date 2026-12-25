# JD Pinacola for iPhone

SwiftUI iPhone prototype for JD Pinacola, using the existing JD Scopa visual language: forest green felt, ivory cards, and brass gold accents.

## Current scope

- Start screen, rules sheet, and portrait game table
- Two 52-card decks plus four jokers, dealt as 13 cards to each player
- Draw from the stock or collect a discard and the cards above it
- Lay down runs and sets, add cards to your own combinations, then discard
- Simple computer opponent that evaluates discard pickups, lays down available melds, and discards
- Base meld scoring, natural poker and clean long-run doubling, and closing bonus
- Multiple hands with cumulative scores toward 1000 points
- Local save and resume through iOS UserDefaults, including a turn in progress

## Still to refine

The computer opponent uses a simple strategy and does not attach cards to existing melds. Rule edge cases and scoring need a full manual playthrough. The interface also needs device-size review. This prototype is not prepared for App Review.

## Build

Open `JDPinacola.xcodeproj` in Xcode and build the `JDPinacola` scheme for an iOS 17 or later device. GitHub Actions runs the unsigned iOS build for pushes to `main` and pull requests.
