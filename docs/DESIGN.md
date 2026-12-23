# Office Boss Tycoon: how the Roblox version works

This is the Roblox rebuild of **The Sweatshop 3D** (github.com/idswebflare/sweatshop-3d). The original repo
is only read, never changed: the numbers and rules were ported from `dev/game_source.html`, and the
models come from `dev/blender/` through `tools/blender/export_roblox.py`.

## 1. The world and multiplayer towers

```
                         [Tower 1]
              [Tower 8]       |        [Tower 2]
                     \        |        /
                      \   road spokes /
      [Tower 7] ------   ( HUB PLAZA )   ------ [Tower 3]
                      /  spawn, 2 global \
                     /   leaderboards     \
              [Tower 6]       |        [Tower 4]
                         [Tower 5]
```

* One server holds up to **8 players** and has 8 tower plots in a ring around a hub. Set the place's
  **Max Players to 8** (Game Settings), because the 9th player is turned away with a friendly kick.
* When you join, you're given the first free tower. Its sign shows your name, and its windows light up
  floor by floor as you unlock floors.
* Each tower is stacked like this (1 storey = 15 studs, 1 metre = 3 studs):

```
  level 11  PENTHOUSE  (2 storeys, glass, mezzanine, spiral stairs, central lift)  <- visitors allowed
  level 10  Executive Suite
   ...      office floors 1-10, private: only the owner's elevator goes here
  level 1   Basement Helpdesk
  level 0   LOBBY (open to the street, elevator on the west wall)
```

* **Visiting:** from the elevator or the Penthouse menu, *Visit* takes you to another player's penthouse
  (allowed for friends by default; the owner can change it to everyone or nobody). Visitors can sit,
  play the piano, rev the car, feed the fish and so on. Office floors stay private.
* When a player leaves, their tower is freed, their penthouse is removed and visitors are sent home.

## 2. Who does what: server vs client

| Server (authoritative) | Client (what you see) |
|---|---|
| Your save, coins, every price and payout | Office interior of the floor you're standing on |
| Simulation tick (0.25 s): slacking, breaks, lunch, crashes, stress, wages, strikes, quits, gifts | Workers (chibi rigs), walking to break spots, poses, status labels |
| Validates every action (range, cost, limits) | Menus, HUD, toasts, floating "+coins", camera kick |
| Bonk results, camera and HR fines | The bat tool and picking which desk you're facing |
| Tower shells, penthouse and decor (everyone sees them) | Day/night (from your own in-game clock) |
| DataStore saves, leaderboards, game passes | Security camera sweep zones and the HR patrol (same deterministic maths as the server) |

Why office interiors are client-only: 8 towers × 10 floors × 12 workers would be thousands of animated
parts if replicated. Only the owner can enter their office floors, so each client builds just the one
floor it is on. HR's patrol and the camera sweeps are pure functions of server time
(`Layout.hrAt`, `Layout.camSpot`), so both sides agree on where they are without sending anything.

### Networking (`src/shared/Net.luau`)

| Remote | Direction | Purpose |
|---|---|---|
| `Action` (function) | client → server | Every button: `Hire`, `PayAll`, `BuyDecor`, `Elevator`, `Visit`... returns ok + message |
| `Bonk` (event) | client → server | Swing hit desk *j*; server checks range, cooldown, state |
| `State` (event) | server → owner | Compact snapshot 4×/s (current floor) and every 2 s (all floors). See `Snapshot.luau` |
| `Notify` (event) | server → client | Toasts, sounds, floating text, fades, menu opens, telescope |
| `FX` (event) | server → nearby | Penthouse effects (piano notes, engine rev, fish food) |
| `Ranks` (function) | client → server | Cached leaderboard lists |

## 3. Systems ported from the original

| Original (`game_source.html`) | Roblox |
|---|---|
| `F`, `R`, `SAL`, `BAT`, `ITEMS`, cost curves `DSK`/`AN` | `Config.luau` + `Economy.luau` (unit-tested against the JS formulas) |
| `sim()`, `payStep()`, `dropStep()`, `checkBk()` | `GameService.luau` (same probabilities and timers) |
| `bonk()`, `busted()` (cameras, HR cone) | `GameService.luau` Bonk handler |
| `deskAct`, `hire`, `fire`, `treat`, `nameW`, `payAll`, `hireHR`... | `Action` handlers in `GameService.luau` |
| `okSpend()` payroll warning | `Store.spend()` on the client |
| `LS` penthouse spots (11 spots, 41 items, `LBON` bonuses) | `PenthouseCatalog.luau`, `PenthouseService.luau` |
| Walk-in elevator | ProximityPrompt → floor menu → fade + teleport |
| `catchUp()` offline progress (max 2 h) | Simulated on join from the save timestamp |
| `S.f10` time to floor 10 | Global `OrderedDataStore` leaderboard |
| localStorage save | DataStore with session lock (`DataService.luau`) |
| Mobile controls, gamepad, VR box | Roblox's built-in touch/gamepad/VR controls; ProximityPrompts work on all of them |

**Changed on purpose (kid-friendly, for the maturity questionnaire):** bats are toys (Foam Bat, Pool Noodle,
Squeaky Hammer, Rubber Chicken, Golden Gavel, Quantum Boinger), hits show stars and "Back to work!", there is
no blood or damage, and the bar is a juice/smoothie bar. Worker names typed by players go through Roblox's
text filter.

**New:** game passes (Double Income ×2, VIP Decor = a gold statue of your own avatar in the penthouse), visiting,
a visitors setting, and leaderboards shown on boards in the hub.

## 4. Save format

