# nix-configuration

## Targets

| Machine | Name | OS | System |
|---------|------|----|--------|
| MacBook Air M1 | test | macOS | aarch64-darwin |
| MacBook Pro M5 | work | macOS | aarch64-darwin |
| MacBook Pro M1 | home | macOS | aarch64-darwin |

## Usage

### test

```sh
sudo nix run nix-darwin --extra-experimental-features 'flakes nix-command' -- switch --flake .#test --verbose
```

### work

```sh
sudo nix run nix-darwin --extra-experimental-features 'flakes nix-command' -- switch --flake .#work --verbose
```

### home

```sh
sudo nix run nix-darwin --extra-experimental-features 'flakes nix-command' -- switch --flake .#home --verbose
```

## GitHub access token

`nix.conf` includes `/etc/nix/access-tokens.conf`, which holds the GitHub access token. The token is not managed by Nix and must be set by hand.

`switch` creates the file as an empty file (one comment line) owned by `root:wheel` with mode `600` if it does not exist. An existing file is never overwritten.

Add the token with `sudo -e`:

```sh
sudo -e /etc/nix/access-tokens.conf
```

Write one line in the editor:

```
access-tokens = github.com=<token>
```

Do not pass the token as a command argument, because it would remain in the shell history.

Without the token, `sudo darwin-rebuild` calls the GitHub API unauthenticated. When the rate limit is exceeded, it prints an `HTTP error 403` warning and uses the cached version instead, so the latest version is not fetched.

To verify, the following must print `1` or more:

```sh
sudo nix config show | grep -c access-tokens
```
