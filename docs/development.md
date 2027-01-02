# Development

[Shortcode](../README.md) · [Install](install.md) · [Usage](usage.md) · [Settings](settings.md) · [Linux](../linux/README-linux.md) · **Development**

Shortcode is written in [Blood](https://github.com/anomalyco/blood), a pre-alpha language, except for the system calls: those are in Swift on macOS and in C on Linux. [`workspace.blood`](../workspace.blood) names the version.

## Build and test

`./tool` is the one entry point, and `./tool help` lists everything. What it makes goes in `build/`.

```sh
./tool verify           # before every commit: check, shots and e2e
./tool check            # typecheck, lint and test
./tool shots            # draw every scenario and compare it with browse/verify/expected
./tool e2e              # type at the real daemon in a private process
./tool watch            # on save: rebuild and draw every tab to build/preview/
./tool watch --window   # on save: rebuild and open the window again
./tool run settings     # the whole app, apart from the installed one
```

After `verify`, open `build/INDEX.md`: it lists every picture, finding and typing result. Exit code 77 means that a part was skipped, which is not a pass.

`./tool run` starts `build/Shortcode Dev.app`. It has its own identifier, its own settings in `build/dev-config` and `;` as the trigger, so it can run next to the installed app. It uses the Accessibility permission of your terminal. `watch` needs [watchexec](https://github.com/watchexec/watchexec).

| Variable | Purpose |
|---|---|
| `SHORTCODE_CONFIG_DIR` | Use another settings folder |
| `SHORTCODE_TARGET_PID` | macOS: watch and type into this process only; Shortcode does not start if there is none |

### Pictures in the README

`./tool media` draws `docs/assets` again from the real window and popup, without opening either. The animation is a script of key presses in [`shots/demo.blood`](../shots/demo.blood) that goes through the app's own search and popup; [`scripts/media.swift`](../scripts/media.swift) adds the text window and [ffmpeg](https://ffmpeg.org) makes the GIF. All data in them is made up.

## Design

```mermaid
flowchart LR
  K["Key press"] --> S["shell<br/>system calls"]
  S --> D["app<br/>daemon"]
  D --> C["core<br/>trigger and search"]
  D -->|popup, insert| S
  W["browse<br/>window"] <-->|small files| D
  W --> C
```

| Package | What it does |
|---|---|
| [`core`](../core) | Emoji data, search, the `:trigger:` state machine, settings format and stats; no access to the system |
| [`app`](../app) | The daemon in the menu bar, and the commands |
| [`shell`](../shell) | What the system does for the daemon: AppKit and Accessibility on macOS, X11 on Linux. [`shell/mac`](../shell/mac) is a Swift package, which also has the window's About item and the drawing for `shots` |
| [`browse`](../browse) | The window, in Blood's `pkg/ui`, with one file per tab |
| [`shots`](../shots) | Draws the popup for the tests and for the README |

The daemon and the window are two programs. They share small files in the settings folder: the settings, which the daemon reads again when they change, its status for the Setup tab, and the tab to open. [`DESIGN.md`](../design/DESIGN.md) records the rules and settled choices for the look of the window, and [`AGENTS.md`](../AGENTS.md) the rules for changing the code.

On macOS the window is an app inside the app, at `Contents/Helpers/Shortcode.app`. macOS takes the Dock icon and the name in the menu bar from the app that a program is in, and the daemon's has neither.

### Signing

There is no Developer ID, so the app is signed ad hoc. macOS ties the Accessibility permission to the signature, and a plain ad hoc one changes with every build. `./tool` therefore signs with the requirement `identifier "com.tbcrawford.shortcode"`, which stays the same, so the permission should survive an update. The cost is that another program on the same Mac could sign itself with that identifier.

## Update Blood

`blood update` alone does not move the project. This installs the compiler, updates the packages and the pin, and runs the checks:

```sh
./tool blood            # the latest release
./tool blood 0.0.31     # or a given version
```

Blood refuses a checkout whose pin is too old for it. To move one that you trust, put `BLOOD_TOOLCHAIN=local` in front of that command.

## Continuous integration

[`ci.yml`](../.github/workflows/ci.yml) runs on pull requests and on `main`: `check`, `e2e` and `shots` on Linux, then `verify` on macOS. If a part cannot run there, the run says so in a warning. A green run with that warning is not a full pass, so run `./tool verify` on a Mac.

## Release

Set the version in `core/version.blood` and in the five `package.blood` files and merge that. Then push the tag:

```sh
git tag "v$(./tool version)" && git push origin "v$(./tool version)"
```

[`release.yml`](../.github/workflows/release.yml) refuses a tag that is not that version. It builds the `.dmg` and the Linux archive with `./tool package` and attaches them to a GitHub release. On a pull request that touches the packaging it builds them too, and publishes nothing.

### Homebrew

After a release, a second job writes the cask to [tbcrawford/homebrew-tap](https://github.com/tbcrawford/homebrew-tap). Change the cask in [`scripts/homebrew-cask.sh`](../scripts/homebrew-cask.sh), not in the tap. The job skips prereleases and versions older than the one in the tap. If it fails, the release stays; fix the cause and run the job again.

The job needs the repository secret `HOMEBREW_TAP_TOKEN`: a fine-grained access token for `tbcrawford/homebrew-tap` only, with **Contents: Read and write**. Without it, the job warns and skips the tap.
