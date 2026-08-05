# dbcli

A small wrapper around [db-fwd](https://github.com/traderepublic/db-fwd) and Teleport to open **pgcli** sessions in iTerm.

## What it does

- **`dbcli`** — show help and prerequisites
- **`dbcli list`** — list configured databases (db-fwd profiles)
- **`dbcli env <env>`** — list Teleport databases for an environment (`sandbox`, `staging`, `prod`)
- **`dbcli active`** — show active proxy sessions
- **`dbcli config`** — open `db-fwd` config.yaml
- **`dbcli <database>`** — open pgcli in a new iTerm window (tunnel must already be up)

Before connecting to a database, start the tunnel:

```bash
sudo db-fwd connect <database-name>
```

## Configuration

Database profiles are defined in db-fwd's `config.yaml` (default: `~/Library/Application Support/db-fwd/config.yaml`). That file is the source of truth for which databases `dbcli list` shows and which names you can pass to `db-fwd connect` / `dbcli <database>`. Use `dbcli config` to open it.

To use a different path, set `DBFWD_CONFIG`:

```bash
export DBFWD_CONFIG=/path/to/config.yaml
```

## Prerequisites

- macOS with iTerm
- `db-fwd`, `tsh`, and `pgcli` installed
- Logged into Teleport (`tsh login --proxy=teleport.tradetalk.us:443 --auth=google`)
- Sandbox/Prod access requires the read/write role

## Install

```bash
mkdir -p ~/.local/bin
cp dbcli.sh ~/.local/bin/dbcli
chmod +x ~/.local/bin/dbcli
```

Make sure `~/.local/bin` is on your `PATH` (e.g. in `~/.zshrc`):

```bash
export PATH="$HOME/.local/bin:$PATH"
```
