# Battle.net Buddies Craft

**Deutsch** · [English](#english)

*Früher "Postillion Craft". Der alte Befehl `/ppc` funktioniert weiter.*

Erweiterung für [Battle.net Buddies](https://github.com/nevrion/BattleNetBuddies) (WoW Forever, Interface 16001): Deine Berufe werden **automatisch** mit Freunden ausgetauscht, die dieses Addon auch haben. Battle.net Buddies zeigt sie dann als Symbole in der Freundesliste und im Tooltip, mit Berufsstufe. Befehl im Spiel: `/bnbc`

**Status:** Beta, bisher nur offline (Simulation) geprüft. Voraussetzung: Battle.net Buddies ab Version 0.13.0.

## Was es tut

- Liest deine zwei Hauptberufe samt Stufe und schickt sie an Freunde, die gerade online sind und Battle.net Buddies Craft haben (Flüstern per Addon-Nachricht, unsichtbar im Chat).
- Empfängt ihre Berufe und zeigt sie in Battle.net Buddies an: Symbole in der Zeile, Berufe mit Stufe und "Stand vor ..." im Tooltip. Von Hand eingetragene Berufe in Battle.net Buddies bleiben als Rückfall.
- Ist ein Freund offline, bleibt sein zuletzt empfangener Stand gespeichert.

## Datenschutz

- **Nur Freunde:** Gesendet und angenommen wird ausschließlich mit **Battle.net-Freunden und Freunden der normalen Freundesliste**. Niemals an Gruppe, Schlachtzug, Gilde, Welt oder fremde Spieler. Nachrichten von Namen, die Battle.net Buddies nicht als Freund kennt, werden verworfen.
- **Standardmäßig an, jederzeit abschaltbar:** Im Reiter **Craft** (Battle.net Buddies-Fenster) oder mit `/bnbc teilen`. Senden und Empfangen lassen sich getrennt ausschalten.
- Es werden nur Berufe und Stufe übertragen, sonst nichts. Alle Daten bleiben lokal in deiner SavedVariables-Datei.

## Installation

Battle.net Buddies und Battle.net Buddies Craft in `Interface/AddOns/` legen (WoWUp: Spielversion Forever, "Von URL installieren", Repo-Adresse einfügen). Beide Addons nötig, Craft hängt von Battle.net Buddies ab.

## Befehle

| Befehl | Wirkung |
|---|---|
| `/bnbc` | Reiter Craft öffnen |
| `/bnbc teilen` | Senden ein- oder ausschalten |
| `/bnbc senden` | jetzt an online befindliche Freunde senden |
| `/bnbc liste` | empfangene Berufe im Chat |
| `/bnbc probe` | zeigt, welche Spiel-Schnittstellen verfügbar sind (bitte bei Problemen angeben) |

## Fehler melden

Vor dem Test `/console scriptErrors 1` eingeben und den Text eines Lua-Fehlers zusammen mit der Ausgabe von `/bnbc probe` als [Issue](../../issues) melden (Freundesnamen bitte unkenntlich machen).

## Lizenz

[MIT](LICENSE)

---

# English

*Formerly "Postillion Craft". The old command `/ppc` still works.*

Extension for [Battle.net Buddies](https://github.com/nevrion/BattleNetBuddies) (WoW Forever, Interface 16001): your professions are **automatically** exchanged with friends who have this addon too. Battle.net Buddies then shows them as icons in the friends list and in the tooltip, with skill level. In-game command: `/bnbc`

**Status:** Beta, checked offline (simulation) only so far. Requires Battle.net Buddies 0.13.0 or newer.

## What it does

- Reads your two main professions with skill level and sends them to friends who are online and have Battle.net Buddies Craft (addon whisper, invisible in chat).
- Receives their professions and shows them in Battle.net Buddies: icons in the row, professions with skill level and "as of ..." in the tooltip. Professions entered by hand in Battle.net Buddies stay as a fallback.
- If a friend is offline, their last received state stays stored.

## Privacy

- **Friends only:** data is sent to and accepted from **Battle.net friends and friends of the regular friends list** only. Never to group, raid, guild, world or strangers. Messages from names Battle.net Buddies does not know as friends are discarded.
- **On by default, can be switched off any time:** in the **Craft** tab (Battle.net Buddies window) or with `/bnbc share`. Sending and receiving can be switched off separately.
- Only professions and skill levels are transferred, nothing else. All data stays local in your SavedVariables file.

## Installation

Put Battle.net Buddies and Battle.net Buddies Craft into `Interface/AddOns/` (WoWUp: choose the Forever game version, "Install from URL", paste the repo address). Both addons are required, Craft depends on Battle.net Buddies.

## Commands

| Command | Effect |
|---|---|
| `/bnbc` | open the Craft tab |
| `/bnbc share` | toggle sending |
| `/bnbc send` | send now to friends who are online |
| `/bnbc list` | received professions in chat |
| `/bnbc probe` | shows which game interfaces are available (please include it with problem reports) |

## Reporting bugs

Enter `/console scriptErrors 1` before testing and report the text of a Lua error together with the output of `/bnbc probe` as an [issue](../../issues) (please blur your friends' names).

## License

[MIT](LICENSE)
