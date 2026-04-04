# ------------------------------------------------------------------------------
# GitButler Zsh Plugin
# ------------------------------------------------------------------------------
# A Zsh plugin for GitButler that provides CLI aliases, a Git protection shield
# to prevent accidental git commands on the gitbutler/workspace branch, and
# prompt integration for both standard Oh My Zsh themes and Powerlevel10k.
# Requires the `but` CLI to be installed (https://gitbutler.com).
# ------------------------------------------------------------------------------

if ! (( $+commands[but] )); then
  echo "[GitButler Plugin] Warning: 'but' command not found."
  return
fi

# ------------------------------------------------------------------------------
# ALIASES (GitButler CLI Shortcuts)
# ------------------------------------------------------------------------------

# Inspection
alias bst='but status'           # Show workspace state
alias bstv='but status -f -v'   # Show status with committed files and verbose output
alias bstu='but status -u'       # Show unintegrated upstream commits
alias bd='but diff'              # Show diff of current changes
alias bsh='but show'             # Show details of a commit or branch

# Branch Management
alias bb='but branch'            # List branches
alias bbl='but branch list'      # List all branches with search
alias bbn='but branch new'       # Create a new parallel branch
alias bbns='but branch new --anchor'  # Create a new stacked 
alias bbr='but branch reword'    # Rename a branch name
alias bbd='but branch delete'    # Delete a branch
alias bbm='but branch move'      # Move/restack a branch
alias bbs='but branch show'      # Show commits ahead of base for a specific branch
alias bba='but apply'            # Apply a branch to the workspace
alias bbua='but unapply'         # Unapply a branch from the workspace

# Committing
alias bcm='but commit -m'        # Commit with a message
alias bcai='but commit --ai'      # Commit with AI-generated message
alias bcc='but commit -c'        # Create a new branch and commit to it
alias bco='but commit --only'    # Commit only already-staged changes
alias bsg='but stage'            # Stage a file or hunk to a branch
alias bab='but absorb'           # Absorb changes into appropriate commits
alias buc='but uncommit'         # Uncommit changes back to unstaged area
alias bam='but amend'            # Amend a file change into a specific commit

# Remote & PR
alias bp='but push'              # Push all branches with unpushed commits
alias bpf='but push --with-force'  # Force push a branch
alias bl='but pull'              # Pull and integrate all active branches
alias blc='but pull --check'     # Preview what a pull would do
alias bpr='but pr'               # Manage pull requests
alias bprn='but pr new'          # Create a new pull request
alias bprd='but pr set-draft'    # Set a PR as draft
alias bprr='but pr set-ready'    # Set a PR as ready to review

# Commit Editing
alias brw='but reword'           # Edit a commit message
alias bsq='but squash'           # Squash commits together
alias bmv='but move'             # Move a commit or branch
alias bdc='but discard'          # Discard uncommitted changes
alias bcp='but pick'             # Cherry-pick a commit into an applied branch
alias brb='but rub'              # Combine two commits or branches

# Operation Log
alias bundo='but undo'           # Undo the last operation
alias bol='but oplog'            # Show operation history
alias bols='but oplog snapshot'  # Create an on-demand snapshot
alias bolr='but oplog restore'   # Restore to a specific snapshot

# Conflict Management
alias brs='but resolve'          # Enter conflict resolution mode
alias bmrg='but merge'           # Merge a branch into local target branch

# Auto-Assignment
alias bmk='but mark'             # Mark a branch or commit for auto-stage/commit
alias bumk='but unmark'          # Remove all marks from workspace

# Workspace
alias bgui='but gui'             # Open the GitButler GUI
alias bcl='but clean'            # Remove empty branches
alias bsu='but setup'            # Set up GitButler in current repository
alias btd='but teardown'         # Return to vanilla git branch management

# ------------------------------------------------------------------------------
# GIT PROTECTION SHIELD (Git Wrapper)
# ------------------------------------------------------------------------------
function git() {
  local current_branch=$(command git branch --show-current 2>/dev/null)

  if [[ "$current_branch" == "gitbutler/workspace" ]]; then
    local restricted_cmds=(add commit push checkout merge rebase stash cherry-pick branch)
    local cmd="$1"
    
    if (( ${restricted_cmds[(I)$cmd]} )); then
      echo "\e[33m[GitButler Protection]\e[0m Using \e[1mgit $cmd\e[0m in GitButler mode will break the structure."
      echo "Please use 'but' commands (e.g.: \e[32mbut commit, but branch new, but stage\e[0m)."

      if read -q "?Are you sure you want to continue with the standard git command? [y/N] "; then
        echo "\n"
        command git "$@"
      else
        echo "\n\e[31mOperation cancelled.\e[0m"
        return 1
      fi
    else
      command git "$@"
    fi
  else
    command git "$@"
  fi
}

