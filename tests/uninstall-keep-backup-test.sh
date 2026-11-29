#!/bin/sh
# Uninstall purge (host/*/boot/uninstall.sh), device audit 2026-11-26: with no docs manifest the "missing files" count stayed
# 0, so the pre-install backups were deleted without anything to check against; cc.db.* backups were deleted always.
# Now every backup delete sits in the branch "manifest present AND nothing missing", only timestamp-named files are matched
# (veradroid-user-backup-KEEP-* or any renamed backup is never touched), and no manifest -> backups kept + message.
cd "$(dirname "$0")/.." || exit 2
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
for l in pw6 k49 legacy; do
    u=host/$l/boot/uninstall.sh
    sh -n $u || { echo "FAIL $l: syntax"; fail=1; continue; }
    awk -v L=$l '
        /^    if \[ -f \$man \] && \[ "\$miss" = 0 \]; then$/ { inb = 1; ok = 1; next }
        /^    elif \[ ! -f \$man \]; then$/ { inb = 0; el = 1; next }
        /^    else$/ || /^    fi$/ { inb = 0 }
        /rm -f/ && (/user-backup/ || /cc\.db/ || /documents-backup/ || /docs-manifest/) && !inb { print "FAIL " L ": backup/manifest delete outside the checked branch: " NR; bad = 1 }
        /rm / && /backup-KEEP/ { print "FAIL " L ": removes a KEEP backup: " NR; bad = 1 }
        /rm -f/ && /cc\.db\.\*/ { print "FAIL " L ": cc.db.* glob (would match renamed copies): " NR; bad = 1 }
        /rm -f/ && /user-backup-\*/ { print "FAIL " L ": user-backup-* glob: " NR; bad = 1 }
        END { if (!ok) { print "FAIL " L ": no manifest-present branch"; bad = 1 } if (!el) { print "FAIL " L ": no no-manifest branch"; bad = 1 } exit bad }
    ' $u || fail=1
    # the patterns only match timestamp names
    mkdir -p $T/$l; cd $T/$l || exit 2
    : > veradroid-user-backup-KEEP-20261101-101010.tgz; : > veradroid-user-backup-20261101-101010.tgz; : > cc.db.20261101-101010; : > cc.db.old
    rm -f veradroid-user-backup-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9].tgz cc.db.[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9][0-9][0-9]
    [ "$(ls | tr '\n' ' ')" = "cc.db.old veradroid-user-backup-KEEP-20261101-101010.tgz " ] || { echo "FAIL $l: pattern check [$(ls | tr '\n' ' ')]"; fail=1; }
    cd - >/dev/null || exit 2
done
[ $fail = 0 ] && echo "uninstall-keep-backup-test OK"
exit $fail
