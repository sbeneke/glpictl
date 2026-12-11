# glpictl

**Ein selbst betriebenes GLPI sicher aktuell halten – per Cron, mit Testsystem vorweg.**

[English](README.md) · Die englische README ist die ausführliche Fassung.

glpictl ist ein einzelnes Bash-Skript. Es aktualisiert eine
[GLPI](https://glpi-project.org/)-Installation auf das neueste Release ihrer
Hauptversion: Es sichert die Datenbank, prüft das Release-Archiv, entpackt es
neben die laufende Version, schaltet atomar um und prüft, ob GLPI danach noch
antwortet. Ein Testsystem kann vorangehen und sein Ergebnis veröffentlichen;
das Produktivsystem folgt nur auf Versionen, die dort sauber durchgelaufen sind.

> Inoffizielles Projekt, nicht verbunden mit Teclib' oder dem GLPI-Projekt.
> „GLPI“ ist eine Marke von Teclib'.

## Funktionen

- **Patch-Updates innerhalb der installierten Hauptversion**, z. B. 12.0.2 → 12.0.3.
  Eine neue Hauptversion wird einmal gemeldet und nur mit `--allow-major` eingespielt.
- **Testsystem zuerst**: `--publish` auf dem Testsystem, `--follow` auf dem Produktivsystem.
- **Atomares Umschalten** per Symlink zwischen Release-Verzeichnissen.
- **Sicherung** von Datenbank und Konfiguration vor jedem Update.
- **SHA-256-Prüfung** des Archivs gegen die Prüfsumme, die GitHub veröffentlicht.
- **Health-Check** vorher und nachher, lokal oder über den Reverse Proxy.
- **Rollback** der Dateien in Sekunden (die Datenbank braucht den Dump, siehe unten).
- **migrate**: stellt eine bestehende Installation auf das erwartete Layout um
  (Konfiguration, Dateien, Logs und Marketplace außerhalb des Webroots, wie von
  GLPI empfohlen), vorher mit Probelauf.
- Im Cron still, solange nichts zu tun ist – Mails kommen nur, wenn etwas passiert ist.

## Ablauf Test- und Produktivsystem

```mermaid
flowchart LR
    GH[(GitHub-Releases<br/>glpi-project/glpi)]
    subgraph Test["Testsystem, 04:17 Uhr"]
        S[glpictl upgrade --cron<br/>--publish status.txt]
    end
    subgraph Prod["Produktivsystem, 06:47 Uhr"]
        P[glpictl upgrade --cron<br/>--follow https://test/status.txt]
    end
    GH -->|neuestes Patch-Release| S
    S -->|"version=12.0.3<br/>status=ok"| ST[(status.txt per HTTP)]
    ST --> P
    GH -->|genau diese Version| P
```

Geht etwas **vor** dem Schema-Update schief, schaltet glpictl selbst zurück.
**Nach** dem Schema-Update bleibt der Wartungsmodus an, und glpictl nennt den
Weg vorwärts oder zurück.

## Voraussetzungen

Linux mit Bash 4.4+, `php` (CLI), MariaDB/MySQL-Client, `wget`, `curl`, `jq`,
`rsync`, `tar`, `sha256sum`, `sudo`, `systemctl`. GLPI aus dem offiziellen
Tarball (getestet mit GLPI 12). Läuft als root.

## Installation und erste Schritte

```sh
wget https://github.com/sbeneke/glpictl/releases/latest/download/glpictl
wget https://github.com/sbeneke/glpictl/releases/latest/download/SHA256SUMS
sha256sum --check --ignore-missing SHA256SUMS
install -m 0755 -o root -g root glpictl /usr/local/sbin/glpictl

install -d -m 0755 /etc/glpictl
wget -O /etc/glpictl/glpictl.conf \
  https://github.com/sbeneke/glpictl/releases/latest/download/glpictl.conf.example
chmod 0600 /etc/glpictl/glpictl.conf
```

1. Liegt GLPI nicht unter `/opt/glpi`, zuerst `GLPI_LINK` in
   `/etc/glpictl/glpictl.conf` setzen (z. B. `GLPI_LINK=/var/www/glpi`).
2. `glpictl migrate --dry-run` – zeigt, was umgestellt würde.
3. `glpictl migrate` – stellt um (am besten vorher einen Snapshot anlegen).
   Danach die ausgegebenen Hinweise prüfen (Symlinks im Webserver, Document Root,
   `open_basedir`, Cron-Pfad).
4. `glpictl check`, dann einmal `glpictl upgrade` von Hand.
5. Automatisieren mit Cron oder systemd-Timer, siehe [examples](examples/).

## Befehle

| Befehl | |
|---|---|
| `glpictl upgrade` | auf das neueste Release der installierten Hauptversion aktualisieren |
| `glpictl check` | nur Versionen vergleichen (wie `upgrade --check`) |
| `glpictl rollback` | auf das vorherige Release zurückschalten (nur Dateien) |
| `glpictl migrate` | Installation auf das erwartete Layout umstellen |

Exit-Codes: `0` ok/aktuell, `1` Fehler, `2` falscher Aufruf,
`3` neue Hauptversion verfügbar (einmal je Version gemeldet).

## Konfiguration

`/etc/glpictl/glpictl.conf` mit Zeilen `SCHLÜSSEL=Wert`. Die Datei wird
gelesen, nicht ausgeführt, muss root gehören und darf für andere nicht
beschreibbar sein. Alle Einstellungen mit Standardwerten stehen in
[examples/glpictl.conf.example](examples/glpictl.conf.example). Einzelne Werte
lassen sich pro Lauf mit `GLPICTL_<SCHLÜSSEL>` überschreiben.

## Wenn etwas schiefgeht

```sh
# Zugangsdaten: siehe /etc/glpi/config_db.php
gunzip -c /var/backups/glpi/glpi-db-<alte Version>-<Zeitstempel>.sql.gz | mysql -u <user> -p <datenbank>
glpictl rollback
```

Das Testsystem meldet `failed`, bis ein späterer Lauf klappt – das
Produktivsystem bleibt so lange stehen.

## Sprache

Die Meldungen sind englisch. Übersetzungen lassen sich als `lang/<code>.sh`
ergänzen, ohne die Logik anzufassen, siehe [lang/README.md](lang/README.md).
Eine deutsche Übersetzung ist geplant.

## Wie das entstanden ist

glpictl ist mit erheblicher Unterstützung von **Claude** entstanden, einem
KI-Modell von Anthropic: Große Teile von Code, Tests und Dokumentation hat
Claude erzeugt; der Autor hat sie geprüft, getestet und betreibt sie
produktiv. Commits tragen einen entsprechenden `Co-Authored-By`-Vermerk. Die
Anforderungen und das Konzept stammen aus dem Betrieb eines Test- und eines
Produktiv-GLPI mit automatischen Updates; der Autor prüft, testet und
betreibt das Werkzeug.

## Lizenz

[GPL-3.0-or-later](LICENSE). Copyright (C) 2026 Sebastian Beneke.
