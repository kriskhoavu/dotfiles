#!/bin/bash
# Memory used percentage for the tmux status bar.
# memory_pressure reports the free percentage (cached files count as free),
# so used = 100 - free.
/usr/bin/memory_pressure 2>/dev/null | awk -F': ' '/free percentage/{gsub(/%/,"",$2); print 100 - $2}'
