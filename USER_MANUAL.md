# LUTANGAI v1.0.0 — User Manual

**LUTANGAI — Flip. Run. Survive. Win.**  
A gravity-switching arcade racer built with Flutter and Flame for Android, Windows, and modern Web browsers.

---

## 1. Quick Start

1. Launch **LUTANGAI** (landscape orientation on phones/tablets; resizable window on Windows and Web).
2. On the **Title Screen**, press `Space` or tap anywhere to begin.
3. On your first run, LUTANGAI opens the **12-Lesson Interactive Tutorial** so you can practice flipping gravity, checkpoints, moving platforms, boost pads, slipstream, sprint overdrive, and skill orbs. You can also replay it anytime from **Main Menu -> Tutorial**.
4. Pick your runner and outfit from the right-hand **Profile Card** (`CHANGE RUNNER & OUTFIT`) on the Main Menu.

---

## 2. The Eight Runners

All eight runners share the same competitive hitbox and physics—your choice expresses your style, aura particles, outfits, and signature taunt:

| Runner | Identity | Signature Taunt | Accent Color |
| --- | --- | --- | --- |
| **EMBER** | Fire | *Too hot!* | Red |
| **DASH** | Wind & speed | *Too slow!* | Blue |
| **LEAF** | Nature | *Grow up!* | Green |
| **SPARK** | Electricity | *Shocking!* | Yellow |
| **MIST** | Mist | *Poof!* | Purple |
| **RUSH** | Momentum | *Keep up!* | Orange |
| **PIXIE** | Stars & hearts | *Cute try!* | Pink |
| **WAVE** | Water | *Wipeout!* | Cyan |

---

## 3. Controls (Desktop, Mobile, and Accessibility)

### Keyboard Controls (Windows & Web)
| Action | Default Keys | Notes |
| --- | --- | --- |
| **Flip Gravity** | `Space`, `W`, `S`, `Up Arrow`, `Down Arrow`, `Enter` | Switches gravity instantly between floor and ceiling. Also supports pre-landing input buffering. |
| **Sprint / Overdrive** | `Shift`, `D`, `Right Arrow` | Activates sprint burst when the sprint meter has charge (or Overdrive at 100%). |
| **Skill Orb** | `E`, `F` | Fires your held orb (**Uppercut** or **Quake**) when Arcade Skills are enabled. |
| **Emotes** | `1`, `2`, `3`, `4` | Broadcasts quick runner taunts/reactions during non-practice races. |
| **Pause / Race Menu** | `Esc`, `P` | Offline: freezes physics and opens Pause Menu. Online: opens non-blocking `STILL RACING` menu while match continues. |

Custom keys can be rebound under **Settings -> Controls -> Keys** (click a binding and press any key, or `Esc` to cancel, or `Reset keys` to restore defaults).

### Touch Controls (Android & Touchscreen Tablets/PCs)
- **Flip Gravity:** Tap anywhere on the playfield or tap the large **FLIP** thumb button. Input triggers on **pointer down** (not finger release) for minimal latency.
- **Sprint / Overdrive & Skill:** Dedicated **SPRINT** / **OVERDRIVE** and **SKILL** buttons sit beside **FLIP**.
- **Left-Handed Layout:** Enable **Settings -> Controls -> Left-handed** to mirror **FLIP**, **SPRINT**, and **SKILL** to the left edge.
- **Haptics:** Enable/disable **Vibration** on knock-ups and wipeouts under **Settings -> Controls**.
- **Emotes:** Shown inline along the bottom on tablets/desktops; collapsed under the **EMOTE** chip on compact phone screens.

### Visual & Audio Accessibility
- **Colour Assist (`Settings -> Accessibility`):** Adds `!` warning markers and peeking spike cues alongside color flashes for pop-up hazards.
- **Reduced Motion:** Automatically disables screen shake when your OS requests reduced animations.
- **Adaptive Quality (`Settings -> Graphics`):** `High`, `Medium`, or `Low`. On `High`/`Medium`, if sustained frame drops occur, graphics automatically step down to preserve smooth physics.
- **Audio (`Settings -> Sound`):** Toggle sound on/off or adjust **Music** and **Effects** sliders independently.

---

## 4. Offline Game Modes (100% Available Without Internet)

Every solo mode runs completely offline using deterministic seeded generation and local persistence (`shared_preferences`):

1. **Solo Race (`Race -> Solo Race`):**
   - **Maps (5 curated stages):** `01 FIRST RUN` (Easy), `02 THE CROSSING` (Normal), `03 SPLIT PASSAGE` (Normal), `04 BROKEN GROUNDS` (Hard), `05 FINAL STRETCH` (Expert).
   - **Rules:**
     - **Classic:** Standard race to the checkered gate; respawns at checkpoints on wipeout.
     - **Knockout:** Periodic countdown eliminates the runner in last place (`CUT Xs` badge).
     - **Chase:** Rising hazard wall pushes from behind (`WALL Xm` badge)—don't get caught.
   - **Race Style:**
     - **Arcade:** Includes Sprint meter, boost pads, slipstream drafting behind rivals, perfect-flip boosts, and optional Skill Orbs (**Uppercut** & **Quake**).
     - **Classic Gravity:** Pure gravity-flipping skill—no sprint, boost pads, slipstream, or skill orbs; all runners share identical speed.
   - **Track Level & Length:** Choose `Easy`, `Normal`, `Hard`, or `Insane` tracks and `Short`, `Standard`, or `Long` race lengths.
   - **Rivals:** Race against **1 to 7 AI runners** across `Easy`, `Normal`, `Hard`, or `Expert` AI skill.
