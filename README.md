# AgentMelts

English | [日本語](README.ja.md)

Menu bar apps for macOS that show how much of your coding agent's usage limit you've used.

| App | Shows usage for | Screenshot | Install |
| :---: | --- | --- | --- |
| <img src="Icons/ClaudeMelt.png" alt="" width="64" height="64"><br>ClaudeMelt | Claude Code<br>(Claude Pro / Max) | <img src="docs/images/claudemelt-menu-bar.png" alt="ClaudeMelt in the menu bar" width="60" height="30"><br><img src="docs/images/claudemelt-menu.png" alt="ClaudeMelt menu" width="280"> | `brew install p-chan/tap/claudemelt`<br>or [download the zip](https://github.com/p-chan/AgentMelts/releases?q=claudemelt) |
| <img src="Icons/CodexMelt.png" alt="" width="64" height="64"><br>CodexMelt | Codex<br>(ChatGPT Plus / Pro) | <img src="docs/images/codexmelt-menu-bar.png" alt="CodexMelt in the menu bar" width="52" height="30"><br><img src="docs/images/codexmelt-menu.png" alt="CodexMelt menu" width="280"> | `brew install p-chan/tap/codexmelt`<br>or [download the zip](https://github.com/p-chan/AgentMelts/releases?q=codexmelt) |
| <img src="Icons/CopilotMelt.png" alt="" width="64" height="64"><br>CopilotMelt | GitHub Copilot<br>(paid plans) | <img src="docs/images/copilotmelt-menu-bar.png" alt="CopilotMelt in the menu bar" width="52" height="30"><br><img src="docs/images/copilotmelt-menu.png" alt="CopilotMelt menu" width="280"> | `brew install p-chan/tap/copilotmelt`<br>or [download the zip](https://github.com/p-chan/AgentMelts/releases?q=copilotmelt) |

Install only the ones you use. Each app runs on its own.

## Features

- Shows the percentage used in the menu bar: the session (5-hour) window, or the weekly window if there's no session window. CopilotMelt shows the monthly window, the only one Copilot has.
- Shows the session and weekly windows (monthly for Copilot), the time until each resets, and your plan in the menu.
- Refreshes every 2 minutes by default, and once a few seconds after waking from sleep.
- Pauses automatic refresh after a rate limit response (HTTP 429), until `Retry-After` (at most 24 hours) or for 5 minutes.
- Launch at login, turned on in Settings. It's per Mac, so it isn't stored in the config file.
- English and Japanese.

## How it works

The apps read the credentials that Claude Code, Codex, and GitHub Copilot CLI (or the GitHub CLI) already store on your Mac, and call the same usage endpoints the coding agents use.

| App | Credentials | Endpoint |
| --- | --- | --- |
| ClaudeMelt | Keychain item `Claude Code-credentials` (via `/usr/bin/security`), or `~/.claude/.credentials.json` | `https://api.anthropic.com/api/oauth/usage` |
| CodexMelt | `~/.codex/auth.json` | `https://chatgpt.com/backend-api/wham/usage` |
| CopilotMelt | Keychain item `copilot-cli`, or `gh:github.com` if Copilot CLI has no login of its own (via `/usr/bin/security`) | `https://api.github.com/copilot_internal/user` |

- The apps never refresh tokens or write credentials. If a token has expired, run the CLI once to refresh it. For CopilotMelt, log in again with `copilot login` or `gh auth login`.
- Tokens are never logged, printed, or shown in the UI.
- Requests use an ephemeral session, with no cache or cookies.

> [!WARNING]
> These endpoints are undocumented and may change or stop working at any time.

ClaudeMelt and CopilotMelt read the keychain through `/usr/bin/security`. macOS may ask you to allow access the first time, and again after the CLI updates its credentials.

Like Copilot CLI, CopilotMelt uses the account you logged in to with `copilot login`, or the active GitHub CLI account if there isn't one. It doesn't read tokens in environment variables or tokens that Copilot CLI stored in plain text, and supports only github.com.

## Install

With [Homebrew](https://brew.sh):

```sh
brew install p-chan/tap/claudemelt
brew install p-chan/tap/codexmelt
brew install p-chan/tap/copilotmelt
```

Or download the zip from [Releases](https://github.com/p-chan/AgentMelts/releases). The apps are signed with Developer ID and notarized by Apple.

## Requirements

- macOS 26 or later on Apple silicon
- Logged in to Claude Code with a Claude subscription, to Codex with ChatGPT (API key login isn't supported), or to Copilot CLI or the [GitHub CLI](https://cli.github.com) with an account that has Copilot

## Build

Requires Xcode 26 or later (Swift 6.2 or later).

```sh
scripts/build-app.sh            # builds all the apps into build/
scripts/build-app.sh ClaudeMelt # builds one app
```

The apps are signed ad hoc. To sign with a Developer ID (with the Hardened Runtime), set `CODESIGN_IDENTITY`:

```sh
CODESIGN_IDENTITY="Developer ID Application: …" scripts/build-app.sh
```

To check that the built apps launch without the build directory, as they do once installed:

```sh
scripts/check-launch.sh
```

To check fetching from the command line without the UI:

```sh
swift run melt-check
```

## Release

Each app is released on its own. Push a tag named `claudemelt-v<version>`, `codexmelt-v<version>`, or `copilotmelt-v<version>`:

```sh
git tag claudemelt-v0.1.0
git push origin claudemelt-v0.1.0
```

The [Release workflow](.github/workflows/release.yml) builds the app, signs it with Developer ID, notarizes it, publishes a GitHub Release with the zip, and asks [p-chan/homebrew-tap](https://github.com/p-chan/homebrew-tap) to bump the cask. The release notes list only the pull requests that changed that app ([`scripts/release-notes.sh`](scripts/release-notes.sh)).

## Configuration

Settings are in the app's Settings window. Except for launch at login, they're stored in a JSON file you can edit or keep in your dotfiles.

| App | Config file |
| --- | --- |
| ClaudeMelt | `$XDG_CONFIG_HOME/claudemelt/config.json` |
| CodexMelt | `$XDG_CONFIG_HOME/codexmelt/config.json` |
| CopilotMelt | `$XDG_CONFIG_HOME/copilotmelt/config.json` |

`$XDG_CONFIG_HOME` defaults to `~/.config`.

```json
{
  "language" : "system",
  "refreshIntervalMinutes" : 2
}
```

| Key | Values |
| --- | --- |
| `language` | `system`, `en`, `ja`. A change takes effect after a restart. |
| `refreshIntervalMinutes` | `1`, `2`, `5`, `10`, `15`, `30` |

The apps reload the file when it changes. If the file is a symlink, they write to its target.

## Support

I maintain the apps for the services I use. If I stop using one, its app may stop being maintained.

## License

[MIT](LICENSE). The menu bar icons and the logos in the app icons are from [Lobe Icons](https://github.com/lobehub/lobe-icons) ([MIT](Sources/ClaudeMelt/lobe-icons/LICENSE)).

AgentMelts isn't affiliated with or endorsed by Anthropic, OpenAI, or GitHub. Claude and Claude Code are trademarks of Anthropic. Codex and ChatGPT are trademarks of OpenAI. GitHub and GitHub Copilot are trademarks of GitHub.
