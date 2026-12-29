#!/bin/sh

#
# ansible-vault-merge: helper script for merging changes in ansible-vault file
#

PROGNAME=$(basename "$0")

usage() {
    cat <<USAGE
usage: ${PROGNAME} [OPTION]... [--] BASE CURRENT OTHER [LOCATION]

  -h, --help Display this help
USAGE
}

# git only treats exit codes up to 128 as a conflict; CURRENT is still encrypted here
die() {
    echo "${PROGNAME}: ${LOCATION}: $*" >&2
    exit 1
}

while test $# -gt 0; do
    case $1 in
        --help|-h)
            usage
            exit 0
            ;;
        --)
            shift 1
            break
            ;;
        -*)
            echo "${PROGNAME}: unknown option $1" >&2
            usage >&2
            exit 1
            ;;
        *)
            # probably the first positional argument
            break
    esac
done

if test $# -lt 3; then
    echo "${PROGNAME}: not enough arguments" >&2
    usage >&2
    exit 1
fi

BASE=$1
CURRENT=$2
OTHER=$3
LOCATION=${4:-$CURRENT}

echo "ansible-vault-merge ${LOCATION}"

# Plaintext only ever lives in here (mode 0700, RAM-backed where available), never in
# the worktree, where git would pick it up after a failed merge.
WORKDIR=$(mktemp -d "${XDG_RUNTIME_DIR:-${TMPDIR:-/tmp}}/ansible-vault-merge.XXXXXX") \
    || die "cannot create a temporary directory"
trap 'rm -rf "$WORKDIR"' EXIT
trap 'exit 1' HUP INT TERM

decrypt() {
    if test -s "$1"; then
        ansible-vault decrypt --output "$2" -- "$1" > /dev/null
    else
        # git passes an empty BASE when both sides added the file
        : > "$2"
    fi
}

# keeps the file name, so the editor detects the file type
mkdir "$WORKDIR/merged" || die "cannot create a temporary directory"
MERGED=$WORKDIR/merged/$(basename -- "$LOCATION")

decrypt "$BASE" "$WORKDIR/base" || die "cannot decrypt the common ancestor"
decrypt "$CURRENT" "$MERGED" || die "cannot decrypt the current version"
decrypt "$OTHER" "$WORKDIR/other" || die "cannot decrypt the other version"

git merge-file -L CURRENT -L BASE -L OTHER "$MERGED" "$WORKDIR/base" "$WORKDIR/other"
conflicts=$?
test $conflicts -le 127 || die "git merge-file failed"

if test $conflicts -gt 0; then
    echo "Merge conflict; opening editor to resolve." >&2
    # unquoted: EDITOR may contain arguments
    ${EDITOR:-vi} "$MERGED" || die "editor failed, conflict not resolved"
    if grep -qE '^(<<<<<<< CURRENT|\|\|\|\|\|\|\| BASE|=======|>>>>>>> OTHER)$' "$MERGED"; then
        die "conflict markers left, not resolved"
    fi
fi

# Keep the vault ID of the current version. The configured default identity may be a
# different one, readable by other people.
VAULT_ID=$(head -n 1 "$CURRENT" | cut -s -d ';' -f 4)
ansible-vault encrypt ${VAULT_ID:+"--encrypt-vault-id=$VAULT_ID"} \
    --output "$WORKDIR/encrypted" "$MERGED" > /dev/null \
    || die "cannot encrypt the merge result"
cat "$WORKDIR/encrypted" > "$CURRENT" || die "cannot write the merge result"
