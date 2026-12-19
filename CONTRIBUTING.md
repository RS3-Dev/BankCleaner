# Contributing

Keep Bank Cleaner small, readable and focused on finding bank items to move to
other storage or review for reclaiming. Shared bank integration belongs in Bank Core.

- Open an issue before adding or changing a public API so we can discuss the need
  and how other plugins would use it.
- Keep pull requests focused. Avoid unrelated rewrites, new dependencies and
  abstractions that make a simple change harder to follow.
- Use clear names and short comments that a new junior developer can follow.
  Explain necessary technical terms in plain language; avoid repeating the code.
- AI assistance is welcome, but you must understand and review everything you
  submit. Do not submit code you cannot explain or maintain.
- Do not use AI to generate your PR body. The PR body must be handwritten.
  Pull requests with AI-generated bodies will be closed.
- Run `lua tests/run.lua` with Lua 5.4 from the repository root. Set `BANKCORE_ROOT`
  to a Bank Core checkout with its test host helpers for integration tests. See
  the [test instructions](tests/README.md) for details.
- Try your changes in RuneScape. For input or layout changes, check bank opening
  and closing, reloads, dragging, scrolling and different interface scales.
- Explain what changed, why, how you checked it and any problems still known.
  Update the docs or examples when their behavior changes.

Contributions use the project's [BSD-2-Clause license](LICENSE).

## Updating tabs

Edit the JSON under `tabs/`. Each numbered directory is a sidebar folder.
Its `folder.json` sets the label and icon. Other JSON files in that directory
each define one tab. Folder and file names sort alphabetically, so use numeric
prefixes to control order. Keep tab IDs stable when moving or renaming tabs.

For a simple tab, copy this shape and use names from the game's `id.Obj` table.

```json
{
  "id": "ores",
  "label": "Ores",
  "icon": "TIN_ORE",
  "items": ["TIN_ORE", "COPPER_ORE"]
}
```

For sections, follow [Spirits](tabs/2-utility-storage/05-spirits.json).
List the sections in display order and map each object name to a section ID.
The two quest rules use lists of `id.Quest` names. Storage Chest also accepts
`true` for an item with no quest requirement and depends on Quest Items.
New rule types require a plugin release. The runtime ZIP includes no catalogs.
The plugin stores the last complete JSON download in PersistentDB.

Run `python tools/manifest.py` and `lua5.4 tests/tabs_test.lua` from the root
to preview and validate changes. Check new config names in-game. CI validates
the data structure and cannot verify names against the live game.

The [workflow](.github/workflows/tabs.yml) validates pull requests and commits
`tabs/manifest.json` on main. It needs permission to push to main. Each tab's
version is its Git blob SHA. Folder details and tab order live in the index,
so reordering files alone requires no new blob downloads. Avoid editing the
index by hand. To roll back a tab, revert its JSON and let the workflow run.
