# Windows is shebangless
# ~

# This script is used to read and apply the git config settings configured by
# the ~/.gitconfig.base and write them to ~/.gitconfig. See the adjacent README
# for a thorough explanation of "why" we managed ~/.gitconfig this way.

# You can evaluate the state (with inclusions) with --global or --file e.g.
# git config --global --list --includes ## OR
# git config --file ~/.gitconfig.base --list --includes

# Save current shell options
$SAVED_ERROR_ACTION = $ErrorActionPreference

$ErrorActionPreference = "Stop"

################################################################################
# Get script directory
$THIS_SCRIPT_DIR = Split-Path -Parent $MyInvocation.MyCommand.Path
# There is no powershell compat checking script (yet?)
################################################################################

$GITCONFIG = Join-Path $THIS_SCRIPT_DIR "..\\..\\.gitconfig"
$GITCONFIG_BASE = "$GITCONFIG.base"
$GITCONFIG_DIFF = "$GITCONFIG.diff"

# This can be used to retrieve a full global scope config list.
# It drops the global scope prefix, so the lines after can just be run!
function Capture-GlobalState {
    git config --global --list --includes
}

function Capture-GlobalStateSansIncludes {
    Capture-GlobalState | Where-Object { $_ -notmatch "^include\." -and $_ -notmatch "^includeif\." }
}

function Capture-BaseState {
    git config --file "$GITCONFIG_BASE" --list --includes
}

function Capture-BaseStateSansIncludes {
    Capture-BaseState | Where-Object { $_ -notmatch "^include\." -and $_ -notmatch "^includeif\." }
}

# Step 1: Read and store the existing state of ~/.gitconfig
$EXISTING_STATE = (Capture-GlobalState | Sort-Object) -join "`n"

# Step 2: Capture base state, dropping includes, _AFTER_ following them!
$TARGET_STATE = (Capture-BaseStateSansIncludes | Sort-Object) -join "`n"

# WIP >>>

# Step 4: Empty ~/.gitconfig to get a clean slate
Remove-Item $GITCONFIG # Windows is not happy if it's just an empty file.. so completely remove it

# Step 5: Write the captured global state to ~/.gitconfig (the "base" state)
# This establishes what the default configuration should be
$TARGET_STATE -split "`n" | ForEach-Object {
    if ($_ -match "^(.+?)=(.*)$") {
        $key = $matches[1]
        $value = $matches[2]
        # If you are getting errors, it is highly likely from escape sequence shenanigans
        git config --file $GITCONFIG $key $value
    }
}

# Step 6: Compare the states
if ($EXISTING_STATE -ne $TARGET_STATE) {
    # Step 7: Write the differing pieces from EXISTING_STATE to a diff file
    "Diff ~ < Prior state --- > Target state" | Out-File $GITCONFIG_DIFF
    $PRIOR_OBJ = $EXISTING_STATE -split "`n" | Sort-Object
    $TARGET_OBJ = $TARGET_STATE -split "`n" | Sort-Object
    Compare-Object $PRIOR_OBJ $TARGET_OBJ | Out-File $GITCONFIG_DIFF -Append
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $WARNSIGN = [char]::ConvertFromUtf32(0x26A0)
    Write-Host "$WARNSIGN  WARNING: Git config has diverged from the managed configuration!"
    Write-Host "$WARNSIGN  Differences saved to: $GITCONFIG_DIFF"
    Write-Host "$WARNSIGN  Please review and merge any necessary custom settings."
    Write-Host ""
    Get-Content $GITCONFIG_DIFF
} else {
    $TICK = [char]::ConvertFromUtf32(0x2705)
    Write-Host "$TICK  Git config is in sync with managed configuration"
}

# Restore original PowerShell preferences
$ErrorActionPreference = $SAVED_ERROR_ACTION
