# Development

Needs macOS 14 or later and Xcode or the Command Line Tools.

```bash
swift test                  # tests
scripts/build.sh            # dist/WinkClaude.app and dist/WinkClaude.dmg
python3 scripts/music.py    # the intro's sound (needs numpy)
WINK_PICTURES=/some/folder WINK_FILM=1 swift test --filter Pictures   # draws the intro and panel
```

## Making a release

`$KEYS` is a private folder with `update-key.txt`, `mac-signing.p12` and `mac-signing-password.txt`. Losing the first means installed apps can no longer update themselves.

1. Raise the version and build number in `scripts/build.sh`.
2. `WINK_KEYS="$KEYS" scripts/build.sh`
3. `swift scripts/update-manifest.swift "$KEYS/update-key.txt" v1.1.0 dist/WinkClaude.dmg 1.1.0 2 dist/update.json`
4. Upload both `WinkClaude.dmg` and `update.json`. Every release needs both.

## How it works

- `WinkHook` is a tiny helper that Claude Code runs on its hook events. It sends a short message to the app over a local socket: the event, session, folder, tool name and file name. If the app isn't running, it exits at once.
- `WinkCore` holds the session states, the light patterns, and the editor for Claude Code's settings, which keeps the order and exact text of everything already there.
- `WinkClaude` is the app. It also reads `~/.claude/sessions`, which adds titles, finds sessions that were already open, and notices when a question has been answered. That folder isn't documented, so the app works without it.
- The light is on or off, so in-between levels are flashes about 18 ms apart.

Set `WINK_HOME` and `CLAUDE_CONFIG_DIR` to temporary folders to try things without touching your own setup.
