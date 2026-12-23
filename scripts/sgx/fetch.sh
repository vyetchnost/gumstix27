# Sourced by the SGX build steps: fetch_pinned <dir> <repo> <branch> <commit>
# Fetches as little history as reaches the commit (git.ti.com does not serve partial clones),
# checks it out and removes everything else in the tree, build outputs included.
fetch_pinned() {
  local dir=$1 repo=$2 branch=$3 rev=$4 depth=1
  git config --global --add safe.directory '*'
  if [ ! -d "$dir/.git" ]; then
    git init -q "$dir"
    git -C "$dir" remote add origin "$repo"
  fi
  until git -C "$dir" cat-file -e "$rev^{commit}" 2>/dev/null; do
    [ $depth -le 4096 ] || { echo "$rev not found on $branch of $repo" >&2; return 1; }
    echo "Fetching $repo $branch (depth $depth)"
    git -C "$dir" fetch -q --depth $depth origin "+refs/heads/$branch:refs/remotes/origin/pin"
    depth=$((depth * 4))
  done
  git -C "$dir" checkout -q -f "$rev"
  git -C "$dir" clean -q -ffdx
}
