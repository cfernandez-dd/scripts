#!/bin/bash

set -e

usage() {
    echo "Usage: $0 [--cleanup] <branch-name> [base-branch]"
    echo "  --cleanup: Remove all worktrees and their branches"
    echo "  branch-name: Name for the new branch and worktree"
    echo "  base-branch: Base branch to create from (default: main)"
    exit 1
}

# Check for cleanup flag
if [ "$1" = "--cleanup" ]; then
    CLEANUP_MODE=true
else
    CLEANUP_MODE=false
fi

if [ "$CLEANUP_MODE" = false ] && [ $# -lt 1 ]; then
    usage
fi

if [ "$CLEANUP_MODE" = false ]; then
    BRANCH_NAME="$1"
    BASE_BRANCH="${2:-main}"
fi

if ! git rev-parse --git-dir > /dev/null 2>&1; then
    echo "Error: Not in a git repository"
    exit 1
fi

REPO_ROOT="$(git rev-parse --show-toplevel)"
REPO_NAME="$(basename "${REPO_ROOT}")"
PARENT_DIR="$(dirname "${REPO_ROOT}")"
WORKTREES_DIR="${PARENT_DIR}/${REPO_NAME}-worktrees"

# Handle cleanup mode
if [ "$CLEANUP_MODE" = true ]; then
    echo "Cleaning up all worktrees..."
    
    # List all worktrees (excluding the main worktree)
    WORKTREES=$(git worktree list --porcelain | grep "^worktree" | cut -d' ' -f2 | grep -v "^${REPO_ROOT}$" || true)
    
    if [ -z "$WORKTREES" ]; then
        echo "No worktrees found to clean up."
    else
        for WORKTREE in $WORKTREES; do
            WORKTREE_BRANCH=$(git worktree list --porcelain | grep -A1 "^worktree ${WORKTREE}$" | grep "^branch" | cut -d' ' -f2 | sed 's|refs/heads/||')
            
            # Kill tmux session if it exists
            if tmux has-session -t "${WORKTREE_BRANCH}" 2>/dev/null; then
                echo "Killing tmux session: ${WORKTREE_BRANCH}"
                tmux kill-session -t "${WORKTREE_BRANCH}"
            fi
            
            echo "Removing worktree: ${WORKTREE}"
            git worktree remove --force "${WORKTREE}" 2>/dev/null || true
            
            # Delete the branch if it exists
            if git show-ref --verify --quiet "refs/heads/${WORKTREE_BRANCH}"; then
                echo "Deleting branch: ${WORKTREE_BRANCH}"
                git branch -D "${WORKTREE_BRANCH}" 2>/dev/null || true
            fi
        done
    fi
    
    # Clean up the worktrees directory if it exists and is empty
    if [ -d "${WORKTREES_DIR}" ]; then
        rmdir "${WORKTREES_DIR}" 2>/dev/null || echo "Worktrees directory not empty or could not be removed"
    fi
    
    # Prune any stale worktree references
    git worktree prune
    
    echo "Cleanup complete!"
    exit 0
fi

WORKTREE_PATH="${WORKTREES_DIR}/${BRANCH_NAME}"

# Get the relative path from repo root to current directory
CURRENT_DIR="$(pwd)"
RELATIVE_PATH="${CURRENT_DIR#${REPO_ROOT}}"
RELATIVE_PATH="${RELATIVE_PATH#/}"  # Remove leading slash if present

if [ ! -d "${WORKTREES_DIR}" ]; then
    echo "Creating worktrees directory: ${WORKTREES_DIR}"
    mkdir -p "${WORKTREES_DIR}"
fi

if git show-ref --verify --quiet "refs/heads/${BRANCH_NAME}"; then
    echo "Error: Branch '${BRANCH_NAME}' already exists"
    exit 1
fi

if [ -d "${WORKTREE_PATH}" ]; then
    echo "Error: Worktree directory '${WORKTREE_PATH}' already exists"
    exit 1
fi

echo "Creating worktree '${WORKTREE_PATH}' with branch '${BRANCH_NAME}' from '${BASE_BRANCH}'..."
git worktree add -b "${BRANCH_NAME}" "${WORKTREE_PATH}" "${BASE_BRANCH}"

if tmux has-session -t "${BRANCH_NAME}" 2>/dev/null; then
    echo "Tmux session '${BRANCH_NAME}' already exists. Attaching..."
    tmux attach-session -t "${BRANCH_NAME}"
else
    # Determine the target directory (worktree path + relative path)
    TARGET_DIR="${WORKTREE_PATH}"
    if [ -n "${RELATIVE_PATH}" ]; then
        TARGET_DIR="${WORKTREE_PATH}/${RELATIVE_PATH}"
    fi
    
    echo "Creating tmux session '${BRANCH_NAME}' in directory: ${TARGET_DIR}"
    tmux new-session -d -s "${BRANCH_NAME}" -c "${TARGET_DIR}"
    
    tmux send-keys -t "${BRANCH_NAME}" "claude" C-m
    
    tmux attach-session -t "${BRANCH_NAME}"
fi