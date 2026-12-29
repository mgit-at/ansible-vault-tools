#!/bin/sh

#
# ansible-vault-view: git textconv helper, shows the decrypted ansible-vault file
#

if test $# -ne 1; then
    echo "usage: $(basename "$0") FILE" >&2
    exit 1
fi

# git aborts the whole diff when textconv fails, so show vaults we have no password for
# in their encrypted form
# --: file names come from the repository and may look like options
ansible-vault view -- "$1" || cat -- "$1"
