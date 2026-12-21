# Office Boss Tycoon (Roblox)

The Roblox rebuild of **The Sweatshop 3D**. You're the boss of a tower: build desks, hire staff, keep them
working (a foam-bat bonk gets slackers back to work), pay wages before they strike, climb 10 floors, then
decorate a two-storey glass penthouse that friends can visit.

* All game logic is Luau in `src/`, synced into Roblox Studio with **Rojo**.
* Architecture, multiplayer and the system-by-system port: **[docs/DESIGN.md](docs/DESIGN.md)**.
* The original repo (`idswebflare/sweatshop-3d`) is never modified. Numbers come from its
  `dev/game_source.html`, and models come from its `dev/blender/` scripts via `tools/blender/export_roblox.py`.

The game runs as-is with placeholder geometry built from code. Imported Blender meshes replace the
placeholders automatically once they're in `ReplicatedStorage > Assets`.

---

## 1. Publishing: GitHub does it for you

Every push to `main` builds the game and publishes it to Roblox (`.github/workflows/publish.yml`). There's
nothing to install on your PC.

One-time setup (all in the browser):
1. **Publish once from Studio** so the game exists (paste the installer, then File > Publish to Roblox).
2. **Find the Place ID:** Creator Dashboard > your game > **Places** > click the place. The number is in the URL.
3. **Create an API key:** Creator Dashboard > **Open Cloud > API Keys** > Create API Key.
   * Access permissions: add your game, then **universe:publish**.
   * Accepted IP addresses: `0.0.0.0/0` (GitHub's servers change IPs).
   * Copy the key; you'll only see it once.
4. In this GitHub repo: **Settings > Secrets and variables > Actions**
   * **Secrets** tab > New secret: `ROBLOX_API_KEY` = the key
   * **Variables** tab > New variable: `ROBLOX_PLACE_ID` = the Place ID
5. Repo > **Actions** tab > "Publish to Roblox" > **Run workflow**. About a minute later, rejoin on your phone.

The workflow replaces the whole place with what's in this repo, so make changes here rather than in Studio.

**Local development (optional):** with Rojo installed, `rojo serve` and the Studio Rojo plugin give live sync.
`rokit install` installs the pinned Rojo version.

## 2. What you do in Studio vs. what the code does

| You, in Studio | The code (this repo) |
|---|---|
| Publish the place, set **Max Players = 8** (Game Settings > Places) | Towers, city ground, hub, leaderboard boards (built at server start) |
| Turn on API Services (for DataStores) | Saves with session locking, offline progress (up to 2 h), leaderboards |
| Import meshes into `ReplicatedStorage > Assets` (section 3) | Swaps imported meshes in for placeholders, scales them to fit, colours them |
| Create the game passes and paste their IDs into `Config.GamePasses` (section 4) | Double income, VIP decor, purchase prompts |
| Pick sounds in the Creator Store, paste IDs into `Config.Sounds` | Plays them |
| Optional: build a nicer city in a `Workspace > City` folder (the code then skips its own ground) | All gameplay, UI, menus, effects |
| Fill in the Maturity & Compliance questionnaire (section 5) | Kid-friendly content: toy bats, stars, juice bar, filtered names |

Everything you tune (prices, timers, bat names, decor) is in **`src/shared/Config.luau`** and
**`src/shared/PenthouseCatalog.luau`**.

## 3. Importing the Blender models

The `.glb` files in the original repo's `assets/` folder **won't import into Roblox**: they're
meshopt-compressed for the web, and the lounge mesh is 30,680 triangles (Roblox's limit is 20,000 per mesh).
`tools/blender/export_roblox.py` re-runs your original build scripts **read-only** (it patches their
Linux paths in memory, skips the lightmap bake, and never writes into your repo) and writes clean files:

* one `.glb` per asset, named like the Blender nodes: `sofa_0` … `car_3`, `Desk`
* each asset split by material, with parts named after the material (`gold`, `chrome`, `spin_diamond`)
* anything over 19,000 triangles cut into pieces automatically

Run it (adjust the Blender path to your version):

```
"C:\Program Files\Blender Foundation\Blender 4.2\blender.exe" -b -P tools\blender\export_roblox.py -- --repo C:\path\to\sweatshop-3d --kind decor --out C:\path\to\roblox_export
"C:\Program Files\Blender Foundation\Blender 4.2\blender.exe" -b -P tools\blender\export_roblox.py -- --repo C:\path\to\sweatshop-3d --kind desk  --out C:\path\to\roblox_export
```

(Tested here: 41 decor assets + the desk, every part well under the limit.)

Then in Studio:
1. In ReplicatedStorage, create a **Folder** named `Assets`.
2. **Import 3D** (File menu, or the Home / Avatar tab), select all the `.glb` files, then import. Keep the default settings.
3. Drag the imported Models into `ReplicatedStorage > Assets`. **Don't rename them.**
4. Press Play: the penthouse and office desks now use your meshes. Colours come from
   `Config.MeshMaterials` (the original game's material colours), so you don't need to set any by hand.

If a mesh looks rotated, rotate the Model in `Assets` once; the game keeps your rotation.

## 4. Monetisation (pay-to-win shop)

Everything is wired up: the 💎 Shop (HUD button, tapping your coins, or B on PC), "💎 Unlock now" on the next
floor in the elevator, and the VIP statue in the penthouse. Items show "Soon" until their ID is set.

Create each one on the Creator Dashboard (your game > **Monetization** > Passes / Developer Products), then put
its ID in `src/shared/Config.luau` (`Config.GamePasses` / `Config.Products`):

| Config key | Type | Name | Suggested Robux |
|---|---|---|---|
| DoubleIncome | Pass | 2x Income | 399 |
| AutoBonker | Pass | Auto Bonker | 299 |
| DoubleBonk | Pass | 2x Bonk Coins | 149 |
| VIP | Pass | VIP Boss (+25% income, no fines, gold tag) | 499 |
| VipDecor | Pass | Golden Statue (penthouse) | 99 |
| SkipFloor | Product | Skip a Floor | 99 |
| Overtime | Product | Overtime Rush (x2 for 10 min) | 49 |
| CoinsSmall | Product | Coin Bag (10 min of income) | 25 |
| CoinsMedium | Product | Coin Briefcase (1 h) | 99 |
| CoinsLarge | Product | Coin Vault (6 h) | 399 |
| CoinsMega | Product | Mega Vault (24 h, at least 2M) | 999 |

Also built in: daily login rewards (7-day streak, opens on join) and +10% income per friend in your server
(up to +30%), with an Invite button in the Visit panel and Settings.

Coin packs scale with your current income, so they stay worth buying at every stage. Products are granted
through `ProcessReceipt` with the PurchaseId remembered in the save, so a retry never pays out twice.

## 5. Publishing checklist and maturity questionnaire

* Game Settings: Max Players 8, Avatar R15, Allow Private Servers (nice for friends).
* Security: API Services on.
* **Maturity & Compliance questionnaire:** answer for the most intense thing a player can see. Here that's
  repeated cartoon "bonks" (toy bat, stars, no blood, no injury, no death) and nothing else.
  Roblox's **Mild** label covers repeated mild violence. Minimal and Mild games stay open to younger
  accounts. Don't add alcohol (the bar is a juice bar on purpose), realistic weapons or blood, or the label goes up.
* Player-typed worker names go through Roblox's text filter (required).

## 6. Project layout

See [docs/DESIGN.md §5](docs/DESIGN.md#5-folder-structure). The short version: `src/shared` (config,
economy, layout), `src/server` (services and builders), `src/client` (office view, workers, bat, UI).

## 7. Known limits of this first build

* Placeholder visuals: everything is primitive parts until you import meshes. Workers are part-built
  chibis (cheap on phones). A skinned version of the original character is a later step.
* Sounds use Roblox's built-in sample sounds; swap in your own in `Config.Sounds`.
* The bat is a local tool, so other players don't see it, which is fine because office floors are private.
* Visiting works within one server. Use **Join** on a friend's profile to get into their server first.
