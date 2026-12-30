# ~/.bashrc: executed by bash(1) for non-login shells.
# see /usr/share/doc/bash/examples/startup-files (in the package bash-doc)
# for examples

# If not running interactively, don't do anything
case $- in
    *i*) ;;
      *) return;;
esac

# check the window size after each command and, if necessary,
# update the values of LINES and COLUMNS.
shopt -s checkwinsize

# set variable identifying the chroot you work in (used in the prompt below)
if [ -z "${debian_chroot:-}" ] && [ -r /etc/debian_chroot ]; then
    debian_chroot=$(cat /etc/debian_chroot)
fi

# enable color support of ls (eza überschreibt den Alias weiter unten, falls installiert)
if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
fi

if [ -f ~/.bash_aliases ]; then
    . ~/.bash_aliases
fi

# enable programmable completion features
if ! shopt -oq posix; then
  if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
  elif [ -f /etc/bash_completion ]; then
    . /etc/bash_completion
  fi
fi

# ===== Prompt =====
# Ozean-Prompt: janbah hellblau, thinkpad cyan, Pfad schaumweiß
PS1='\[\e[38;2;127;180;217m\]\u\[\e[38;2;232;241;248m\]@\[\e[38;2;86;182;194m\]\h\[\e[38;2;232;241;248m\]:\[\e[38;2;245;201;123m\]\w\[\e[0m\]\$ '
PROMPT_DIRTRIM=2

# ===== Verlauf =====
HISTSIZE=100000
HISTFILESIZE=100000
HISTCONTROL=ignoreboth:erasedups   # keine Duplikate, Befehle mit Leerzeichen davor werden nicht gespeichert
shopt -s histappend                # mehrere Terminals überschreiben sich nicht gegenseitig
# Befehle sofort in den Verlauf schreiben (nicht erst beim Schließen des Terminals)
PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}"

# ===== Editor =====
# export ist wichtig, sonst sehen git & Co. die Variable nicht
export EDITOR=vim
export VISUAL=vim

# ===== Vim-Modus =====
# Steht auch in ~/.inputrc, hier zusätzlich, damit fzf unten
# seine Tasten (Strg+R, Strg+T, Alt+C) für den Vim-Modus einrichtet.
set -o vi
# Alt+h tippt ~/
bind -m vi-insert '"\eh": "~/"'
# Pfeil hoch/runter (Verlaufssuche) und Tab-Verhalten stehen in ~/.inputrc

# ===== Navigation =====
CDPATH=.:$HOME

# ===== Redmine =====
export REDMINE_URL="https://issues.saltation.de"
export REDMINE_API_KEY="$(secret-tool lookup service redmine 2>/dev/null)"

# ===== .NET / NuGet =====
# Paket: GitLab-NuGet-Credentials nur für den Aufruf aus dem Keyring laden
paket() {
  NUGET_GITLAB_USER="jbahlmann" \
  NUGET_GITLAB_TOKEN="$(secret-tool lookup service gitlab-nuget user janbah)" \
  dotnet paket "$@"
}

# NuGet-Publish: GitLab-Token nur für den Aufruf aus dem Keyring laden
publish_nuget() {
  NUGET_GITLAB_TOKEN="$(secret-tool lookup service gitlab-nuget-push user janbah)" \
  ./publish_nuget.sh "$@"
}

# ===== nvm =====
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# ===== Tools =====
alias bat=batcat
alias fd=fdfind
if command -v eza >/dev/null; then
  alias ls='eza --icons=auto'
  alias lt='eza --tree --level=2 --icons=auto'
fi

command -v lazygit >/dev/null && alias lg=lazygit

# yazi über "y" starten: beim Beenden landet die Shell im zuletzt besuchten Ordner
function y() {
	local tmp cwd; tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
	command yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" || builtin true
	command rm -f -- "$tmp"
}

# ===== fzf, zoxide & direnv (am Ende, nach set -o vi) =====
command -v fzf    >/dev/null && eval "$(fzf --bash)"
command -v zoxide >/dev/null && eval "$(zoxide init bash)"
# direnv: lädt/entlädt .envrc beim Betreten/Verlassen eines Ordners
command -v direnv >/dev/null && eval "$(direnv hook bash)"

# ===== SSH-Host per fzf wählen =====
# Host aus ~/.ssh/config per fzf wählen und verbinden
s() {
    local host
    host=$(awk '/^Host /{for (i=2; i<=NF; i++) if ($i !~ /[*?]/) print $i}' ~/.ssh/config | sort -u | fzf --height 40% --reverse) || return
    ssh "$host"
}
. "$HOME/.cargo/env"

# Wert eines Schlüssels aus einem Abschnitt der pg_service.conf: _db_conf <datei> <service> <schlüssel>
_db_conf() {
    awk -v s="[$2]" -v k="$3=" '$0 == s { f = 1; next } /^\[/ { f = 0 } f && index($0, k) == 1 { print substr($0, length(k) + 1); exit }' "$1"
}

