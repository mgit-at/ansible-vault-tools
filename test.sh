#!/bin/sh

#
# Tests the git integration in a scratch repository, needs git, gpg and ansible-vault
#

# shellcheck disable=SC2016  # $ANSIBLE_VAULT is the file header, not a variable
set -eu

SRC=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
trap 'gpgconf --kill all 2> /dev/null || :; rm -rf "$TMP"' EXIT

# independent of the user's git and ansible configuration
export HOME="$TMP" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GNUPGHOME="$TMP/gnupg" XDG_RUNTIME_DIR="$TMP/run"
unset ANSIBLE_CONFIG ANSIBLE_VAULT_PASSWORD_FILE ANSIBLE_VAULT_IDENTITY_LIST 2>/dev/null || :
mkdir "$TMP/run"
mkdir -m 700 "$TMP/gnupg"

fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }

git init -q -b main "$TMP/repo"
cd "$TMP/repo"
git config user.name test
git config user.email test@example.invalid
git config diff.ansible-vault.textconv "'$SRC/ansible-vault-view.sh'"
git config diff.ansible-vault.cachetextconv false
git config merge.ansible-vault.driver "'$SRC/ansible-vault-merge.sh' -- %O %A %B %P"
mkdir "sub dir"
V="sub dir/vault.yml"
echo 'vault.yml diff=ansible-vault merge=ansible-vault' > .gitattributes
printf '[defaults]\nvault_password_file = .git/pw\n' > ansible.cfg
echo secret > .git/pw

# commit_vault MESSAGE CONTENT
commit_vault() {
    printf '%b' "$2" > "$V"
    ansible-vault encrypt "$V" > /dev/null 2>&1
    git add -A
    git commit -qm "$1"
}
encrypted() { head -n 1 "$V" | grep -q '^\$ANSIBLE_VAULT;'; }
no_leftovers() { test -z "$(ls -A "$TMP/run")" || fail "$1: plaintext left in the temp directory"; }
# expect_conflict NAME: merge must stop, with our encrypted version in the worktree
expect_conflict() {
    git ls-files -u | grep -q . || fail "$1: not reported as conflict"
    encrypted || fail "$1: plaintext in the worktree"
    git diff --quiet HEAD -- "$V" || fail "$1: our version was changed"
    no_leftovers "$1"
    git merge --abort
    ok "$1"
}

commit_vault base 'a: 1\nb: 2\nc: 3\nd: 4\ne: 5\nf: 6\ng: 7\n'
git checkout -qb other
commit_vault other 'a: 1\nb: 2\nc: 3\nd: 4\ne: 5\nf: 6\ng: other\n'
git checkout -qb clash main
commit_vault clash 'a: clash\nb: 2\nc: 3\nd: 4\ne: 5\nf: 6\ng: 7\n'
git checkout -qb foreign main
echo different > .git/pw
commit_vault foreign 'a: 1\nb: 2\nc: 3\nd: 4\ne: 5\nf: 6\ng: foreign\n'
echo secret > .git/pw
git checkout -q main
commit_vault ours 'a: ours\nb: 2\nc: 3\nd: 4\ne: 5\nf: 6\ng: 7\n'

git diff HEAD~1 HEAD | grep -q '^+a: ours$' || fail "diff does not show plaintext"
ok "diff"
git diff main foreign 2> /dev/null | grep -q '^+\$ANSIBLE_VAULT;' || fail "diff of an undecryptable vault"
ok "diff falls back to ciphertext"

git merge -q -m merge other > /dev/null 2>&1 || fail "clean merge"
encrypted || fail "clean merge: not encrypted"
test "$(ansible-vault view "$V")" = "$(printf 'a: ours\nb: 2\nc: 3\nd: 4\ne: 5\nf: 6\ng: other')" \
    || fail "clean merge: wrong result"
no_leftovers "clean merge"
ok "clean merge"
git reset -q --hard HEAD~1

EDITOR=true git merge -m merge clash > /dev/null 2>&1 && fail "markers: merge succeeded"
expect_conflict "conflict markers left"

EDITOR=false git merge -m merge clash > /dev/null 2>&1 && fail "editor: merge succeeded"
expect_conflict "editor fails"

git merge -m merge foreign > /dev/null 2>&1 && fail "undecryptable: merge succeeded"
expect_conflict "other side undecryptable"

cat > "$TMP/editor" <<'ED'
#!/bin/sh
test "$1" = --wait && printf 'a: resolved\n' > "$2"
ED
chmod +x "$TMP/editor"
EDITOR="$TMP/editor --wait" git merge -q -m merge clash > /dev/null 2>&1 || fail "resolved conflict"
encrypted || fail "resolved conflict: not encrypted"
test "$(ansible-vault view "$V")" = "a: resolved" || fail "resolved conflict: wrong result"
no_leftovers "resolved conflict"
ok "resolved conflict"
git reset -q --hard HEAD~1

git checkout -q --orphan unrelated
commit_vault unrelated 'a: unrelated\n'
EDITOR="$TMP/editor --wait" git merge -q -m merge --allow-unrelated-histories main > /dev/null 2>&1 \
    || fail "both sides added the file"
encrypted || fail "both sides added the file: not encrypted"
ok "both sides added the file"

PW="$TMP/vault pass"
printf 'old\n' > "$PW"
echo new | "$SRC/gpg-vault-password-file.sh" "$PW" > /dev/null 2>&1 && fail "password file: worked without a gpg key"
test "$(cat "$PW")" = old || fail "password file: old password lost when gpg fails"
ok "password file kept when gpg fails"

gpg --batch --quiet --pinentry-mode loopback --passphrase '' --quick-generate-key test@example.invalid 2> /dev/null
echo | "$SRC/gpg-vault-password-file.sh" "$PW" > /dev/null 2>&1 || fail "password file: keep current"
test "$("$PW")" = old || fail "password file: current password not kept"
printf '%s\n' 'n\e w' | "$SRC/gpg-vault-password-file.sh" "$PW" > /dev/null 2>&1 || fail "password file: new password"
test "$("$PW")" = 'n\e w' || fail "password file: wrong password"
ok "password file"
