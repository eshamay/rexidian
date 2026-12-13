# mdv: open a Markdown file in Rexidian, in a split to the right of this pane.
#
# Source it from your shell rc:
#   source /path/to/rexidian/rex/mdv.sh
#
# Usage: mdv FILE [--ratio N]
mdv() {
  if [ -z "$1" ]; then
    echo "usage: mdv FILE [--ratio N]" >&2
    return 2
  fi
  if [ -z "$REX_BLOCK" ]; then
    echo "mdv: not in a Rex pane (REX_BLOCK is unset); running rexidian here" >&2
    rexidian "$1"
    return
  fi
  file=$1
  shift
  rex split -b "$REX_BLOCK" --split=right --label "md: ${file##*/}" "$@" -- rexidian "$file"
}
