# Time Tracker CLI (Swift / macOS)

Utility CLI in Swift per macOS che monitora il tempo di utilizzo di un'applicazione (configurata su Fortnite), mostra il tempo residuo all'avvio tramite finestra `NSAlert` e chiude automaticamente l'app al raggiungimento del limite impostato.

## Funzionalità

- **Monitoraggio in background**: avviando `./app_limiter` il processo si stacca in background liberando il Terminale.
- **Avviso all'avvio**: mostra ore, minuti e secondi rimasti in una finestra `NSAlert` in primo piano (`floating`).
- **Salvataggio continuo**: salva il tempo accumulato ogni 5 secondi in `~/.app_limiter_state.json`.
- **Chiusura automatica**: al raggiungimento del limite, chiude l'applicazione monitorata e termina anche `app_limiter`.
- **Protezione con password macOS**: i comandi di modifica (`reset`, `ore`, `annulla`) richiedono l'autenticazione del Mac (password o Touch ID) tramite `LocalAuthentication`.

## Compilazione

Richiede i Command Line Tools di Xcode:

```bash
swiftc -O script.swift -o app_limiter
```

## Comandi disponibili

```bash
./app_limiter              # Avvia il monitoraggio in background
./app_limiter --fg         # Avvia il monitoraggio in primo piano
./app_limiter status       # Mostra stato (attivo/non attivo), tempo usato, rimasto e limite
./app_limiter reset        # Azzera le ore accumulate (richiede password Mac)
./app_limiter ore <ore>    # Imposta un nuovo limite in ore, es. 2.5 (richiede password Mac)
./app_limiter add <ore>    # Aggiunge ore al limite attuale, es. 1 (richiede password Mac)
./app_limiter app <id>     # Cambia il bundleID dell'app da monitorare (richiede password Mac)
./app_limiter annulla      # Ferma il monitoraggio attivo (richiede password Mac)
```

## Configurazione

Nel file `script.swift`:
- `bundleID`: `com.epicgames.FortniteGame.KAT6C24B76`
- `defaultLimit`: `82800` secondi (23 ore)
- File di stato: `~/.app_limiter_state.json`