2. **Practice (`Race -> Practice`):**
   - Solo track mastery with no rivals.
   - Configure **Practice speed** (`60%`, `80%`, `Full`), **Spikes** (`Deadly` or `Harmless`), and **Checkpoints** (`On` or `Off`).
3. **Endless Run (`Race -> Endless`):**
   - Played on `06 ENDLESS RUN` with **3 lives**, rising speed, no finish line, and elimination survival against AI rivals.
4. **Tournament (`Race -> Tournament`):**
   - **4-Race Cup** across four tracks with shuffleable running order and cumulative Cup standings points.
5. **Daily Run (`Main Menu -> DAILY RUN`):**
   - One shared deterministic challenge per UTC calendar day, tracking completion status and daily streak locally.
6. **Personal Ghost Racing (`Solo Setup -> Personal ghost`):**
   - Automatically records your fastest Solo completion trajectory per `(map, length, track)` combination locally so you can race your own Ghost (`GHOST +/-Xm` badge).
7. **Tutorial (`Main Menu -> Tutorial`):**
   - 12 progressive lessons teaching gravity flipping, spikes, checkpoints, floating bridges, moving platforms, boost pads, slipstream, sprint overdrive, skill orbs, knockout, and chase walls.
8. **Records (`Main Menu -> Records`):**
   - Inspect best solo times, Endless distances, Cup finishes, and personal stats stored offline.

---

## 5. Multiplayer Guide (LAN, Wi-Fi, Hotspot & Online)

LUTANGAI supports **2 to 8 human + AI racers** in synchronized Protocol v3 multiplayer races. **Offline LAN requires zero internet connection or online account.**

### Mode A: Wi-Fi LAN Multiplayer (Same Router / Access Point)
**Requirements:** All phones/PCs connected to the same Wi-Fi network (and router AP/Client Isolation turned off).

**On the Host device (Android or Windows):**
1. Open **Main Menu -> Online / LAN**.
2. Keep the top switch on **LAN · Wi-Fi / Hotspot IP**.
3. Tap **Host Game**, configure Map/Mode/Track/AI Bots (0–6 AI), and tap **Open LAN Room (Port 8080)** *(falls back automatically to `8081–8083` or `9000` if `8080` is busy)*.
4. Share the **5-character Room Code** (e.g. `K7QF2`) and the **Join IP:Port** displayed at the top of the lobby (e.g. `192.168.1.42:8080`).

**On each Joining device (Android, Windows, or Browser via external relay):**
1. Open **Main Menu -> Online / LAN -> Join Game**.
2. Either:
   - **Auto-Discovery:** Wait 1–2 seconds for **NEARBY LAN ROOMS** (UDP port `41234`), tap **Select** on the room; **or**
   - **Manual IP Address Joining (Always Works):** Enter the Host's **Manual Host IP Address** (e.g. `192.168.1.42`), **Port** (`8080` or `9000` for standalone Node relay), and the **5-character Room Code**, then tap **Join LAN Room**.
3. Ready up! Once all human players are ready (minimum 2 humans), the Host taps **Start Race** and every device counts down in sync.

### Mode B: Mobile Hotspot Multiplayer (No Router Needed)
Play anywhere by having one device act as the Wi-Fi Hotspot:
1. Turn on **Mobile Hotspot** on the host phone (or Windows Mobile Hotspot on a laptop).
   - Tip: Mobile data does **not** need to be turned on—only local hotspot Wi-Fi is needed.
2. Connect all joining phones/laptops to that hotspot's Wi-Fi SSID.
3. On the Host device, open **Online / LAN -> Host Game**. Look at **REACHABLE LOCAL NETWORK ADDRESSES** (hotspot gateways are commonly `192.168.43.1`, `192.168.137.1`, or `172.20.10.1`). Tap the refresh icon if you turned on the hotspot after opening the screen.
4. On joining devices, open **Online / LAN -> Join Game**.
   - Many mobile hotspots drop UDP broadcast discovery packets—if no nearby room appears automatically, simply type the **Host IP Address**, **Port (`8080`)**, and **Room Code** manually and tap **Join LAN Room**.
5. *If the hotspot phone acts only as a router and a **separate** Android/Windows device joins as the game host*, read the **game host's** IP listed under `REACHABLE LOCAL NETWORK ADDRESSES` (`192.168.43.x`) rather than the hotspot gateway IP.

### Mode C: Online Multiplayer (`Online · WSS`)
Play across different networks or from Web browsers using a deployed **LUTANGAI Node.js `/ws` server** over encrypted HTTPS/WSS:
1. Open **Main Menu -> Online / LAN** and select **Online · WSS**.
2. Tap **Server settings** (top-right or **Configure**):
   - If you opened LUTANGAI on an `https://` Web host that includes `/ws`, the server defaults to that origin automatically.
   - Otherwise, enter your online server hostname (e.g. `play.example.com`) and leave **Require HTTPS / WSS (TLS)** enabled.
   - Tap **Check Server** to verify `/health` connectivity, then tap **Save**.
3. **Host Game -> Open Online Room** generates a 5-character room code (and on Web builds adds a **Copy invite link** button creating `?room=CODE&net=online&server=...`).
4. **Join Game** accepts the 5-character room code or opens directly from a shared Web invite URL.

### Mid-Race Reconnection Support
- Online and LAN `/ws` sessions assign each guest a reconnect token. If your Wi-Fi hiccups mid-race, the server holds your slot for **25 seconds** while showing `RECONNECTING…` on the HUD and automatically syncs you back into the live match once connectivity returns.
- Online races never pause the world for other players—opening Pause shows `STILL RACING` so you can return immediately or retire cleanly.
