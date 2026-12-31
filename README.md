# Pier

Natives macOS-Dock mit Live-Widgets (SwiftUI, macOS 14+). Kann das Systemdock ersetzen.

**Widgets:** Uhr, Wetter (Open-Meteo), Apps & Ordner mit laufenden Apps und Papierkorb, Musik/Spotify,
Termine, Erinnerungen, System (CPU/RAM/SSD), Akku, Pomodoro, Wasser, Fortschritt, Notiz, Suche,
Zwischenablage-Verlauf, Schalter, Datei-Ablage, Farbpipette, Bildschirmfoto.

**Weiteres:** Profile, Stile (Glas/Dunkel/Hell/Farbig), Größe/Radius/Abstand/Akzentfarbe,
Position unten/oben/frei schwebend, Bildschirmwahl, Start bei Anmeldung, Systemdock ausblenden.

## Bauen

```sh
./scripts/build-app.sh      # -> build/Pier.app
open build/Pier.app
```

Debug: `build/Pier.app/Contents/MacOS/Pier --snapshot /tmp/dock.png` rendert das Dock als PNG.
