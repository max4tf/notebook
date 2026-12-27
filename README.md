# Notebook

Notizbuch für gelesene Bücher und normale Notizen. SwiftUI, ab macOS 15.

## Installieren

`Notebook.dmg` vom [neuesten Release](https://github.com/max4tf/notebook/releases/latest) laden, App in „Programme“ ziehen. Die App ist nicht von Apple notarisiert: Beim ersten Start einmal in Systemeinstellungen → Datenschutz & Sicherheit auf „Dennoch öffnen“ klicken.

## Speicherung

Ein Ordner in iCloud Drive, eine Markdown-Datei pro Buch und pro Tag:

```
Notebook/
  Bücher/Die Verwandlung.md
  Notizen/2026-12-27.md
  Todos.md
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

Ändern zwei Geräte dieselbe Datei, führt die App die Notizen einzeln zusammen. Haben beide dieselbe Notiz geändert, bleiben beide Fassungen stehen.

Notizen eines Tages stehen mit Uhrzeit in einer Datei. Lose Textdateien im Ordner „Notizen“ übernimmt die App in den Tag ihrer letzten Änderung und legt das Original in den Papierkorb.

## Todos

`Todos.md` ist eine normale Checkliste und lässt sich überall bearbeiten. `[/]` heißt „In Arbeit“:

```
- [ ] Buch zurückgeben (bis 30.12.2026)
- [/] Fazit schreiben
- [x] Regal ausmisten (erledigt 27.12.2026)
```

## Sperre

Touch ID oder Mac-Passwort beim Start, nach 5 Minuten im Hintergrund und nach dem Ruhezustand. Die Sperre schützt die App, die Textdateien sind nicht verschlüsselt.

## Veröffentlichen

Jeder Push auf `main` baut, testet und veröffentlicht ein Release `v1.0.<Build>`. Installierte Apps suchen beim Start, beim Wechsel in die App und alle 30 Minuten danach, laden es im Hintergrund und installieren es beim Beenden.

`Notebook.xcodeproj` wird mit `xcodegen generate` aus `project.yml` erzeugt.

Schriften: Bricolage Grotesque und Hanken Grotesk, SIL Open Font License (`Notebook/Fonts`).
