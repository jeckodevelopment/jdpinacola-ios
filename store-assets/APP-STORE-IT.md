# JD Pinacola — materiali App Store (italiano)

## Scheda prodotto

- **Nome:** JD Pinacola
- **Sottotitolo:** Pinacola classica contro il computer
- **Testo promozionale:** La pinacola sul tuo iPhone: gioca contro il computer, segui la sua mossa e chiedi un suggerimento quando serve.
- **Categoria:** Giochi · Carte
- **Lingua principale:** Italiano
- **Versione iniziale proposta:** 1.0 (build 1)

## Descrizione

Porta la pinacola sul tuo iPhone e sfida il computer.

Pesca dal mazzo o raccogli dal pozzo, costruisci scale e gruppi, attacca le combinazioni già aperte e scegli con attenzione cosa scartare. Segui la mossa del computer, consulta le regole e usa i suggerimenti per orientare il tuo turno.

**Caratteristiche**

- Partita in solitaria contro il computer
- Due mazzi francesi e quattro jolly
- Pesca dal mazzo o raccolta delle carte dal pozzo
- Scale, tris, poker e attacchi alle combinazioni
- Punteggio con raddoppi e bonus di chiusura
- Partite a più smazzate fino a 1000 punti
- Salvataggio locale e ripresa della partita
- Regole e suggerimenti consultabili durante il gioco

Una bella mano. La combinazione giusta.

## Parole chiave

`pinacola,carte,gioco,scala,tris,jolly,solitario,mazzo,punti`

## Novità della versione 1.0

Prima versione di JD Pinacola per iPhone: partite contro il computer, combinazioni e attacchi, suggerimenti, regole consultabili e salvataggio locale.

## Screenshot

La CI genera quattro catture reali dal simulatore e quattro immagini App Store con sfondo verde/oro, titolo e schermata dell’app nell’artefatto GitHub Actions **`jd-pinacola-app-store-screenshots`**. La cartella `raw/` contiene le catture originali; `store-ready/` contiene le immagini impaginate 1290 × 2796:

1. `Store-01-partita.png` — partita e mano iniziale
2. `Store-02-partita.png` — mossa recente del computer
3. `Store-03-suggerimenti.png` — suggerimento contestuale
4. `Store-04-regole.png` — regole del gioco

Le schermate sorgenti sono dell’app eseguita, con barra di stato pulita; la CI le impagina su uno sfondo coerente con il feltro verde e gli accenti oro. Prima dell’invio vanno selezionate e controllate in App Store Connect e su un iPhone fisico.

## Icona

L’asset `Assets.xcassets/AppIcon.appiconset/AppIcon.png` è l’icona 1024 × 1024 usata dall’app e da App Store Connect.

## Privacy e revisione

- Il codice dell’app non integra account, pubblicità, analytics o chiamate di rete.
- La partita viene salvata in `UserDefaults` sul dispositivo. Sulla base del codice attuale, la dichiarazione App Privacy da compilare in App Store Connect è **Data Not Collected**.
- Il manifest `PrivacyInfo.xcprivacy` dichiara l’uso di `UserDefaults` con la motivazione Apple `CA92.1`.
- L’URL privacy richiesto da Apple deve puntare a un’informativa pubblica che includa esplicitamente JD Pinacola iOS. La pagina generale oggi indica che le app scaricate possono avere informative proprie: pubblicare prima `PRIVACY-POLICY-IT.md` in una pagina dedicata e inserire il relativo URL.
- Inserire un URL di supporto pubblico con un contatto effettivo. Il sito Jecko Development pubblica `info@jeckodevelopment.com`; scegliere la pagina di supporto definitiva in App Store Connect.
- Nelle note per App Review: “JD Pinacola è giocabile senza account o acquisti. La partita si svolge localmente contro il computer. Le regole sono consultabili dalla schermata iniziale e durante la partita.”
- Completare in App Store Connect la classificazione per età, le dichiarazioni sui diritti dei contenuti e l’esportazione. Non ci sono acquisti in-app né contenuti online nell’app attuale.

## Operazioni nel Mac e in App Store Connect

1. Aprire il progetto con Xcode, selezionare il Team Apple e verificare la firma automatica.
2. Eseguire una prova su iPhone fisico con iOS 17 o successivo.
3. Fare Archive con schema `JDPinacola` e caricare la build su App Store Connect.
4. Creare la scheda app, compilare privacy policy/support URL e questionario età, poi caricare descrizione e screenshot.
5. Invitare tester in TestFlight; dopo la prova, inviare la versione 1.0 ad App Review.

L’account Apple Developer, il Team di firma, gli URL pubblici e l’invio in App Store Connect appartengono al titolare e non sono contenuti nel repository.
