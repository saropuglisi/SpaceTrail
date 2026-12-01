# Cronologia dei file eliminati (macOS)

## Scopo
Cercando un nome in SpaceTrail, ritrovare anche i file eliminati definitivamente (per esempio svuotando il Cestino).

## Comportamento
- Si registra ciò che **sparisce dal Cestino** e ciò che viene **eliminato definitivamente da dentro SpaceTrail**.
- Si salvano nome, posizione, dimensione e data di eliminazione. Il contenuto non viene conservato.
- La posizione è quella da cui il file è sparito (di norma dentro il Cestino).
- Sono inclusi i file e le cartelle contenuti in cartelle eliminate.
- Un file ripristinato o spostato fuori dal Cestino **non** risulta eliminato.
- In "Search Disk" compare una sezione **Deleted** sotto i risultati normali, senza azioni sui file.
- La cronologia resta finché non la si svuota da Impostazioni.

## Non obiettivi
Recupero dei file, versione Windows, eliminazioni fatte da Terminale o da altre app fuori dal Cestino.

## Limiti
- Ciò che è già sparito dall'indice non si recupera.
- Se il Cestino viene svuotato prima che SpaceTrail abbia registrato l'ingresso di un file, quel nome può mancare.

## Approcci considerati
- **A (scelto):** solo Cestino ed eliminazioni dall'app. Cronologia pulita, copertura parziale.
- **B:** tutto ciò che sparisce. Copertura maggiore, ma molto rumore (cache, temporanei, spostamenti).
