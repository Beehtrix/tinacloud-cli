# TinaCloud CLI

A CLI tool to interact with TinaCloud related services.

## Installation

### Homebrew (macOS & Linux)

```sh
brew install tinacms/tap/tinacloud
```

Upgrade with:

```sh
brew upgrade tinacloud
```

### Install script (macOS & Linux)

```sh
curl -fsSL https://github.com/tinacms/tinacloud-cli/raw/main/scripts/install.sh | bash
```

The script installs `tinacloud` to `~/.local/bin` and man pages to
`~/.local/share/man/man1`. Set `INSTALL_PATH`, `MAN_PATH`, or `VERSION` to
override the defaults:

```sh
curl -fsSL https://github.com/tinacms/tinacloud-cli/raw/main/scripts/install.sh | INSTALL_PATH=$HOME/bin VERSION=v0.3.1 bash
```

### Manual Download (Any Platform)
Download and extract the archive file for your platform from the latest release
on the [GitHub releases
page](https://github.com/tinacms/tinacloud-cli/releases/).

- darwin (Apple Silicon): tinacloud-darwin-aarch64.tar.gz
- darwin (Intel): tinacloud-darwin-x86_64.tar.gz
- Linux (x86_64): tinacloud-linux-x86_64.tar.gz
- Linux (ARM): tinacloud-linux-aarch64.tar.gz
- Windows (x86_64): tinacloud-windows-x86_64.zip
- Windows (ARM): tinacloud-windows-aarch64.zip

The archive contains the TinaCloud CLI binary and its manual pages in `man/`.
To add the binary to your PATH, you must do this yourself.

### Build from source
```
$ git clone https://github.com/tinacms/tinacloud-cli
$ cd tinacloud-cli
$ make build man
$ mv build/tinacloud /usr/local/bin/
$ mv build/man/* /usr/local/share/man/man1/
```

## Getting started
Before using `tinacloud`, you need to authenticate with TinaCloud:
```
$ tinacloud auth login
```

Most commands require you to pass in your TinaCloud organization ID and/or
project ID. To make this process less repetitive, if inside a TinaCMS project,
running `tinacloud configure` will write these two IDs to
`<project-root>/<tina-dir>/tinacloud.json`. Once written, commands that require
any of these two values will attempt to read from said file first.

For additional usage guidance, each command has an accompanying help menu:
```
$ tinacloud --help
Usage: tinacloud <command> [flags]

Available Commands:
  auth        Authenticate with TinaCloud
  org         Interact with organizations
  project     Interact with projects
  configure   Configure a local Tina project
  completion  Generate shell completion scripts
```

## Telemetry

Telemetry is disabled by default. To enable usage and error reporting, set
`TINACLOUD_TELEMETRY=true` in the environment before running the CLI.

When enabled, the CLI sends:

- A configuration-completed event with the configuration method.
- A failed-command event with the command path, error message, and command
  arguments.

Events are associated with the signed-in TinaCloud user when available;
otherwise, they use a random ID for that CLI invocation.

### Enable Autocomplete

Homebrew installs `bash`, `zsh`, and `fish` completions with `tinacloud`.

For other installs, add a completion script to your shell profile:

```
$ tinacloud completion --help

Available Commands:
  bash        Generate the bash completion script
  zsh         Generate the zsh completion script
  fish        Generate the fish completion script
  powershell  Generate the PowerShell completion script
```

Select the shell according to the terminal you use, then run `tinacloud
completion <shell> --help`. Follow the printed instructions, then restart your
terminal for the changes to take effect.

## Uninstall

### Homebrew

```sh
brew uninstall tinacloud
brew untap tinacms/tap
```

### Install script

```sh
rm -f ~/.local/bin/tinacloud ~/.local/share/man/man1/tinacloud*.1
```

If you set `INSTALL_PATH` or `MAN_PATH`, remove `$INSTALL_PATH/tinacloud` and
`$MAN_PATH/tinacloud*.1`.

### Clear cached tokens

Before uninstalling, sign out to end your session and clear cached tokens:

```sh
tinacloud auth logout
```

After uninstalling, delete the config directory:

- **macOS**: `~/Library/Application Support/tinacloud`
- **Linux**: `~/.config/tinacloud` (or `$XDG_CONFIG_HOME/tinacloud` if set)
- **Windows**: `%AppData%\tinacloud`

## Documentation
- [Contribution guide - **please read before opening a PR**](./docs/contributing.md)
- [Hacking on tinacloud-cli](./docs/hacking.md)

## Support
For support, please reach out via the [TinaCMS community
Discord](http://tina.io/discord) or [email
support@tina.io](mailto:support@tina.io)