# ------------------------------------------------------------------------------
# PROMPT METRICS (For Standard OMZ Themes)
# ------------------------------------------------------------------------------
function git_prompt_info() {
  local ref
  if [[ "$(command git config --get oh-my-zsh.hide-status 2>/dev/null)" != "1" ]]; then
    ref=$(command git symbolic-ref HEAD 2> /dev/null) || ref=$(command git rev-parse --short HEAD 2> /dev/null) || return 0
    local branch_name="${ref#refs/heads/}"
    
    if [[ "$branch_name" == "gitbutler/workspace" ]]; then
      if ! (( $+commands[jq] )); then echo "jq-req"; return; fi
      local status_json=$(but status --json 2>/dev/null)
      if [[ -z "$status_json" || "$status_json" == "{}" ]]; then return; fi

      # '' symbol added instead of letter 'a', placed before the number
      local parsed=$(echo -E "$status_json" | jq -r '
        (if .stacks then ([.stacks[].branches[]] | length) else 0 end) as $active |
        (if (.unassignedChanges | length > 0) or ([.stacks[] | select(has("assignedChanges")) | .assignedChanges[]] | length > 0) then "DIRTY" else "CLEAN" end) as $dirty |
        (if .stacks then ([.stacks[].branches[] | select(.branchStatus != "nothingToPush" and .branchStatus != null)] | length) else 0 end) as $pending |
        if $pending > 0 then " \($active) %F{cyan}⇡\($pending)%f|\($dirty)" else " \($active)|\($dirty)" end
      ')

      local metrics="${parsed%|*}"
      local dirty_state="${parsed#*|}"

      local dirty_suffix=""
      if [[ "$dirty_state" == "DIRTY" ]]; then
        dirty_suffix="$ZSH_THEME_GIT_PROMPT_DIRTY"
      else
        dirty_suffix="$ZSH_THEME_GIT_PROMPT_CLEAN"
      fi

      local but_prefix="${ZSH_THEME_GIT_PROMPT_PREFIX//git/but}"
      echo "${but_prefix}${metrics}${dirty_suffix}${ZSH_THEME_GIT_PROMPT_SUFFIX}"
    else
      echo "$ZSH_THEME_GIT_PROMPT_PREFIX${branch_name}$(parse_git_dirty)$ZSH_THEME_GIT_PROMPT_SUFFIX"
    fi
  fi
}

# ------------------------------------------------------------------------------
# POWERLEVEL10K PATCH
# ------------------------------------------------------------------------------
function _gitbutler_apply_p10k_patch() {
  if [[ -n "$_gitbutler_p10k_patched" ]]; then return; fi

  if (( $+functions[my_git_formatter] )); then
    functions[_original_p10k_my_git_formatter]="${functions[my_git_formatter]}"
    
    function my_git_formatter() {
      if [[ "$VCS_STATUS_LOCAL_BRANCH" == "gitbutler/workspace" ]]; then
        local status_json=$(but status --json 2>/dev/null)
        
        if [[ -n "$status_json" && "$status_json" != "{}" ]]; then
          # '' symbol added instead of letter 'a'
          local metrics=$(echo -E "$status_json" | jq -r '
            (if .stacks then ([.stacks[].branches[]] | length) else 0 end) as $active |
            (if (.unassignedChanges | length > 0) or ([.stacks[] | select(has("assignedChanges")) | .assignedChanges[]] | length > 0) then " %F{226}*%f" else "" end) as $dirty |
            (if .stacks then ([.stacks[].branches[] | select(.branchStatus != "nothingToPush" and .branchStatus != null)] | length) else 0 end) as $pending |
            if $pending > 0 then "\($active) %F{039}⇡\($pending)%f\($dirty)" else " \($active)\($dirty)" end
          ')
          
          typeset -g my_git_format="⧓ ${metrics}"
        else
          typeset -g my_git_format="⧓ ..."
        fi
        return
      fi
      
      _original_p10k_my_git_formatter "$@"
    }
    
    _gitbutler_p10k_patched=1
  fi
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _gitbutler_apply_p10k_patch
