# Contributing

## Adding a game profile

1. Make the profile in Saystroke and test it in the game.
2. Right-click it → **Export…** to get the `.json` file.
3. Either open an issue with **Share a game profile** (the app's *Share with the community* does this for you), or open a pull request:
   - Add the file as `profiles/<game-id>.json`.
   - Run the checks and rebuild the catalog index:

     ```bash
     python3 tools/validate_profiles.py profiles/<game-id>.json
     python3 tools/build_index.py
     ```

   - Commit both the profile and `profiles/index.json`.

### What the checks enforce

- The profile names its game (`appMatch`, at least 3 characters), so it never acts in other apps.
- Every command has at least one phrase, no phrase is used twice, and every step does exactly one thing.
- Only known keys and mouse buttons; at most 30 steps per command; holds and waits between 0 and 5000 ms.
- No unknown fields.

### Review

A maintainer also reads every profile: the phrases make sense for the game, and the keys match the game's default bindings (or the description says which bindings it assumes).

Tips:
- Short phrases work best. Add the ways the recognizer mishears a phrase as extra phrases.
- In-game command menus usually need a 200–250 ms wait between steps.
- Put team names first so commands chain: “red team” + “stack up”.

## Code

Swift Package, macOS 14+. `./build.sh` builds and signs `build/Saystroke.app`. Keep `tools/validate_profiles.py` in step with `Sources/Saystroke/Validation.swift`.

Strings shown in the app go through `L("…")` or SwiftUI literals; add the Spanish translation to `Resources/es.lproj/Localizable.strings`.

### Test hooks

For automated checks the app listens to distributed notifications: `Saystroke.simulate` (object: a phrase, as if heard), `Saystroke.show` (`profiles`, `catalog`, `settings`, `onboarding`), `Saystroke.dump` (writes the state to the log) and `Saystroke.snapshot` (object: a folder; saves PNGs of the open windows). Launch with `--data <folder>` to use a separate profiles and settings folder.

## Releasing

Bump `CFBundleShortVersionString` in `Resources/Info.plist`, then push a tag (`git tag v1.0.1 && git push origin v1.0.1`). The Release workflow builds a universal DMG and attaches it to that release. It is signed ad hoc unless the Developer ID secrets listed in `.github/workflows/release.yml` are set, in which case it is also notarized.
