# Bing-Archiv Wallpaper Downloader

Lädt Bilder aus dem Bing-Wallpaper-Archiv herunter und kann kleinere Bilder mit Real-ESRGAN hochskalieren.

![Bing-Archiv in Aktion mit Einstellungen, 4K-Galerie und Live-Protokoll](docs/bing-archiv-demo.gif)

## Windows-EXE

Lade `Bing-Archiv.exe` aus den [GitHub-Releases](https://github.com/OG-KrizNice/Bing-Archiv-Wallpaper-Downloader/releases) herunter und starte sie. Die App prüft beim Start das offizielle Real-ESRGAN-Windows-Paket und kann es automatisch herunterladen und aktualisieren. Das Hochskalieren benötigt eine Vulkan-kompatible Grafikkarte.

Einstellungen und App-Daten liegen unter **Dokumente → Bing-Archiv**. Originale landen standardmäßig unter **Downloads → Bing-Archiv**. Den Download- und den 4K-Ordner kannst du im Einstellungsfenster ändern und speichern.

- **Speichern und starten** öffnet das Live-Protokoll für Download und Hochskalieren.
- **Galerie** öffnet rechts den eingestellten 4K-Ordner. Wähle einen Unterordner und ein Bild, um Vorschau, Auflösung, Dateigröße und lesbare Bildmetadaten anzuzeigen.
- **Design → Canva** enthält 45 [Canva-Farbpaletten](https://www.canva.com/de_de/lernen/schoene-farbpaletten-und-farbkombinationen/) mit je einer hellen und dunklen Variante. **System** folgt dem Windows-App-Modus und wechselt zwischen den Standarddesigns **Hell** und **Dunkel**. Eigene Design-JSON-Dateien lassen sich weiterhin importieren und verwalten.

## Aus dem Quellcode bauen

Starte im Projektordner unter Windows `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Build-Exe.ps1`. Das Buildskript verwendet den C#-Compiler aus dem auf Windows vorhandenen .NET Framework und legt `Bing-Archiv.exe` im Projektordner ab.

## Version 1.0.2

- Zehn Oberflachensprachen. Deutsch bleibt die Voreinstellung. Arabische Formulare verwenden eine Rechts-nach-links-Anordnung.
- Gemeinsame Theme-JSONs importieren, auswahlen und entfernen. Unterstutzt den System-, Hell- und Dunkelmodus sowie Kopfzeilenverlaufe.
- Optionaler App-Update-Check beim Start. Ein neuer Download muss bestatigt werden; die EXE wird nicht automatisch ersetzt.
- Zum Aktualisieren das bisherige Fenster schliessen und nur die EXE ersetzen. Die Bilder und Einstellungen bleiben im bisherigen Ordner.
