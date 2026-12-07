<p align="center"><img src="docs/icon.png" width="128" alt="Saystroke icon"></p>

<h1 align="center">Saystroke</h1>

<p align="center"><b>Voice commands for games on the Mac.</b><br>
Say “red team, stack up” and Saystroke presses the keys for you.<br>
Free and open source. A VoiceAttack alternative for macOS.</p>

<p align="center"><img src="docs/ui-tour.gif" width="720" alt="Saystroke: a game profile with its voice commands, and the settings"></p>

<!-- TODO: gameplay GIF (say “red team, stack up” in Ready or Not) -->

## What it does

- **Listens only while your game is in front.** Each game has a profile; Saystroke switches profiles when you switch apps and turns the microphone off when no game with a profile is in front.
- **Works with Windows games in CrossOver, Whisky or Heroic.** Those games show up as their `.exe` name, and a profile matches on a word from that name (`readyornot`).
- **Speech stays on your Mac.** It uses Apple's on-device speech recognition. Nothing is uploaded.
- **Push-to-talk if you want it.** Always listening, hold a key or mouse button, or press once to toggle.
- **Ignores the game's own voices** with echo cancellation, for playing without headphones.
- **Learns how you say things.** When it doesn't understand a phrase, it suggests the closest command; one click adds what you said as another way to say it.
- **Community profiles.** Browse ready-made profiles in the app, see every phrase and every key it presses, then install.

Included: a 38-command profile for **Ready or Not** (teams, stack up, breach and clear, deploy, restrain).

## Install

1. Download the `.dmg` from [Releases](https://github.com/vvelc/saystroke/releases), open it and drag **Saystroke** into Applications.
2. Open it. The app isn't notarized yet, so the first time macOS says it can't verify it: click **Done**, then go to System Settings → Privacy & Security, scroll down and click **Open Anyway**. A short setup asks for three permissions, one at a time:
   - **Microphone**, to hear you.
   - **Speech recognition**, to turn what you say into text, on the device.
   - **Accessibility**, so it can press keys and click in the game. macOS needs this for any app that sends keystrokes.
3. Open your game and talk. The menu bar icon shows when it's listening.

Requires macOS 14 or later. The download is a universal app (Apple silicon and Intel); it has been tested on Apple silicon.

### Build from source

```bash
git clone https://github.com/vvelc/saystroke.git
cd saystroke
./build.sh
open build/Saystroke.app
```

`build.sh` signs with your first “Apple Development” certificate if you have one (permissions then survive rebuilds), otherwise ad hoc. Set `SIGN_IDENTITY` to choose another.

## Profiles

A profile is a JSON file: which app it's for, the language, and commands. Each command has phrases and steps.

```json
{
  "schema": 1,
  "id": "ready-or-not",
  "name": "Ready or Not",
  "appMatch": ["readyornot"],
  "locale": "en-US",
  "commands": [
    { "phrases": ["red team", "bravo team"], "steps": [{ "key": "F7" }] },
    { "phrases": ["stack up"], "steps": [{ "mouse": "middle" }, { "waitMs": 250 }, { "key": "1" }, { "waitMs": 200 }, { "key": "1" }] }
  ]
}
```

Steps: `{"key": "F7", "holdMs": 50}` taps a key, `{"down": "shift"}` / `{"up": "shift"}` hold and release, `{"mouse": "middle"}` clicks (`left`, `right`, `middle`, `button4`, `button5`), `{"waitMs": 250}` waits. You can edit all of this in the app; the files live in `~/Library/Application Support/Saystroke/profiles`.

Say commands back to back to chain them: “red team stack up”.

## Share a profile

Right-click your profile in the sidebar → **Share with the community**. It saves the profile file and opens a ready-to-fill GitHub issue; drag the file into it. Or open a pull request that adds `profiles/<game>.json` and runs `python3 tools/build_index.py`. See [CONTRIBUTING.md](CONTRIBUTING.md), and [PRODUCT.md](PRODUCT.md) for what Saystroke is for and what comes next.

Every profile is checked automatically (it can only press keys and click, and only in its game) and reviewed before it appears in the app.

## Privacy

Saystroke has no account, no analytics and no server. Speech is recognized on your Mac. It makes only two kinds of network request: downloading the community catalog from this repository when you open it, and looking up each profile's cover art on Steam by the game's name (you can turn that off in Settings). Covers are cached on your Mac.

## Not affiliated

Saystroke is not affiliated with VoiceAttack, VoiceCmd or any game publisher. Game names are used only to say which game a profile is for.

## License

[MIT](LICENSE)
