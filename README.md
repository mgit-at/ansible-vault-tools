# Ansible vault tools

Readable `git diff`, working `git merge` and searchable `git grep` for files
encrypted with [Ansible Vault][], plus a GPG-protected vault password file.

 * `ansible-vault-view` shows decrypted vaults in `git diff`, `git log -p` and
   `git grep`
 * `ansible-vault-merge` merges the decrypted contents and encrypts the result
   again, plaintext never touches the worktree
 * `gpg-vault-password-file` keeps the vault password encrypted with your GPG key

Small shell scripts without dependencies beyond `git`, `ansible-vault` and, for the
password file, `bash` and `gpg`.

This is the maintained continuation of [building5/ansible-vault-tools][] by
David M. Lee, developed by [mgIT][] since v2.1.0.

### Changes since the original

 * `ansible-vault-view`: vaults you can't decrypt show up encrypted, instead of
   aborting the whole diff
 * Safer merges: no plaintext in the worktree, leftover conflict markers and failed
   decryption are reported as conflicts, and vault IDs are kept
 * `gpg-vault-password-file`: keeps the old password file if gpg fails, and no longer
   shows the end of the current password
 * Enable the drivers only for trusted repositories, see [Security](#security)
 * Tests, CI and releases with build provenance

See [CHANGES.md](./CHANGES.md) for details. Report bugs as [issues][] and security
problems [privately][].

## Installation

```bash
$ git clone https://github.com/mgit-at/ansible-vault-tools
$ cd ansible-vault-tools
$ sudo make install                  # to /usr/local/bin
$ make install prefix="$HOME/.local" # or only for you, ~/.local/bin has to exist
```

`make uninstall` with the same `prefix` removes the scripts again.

The [releases][] contain the same scripts as a tarball. To check that it was built
from this repository, run
`gh attestation verify ansible-vault-tools-*.tar.gz --repo mgit-at/ansible-vault-tools`.

## Security

**Enable the git integration only for repositories you trust.** `ansible-vault`
reads the `ansible.cfg` of the repository, and its `vault_password_file` can be a
script. With the diff or merge driver in your global git configuration, a plain
`git log -p` in a hostile clone runs that script. See
[Git configuration](#git-configuration) for how to limit it.

Decrypted diffs are plaintext: keep them out of CI logs, pastes and tickets. Use
`--no-textconv` to see the encrypted form, eg. `git diff --no-textconv`.

During a merge the plaintext is in a private temporary directory, in
`$XDG_RUNTIME_DIR` if set. Your editor may keep its own copies elsewhere, like swap,
undo or backup files.

## Vault Filename Conventions

In order for git to know when to use the ansible vault tools for decrypting
files, it needs to know when it's dealing with a vault file. To do this, you
will need to have a consistent naming convention for your vault files. We
recommend either `vault.yml` (if you like having a single vault) or
`*.vault.yml` (if you like having lots of vaults).

## Git configuration

The pattern for your vault files can be configured in one of three places for
git.

 * `./.gitattributes` - per project, checked into git
 * `./.git/info/attributes` - per project, not checked in
 * `$HOME/.config/git/attributes` - per user config

Wherever you chose to put it, the configuration is the same:

```
# gitattributes
vault.yml diff=ansible-vault merge=ansible-vault
*.vault.yml diff=ansible-vault merge=ansible-vault
```

The drivers in the next sections go into the git configuration. As they can run code
from the repository (see [Security](#security)), don't put them into `~/.gitconfig`
directly. Put them into their own file, eg. `~/.config/ansible-vault-tools/gitconfig`, and include
it only for repositories with a remote you trust (needs git 2.36):

```ini
# ~/.gitconfig
[includeIf "hasconfig:remote.*.url:git@git.example.com:infra/**"]
	path = ~/.config/ansible-vault-tools/gitconfig
[includeIf "hasconfig:remote.*.url:https://git.example.com/infra/**"]
	path = ~/.config/ansible-vault-tools/gitconfig
```

The remote URL is in your `.git/config`, a cloned repository cannot set it. This is
safer than `includeIf "gitdir:~/work/"`, which also covers every foreign repository
cloned somewhere below that directory. One matching remote is enough, so review
branches of other people before you check them out in a trusted repository.

For a single repository, use its `.git/config` instead.

## git diff

Git diff can be configured to convert binary files into text, allowing for an
effective [binary diff][]. Some other projects use this to do some
[pretty cool stuff][spaceman-diff].

```ini
# ~/.config/ansible-vault-tools/gitconfig
[diff "ansible-vault"]
	textconv = ansible-vault-view
	# Do not cache the vault contents
	cachetextconv = false
```

`ansible-vault-view` shows vaults you have no password for in their encrypted
form. With plain `ansible-vault view`, git aborts the whole diff on them.

## git grep

With the textconv settings above, this also allows you to grep into vaulted
files. To do this, you need to pass the `--textconv` option to `git grep`.

```bash
$ git grep --textconv super_secret
group_vars/all/vault.yml:super_secret: tell no one
```

## git merge

You can similarly configure a merge driver for use with ansible vault files. The
provided merge driver uses the underlying `git merge-file` command to merge the
unencrypted contents of the vault files being merged. If there are any merge
conflicts, `$EDITOR` is opened allowing you to resolve the conflict before the
merged file is re-encrypted.

```ini
# ~/.config/ansible-vault-tools/gitconfig
[merge "ansible-vault"]
	name = ansible-vault merge driver
	driver = ansible-vault-merge -- %O %A %B %P
```

If a version cannot be decrypted, the editor fails or conflict markers are left,
git reports a conflict and your encrypted version stays in the worktree. To try
again, run `git checkout --merge -- <file>`.

### Vault IDs

This only matters if you use [vault IDs][], names for different vault passwords. A
file encrypted with one has it at the end of its first line, eg.
`$ANSIBLE_VAULT;1.2;AES256;prod`.

The merge result keeps the vault ID of your version, so it has to be configured. If
it is not, the merge stops as a conflict, even if `vault_password_file` contains the
right password.

#### Example: separate passwords for dev and prod

In bigger repositories, vault IDs allow giving people access to only some of the
vaults. Create one GPG-protected password file per vault ID (see
[Vault password caching](#vault-password-caching)):

```bash
$ mkdir -p ~/.vault
$ gpg-vault-password-file ~/.vault/dev
$ gpg-vault-password-file ~/.vault/prod
```

List them in the `ansible.cfg` of the repository, instead of `vault_password_file`:

```ini
# ansible.cfg
[defaults]
vault_identity_list = dev@~/.vault/dev, prod@~/.vault/prod
```

Everybody can use the same `ansible.cfg`. Without `~/.vault/prod`, Ansible only prints
a warning, the `dev` vaults still work and the `prod` vaults stay encrypted.

Name the vault ID when encrypting a file. Viewing, editing and merging keep it:

```bash
$ ansible-vault encrypt --encrypt-vault-id dev group_vars/dev/vault.yml
$ ansible-vault encrypt --encrypt-vault-id prod group_vars/prod/vault.yml
$ ansible-vault edit group_vars/prod/vault.yml
```

To move an existing vault to a vault ID, run this while its old password is still
configured:

```bash
$ ansible-vault rekey --new-vault-id prod@~/.vault/prod group_vars/prod/vault.yml
```

The passwords can also come from plain files or other executable scripts. Don't give
scripts names ending in `-client`, unless they support the `--vault-id` argument
Ansible then passes to them.

## Vault password caching

Ansible vault allows you to configure the
[location of the vault password file][vault-config], which can go into any of
Ansible's configuration files.

 * `./ansible.cfg` - per project configuration
 * `$HOME/.ansible.cfg` - per user configuration
 * `/etc/ansible/ansible.cfg` - per system configuration

```ini
# ansible.cfg
[defaults]
vault_password_file = /path/to/vault_password_file
```

While normally the vault password file is a file that contains the plain text
vault password (which seems like a bad idea), this password file could be an
executable script, which can use a tool with good password caching (like
[gpg][]) to decrypt the password file. Please look up the [gpg-agent][] for
instructions on how to use it effectively.

The helper `gpg-vault-password-file` can be used to create a script that can be
used to store the vault password in a GPG encrypted file. This will create an
executable script in the location given, and the vault password encrypted with
the default self key.

Used in this manner, `ansible-vault` will prompt for your GPG password when
used, which will be cached for some period of time.

If the file already exists, its password is kept and encrypted. A plain text password
that was ever committed stays in the git history, so change it in that case.

```bash
$ gpg-vault-password-file /path/to/vault_password_file
```

## License

[ISC License](./LICENSE)

 [building5/ansible-vault-tools]: https://github.com/building5/ansible-vault-tools
 [mgIT]: https://www.mgit.at/
 [issues]: https://github.com/mgit-at/ansible-vault-tools/issues
 [privately]: https://github.com/mgit-at/ansible-vault-tools/security/advisories/new
 [releases]: https://github.com/mgit-at/ansible-vault-tools/releases
 [ansible vault]: https://docs.ansible.com/ansible/latest/vault_guide/index.html
 [binary diff]:  https://git-scm.com/docs/gitattributes#_performing_text_diffs_of_binary_files
 [spaceman-diff]: https://github.com/holman/spaceman-diff
 [vault IDs]: https://docs.ansible.com/ansible/latest/vault_guide/vault_managing_passwords.html
 [vault-config]: https://docs.ansible.com/ansible/latest/reference_appendices/config.html#default-vault-password-file
 [gpg]: https://www.gnupg.org/
 [gpg-agent]: https://www.gnupg.org/documentation/manuals/gnupg/Invoking-GPG_002dAGENT.html
