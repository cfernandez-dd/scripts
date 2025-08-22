#!/bin/bash

tms() {
  local session
  
  # If not in tmux, handle differently
  if [ -z "$TMUX" ]; then
    # List sessions or create a new one
    session=$(tmux list-sessions -F "#{session_name}" 2>/dev/null | fzf --exit-0 --query="$1") || return
    
    # If session exists, attach to it, otherwise create it
    tmux attach-session -t "$session" 2>/dev/null || tmux new-session -s "$session"
  else
    # Already in tmux, so switch between sessions
    session=$(tmux list-sessions -F "#{session_name}" | fzf --exit-0 --query="$1") || return
    tmux switch-client -t "$session"
  fi
}

# Run the function
tms "$@"
