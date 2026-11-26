# Changelog

## 0.3.3
- **EN:** The *Craft* tab now shows the recipe status (which of your recipes were read, how many recipes arrived from friends) and has a button to clear the material tracker. Everything is reachable from the window, no chat commands needed.
- **DE:** Der Reiter *Craft* zeigt jetzt den Rezept-Status (welche deiner Rezepte gelesen wurden, wie viele Rezepte von Freunden angekommen sind) und hat einen Knopf zum Leeren der Materialverfolgung. Alles ist im Fenster erreichbar, Chat-Befehle sind nicht nötig.

## 0.3.2
- **EN:** Fix: a friend with several characters showed the same professions (and recipes) on all of them, because the data was stored per Battle.net friend. Professions, recipes and requests are now stored per character. Old data is dropped once; your friends' addons send it again by themselves.
- **DE:** Behoben: Ein Freund mit mehreren Charakteren zeigte auf allen dieselben Berufe (und Rezepte), weil die Daten je Battle.net-Freund gespeichert wurden. Berufe, Rezepte und Anfragen werden jetzt je Charakter gespeichert. Alte Daten werden einmal verworfen; die Addons deiner Freunde senden sie von selbst neu.

## 0.3.1
- **EN:** Checks the Battle.net Buddies version on load and tells you to update if it is older than 0.14.0 instead of failing with Lua errors. First public beta.
- **DE:** Prüft beim Laden die Version von Battle.net Buddies und meldet, dass du aktualisieren sollst, wenn sie älter als 0.14.0 ist, statt mit Lua-Fehlern abzubrechen. Erste öffentliche Beta.

## 0.3.0
- **EN:** Recipes: read from the trade skill window (with materials), shared with friends in checksummed packets, searchable ("who can make this?"), shown in item tooltips. Crafting orders to all friends who have the addon; only friends who know the recipe see them; offers with fee (free, tip, gold, negotiable) and material split; accept, mail or whisper. Material tracker in its own movable window. New tabs *Recipes* and *Orders*, more switches in *Craft*, `/bnbc tracker`. Requires Battle.net Buddies 0.14.0. Reading recipes is untested on WoW Forever, see `/bnbc probe`.
- **DE:** Rezepte: aus dem Handwerksfenster gelesen (mit Zutaten), mit Prüfsumme an Freunde weitergegeben, durchsuchbar ("wer kann das herstellen?"), im Gegenstands-Tooltip. Crafting-Aufträge an alle Freunde mit dem Addon; nur Freunde, die das Rezept kennen, sehen sie; Angebote mit Entgelt (kostenlos, Trinkgeld, Gold, Verhandlung) und Materialaufteilung; Annehmen, Post oder Flüstern. Materialverfolgung in eigenem verschiebbarem Fenster. Neue Reiter *Rezepte* und *Aufträge*, mehr Schalter in *Craft*, `/bnbc tracker`. Braucht Battle.net Buddies ab 0.14.0. Das Lesen der Rezepte ist für WoW Forever ungeprüft, siehe `/bnbc probe`.

## 0.2.1
- **EN:** Uses the Battle.net Buddies logo in the addon list. Requires Battle.net Buddies 0.13.1.
- **DE:** Nutzt das Logo von Battle.net Buddies in der Addon-Liste. Braucht Battle.net Buddies ab 0.13.1.

## 0.2.0
- **EN:** Renamed from *Postillion Craft* to **Battle.net Buddies Craft** (command `/bnbc`, `/ppc` still works). Requires Battle.net Buddies 0.13.0 or newer. Saved data is carried over.
- **DE:** Umbenannt von *Postillion Craft* in **Battle.net Buddies Craft** (Befehl `/bnbc`, `/ppc` funktioniert weiter). Braucht Battle.net Buddies ab 0.13.0. Gespeicherte Daten werden übernommen.

## 0.1.0
- **EN:** First version. Shares your two main professions (with skill level) automatically with friends who have Postillion Craft too, and shows theirs in Postillion (profession icons and tooltip). Only Battle.net and regular friends, never group, guild or world. On by default, can be switched off. New *Craft* tab in the Postillion window, `/ppc probe` shows which game interfaces are available.
- **DE:** Erste Version. Tauscht deine zwei Hauptberufe (mit Stufe) automatisch mit Freunden, die Postillion Craft auch haben, und zeigt ihre in Postillion an (Berufssymbole und Tooltip). Nur Battle.net- und normale Freunde, nie Gruppe, Gilde oder Welt. Standardmäßig an, abschaltbar. Neuer Reiter *Craft* im Postillion-Fenster, `/ppc probe` zeigt, welche Spiel-Schnittstellen es gibt.
