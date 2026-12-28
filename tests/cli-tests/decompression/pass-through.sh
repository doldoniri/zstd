#!/bin/sh

set -e

. "$COMMON/platform.sh"

echo "" > 1
echo "2" > 2
echo "23" > 3
echo "234" > 4
echo "some data" > file

println "+ passthrough enabled"

zstd file

# Test short files
zstd -dc --pass-through 1 2 3 4

# Test *cat symlinks
zstdcat file
"$ZSTD_SYMLINK_DIR/zcat" file
"$ZSTD_SYMLINK_DIR/gzcat" file

# Test multiple files with mix of compressed & not
zstdcat file file.zst
zstdcat file.zst file

# Test --pass-through
zstd -dc --pass-through file
zstd -d --pass-through file -o pass-through-file

# Count decoded frames, but not the bytes copied through. Exercise both
# a short header and an unrecognized four-byte header after valid frames.
cat file.zst 1 > short-tail
cat file.zst file.zst 4 > long-tail
cat file 1 file file 4 file file > expected
zstd -dcv --no-progress --pass-through short-tail long-tail file file.zst > actual 2> log
cmp expected actual
grep -Eq '^4 files decompressed : +40 bytes total *$' log || { cat log >&2; exit 1; }

# A mixed input whose removal fails must not contribute to the total.
if [ "$isWindows" = false ]; then
    mkdir locked out
    cp long-tail locked/failed.zst
    cp short-tail good.zst
    trap 'chmod u+w locked' 0
    chmod a-w locked
    if [ ! -w locked ]; then  # Privileged users can still remove files.
        status=0
        zstd -d --pass-through --rm --no-progress --output-dir-flat out \
            locked/failed.zst good.zst 2> removal.log || status=$?
        [ "$status" -eq 1 ]
        [ -f locked/failed.zst ]
        [ ! -f good.zst ]
        cat file file 4 | cmp - out/failed
        cat file 1 | cmp - out/good
        grep -Eq '^1 files decompressed : +10 bytes total *$' removal.log || { cat removal.log >&2; exit 1; }
    fi
    chmod u+w locked
    trap - 0
fi

# Test legacy implicit passthrough with -fc
zstd -dcf file
zstd -dcf file file.zst
zstd -df < file
zstd -dcf < file file.zst -
zstd -dcf < file.zst file -

$DIFF file pass-through-file

println "+ passthrough disabled"

# Test *cat
zstdcat --no-pass-through file && die "should fail"
"$ZSTD_SYMLINK_DIR/zcat" --no-pass-through file && die "should fail"
"$ZSTD_SYMLINK_DIR/gzcat" --no-pass-through file && die "should fail"
# Test zstd without implicit passthrough
zstd -d file -o no-pass-through-file && die "should fail"
zstd -d < file && die "should fail"

# Test legacy implicit passthrough with -fc
zstd --no-pass-through -dcf file && die "should fail"
zstd --no-pass-through -dcf file file.zst && die "should fail"
zstd --no-pass-through -df < file && die "should fail"
zstd --no-pass-through -dcf < file file.zst - && die "should fail"
zstd --no-pass-through -dcf < file.zst file - && die "should fail" ||:
