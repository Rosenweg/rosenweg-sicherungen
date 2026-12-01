<p align="center"><img src="assets/logo/rosenweg-sicherungen-512.png" width="96" alt="Logo"></p>
<h1 align="center">Rosenweg Sicherungen</h1>
<p align="center">Sicherungen der Rosenweg-Anlage im Blick und PCs per Klick sichern.</p>
<p align="center"><a href="docs/anleitung.md">Anleitung</a> · <a href="https://www.rosenweg4303.ch/apps">Herunterladen</a></p>

## Was die App kann

Für Technik und Präsident (wie die Web-Seite `sicherungen.html`, die bleibt). **Immer grün**:
Symbol, Logo und Farbe wechseln nie.

- **Backup-Server:** was auf dem Backup-Server (PBS) liegt, je Bereich und Gruppe mit letzter
  Sicherung, Anzahl, Grösse und Prüfung; Warnungen oben, Computer ohne Sicherung, Belegung.
  Nur lesend.
- **PCs:** jeder PC mit „Schritt n von 6“ und dem einen nächsten Knopf: MAC-Adresse eintragen,
  Sicherung vormerken (mit „danach automatisch sichern“), PC vom Netz starten, **Bereit zum
  Sichern** → Sicherung starten, Fortschritt, danach **PC neu starten** oder **PC ausschalten**.
  Fragt alle 10 Sekunden nach, solange etwas geschieht und die Seite zu sehen ist (sonst jede
  Minute). Auf dem Desktop eine Tabelle, auf dem Handy Karten.
- **PC eintragen, ändern, löschen** (eigene Einträge; Stationen nur MAC und Adresse).
- **Hinweise zur fehlenden Einrichtung:** was geht deshalb nicht, wer richtet es ein.
- Heikle Aktionen (PC neu starten, ausschalten, Eintrag löschen) warten mit der Karte auf die
  Bestätigung per E-Mail (Karten-Bestätigung der Basis), mit dem Konto laufen sie sofort.
- Nichts wird auf dem Gerät gespeichert. Nicht im Katalog der geteilten Telefone.

API: `/api/sicherungen/…` der Haupt-API (Rosenweg/Website `api/routes/sicherungen.js`, Branch
`sicherungen-alles-klickbar`, PR #270).

Angelegt aus der App-Vorlage von [rosenweg-basis](https://github.com/Rosenweg/rosenweg-basis).
Anmeldung, API, Gerüst, Updater und Logo kommen aus der Basis; hier steht nur, was diese App
eigen macht.

## Läuft auf

| Plattform | Datei | Grenzen |
|---|---|---|
| Linux (Debian 13) | `rosenweg-sicherungen_<version>_amd64.deb` | Updater der App |
| Android 8 und neuer | `rosenweg-sicherungen-<version>.apk` (Rosenweg-Schlüssel) | nicht auf geteilten Telefonen |
| Windows 10/11 | `Rosenweg-Sicherungen-<version>-Setup.exe` | unsigniert, solange kein Code-Signing-Zertifikat da ist |
| macOS 11 und neuer | `Rosenweg-Sicherungen-<version>.dmg` | ohne Apple Developer ID ad hoc signiert |
| iOS/iPadOS | – | baut in CI ohne Signatur, verteilt wird erst mit dem Apple Developer Program |

## Entwickeln

```sh
# rosenweg-basis daneben auschecken, dann lokal gegen sie bauen:
printf 'dependency_overrides:\n  rosenweg_basis:\n    path: ../rosenweg-basis\n' > pubspec_overrides.yaml
flutter pub get
flutter run -d linux --dart-define=RW_ATTRAPPE=1   # ohne Server, mit Vorführdaten (lib/attrappe.dart)
flutter analyze && flutter test
```

`pubspec_overrides.yaml` wird nicht eingecheckt; `pubspec.lock` darf nicht auf `../rosenweg-basis` zeigen.

| Ordner | Inhalt |
|---|---|
| `lib/app.dart` | `RosenwegApp`: Kennung `ch.rosenweg4303.sicherungen`, Gruppe technik |
| `lib/sicherungen.dart` | Modelle und API-Aufrufe |
| `lib/texte.dart` | alle Texte und Fehlersätze (rein, getestet) |
| `lib/aktionen.dart` | Knöpfe je Stand und ihre Abläufe (Rückfrage, API, Meldung) |
| `lib/pcs_modell.dart` | geteilter Stand der PCs mit Nachfragen alle 10 s |
| `lib/seiten/` | Backup-Server, PCs, ein PC, PC eintragen |
| `lib/attrappe.dart` | Vorführdaten statt der API (Tests, Entwicklung) |
| `assets/logo/` | Logo aus dem Baukasten der Basis: `sh assets/logo/erzeugen.sh ../rosenweg-basis` |
| `linux/paket/`, `macos/installer/`, `windows/installer/` | Pakete und Installer |
| `.github/workflows/` | `app.yml` (ruft den gemeinsamen Bau- und Release-Workflow aus rosenweg-basis), `apps.yml` (Release an /apps) |

## Veröffentlichen

Version in `pubspec.yaml` erhöhen, Pull Request, Merge auf main; die Workflows bauen und
veröffentlichen. Stationen: keine.

## Lizenz

GPL-3.0-or-later, siehe [LICENSE](LICENSE). Logo-Zeichen: Material Symbols (Apache-2.0), siehe
rosenweg-basis `werkzeug/logo/zeichen/LIZENZEN.md`.
