# Notebook

Notizbuch für gelesene Bücher und normale Notizen. SwiftUI, ab macOS 15, Apple Silicon.

## Installieren

`Notebook.dmg` vom [neuesten Release](https://github.com/max4tf/notebook/releases/latest) laden, App in „Programme“ ziehen. Die App ist nicht von Apple notarisiert: Beim ersten Start einmal in Systemeinstellungen → Datenschutz & Sicherheit auf „Dennoch öffnen“ klicken.

## Speicherung

Ein Ordner in iCloud Drive, eine Markdown-Datei pro Buch und Notiz:

```
Notebook/
  Bücher/Die Verwandlung.md
  Notizen/Buchideen.md
  Cover/Die Verwandlung 4F21A0.jpg
```

```
---
id: 5B0C…
autor: Franz Kafka
status: lese ich gerade
cover: Die Verwandlung 4F21A0.jpg
erstellt: 27.12.2026
---
# Die Verwandlung

## Seite 5 | 27.12.2026
Text der Notiz
```

Ändern zwei Geräte dieselbe Datei gleichzeitig, bleibt die zweite Fassung als „(Konflikt)“ daneben liegen.

## Apple Notizen

Unter „Speicherort“ lässt sich ein Ordner aus Apple Notizen verknüpfen.

- Bücher und Notizen werden dort als Notizen angelegt und aktualisiert
- Neue und geänderte Notizen aus dem Ordner kommen zurück in die App
- Neue Zeilen in einer Buch-Notiz werden als Buchnotiz übernommen
- Notizen mit Anhängen und gesperrte Notizen überschreibt die App nie
- In der App gelöscht: auch in Apple Notizen gelöscht. In Apple Notizen gelöscht: bleibt in der App

## Veröffentlichen

Jeder Push auf `main` baut, testet und veröffentlicht ein Release `v1.0.<Build>`. Installierte Apps holen es sich beim nächsten Start.

`Notebook.xcodeproj` wird mit `xcodegen generate` aus `project.yml` erzeugt.

Schriften: Bricolage Grotesque und Hanken Grotesk, SIL Open Font License (`Notebook/Fonts`).
