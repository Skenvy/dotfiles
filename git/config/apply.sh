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

# EVAL_ONLY defaults to FALSE
#     If EVAL_ONLY is set to TRUE, the script exits with the result of comparing
#     the existing and target state as either a 0 exit code for no difference,
#     or an exit code of 1 if any difference is found. This exits before any of
#     the verbose messaging or writing the diff or overwriting the global config
#     to provide a way to indicate when this script should be manually run, if
#     automatic runs aren't your vibe.
EVAL_ONLY="${EVAL_ONLY:-FALSE}"

################################################################################
# Our standard bash compat check
THIS_SCRIPT_DIR="$(dirname "${BASH_SOURCE[0]}")"
source $THIS_SCRIPT_DIR/../../bin/system-bash-compat
################################################################################

GITCONFIG="$(realpath "$THIS_SCRIPT_DIR/../../.gitconfig")"
GITCONFIG_HOME="$(realpath ~/.gitconfig)"
GITCONFIG_BASE="$GITCONFIG.base"
GITCONFIG_DIFF="$GITCONFIG.diff"

[[ "$GITCONFIG" == "$GITCONFIG_HOME" ]] && TEST="" || TEST="TRUE"

##### git config --file "$GITCONFIG" --list --includes
# This can be used to retrieve a full global scope config list, that follows
# resolved include paths (depending on any "includeif" conditionals also).
# "--global" as a flag instructs git to use our ~/.gitconfig -- we substitute
# that here for using '--file "$GITCONFIG"' as either our intended target or
# as a test target.

# Visually obvious warning that ignores "EVAL_ONLY" if you're not in home...
# You should only see this if you aren't running this in home as the resolved
# file, OR in home as the symlinked file -- as ~/git/config/apply.sh either way.
if [[ -n "$TEST" ]]; then
  echo "⚠️  ⚠️  ⚠️  TEST DETECTED (you're not in $HOME) ⚠️  ⚠️  ⚠️"
  echo "⚠️  ⚠️  ⚠️  Home's gitconfig is $GITCONFIG_HOME"
  echo "⚠️  ⚠️  ⚠️  Here's gitconfig is $GITCONFIG"
  echo >&2 # Newline
fi

# If we're running this for the first time, or not in home, or for any other
# reason we happen to be missing this non-checked-in file, we need to check
# that it exists first.
capture-global-state(){
  if [[ -f "$GITCONFIG" ]]; then
    echo "$(git config --file "$GITCONFIG" --list --includes)"
  else
    echo ""
  fi
}

# Base config is checked in and should always exist...
capture-base-state(){
  echo "$(git config --file "$GITCONFIG_BASE" --list --includes)"
}

capture-base-state-sans-includes(){
  echo "$(capture-base-state)" | grep -v "^include\." | grep -v "^includeif\."
}

capture-base-state-only-includes(){
  echo "$(capture-base-state)" | grep -e "^include\." -e "^includeif\."
}

# Step 1: Read and store the existing state of ~/.gitconfig
EXISTING_STATE="$(capture-global-state | sort)"

# Step 2: Capture base state, dropping includes, _AFTER_ following them!
TARGET_STATE="$(capture-base-state-sans-includes | sort)"

# Step 3: Compare the states
if [ "$EXISTING_STATE" != "$TARGET_STATE" ]; then
  if [[ "$EVAL_ONLY" == "TRUE" ]]; then
    eval "$SAVED_OPTS"
    exit 1
  fi
  # Step 4: Write the differing pieces from EXISTING_STATE to a diff file
  echo "Diff: \"< Existing state\" --- \"> Target state\"" > "$GITCONFIG_DIFF"
  set +e
  diff <(echo "$EXISTING_STATE") <(echo "$TARGET_STATE") >> "$GITCONFIG_DIFF"
  set -e
  # If you for some reason are doing this in a directory that's a subfolder of
  # a $HOME that is not your $HOME but one that your $HOME is a partial match of
  # then this will result in these replacements leaving the unmatched portion in
  # after the ~ and before the first / -- I'm going to just ignore this problem.
  echo "⚠️  WARNING: ${GITCONFIG/#$HOME/\~} has diverged from the target!" >&2
  echo "⚠️  Differences saved to: ${GITCONFIG_DIFF/#$HOME/\~}" >&2
  echo "⚠️  Please review and merge any necessary custom settings." >&2
  echo "⚠️  Put config you want to save in ${GITCONFIG_BASE/#$HOME/\~}" >&2
  echo "⚠️  Or in any of the downstream inclusions:" >&2
  _base_dir="$(dirname $GITCONFIG_BASE)"
  echo "$(capture-base-state-only-includes)" | while IFS= read -r line; do
    (
      shopt -s extglob &&
      includes="$(realpath "$_base_dir/${line//include?(if).path=/}")" &&
      echo "⚠️    * ${includes/#$HOME/\~}"
    )
  done
  echo >&2 # Newline
  cat "$GITCONFIG_DIFF" >&2
  echo >&2 # Newline
  echo "⚠️  Now applying the target state to ${GITCONFIG/#$HOME/\~}"
  # Step 5: Empty ~/.gitconfig to get a clean slate
  > "$GITCONFIG"
  # Step 6: Write the target global state to $GITCONFIG
  # This establishes what the default configuration should be
  echo "$TARGET_STATE" | while IFS='=' read -r key value; do
    git config --file "$GITCONFIG" "$key" "$value"
  done
  echo "✅  Finished applying the target state to ${GITCONFIG/#$HOME/\~}"
  # If this is used in tandem with a bashrc that uses __GITCONFIG_APPLICABLE,
  # to signal that this should be run, make sure to 0 it here on running this
  __GITCONFIG_APPLICABLE=0
else
  if [[ "$EVAL_ONLY" == "TRUE" ]]; then
    eval "$SAVED_OPTS"
    exit 0
  fi
  echo "✅  ${GITCONFIG/#$HOME/\~} is in sync with the target config."
fi

# Restore original shell options
eval "$SAVED_OPTS"
