# The developer mode's tools: what the installer's screen offers and what
# milvagoos-install --dev-tools takes. Sourced by both (bash) and by
# milvagoos-provision (sh), which installs them.
# One tool a line: COLUMN ID TICKED MB LABEL
#   COLUMN  where the screen shows it (three columns); 0: not a tick box
#   ID      its name; "-" is a heading, whose label is the name of a text of
#           strings.sh; "engine" is the place of the container engine's list
#   TICKED  1: part of --developer alone, and ticked on the screen
#   MB      to download, measured on 2026-12-21: shown, never computed with
# podman and docker are one choice, never both: a list on the screen.
# Always there with the developer mode, hence not listed: the terminal, git,
# the SSH client, curl and the developer box (milvagoos-box).
dev_tools='
1 -        - -    L_DV_EDITORS
1 code     1 114  Visual Studio Code
1 vim      1 9    Vim
1 neovim   1 7    Neovim
1 -        - -    L_DV_LANGUAGES
1 c        1 115  C / C++ · gcc, gdb, cmake
1 python   1 11   Python · venv, pip, pipx
1 node     1 45   Node.js 24 · npm
1 go       1 49   Go
1 rust     1 166  Rust · cargo
1 java     1 127  Java · OpenJDK 21
1 dotnet   1 252  .NET 10 SDK
2 -        - -    L_DV_CONTAINERS
2 engine   - -    -
0 podman   1 49   Podman
0 docker   0 103  Docker
2 -        - -    L_DV_KUBERNETES
2 kubectl  1 10   kubectl
2 helm     1 20   Helm
2 k9s      1 44   k9s
2 k3s      0 81   L_DV_K3S
2 -        - -    L_DV_DATA
2 db       1 16   psql, mariadb, redis-cli, sqlite3
2 shell    1 6    tmux, ripgrep, fd, fzf, jq, htop, make
3 -        - -    L_DV_CLOUD
3 opentofu 1 35   OpenTofu
3 ansible  1 32   Ansible
3 aws      1 21   AWS CLI
3 azure    1 62   Azure CLI
3 gcloud   1 87   Google Cloud CLI
3 gh       1 7    GitHub CLI
3 -        - -    L_DV_AI
3 aicli    1 -    L_DV_AICLI
3 ollama   1 1700 Ollama
'
# What --developer alone installs.
dev_default() { echo "$dev_tools" | awk '$3 == 1 { printf "%s%s", (n++ ? " " : ""), $2 }'; }
# dev_known ID: succeeds for a tool's name.
dev_known() { echo "$dev_tools" | awk -v id="$1" '$2 == id && id != "-" && id != "engine" { found = 1 } END { exit !found }'; }
