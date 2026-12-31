# Pier

Natives macOS-Dock mit Live-Widgets (SwiftUI, macOS 14+, Apple Silicon). Ersetzt auf Wunsch das Systemdock.

**Download:** [Neueste Version (DMG)](https://github.com/LucaMxlli/pier/releases/latest/download/Pier.dmg) · [Website](https://pier-dock.simpliserv.workers.dev)

**Widgets:** Uhr, Wetter (Open-Meteo), Apps & Ordner mit laufenden Apps, Downloads-Stapel und Papierkorb,
T3 Agents, Musik/Spotify, Termine, Erinnerungen, System (CPU/RAM/SSD), Akku, Pomodoro, Wasser,
Fortschritt, Notiz, Suche, Zwischenablage, Schalter, Datei-Ablage, Farbpipette, Bildschirmfoto.

**Weiteres:** Liquid Glass (macOS 26+), Auto-Ausblenden, Profile, Rechtsklick zum Ein-/Ausblenden von Widgets,
Import der Apps aus dem macOS-Dock.

## Installation

DMG öffnen, Pier nach „Programme“ ziehen. Pier ist nicht notarisiert: beim ersten Start
*Systemeinstellungen → Datenschutz & Sicherheit → „Trotzdem öffnen“* oder
`xattr -dr com.apple.quarantine /Applications/Pier.app`.

## Bauen

```sh
./scripts/build-app.sh      # -> build/Pier.app
./scripts/make-dmg.sh       # -> build/Pier.dmg
```

Website: `site/`, deploy mit `npx wrangler deploy` (Cloudflare Workers, `pier-dock`).

Debug: `Pier --snapshot /tmp/dock.png` rendert das Dock als PNG.
