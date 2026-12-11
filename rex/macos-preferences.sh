#!/usr/bin/env bash
# The look of the Rex app. init.lua can't set these yet, so they go straight
# into the app's macOS preferences. Run by bootstrap.sh.
set -euo pipefail

pref() { defaults write com.superlogical.rex "$@"; }

# Theme
pref Workspace.appearance            -string dark
pref Workspace.darkThemeID           -string ink-meridian
pref Workspace.lightThemeID          -string porcelain-morning
pref Workspace.interfaceStyle        -string blendTheme
pref Workspace.cursorShadersEnabled  -bool true

# Font
pref Workspace.terminalFontName      -string "Iosevka Nerd Font Mono"
pref Workspace.terminalFontPointSize -float 13

# Tabs, panes and sidebar
pref Workspace.tabStyle              -string vertical
pref Workspace.tabIconTintMode       -string off
pref Workspace.paneDensity           -string compact
pref Workspace.sidebarPosition       -string left
pref Workspace.sidebarShowsActivity  -bool false
pref Workspace.activityGrouping      -string priority

# Agents don't rename sessions
pref rex.agents.names-sessions       -bool false