# SSH-Tunnel für einen Service, falls der lokale Port frei ist: _db_tunnel <datei> <service> <port> <präfix>
# Setzt sock der aufrufenden Funktion, wenn ein Tunnel aufgebaut wurde. Optionale Kommentarzeilen
# im Service-Eintrag (libpq ignoriert sie): #ssh=<ssh-alias|none> (Default: Service-Name),
# #remote=<host:port> auf dem Server (Default: localhost:5432).
_db_tunnel() {
    local ssh_host remote
    ssh_host=$(_db_conf "$1" "$2" "#ssh")
    remote=$(_db_conf "$1" "$2" "#remote")
    [[ $ssh_host == none ]] && return 0
    [[ -n $(ss -Hltn "sport = :$3") ]] && return 0
    sock="${XDG_RUNTIME_DIR:-/tmp}/$4-$2-$$.sock"
    ssh -fNM -S "$sock" -o ControlPersist=no -o ExitOnForwardFailure=yes \
        -L "$3:${remote:-localhost:5432}" "${ssh_host:-$2}" || { sock=; return 1; }
}

# Datenbank aus ~/.pg_service.conf per fzf wählen, SSH-Tunnel aufbauen, pgcli starten.
# Passwort aus dem Keyring (service pg db <name>); ist der Port schon belegt, wird der
# vorhandene Tunnel mitbenutzt und am Ende nur ein selbst aufgebauter geschlossen.
db() {
    local conf=~/.pg_service.conf svc port opts sock= pw
    svc=${1:-$(sed -n 's/^\[\(.*\)\]$/\1/p' "$conf" | fzf --height 40% --reverse)} || return
    [[ -n $svc ]] || return
    port=$(_db_conf "$conf" "$svc" port)
    # pgcli ignoriert options= im Service-Eintrag, libpq liest es aber aus PGOPTIONS.
    opts=$(_db_conf "$conf" "$svc" options)
    if [[ -z $port ]]; then echo "db: kein Eintrag mit port für '$svc' in $conf" >&2; return 1; fi

    _db_tunnel "$conf" "$svc" "$port" db || return

    pw=$(secret-tool lookup service pg db "$svc" 2>/dev/null)
    if [[ -n $pw ]]; then
        PGOPTIONS=$opts PGPASSWORD=$pw pgcli "service=$svc"
    else
        PGOPTIONS=$opts pgcli "service=$svc"
    fi

    if [[ -n $sock ]]; then ssh -S "$sock" -O exit "$svc" 2>/dev/null; fi
}

# dbdump [svc] [zielverzeichnis]: Dump der Service-DB über SSH-Tunnel im Custom-Format,
# Default-Ziel ~/Backups. Tunnel und Passwort wie bei db; Datei nur für den User lesbar.
dbdump() {
    local conf=~/.pg_service.conf svc port sock= pw out
    svc=${1:-$(sed -n 's/^\[\(.*\)\]$/\1/p' "$conf" | fzf --height 40% --reverse)} || return
    [[ -n $svc ]] || return
    port=$(_db_conf "$conf" "$svc" port)
    if [[ -z $port ]]; then echo "dbdump: kein Eintrag mit port für '$svc' in $conf" >&2; return 1; fi
    out="${2:-$HOME/Backups}/$svc-$(date +%F_%H%M).dump"
    mkdir -p "${out%/*}" || return

    _db_tunnel "$conf" "$svc" "$port" dbdump || return

    pw=$(secret-tool lookup service pg db "$svc" 2>/dev/null)
    (umask 077; PGPASSWORD=$pw pg_dump "service=$svc" -Fc -f "$out") \
        && echo "Dump: $out ($(du -h "$out" | cut -f1))"

    if [[ -n $sock ]]; then ssh -S "$sock" -O exit "$svc" 2>/dev/null; fi
}

# dbpw <ssh-host> <domain>, z. B. dbpw cb-dev mein-cashback-stage.saltation.de
dbpw() {
  scp -qO "$1:/var/www/dotnet/$2/appsettings.json" /dev/stdout \
    | jq -er '.AppSettings.Database.Password' | tr -d '\n' | wl-copy \
    && echo "DB-Passwort für $2 in der Zwischenablage"
}

# dbpw-store <svc> <domain>: DB-Passwort vom Server in den Keyring, unter dem Schema von db
# <svc> = Eintrag in ~/.pg_service.conf = SSH-Alias, z. B. dbpw-store mgs-stage <domain>
dbpw-store() {
  local pw
  pw=$(scp -qO "$1:/var/www/dotnet/$2/appsettings.json" /dev/stdout \
    | jq -er '.AppSettings.Database.Password') || { echo "Passwort für $2 nicht gelesen" >&2; return 1; }
  [ -n "$pw" ] || { echo "Passwort für $2 ist leer" >&2; return 1; }
  printf '%s' "$pw" | secret-tool store --label="Postgres $1" service pg db "$1" \
    && echo "DB-Passwort für $1 im Keyring"
}

# dbpw-get <svc>: DB-Passwort aus dem Keyring in die Zwischenablage, z. B. dbpw-get mgs-stage
dbpw-get() {
  local pw
  pw=$(secret-tool lookup service pg db "$1") && [ -n "$pw" ] \
    || { echo "Kein Keyring-Eintrag für $1" >&2; return 1; }
  printf '%s' "$pw" | wl-copy && echo "DB-Passwort für $1 in der Zwischenablage"
}
