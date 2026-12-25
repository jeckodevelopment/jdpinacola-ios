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

## Build e firma locale

Apri `JDPinacola.xcodeproj` in Xcode, seleziona lo scheme `JDPinacola`, attiva la firma automatica e scegli il Team Apple in **Signing & Capabilities**. Il bundle identifier è `com.jeckodevelopment.pinacola`; se non è disponibile per il Team selezionato, impostane uno univoco. La versione iniziale è 1.0 (build 1), con iOS 17 come versione minima.

## Materiali di rilascio

La scheda App Store, la bozza dell’informativa e i passaggi per TestFlight sono in [`store-assets/APP-STORE-IT.md`](store-assets/APP-STORE-IT.md). La privacy policy va pubblicata a un URL pubblico prima dell’invio ad Apple.
