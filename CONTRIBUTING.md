# Contributing to Last Bus Home

Thanks for wanting to help. Bug fixes, new features, art, sound, balancing and docs are all welcome.

## Run it locally

You need [Roblox Studio](https://create.roblox.com) and the toolchain in `rokit.toml` (Rojo, StyLua, luau-lsp).

```bash
scripts/setup-tools.sh   # downloads the tools
scripts/serve.sh         # live-sync into Roblox Studio with the Rojo plugin
scripts/check.sh         # lint, format check and type check
scripts/build.sh         # build/LastBusHome.rbxlx
```

## Make a change

1. Fork this repository and create a branch (`git checkout -b my-change`).
2. Make your change and test it in the game.
3. Open a pull request that says what you changed and why. Screenshots or a short clip help a lot.

Small, focused pull requests get reviewed fastest. For anything big, open an issue first so we can agree on the approach.

## Good places to start

- New passenger encounters (`src/shared/Encounters.luau`)
- New shift rules (`src/shared/RulesCatalog.luau`)
- New supernatural events (`src/server/Modules/EventManager.luau`)
- Depot decorations and bus liveries
- Sound design

Issues labelled **good first issue** are picked for newcomers.

## Reporting bugs

Open an issue with what happened, what you expected, and how to make it happen again. Mention your browser or device.

By contributing you agree that your contribution is licensed under this project's MIT license.
