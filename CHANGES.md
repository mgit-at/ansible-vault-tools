# ansible-vault-tools changelog

## v3.0.0 (2026-12-29)

Development continues at [mgit-at/ansible-vault-tools][]. The major version marks
the new maintainer. The commands and the git configuration stay compatible, except
that merges now need the vault ID of the file to be configured.

 * Security: ansible-vault-merge keeps the vault ID of the current version. It
   used to encrypt with the default identity, eg. a `prod` vault with the `dev`
   password. If the vault ID is not configured, the merge stops as a conflict.
 * Security: ansible-vault-view no longer treats file names as options. A file
   named `--vault-password-file=...` could run code from the repository.
 * Security: README recommends to enable the git integration only for trusted
   repositories, as their `ansible.cfg` can run code
 * Pin the GitHub Actions to commits

 [mgit-at/ansible-vault-tools]: https://github.com/mgit-at/ansible-vault-tools

## v2.1.0 (2026-12-22)

 * Fixed tabs in README
 * Add `git grep` section to README
 * ansible-vault-merge: report a conflict when conflict markers are left,
   instead of encrypting them into the merge result
 * ansible-vault-merge: never write plaintext to the worktree; it was left there
   when one of the versions could not be decrypted
 * Add `ansible-vault-view`, a textconv helper that falls back to the encrypted
   form
 * gpg-vault-password-file: run with bash, `read -s` does not exist in dash
 * gpg-vault-password-file: keep the old password file when gpg fails, and
   passwords with backslashes intact
 * gpg-vault-password-file: do not show the end of the current password
 * Add `make test`

## v2.0.2 (2017-08-14)

 * ansible-vault-merge: Fix script when `$EDITOR` is not set. Defaults to `vi`.

## v2.0.1 (2016-08-02)

 * #3 - Fixup `Makefile` to better follow the [GNU Coding Standards][].
   * [Do not set `DESTDIR` explicitly][destdir]
   * [Use `exec_prefix` as the base path for `bindir`][bindir]

 [GNU Coding Standards]: https://www.gnu.org/prep/standards/html_node/Makefile-Conventions.html
 [destdir]: https://www.gnu.org/prep/standards/html_node/DESTDIR.html
 [bindir]: https://www.gnu.org/prep/standards/html_node/Directory-Variables.html

## v2.0.0 (2016-06-16)

 * Change `gpg-vault-password-file` so that if you give it a file that already
   exists, it will get the password from that, and encrypt it. Makes it easier
   to add encryption to existing password file.

## v1.0.1 (2016-01-26)

 * #1 - Updated README
 * #2 - Even more improved docs

## v1.0.0 (2016-01-12)

 * Initial release
