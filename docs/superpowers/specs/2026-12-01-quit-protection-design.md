# Protezione dalla chiusura accidentale (macOS)

## Scopo
Evitare che chi usa SpaceTrail lo chiuda del tutto per sbaglio.

## Comportamento
- Con l'icona nella barra dei menu: ⌘Q, "Quit" del menu dell'app e "Quit" del Dock chiudono le finestre e lasciano l'app nella barra. La prima volta compare l'avviso "SpaceTrail is still in the menu bar".
- La chiusura completa è "Quit Completely…" nel menu della barra, senza scorciatoia e con conferma ("Keep Running" predefinito).
- Con l'icona nascosta: ⌘Q, Dock e chiusura dell'ultima finestra chiedono conferma.
- Spegnimento, riavvio, logout, "Quit & Reopen" di macOS, aggiornamenti e script non vengono bloccati.

## Approcci
- **A (scelto):** ⌘Q lascia l'app nella barra. Protegge meglio, ma si discosta dal normale ⌘Q.
- **B:** conferma a ogni chiusura. Più prevedibile, ma facile da confermare senza leggere.
