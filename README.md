# Battle.net Buddies Craft

**Deutsch** · [English](#english)

*Früher "Postillion Craft". Der alte Befehl `/ppc` funktioniert weiter.*

Erweiterung für [Battle.net Buddies](https://github.com/nevrion/BattleNetBuddies) (WoW Forever, Interface 16001): Berufe und Rezepte werden **automatisch** mit Freunden ausgetauscht, die dieses Addon auch haben. Dazu gibt es eine Rezeptsuche ("wer kann das herstellen?"), **Crafting-Aufträge an alle Freunde** und eine **Materialverfolgung**. Befehl im Spiel: `/bnbc`

**Status:** Beta. Bisher nur in einer Simulation mit zwei Spielern geprüft. **Das Lesen der Rezepte aus dem Handwerksfenster ist für WoW Forever noch ungeprüft** (zwei Lesewege eingebaut, `/bnbc probe` zeigt, was ankommt). Voraussetzung: Battle.net Buddies ab Version 0.14.0.

## Was es kann

- **Berufe automatisch:** Deine zwei Hauptberufe samt Stufe gehen an Freunde, die online sind und das Addon haben. Ihre erscheinen in Battle.net Buddies als Symbole und im Tooltip.
- **Rezepte:** Öffne jeden deiner Berufe einmal im Handwerksfenster, dann liest das Addon deine Rezepte (mit Zutaten) und gibt sie als kurze Pakete an Freunde weiter, nur bei Änderungen, mit Prüfsumme.
- **Rezeptsuche:** Reiter *Rezepte*: Gegenstand eintippen, es erscheinen alle Freunde (und du), die ihn herstellen können, mit Berufsstufe. Im Tooltip eines Gegenstands steht "Herstellbar von: ...".
- **Aufträge:** Reiter *Aufträge*: Gegenstand (Link per Shift-Klick oder Name), Menge, wer das Material stellt, optional Trinkgeld und Notiz, dann "An alle Freunde senden". **Nur Freunde, die das Rezept kennen, sehen die Anfrage** und können antworten: kostenlos, Trinkgeld, Gold oder Verhandlung, und je Zutat "ich stelle" oder "du bringst". Du siehst alle Angebote, wählst **Annehmen**, und gehst per Flüstern, Post (Empfängerfeld wird vorbefüllt) oder Handel weiter. Geld und Material bewegt das Addon nie selbst.
- **Materialverfolgung:** Eigenes, verschiebbares Fenster "Material" mit "Name gefunden/benötigt" (Taschen und Bank), grün und abgehakt, wenn genug da ist. Verfolgt wird, was du bei einem Angebot selbst mitbringen musst, oder die Zutaten eines eigenen Rezepts (Rechtsklick in der Rezeptsuche).

## Datenschutz und Schutz vor Missbrauch

- **Nur Freunde:** Gesendet und angenommen wird ausschließlich mit **Battle.net-Freunden und Freunden der normalen Freundesliste**, nie mit Gruppe, Schlachtzug, Gilde, Welt oder Fremden. Nachrichten von allen anderen werden verworfen.
- **Standardmäßig an, jederzeit abschaltbar** (Reiter *Craft*): Berufe senden, Berufe empfangen, Rezepte teilen/empfangen, Anfragen empfangen, *Nicht stören*, Materialverfolgung.
- Anfragen: höchstens eine alle 2 Minuten pro Absender, höchstens 10 offene, sie verfallen nach 30 Minuten.
- Übertragen werden nur Berufe, Stufen, Rezepte (als Nummern) und Anfragen. Alle Daten bleiben lokal.

## Installation

Battle.net Buddies und Battle.net Buddies Craft in `Interface/AddOns/` legen (WoWUp: Spielversion Forever, "Von URL installieren"). Beide Addons nötig.

## Befehle

| Befehl | Wirkung |
|---|---|
| `/bnbc` | Reiter Craft öffnen |
| `/bnbc rezepte` · `/bnbc auftraege` | Reiter öffnen |
| `/bnbc teilen` | Senden ein- oder ausschalten |
| `/bnbc senden` | jetzt an online befindliche Freunde senden |
| `/bnbc tracker [leeren]` | Materialverfolgung ein-/ausblenden oder leeren |
| `/bnbc probe` | zeigt, welche Spiel-Schnittstellen verfügbar sind (bei geöffnetem Handwerksfenster auch, ob die Rezepte lesbar sind) |

## Fehler melden

`/console scriptErrors 1` eingeben und den Text eines Lua-Fehlers zusammen mit der Ausgabe von `/bnbc probe` (einmal mit geöffnetem Handwerksfenster) als [Issue](../../issues) melden. Freundesnamen bitte unkenntlich machen.

## Lizenz

[MIT](LICENSE)

---

# English

*Formerly "Postillion Craft". The old command `/ppc` still works.*

Extension for [Battle.net Buddies](https://github.com/nevrion/BattleNetBuddies) (WoW Forever, Interface 16001): professions and recipes are **automatically** exchanged with friends who have this addon too. It adds a recipe search ("who can make this?"), **crafting requests to all friends** and a **material tracker**. In-game command: `/bnbc`

**Status:** Beta. Only checked in a simulation with two players so far. **Reading recipes from the trade skill window is still untested on WoW Forever** (two read paths built in, `/bnbc probe` shows what comes through). Requires Battle.net Buddies 0.14.0 or newer.

## What it does

- **Professions, automatically:** your two main professions with skill level go to friends who are online and have the addon. Theirs show up in Battle.net Buddies as icons and in the tooltip.
- **Recipes:** open each of your professions once in the trade skill window; the addon reads your recipes (with materials) and passes them to friends in short packets, only on changes, with a checksum.
- **Recipe search:** *Recipes* tab: type an item, all friends (and you) who can make it appear with their skill level. An item tooltip shows "Craftable by: ...".
- **Orders:** *Orders* tab: item (shift-click a link or type a name), quantity, who provides the materials, optional tip and note, then "Send to all friends". **Only friends who know the recipe see the request** and can answer: free, tip, gold or negotiable, and per material "I provide" or "you bring". You see all offers, pick **Accept**, and continue by whisper, mail (recipient field is pre-filled) or trade. The addon never moves money or materials itself.
- **Material tracker:** its own movable "Materials" window with "name have/need" (bags and bank), green and ticked when you have enough. It tracks what you have to bring for an offer, or the materials of one of your own recipes (right-click in the recipe search).

## Privacy and abuse protection

- **Friends only:** data is sent to and accepted from **Battle.net friends and friends of the regular friends list** only, never group, raid, guild, world or strangers. Messages from anyone else are discarded.
- **On by default, switchable any time** (*Craft* tab): send professions, receive professions, share/receive recipes, receive requests, *Do not disturb*, material tracker.
- Requests: at most one every 2 minutes per sender, at most 10 open, they expire after 30 minutes.
- Only professions, skill levels, recipes (as numbers) and requests are transferred. All data stays local.

## Installation

Put Battle.net Buddies and Battle.net Buddies Craft into `Interface/AddOns/` (WoWUp: choose the Forever game version, "Install from URL"). Both addons are required.

## Commands

| Command | Effect |
|---|---|
| `/bnbc` | open the Craft tab |
| `/bnbc recipes` · `/bnbc orders` | open the tab |
| `/bnbc share` | toggle sending |
| `/bnbc send` | send now to friends who are online |
| `/bnbc tracker [clear]` | show/hide or clear the material tracker |
| `/bnbc probe` | shows which game interfaces are available (with the trade skill window open it also shows whether recipes are readable) |

## Reporting bugs

Enter `/console scriptErrors 1` and report the text of a Lua error together with the output of `/bnbc probe` (once with the trade skill window open) as an [issue](../../issues). Please blur your friends' names.

## License

[MIT](LICENSE)
