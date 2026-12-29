<div align="center">

<img src="docs/assets/banner.svg" alt="WinkClaude: two eyes that tell you how Claude is doing" width="100%">

<br>

**Look away. WinkClaude will wink when Claude needs you.**
<br>
Two little eyes in your menu bar, and the light on your Caps Lock key, show how Claude Code is doing.

<br>

![Mac](https://img.shields.io/badge/macOS-14_or_later-2B2F35?style=flat-square&logo=apple&logoColor=white)
![Works with](https://img.shields.io/badge/works_with-Claude_Code-2B2F35?style=flat-square)
![Size](https://img.shields.io/badge/download-under_3_MB-6B7078?style=flat-square)
![Private](https://img.shields.io/badge/tracking-none-6B7078?style=flat-square)

**[Download](https://github.com/parth-kp/winkclaude/releases/latest/download/WinkClaude.dmg)** ·
[The signals](#-the-signals) ·
[Get started](#-get-started) ·
[What it does](#-what-it-does) ·
[Privacy](#-your-work-stays-yours) ·
[Questions](#-questions)

</div>

---

<div align="center">
<img src="docs/screenshots/intro.webp" alt="The WinkClaude intro: two eyes in the dark, winking above a keyboard" width="100%">
<br>
<sub>The 10-second intro. When it ends, the light on your real keyboard joins in.</sub>
</div>

## 💡 The signals

<div align="center">

| The eyes and the light | What they're telling you |
| :---: | :--- |
| <img src="docs/assets/working.svg" alt="Eyes looking from side to side, with a softly breathing light" width="176"> | **Looking around.** The light breathes softly. Claude is working. Go and get a coffee. |
| <img src="docs/assets/needs.svg" alt="One eye winking twice, in time with the light" width="176"> | **Winking, twice at a time.** So does the light. Claude has a question, or needs your OK. |
| <img src="docs/assets/done.svg" alt="Smiling eyes, with one long glow" width="176"> | **Smiling.** One long glow. All done. |
| <img src="docs/assets/failed.svg" alt="Worried eyes, with one long flash and two short ones" width="176"> | **Worried.** One long flash, two short. Something went wrong. |

</div>

Don't need them all? Switch any signal on or off in **Settings**.

## 📦 Get started

**1. Install it.** Download [**WinkClaude.dmg**](https://github.com/parth-kp/winkclaude/releases/latest/download/WinkClaude.dmg), open it and drag WinkClaude to Applications.

**2. Open it.** A short intro plays, then the light on your keyboard says hello.

**3. Connect.** Click **Connect Claude Code**. That's all. Give Claude something to do and look down.

WinkClaude lives in the menu bar at the top of your screen. Look for the two little eyes.

### If macOS blocks the app

WinkClaude isn't notarized by Apple, so macOS may stop it the first time. Drag it to Applications first, then do **one** of these. You only need to once.

- **In System Settings:** open WinkClaude and close the warning. Then go to **System Settings → Privacy & Security** and click **Open Anyway**.
- **In Terminal:** paste this and press Return. It does the same thing.

```bash
xattr -dr com.apple.quarantine /Applications/WinkClaude.app && open /Applications/WinkClaude.app
```

## ✨ What it does

<table>
<tr>
<td width="50%" valign="top">

### 👀 Every session at a glance
Click the eyes in the menu bar. The session that needs you is in big letters at the top. Below it, you can see what the others are doing, and for how long. Colors help too: orange needs you, blue is working, green has finished, red went wrong.

</td>
<td width="50%" valign="top">

### 🎯 One click to the right place
Click a session to go to it. In iTerm and Terminal, WinkClaude takes you to the exact tab. Everywhere else, it brings the app forward.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 🔔 Never miss an answer
A small pop-up under the eyes tells you when a session finishes or needs you. Finished sessions stay marked, with a dot on the eyes, until you've looked at them.

</td>
<td width="50%" valign="top">

### 🎨 Yours to set up
Pick a light or dark theme, choose which signals you want, and turn pop-ups on or off in Settings.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### ☕ Keeps your Mac awake
Turn this on in Settings and your Mac won't doze off in the middle of a job. Once Claude stops, it sleeps as usual.

</td>
<td width="50%" valign="top">

### ⌨️ Never gets in your way
Your typing isn't affected. With Caps Lock on, the light goes back to its normal job. Press `⌃⌥L` anywhere to turn WinkClaude's light on or off.

</td>
</tr>
</table>

## 📸 Screenshots

<table>
<tr>
<td width="50%"><img src="docs/screenshots/sessions-dark.png" alt="The WinkClaude panel in dark mode, with one session waiting for an answer"></td>
<td width="50%"><img src="docs/screenshots/sessions-light.png" alt="The same panel in light mode"></td>
</tr>
<tr>
<td align="center"><sub>One session is asking for your OK, one has finished, and one is still writing a file.</sub></td>
<td align="center"><sub>Light, dark, or the same as your Mac. Pick one in <b>Settings</b>.</sub></td>
</tr>
</table>

## 🔒 Your work stays yours

- **It stays on your Mac.** No account and no tracking. WinkClaude only goes online to check GitHub for a new version once a day, and you can switch that off.
- **It keeps nothing.** WinkClaude notices when a session starts, works, asks or finishes. Your prompts, your commands and Claude's answers are never saved.
- **It's easy to undo.** Connecting adds a few lines to Claude Code's settings and saves a backup first. **Settings → Disconnect** takes them out again.

## 💬 Questions

**Which Macs does it work on?**
The light needs the built-in keyboard of a MacBook. On any other Mac, or with the lid closed, the eyes in the menu bar show the same signals. It has been tested on a MacBook Air with M4 and macOS 27.

**Does it work with the Claude app, or other AI tools?**
Not yet. For now it follows Claude Code, in any terminal or editor.

**The breathing looks flickery.**
The light can only be on or off, so breathing is made of very quick flashes. Turn off **Soft breathing** in Settings for a simple blink instead.

**Why does macOS ask to let WinkClaude control my terminal?**
That's how it finds the right tab when you click a session. If you say no, it still brings the app forward.

**Could a macOS update break it?**
The light part, yes. Apple doesn't document how to control it. The menu bar would carry on working.

**How do I update?**
WinkClaude updates itself when you aren't using it, and only installs updates signed by us. To get one right away, open **Settings** and click **Check**. If you have version 1.0.0, install this one by hand first. Your settings are kept.

**How do I remove it?**
Click **Disconnect** in Settings, quit WinkClaude, then move it to the Trash.

---

<div align="center">
<sub>Not affiliated with Anthropic or Apple. The way the light is reached comes from <a href="https://github.com/bstncartwright/pi-caps-blink">pi-caps-blink</a> (<a href="THIRD-PARTY.md">MIT</a>). Building it yourself? See <a href="docs/development.md">development notes</a>.</sub>
</div>