One DataStore key per player (`u_<UserId>`) holding `{ S = state, _lock = {job, t} }`. `S` is the same shape
as the original save (`coins, sal, bat, eq, day, tm, hr, fl[10].d[12], ph{u,o,e}, pt, f10`) plus `best`
(peak coins), `set` (settings) and `last` (save time, for offline progress). `Economy.migrate` fills in any
missing fields, so you can add fields later without breaking old saves.

## 5. Folder structure

```
office-boss-tycoon/
├─ default.project.json        Rojo: maps src/ into the place
├─ rokit.toml                  pins the Rojo version
├─ src/
│  ├─ shared/                  -> ReplicatedStorage.Shared
│  │  ├─ Config.luau           all tuning numbers, game pass IDs, sounds, mesh colours
│  │  ├─ Economy.luau          prices, output, wages (pure functions)
│  │  ├─ Layout.luau           tower/floor coordinates, HR patrol, camera sweeps
│  │  ├─ PenthouseCatalog.luau 12 spots / 42 items
│  │  ├─ Snapshot.luau         compact state encoding
│  │  ├─ Build.luau            part helpers + imported-asset swap
│  │  ├─ Format.luau, Net.luau
│  ├─ server/                  -> ServerScriptService.Server
│  │  ├─ Main.server.luau
│  │  ├─ Services/  GameService, DataService, PlotService, PenthouseService,
│  │  │             LeaderboardService, MonetizationService
│  │  └─ Builders/  Tower.luau (shells, city), Penthouse.luau (suite + 42 decor builders)
│  └─ client/                  -> StarterPlayerScripts.Client
│     ├─ Main.client.luau, Store.luau, Bat.luau, Sound.luau
│     ├─ View/  Office.luau (interior), Worker.luau (rigs + poses), Fx.luau
│     └─ UI/    Kit.luau, Hud.luau, Panels.luau
├─ tools/blender/export_roblox.py   original Blender scripts -> Roblox-ready .glb
└─ docs/DESIGN.md
```

## 6. What still needs Studio, and what's next

See the README for the step-by-step. In short, **code** (this repo, synced by Rojo) does all the logic,
UI and placeholder geometry. **Studio** is where you import meshes, place a nicer city, upload sounds,
create the game passes, publish, and fill in the questionnaire.

Next steps, roughly in order:
1. Playtest in Studio with 2 players (Test tab > Clients and Servers) and tune the balance.
2. Import the decor and desk meshes (README section 3).
3. Replace the placeholder sounds with Creator Store audio.
4. Replace the procedural penthouse shell with `build_lounge.py`'s room. This needs the 0.75 scale to go,
   or a re-export at 0.75. Its 30,680-triangle mesh gets split automatically.
5. Workers: a skinned-mesh version of `build_char.py` (Roblox supports skinned meshes), replacing `Worker.luau`'s parts.
6. Cross-server visiting (TeleportService to a friend's server), daily rewards, more floors.

## Office update (pricing, bonks, treats)

- **Pricing is time-based** (`Config.Pricing`). `unit(f)` = coins/s of one starting analyst on floor f.
  Desks cost 80 s of unit and grow ~17.5% each (a little steeper on high floors); hires, floors,
  salaries, bats, machines and tray upgrades are all multiples of it. Tuned with a simulation
  (`sim/`): roughly 50 min of steady play to reach Floor 10, never more than ~2.5 min between purchases.
- **Bonks**: slacker = 50/100/150/200/250/300% of the floor's income per second by bat tier;
  hard worker = 10% (adds stress). Floor 1 minimum 5 x tier / 1. Double Bonk pass x2 on top.
- **Treats**: each floor buys a Vending Machine and a Coffee Machine. Chocolate 25 coins = +10% for 2 min,
  coffee 50 coins = +20% for 3 min, they stack (+32%). Carry them on a tray (3 / 6 / 12) and Give at a desk.
- **Breaks**: lunch shows 🍔 and a burger; short breaks show 💬. ☕ only appears for coffee you gave.
- **Give prompts**: while carrying a treat, "Give 🍫" (F) / "Give ☕" (G) pop up right on each working worker.
- **Office visits (view only)**: the Visit panel has 🏢 Offices and 👑 Penthouse per player, both behind the
  owner's "Who can visit your tower" setting (friends / everyone / nobody). Visitors get a read-only copy of that
  one floor (`snap.visit`), no bat, no prompts except the elevator (`VisitFloor`). Every action already works
  only on the caller's own save, so nothing in the host's office can be changed. Tightening the setting or
  leaving sends visitors home.

## City update (CityService)

- **Fountain boost**: gold ring around the hub fountain. Standing on it donates 1 coin every 3 s per player
  (same price for everyone). At 100 donations: x2 income for the whole server for 2 min (`CityService.boost()`
  multiplies each player's income) plus a coin shower of 10 coins per player, each worth 1 s of the catcher's
  own income (min 10). Then the fountain refills for 10 min. State is mirrored in `ReplicatedStorage.CityState`.
- **Runaway intern**: every 8-12 min one worker in the server (each player has an equal chance) leaves their desk
  (`d.ms`, desk shows "❓ Missing!" and a "brb" screen, earns nothing) and wanders the plaza as an NPC everyone
  can see. First to catch it gets 1 min of their own income (min 500); otherwise it walks back after 3 min.
  Missing workers are always back after a rejoin.
- **Daily missions**: 3 per day per player from `Config.Missions`, seeded by user id + day; rewards are minutes of
  income with a minimum. Progress hooks: slacker bonks, treats given, fountain donations, interns caught,
  hires, desks built, shower coins caught.
