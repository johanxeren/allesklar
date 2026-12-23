# Allesklar

iPhone-App zum Aufräumen der Fotos: links wischen zum Aussortieren, rechts zum
Behalten. Gelöscht wird erst nach einer Prüfliste und der Bestätigung von iOS.
Alles läuft auf dem Gerät. Benötigt iOS 17 oder neuer.

„Allesklar“ ist ein Arbeitstitel. Name und Bundle-ID stehen oben in
[`ios/project.yml`](ios/project.yml).

## IPA laden

Jeder Push baut die App mit GitHub Actions. Unter **Actions → letzter Lauf →
Artifacts** liegt `Allesklar-unsigned`. Die ZIP-Datei enthält die IPA. Sie ist
nicht signiert und muss vor dem Installieren mit einem eigenen Zertifikat
signiert werden, unter Windows zum Beispiel mit Sideloadly.

Falls GitHub gerade keine Macs frei hat, baut [Codemagic](https://codemagic.io)
dieselbe IPA: Repo dort hinzufügen und den Workflow „IPA bauen“ starten.

Zertifikate, Profile und Passwörter gehören nicht in dieses Repo.

## Aufbau

| Ordner | Inhalt |
| --- | --- |
| `core` | Rust: Entscheidungen, Rückgängig, Fortschritt, Löschliste, Speichern |
| `bindgen` | Erzeugt mit UniFFI die Swift-Schnittstelle zum Rust-Kern |
| `ios` | SwiftUI-Oberfläche und Zugriff auf die Fotos |

## Entwickeln

Der Rust-Kern lässt sich überall testen, auch unter Windows:

```
cargo test
```

Die App braucht einen Mac mit Xcode und Rust:

```
scripts/prepare.sh
open ios/PhotoCleaner.xcodeproj
```
