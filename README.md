# JD Pinacola for iPhone

SwiftUI iPhone version of JD Pinacola, with the JD Scopa visual language: forest green felt, ivory playing cards, and brass gold accents.

## Funzioni

- Partita in portrait con regole consultabili e suggerimenti contestuali
- Due mazzi francesi e quattro jolly, 13 carte iniziali per giocatore
- Pesca dal mazzo o raccolta dal pozzo, incluse tutte le carte successive
- Calata di scale e gruppi, attacchi alle combinazioni già aperte e scarto
- Turno del computer con raccolta, nuove combinazioni, attacchi e scarto
- Punteggio per carte, raddoppio di poker naturale e scale pulite lunghe, bonus di chiusura
- Partite a più smazzate fino alla soglia di 1000 punti
- Salvataggio e ripresa locale, annullamento della pesca e ordinamento della mano

## Verifica automatica

GitHub Actions compila l’app, controlla scale, gruppi, jolly e raddoppi, verifica gli attacchi e il ricalcolo del punteggio per entrambi i giocatori, completa una partita automatica fino alla soglia finale, avvia un’altra partita sul simulatore, completa una pesca e uno scarto del giocatore e verifica la risposta del computer. Il job conserva uno screenshot della schermata risultante.

## Build locale

Apri `JDPinacola.xcodeproj` in Xcode, seleziona lo scheme `JDPinacola` e avvia su iPhone con iOS 17 o successivo.