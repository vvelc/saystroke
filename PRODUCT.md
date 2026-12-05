# Saystroke: product notes

What Saystroke is for, what it deliberately is not, and what comes next. If you want to contribute, start here.

## What it is

Saystroke is a free, open-source voice command app for macOS games. You say a phrase ("red team, stack up") and it presses the keys or clicks for you, in the game that is in front.

It is built for Mac players running Windows games through CrossOver, Game Porting Toolkit or Wine, where Windows tools like VoiceAttack don't run. It also works with native Mac games.

## Principles

- **Private.** Speech is recognized on the Mac with Apple's on-device recognizer. Nothing is uploaded, and there are no accounts or analytics.
- **Safe to share.** A profile can only press keys and mouse buttons, and only while its game is in front. It never runs programs. Before installing, you see every key it will press.
- **One profile per game.** Profiles switch automatically when the game comes to the front, and the microphone turns off when you leave it.
- **No friction.** Guided setup for permissions, a visual editor, and ready-made profiles. Editing JSON is optional.
- **Honest about limits.** The README lists what is tested and what isn't.

## How games are recognized

macOS reports the app in front. For a game running in CrossOver, that is the Windows executable's name (for example `ReadyOrNotSteam-Win64-Shipping.exe`), with no bundle id or path. A profile matches on that name, or a part of it, so it keeps working even though Wine runs games from temporary folders.

## Community profiles

- Profiles live in [`profiles/`](profiles/) and are added by pull request.
- CI checks every profile:
  - valid JSON;
  - a non-empty game filter, so a profile can't act in every app;
  - known keys and buttons only, with sane limits on steps and waits;
  - no duplicate phrases.
- A person reviews each pull request before it is merged.
- The app reads `profiles/index.json` and shows a readable preview before installing.
- From the app, "Share with the community" opens a ready-to-send submission on GitHub.

## Version 1.0

- Per-game profiles that switch automatically.
- Listening modes: always, hold to talk, or press to toggle, with a key or mouse button.
- Confirmation sounds.
- Recognition language per profile.
- Phrases it didn't understand appear in the menu with the closest command. One click adds them as another way to say it.
- Optional echo cancellation, so voices from the game's speakers don't trigger commands.
- Visual editor for profiles and commands, with a key recorder.
- Community catalog with preview.
- Guided first-run setup for the three permissions it needs.
- English and Spanish interface.

## Known limits

- Recognition accuracy depends on Apple's recognizer, your microphone and background noise.
- Without headphones, game dialogue can be heard as speech. Use hold-to-talk or echo cancellation.
- Games with anti-cheat may ignore synthetic input.
- Builds are not notarized yet, so the first launch needs "Open Anyway" in System Settings.

## Next

Roughly in order, depending on what players ask for:

1. Notarized builds.
2. Homebrew cask.
3. More community profiles and confirmed games.
4. Spoken replies (text to speech).
5. Automatic updates.
6. Import from other voice command tools, if their formats allow it.

Out of scope for now: variables, conditions, scripting and plugins. They make profiles harder to review and less safe to share.

## How we'll know it's working

The main signal is community profiles: pull requests or issues adding games. Stars, downloads and confirmed games come after that.

Not affiliated with VoiceAttack or any game publisher.
