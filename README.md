# Medieval Sim

A medieval world simulator built in Godot 4. Kingdoms rise, trade, ally, betray, rebel and fall on a procedurally generated continent while you watch (and, in a later step, rule one of them).

## Running it

1. Install [Godot 4.5](https://godotengine.org/download) (the standard build, not .NET).
2. Clone this repo, open Godot, click **Import**, and pick `project.godot`.
3. Press **F5** (or the play button) to run.

## Controls

- **Space**: pause or resume. **1-4**: simulation speed.
- **Click a province** to inspect the realm that holds it. Click realm names in the side panel to jump to them.
- **New world**: type a seed (or leave blank for a random one) and press the button.
- Chronicle filters: show individual battles, or only events involving the selected realm.

## What is simulated (step 1)

- **Map**: about 140 provinces with plains, forests, hills, mountains, deserts and seas. Provinces have population, development, forts and resources.
- **Realms**: 8 major powers plus smaller counties and duchies. Titles change with size (County, Duchy, Kingdom, Empire).
- **Rulers**: named monarchs with dynasties, regnal numbers and traits (ambition, honour, martial skill, diplomacy). They age, die, leave child heirs under regency, fall in battle or let their dynasty die out.
- **Economy**: taxes, trade routes, army upkeep, manpower, building development and forts.
- **Diplomacy**: opinions, alliances (some sealed by royal marriage), trade pacts, allies honouring or abandoning calls to arms, and outright betrayal by treacherous rulers.
- **War**: wars of conquest and reclamation, battles shaped by terrain, forts and commanders, provinces captured, capitals falling, peace treaties with tribute and truces.
- **Upheaval**: unrest from foreign rule, instability, war weariness and overextension. Uprisings, peasant leagues, conquered peoples restoring their old realms, palace coups and civil wars that split realms in two.

## Playing as a ruler (step 2)

When a world is created you can pick a realm to rule, or just watch. Click a realm, then press **Rule this realm**.

- **Your court** (select your own realm): set taxes (low, normal, high), choose whether your armies attack or hold the line, levy or disband troops, and develop or fortify the province you clicked.
- **Diplomacy** (select another realm): send gifts, arrange royal marriages, propose or break alliances, open trade routes and declare war. Their opinion of you decides what they accept.
- **Wars**: demand terms once you are winning, offer a truce, concede, or leave a war you joined as an ally.
- **Decisions** pause the game: allies calling you to war, alliance and trade offers, enemies suing for peace, and court events such as plagues, restless nobles, mercenaries and loans.
- If your realm falls, you can keep watching or pick a new realm.

## Code layout

- `scripts/world.gd`: map generation and the monthly simulation.
- `scripts/map_view.gd`: map rendering and province picking.
- `scripts/main.gd`: UI and simulation clock.
- `scripts/region.gd`, `kingdom.gd`, `ruler.gd`, `war.gd`, `names.gd`: data and name generation.

## Roadmap

1. Core world simulation (done)
2. Play as a ruler (done)
3. Battles and upheaval in more depth (moving armies, sieges)
4. Polish: history chronicle, save/load, art, balancing
