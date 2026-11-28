#!/bin/sh
# Run every minute by the relaunch agent, which exists only while Pacer is meant to be running (a normal quit removes it).
# If Pacer is gone, macOS ended it (storage cleanup does this when the disk is nearly full), so open it again.
pgrep -x Pacer >/dev/null || open -g -b com.joshbrawley.pacer
