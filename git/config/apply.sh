#!/bin/bash
# Although this is shebanged we leave .sh to differentiate from an adjacent .ps1

# This script is used to read and apply the git config settings configured by
# the ~/.gitconfig.base and write them to ~/.gitconfig. See the adjacent README
# for a thorough explanation of "why" we managed ~/.gitconfig this way.

# You can evaluate the state (with inclusions) with --global or --file e.g.
# git config --global --list --includes ## OR
# git config --file ~/.gitconfig.base --list --includes

# Save current shell options
SAVED_OPTS=$(set +o)

set -eu

################################################################################
# Our standard bash compat check
THIS_SCRIPT_DIR="$(dirname "${BASH_SOURCE[0]}")"
source $THIS_SCRIPT_DIR/../../bin/system-bash-compat
################################################################################

GITCONFIG="$THIS_SCRIPT_DIR/../../.gitconfig"
GITCONFIG_BASE="$GITCONFIG.base" # Not used here, just decorative..
GITCONFIG_DIFF="$GITCONFIG.diff"

# This can be used to retrieve a full global scope config list.
# It drops the global, cutting on tabs, so the lines after can just be run!
capture-global-state(){
  echo "$(git config --global --list --includes)"
}

capture-global-state-sans-includes(){
  echo "$(capture-global-state)" | grep -v "^include\." | grep -v "^includeif\."
}

capture-base-state(){
  echo "$(git config --file "$GITCONFIG_BASE" --list --includes)"
}

capture-base-state-sans-includes(){
  echo "$(capture-base-state)" | grep -v "^include\." | grep -v "^includeif\."
}

# Step 1: Read and store the existing state of ~/.gitconfig
EXISTING_STATE="$(capture-global-state | sort)"

# Step 2: Capture base state, dropping includes, _AFTER_ following them!
TARGET_STATE="$(capture-base-state-sans-includes | sort)"

# WIP >>>

# Step 4: Empty ~/.gitconfig to get a clean slate
> "$GITCONFIG"

# Step 5: Write the 2nd captured global state to ~/.gitconfig (the "base" state)
# This establishes what the default configuration should be
echo "$TARGET_STATE" | while IFS='=' read -r key value; do
  git config --file "$GITCONFIG" "$key" "$value"
done

# Step 6: Compare the states
if [ "$EXISTING_STATE" != "$TARGET_STATE" ]; then
  # Step 7: Write the differing pieces from EXISTING_STATE to a diff file
  echo "Diff ~ < Prior state --- > Target state" > "$GITCONFIG_DIFF"
  set +e
  diff <(echo "$EXISTING_STATE") <(echo "$TARGET_STATE") >> "$GITCONFIG_DIFF"
  set -e
  echo "⚠️  WARNING: Git config has diverged from managed configuration!" >&2
  echo "⚠️  Differences saved to: $GITCONFIG_DIFF" >&2
  echo "⚠️  Please review and merge any necessary custom settings." >&2
  echo >&2 # Newline
  cat "$GITCONFIG_DIFF" >&2
else
  echo "✅  Git config is in sync with managed configuration"
fi

# Restore original shell options
eval "$SAVED_OPTS"
