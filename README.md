# WinkClaude

Your Caps Lock light, telling you how Claude Code is doing.

| Light | Meaning |
| --- | --- |
| Breathes softly | Claude is working |
| Winks twice, again and again | Claude needs your answer |
| One long glow | Claude has finished |
| One long, two short | Something went wrong |

Click the key in the menu bar to see every session, what it is doing and for how long. Click a session to jump to it. `⌃⌥L` turns the light on and off from anywhere.

While Caps Lock is on, the light does its usual job. Your typing is never affected.

## Privacy

Everything stays on your Mac, and WinkClaude never goes online. It adds a few lines to Claude Code's settings, after saving a backup, so it hears when a session starts, works, asks or finishes. It never stores your prompts, commands or Claude's answers. **Settings → Disconnect** removes those lines again.

## Needs

macOS 14 or later. The light needs a MacBook's own keyboard; on other Macs the menu bar shows the same signals. Apple doesn't document how to control this light, so a macOS update could break that part.

Not affiliated with Anthropic or Apple. The way the light is reached comes from [pi-caps-blink](https://github.com/bstncartwright/pi-caps-blink) (MIT).

## Build

`scripts/build.sh` makes `dist/WinkClaude.app` and `dist/WinkClaude.dmg`. `swift test` runs the tests.
