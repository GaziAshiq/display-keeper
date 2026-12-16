#!/bin/zsh
# Build DisplayKeeper, install it for the current user, and start it.
# Safe to re-run: it rebuilds, replaces the binary and restarts the agent.
set -euo pipefail
cd "${0:A:h}/.."

LABEL=com.ashiq.display-keeper
BIN_DIR=$HOME/.local/bin
CONFIG_DIR=$HOME/.config/display-keeper
AGENT=$HOME/Library/LaunchAgents/$LABEL.plist
uid=$(id -u)

command -v swift >/dev/null || { echo "swift not found: run 'xcode-select --install' first"; exit 1; }
[[ -x /opt/homebrew/bin/betterdisplaycli ]] || echo "warning: /opt/homebrew/bin/betterdisplaycli missing (brew install waydabber/betterdisplay/betterdisplaycli)"

swift build -c release
mkdir -p $BIN_DIR $CONFIG_DIR ${AGENT:h}
install -m 755 .build/release/display-keeper $BIN_DIR/display-keeper

# Keep an existing config; otherwise start from the example.
[[ -f $CONFIG_DIR/config.json ]] || cp config.example.json $CONFIG_DIR/config.json

# Retire older versions of this tool if present.
for old in com.ashiq.display-rgb-fix com.ashiq.display-rgb-watcher; do
  if [[ -f $HOME/Library/LaunchAgents/$old.plist ]]; then
    launchctl bootout gui/$uid/$old 2>/dev/null || true
    rm $HOME/Library/LaunchAgents/$old.plist
    echo "removed old agent $old"
  fi
done
rm -f $BIN_DIR/display-rgb-watcher

sed "s|__HOME__|$HOME|g" $LABEL.plist.template > $AGENT
launchctl bootout gui/$uid/$LABEL 2>/dev/null || true
# bootout returns before the agent is fully gone; bootstrap too early fails with error 5.
for _ in {1..20}; do launchctl print gui/$uid/$LABEL >/dev/null 2>&1 || break; sleep 0.5; done
launchctl bootstrap gui/$uid $AGENT
echo "DisplayKeeper installed and running."
echo "Logs: log stream --predicate 'subsystem == \"$LABEL\"'"
