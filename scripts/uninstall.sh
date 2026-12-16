#!/bin/zsh
# Stop DisplayKeeper and remove it. Keeps ~/.config/display-keeper unless --purge.
set -u
LABEL=com.ashiq.display-keeper
launchctl bootout gui/$(id -u)/$LABEL 2>/dev/null
rm -f $HOME/Library/LaunchAgents/$LABEL.plist $HOME/.local/bin/display-keeper
[[ ${1:-} == --purge ]] && rm -rf $HOME/.config/display-keeper
echo "DisplayKeeper removed."
