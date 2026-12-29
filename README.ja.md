# AgentMelts

[English](README.md) | 日本語

コーディングエージェントの使用量の上限を、どれだけ使ったかを表示する macOS のメニューバーアプリです。

| アプリ | 表示する使用量 | スクリーンショット | インストール |
| :---: | --- | --- | --- |
| <img src="Icons/ClaudeMelt.png" alt="" width="64" height="64"><br>ClaudeMelt | Claude Code<br>（Claude Pro / Max） | <img src="docs/images/claudemelt-menu-bar.png" alt="メニューバーの ClaudeMelt" width="60" height="30"><br><img src="docs/images/claudemelt-menu.png" alt="ClaudeMelt のメニュー" width="280"> | `brew install p-chan/tap/claudemelt`<br>または [zip をダウンロード](https://github.com/p-chan/AgentMelts/releases?q=claudemelt) |
| <img src="Icons/CodexMelt.png" alt="" width="64" height="64"><br>CodexMelt | Codex<br>（ChatGPT Plus / Pro） | <img src="docs/images/codexmelt-menu-bar.png" alt="メニューバーの CodexMelt" width="52" height="30"><br><img src="docs/images/codexmelt-menu.png" alt="CodexMelt のメニュー" width="280"> | `brew install p-chan/tap/codexmelt`<br>または [zip をダウンロード](https://github.com/p-chan/AgentMelts/releases?q=codexmelt) |
| <img src="Icons/CopilotMelt.png" alt="" width="64" height="64"><br>CopilotMelt | GitHub Copilot<br>（有料プラン） | <img src="docs/images/copilotmelt-menu-bar.png" alt="メニューバーの CopilotMelt" width="52" height="30"><br><img src="docs/images/copilotmelt-menu.png" alt="CopilotMelt のメニュー" width="280"> | `brew install p-chan/tap/copilotmelt`<br>または [zip をダウンロード](https://github.com/p-chan/AgentMelts/releases?q=copilotmelt) |

使っているサービスのアプリだけを入れてください。アプリはそれぞれ単独で動きます。

## 機能

- 使用した割合をメニューバーに表示します。セッション（5時間）の枠を表示し、セッションの枠がなければ週次の枠を表示します。Copilot には月次の枠しかないので、CopilotMelt は月次の枠を表示します。
- メニューには、セッションと週次の枠（Copilot は月次の枠）、それぞれのリセットまでの時間、プランを表示します。
- 既定では2分ごとに更新し、スリープから復帰した数秒後にも1回更新します。
- レート制限（HTTP 429）を受けると、`Retry-After` の時刻まで（最長24時間。指定がなければ5分間）自動更新を止めます。
- 設定画面で、ログイン時に起動するようにできます。Mac ごとの設定なので、設定ファイルには保存しません。
- 英語と日本語に対応しています。

## 仕組み

Claude Code、Codex、GitHub Copilot CLI（または GitHub CLI）が Mac に保存しているログイン情報を読み、各コーディングエージェントと同じ使用量の API に問い合わせます。

| アプリ | ログイン情報 | 問い合わせ先 |
| --- | --- | --- |
| ClaudeMelt | キーチェーンの項目 `Claude Code-credentials`（`/usr/bin/security` で読む）、または `~/.claude/.credentials.json` | `https://api.anthropic.com/api/oauth/usage` |
| CodexMelt | `~/.codex/auth.json` | `https://chatgpt.com/backend-api/wham/usage` |
| CopilotMelt | キーチェーンの項目 `copilot-cli`、Copilot CLI 自身のログイン情報がなければ `gh:github.com`（`/usr/bin/security` で読む） | `https://api.github.com/copilot_internal/user` |

- トークンの更新や、ログイン情報の書き込みはしません。トークンの期限が切れたら、CLI を一度実行して更新してください。CopilotMelt の場合は、`copilot login` か `gh auth login` でログインし直してください。
- トークンをログや標準出力、画面に出すことはありません。
- 通信には一時的なセッションを使い、キャッシュや Cookie は残しません。

> [!WARNING]
> 問い合わせ先の API は公開された仕様ではないため、予告なく変わったり使えなくなったりすることがあります。

ClaudeMelt と CopilotMelt は `/usr/bin/security` でキーチェーンを読みます。初回と、CLI がログイン情報を更新した後に、macOS がアクセスの許可を求めることがあります。

CopilotMelt は Copilot CLI と同じく、`copilot login` でログインしたアカウントを使い、なければ GitHub CLI の有効なアカウントを使います。環境変数のトークンと、Copilot CLI が平文で保存したトークンは読みません。対応しているのは github.com だけです。

## インストール

[Homebrew](https://brew.sh) で入れられます。

```sh
brew install p-chan/tap/claudemelt
brew install p-chan/tap/codexmelt
brew install p-chan/tap/copilotmelt
```

[Releases](https://github.com/p-chan/AgentMelts/releases) から zip をダウンロードすることもできます。アプリは Developer ID で署名され、Apple の公証を受けています。

## 動作環境

- Apple シリコンの Mac で macOS 26 以降
- Claude のサブスクリプションで Claude Code にログインしているか、ChatGPT で Codex にログインしているか（API キーでのログインには対応していません）、Copilot を使えるアカウントで Copilot CLI か [GitHub CLI](https://cli.github.com) にログインしていること

## ビルド

Xcode 26 以降（Swift 6.2 以降）が必要です。

```sh
scripts/build-app.sh            # すべてのアプリを build/ に作る
scripts/build-app.sh ClaudeMelt # 1つだけ作る
```

アプリはアドホック署名されます。Developer ID で署名する（Hardened Runtime を有効にする）ときは、`CODESIGN_IDENTITY` を指定します。

```sh
CODESIGN_IDENTITY="Developer ID Application: …" scripts/build-app.sh
```

作ったアプリが、インストールしたときと同じくビルドディレクトリなしで起動するかを確かめられます。

```sh
scripts/check-launch.sh
```

画面を使わずに、コマンドラインで取得を確かめることもできます。

```sh
swift run melt-check
```

## リリース

アプリごとにリリースします。`claudemelt-v<バージョン>`、`codexmelt-v<バージョン>`、`copilotmelt-v<バージョン>` のいずれかのタグを push します。

```sh
git tag claudemelt-v0.1.0
git push origin claudemelt-v0.1.0
```

[Release ワークフロー](.github/workflows/release.yml) が、アプリのビルド、Developer ID での署名、公証、zip を載せた GitHub Release の公開を行い、[p-chan/homebrew-tap](https://github.com/p-chan/homebrew-tap) に cask の更新を依頼します。リリースノートには、そのアプリを変更した PR だけを載せます（[`scripts/release-notes.sh`](scripts/release-notes.sh)）。

## 設定

設定はアプリの設定ウィンドウで変えられます。ログイン時の起動を除き、設定は JSON ファイルに保存されるので、手で編集したり、dotfiles で管理したりもできます。

| アプリ | 設定ファイル |
| --- | --- |
| ClaudeMelt | `$XDG_CONFIG_HOME/claudemelt/config.json` |
| CodexMelt | `$XDG_CONFIG_HOME/codexmelt/config.json` |
| CopilotMelt | `$XDG_CONFIG_HOME/copilotmelt/config.json` |

`$XDG_CONFIG_HOME` が未設定のときは `~/.config` を使います。

```json
{
  "language" : "system",
  "refreshIntervalMinutes" : 2
}
```

| キー | 値 |
| --- | --- |
| `language` | `system`、`en`、`ja`。変更は再起動後に反映されます。 |
| `refreshIntervalMinutes` | `1`、`2`、`5`、`10`、`15`、`30` |

ファイルが変わると、アプリは読み直します。ファイルがシンボリックリンクの場合は、リンク先に書き込みます。

## サポート

作者が使っているサービスのアプリだけをメンテナンスします。作者が使わなくなったサービスのアプリは、メンテナンスを終えることがあります。

## ライセンス

[MIT](LICENSE)。メニューバーのアイコンと、アプリのアイコンに入っているロゴは [Lobe Icons](https://github.com/lobehub/lobe-icons)（[MIT](Sources/ClaudeMelt/lobe-icons/LICENSE)）のものです。

AgentMelts は Anthropic、OpenAI、GitHub とは関係がなく、推奨も受けていません。Claude と Claude Code は Anthropic の商標です。Codex と ChatGPT は OpenAI の商標です。GitHub と GitHub Copilot は GitHub の商標です。
