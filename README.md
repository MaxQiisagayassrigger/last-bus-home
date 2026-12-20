# Last Bus Home

A 1–6 player co-op Roblox game: drive the final bus of the night through a city that stops
behaving after midnight. One player drives; the others check tickets, watch the passengers, call
the forks and keep the bus running. Every shift opens with three rules. Breaking one never ends
the run — it changes the journey.

This is the **"sensible first version"** from the pitch: one bus, one ~10-minute procedurally mixed
route, four cooperative jobs (with NPC coworkers filling empty seats), fifteen passenger
encounters, six supernatural events, one depot room to decorate, and the rotating rule set.

## Run it in Roblox Studio

```bash
scripts/setup-tools.sh     # one time: downloads Rojo, luau-lsp and StyLua into tools/bin
scripts/build.sh --open    # builds build/LastBusHome.rbxlx and opens it in Studio
```

Press **Play** (or *Test → Start* with 2+ players to try co-op). Optional: enable
*Game Settings → Security → Enable Studio Access to API Services* so reputation, souvenirs and
the depot layout persist between sessions. Without it the game still runs; progress just resets.

For live editing, install the Rojo plugin once (`tools/bin/rojo plugin install`), run
`scripts/serve.sh`, and connect from the Rojo toolbar button in Studio.

## How a shift plays

1. **Prepare** (in the depot): read the three rules on the wall / HUD, pick a job at the roster
   board, grab one item from the locker, repaint the bus, decorate the six slots. The driver sits
   down and starts the shift from the dashboard (**F**) or the HUD button.
2. **Drive**: the city streams past the anchored bus. W/S throttle and brake, A/D pick a side at
   forks. Stop at shelters to let people approach the door.
3. **Investigate**: whoever is at the door can check the **ticket**, **luggage** and **ask**
   questions. Once someone is seated you can also check the **mirror**.
4. **Decide**: the conductor (or anyone, if the conductor is an NPC) admits, refuses or evicts.
   Leave the door open too long and they board on their own.
5. **Reach sunrise**: fares, reputation and souvenirs. Sunrise is at 6:00; the shift clock runs
   12 real minutes.
6. **Expand**: reputation unlocks depot pieces and liveries; souvenirs go on the shelf.

### Jobs

| Role       | Does                                                                    |
| ---------- | ----------------------------------------------------------------------- |
| Driver     | Throttle, brake, steering at forks, door / lights / headlights switches |
| Conductor  | Inspects passengers (walk up, **E**), makes the boarding and eviction calls |
| Navigator  | Reads the route strip, calls forks, listens to dispatch for closures     |
| Mechanic   | Repairs the fuse box and the engine (hold **E**); toolkit halves the time |

Empty roles are covered by NPC coworkers (Dee, Marisol, Wrench). They comment, they repair
slowly, they never make the boarding decision for you.

### The rules pool

Night 1 is always the canonical trio. Later nights draw three from eight:

- Never stop for passengers wearing red.
- Keep the lights off inside tunnels.
- If the radio says your name, don't answer.
- Never drive with the door open.
- Never let the bus go dark outside a tunnel.
- Do not stop anywhere except marked stops.
- Never take a shortcut with more than three passengers aboard.
- Anyone without a valid ticket must be off before the next stop.

Breaking a rule adds **static** (dread) and fires a consequence: lights flicker, the tunnel gets
longer, a passenger vanishes, an extra passenger appears, an unmapped shelter shows up, Route 0
opens. At 40 static the road repeats; at 70 you find Route 0; at 100 the bus is taken to a depot
that isn't yours.

### Events

Radio calls (dispatch… or something saying your name), blackouts, engine stalls, the extra
passenger nobody admitted, Route 0, and the wrong turn that bends back onto the route on its own.

## Project layout

```
default.project.json     Rojo tree (ReplicatedStorage.Shared / ServerScriptService.Server / StarterPlayerScripts.Client)
src/shared/              Data + pure logic used by both sides
  Config                 tunables (segment length, speeds, timings, economy)
  RulesCatalog           the rule pool and the nightly pick
  Encounters             the 15 passengers (+ the phantom) with every inspectable detail
  Events                 event catalogue and souvenir list
  RouteGen               seeded route construction, forks, Route 0, echoes
  WorldBuilder           builds a route segment out of parts (client-rendered): buildings with inset
                         windows, storefronts, fire escapes and rooftops; kerbs, crossings, trees,
                         parked cars, hydrants, bins; tunnels, Route 0, the depot
  RigBuilder             NPC figures: R15 humanoid rigs cloned from a shared template, recoloured and
                         dressed with part-built props (hoods, scarves, hats, luggage), animated with
                         the standard idle/sit/walk animations; blocky fallback if the template fails
  Decorations / Liveries / Equipment
src/server/Modules/
  Shift                  phase machine + route ownership + shift clock
  Drive                  speed/distance authority, fork choices
  PassengerManager       waiting, boarding, inspection, eviction, phantoms
  RuleEngine             continuous and event rules -> dread + consequences
  EventManager           dread, the six events, route bending
  Crew                   roles, NPC coworkers, switches, repairs, driver seat
  Progression            saves, run tally, end-of-run summary
  Depot                  decoration slots, paint
  BusBuilder             the bus
  Net                    remotes + replicated state
src/client/Modules/
  WorldRenderer          streams the city past the bus, animates waiting passengers
  HUD / Panels / UI      overlay, role cards, decision + inspection + fork + summary panels
  Input / FX             driver input, sounds, shake, fog
```

### Design note: the bus never moves

The bus is anchored at the origin and the world slides past it on the client. That keeps four
people walking around inside a "moving" vehicle perfectly stable (Roblox physics is unkind to
characters on moving platforms), lets the server reason about the route as a single scalar
distance, and makes "the road repeats", "the tunnel is longer than it was" and "Route 0" simple
list edits. Scenery is moved with `Workspace:BulkMoveTo` (one call per segment per frame); NPC
rigs are pivoted separately so their animations keep playing.

The bus is 56 × 14 studs (`Config.BUS_*`); every part of it is derived from those numbers.

## Development

```bash
scripts/check.sh   # rojo sourcemap + stylua --check + luau-lsp analyze with Roblox types
scripts/build.sh   # build/LastBusHome.rbxlx
```

Not built yet (deliberately): trading, open-world driving, extra buses/districts, monetization.
The cosmetics-only shape (liveries, depot pieces, souvenirs) is in place for when that comes.

## Contributing

Contributions are welcome: encounters, rules, events, depot decorations, bug fixes. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Released under the [MIT License](LICENSE).
