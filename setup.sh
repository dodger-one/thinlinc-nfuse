#!/bin/bash

PREFIX=/usr/local
LIB_DIR="${PREFIX}/lib"
HELPER_PATH="${PREFIX}/libexec/thinlic-nfuse.sh"
LOADER=/lib64/ld-linux-x86-64.so.2
MOUNT_EXEC_PATH=/opt/thinlinc/libexec
MOUNT_COMMAND=tl-mount-personal
UMOUNT_EXEC_PATH=/opt/thinlinc/bin
UMOUNT_COMMAND=tl-umount-localdrives
LIBNFS_PATCH=1cba84b5d55c9fa0359065076bceb34ee0050e83

abort_message()
{
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

check_thinlinc_paths()
{
    local link
    for link in "${MOUNT_EXEC_PATH}/${MOUNT_COMMAND}" "${UMOUNT_EXEC_PATH}/${UMOUNT_COMMAND}"; do
        [[ -d "${link%/*}" ]] || abort_message "ThinLinc directory not found: ${link%/*}"
        if [[ -e "$link" && ! -L "$link" && ! -f "$link" ]]; then
            abort_message "Cannot replace $link with a symlink"
        fi
        if [[ ! -L "$link" && -f "$link" && ( -e "$link.bck" || -L "$link.bck" ) ]]; then
            abort_message "Move the existing backup aside before replacing $link: $link.bck"
        fi
    done
}

autogen_links()
{
    (( EUID == 0 )) || abort_message "Run -A with sudo"
    [[ -x "$HELPER_PATH" ]] || abort_message "Helper is not installed at $HELPER_PATH"
    local link
    check_thinlinc_paths

    for link in "${MOUNT_EXEC_PATH}/${MOUNT_COMMAND}" "${UMOUNT_EXEC_PATH}/${UMOUNT_COMMAND}"; do
        if [[ -L "$link" ]] && [[ "$(readlink -- "$link")" == "$HELPER_PATH" ]]; then
            continue
        fi
        if [[ ! -L "$link" && -f "$link" ]]; then
            mv -T -- "$link" "$link.bck"
        fi
        ln -sfnT -- "$HELPER_PATH" "$link"
    done
}

setup()
{
    local command fuse_cflags
    for command in git make cc autoreconf automake libtoolize pkg-config xsltproc fusermount sudo; do
        command -v "$command" >/dev/null || abort_message "Required command not found: $command"
    done
    [[ -x "$LOADER" ]] || abort_message "Required x86-64 glibc loader not found: $LOADER"
    fuse_cflags=$(pkg-config --cflags fuse) || abort_message "Install the FUSE 2 development package"
    check_thinlinc_paths

    BUILD_DIR=$(mktemp -d)
    trap 'rm -rf -- "$BUILD_DIR"' EXIT

    printf 'Building libnfs\n'
    git clone --single-branch --branch master https://github.com/sahlberg/libnfs.git "$BUILD_DIR/libnfs"
    (
        cd "$BUILD_DIR/libnfs"
        git merge-base --is-ancestor "$LIBNFS_PATCH" HEAD ||
            abort_message "The libnfs checkout does not contain PR #648"
        ./bootstrap
        ./configure --prefix="$PREFIX" --libdir="$LIB_DIR"
        make
        sudo make install
    )

    printf 'Building fuse-nfs\n'
    git clone --single-branch --branch master https://github.com/sahlberg/fuse-nfs.git "$BUILD_DIR/fuse-nfs"
    (
        cd "$BUILD_DIR/fuse-nfs"
        ./setup.sh
        CPPFLAGS="-I${PREFIX}/include ${fuse_cflags}${CPPFLAGS:+ $CPPFLAGS}" \
            LDFLAGS="-L${LIB_DIR} -Wl,-rpath,${LIB_DIR}${LDFLAGS:+ $LDFLAGS}" \
            ./configure --prefix="$PREFIX"
        make
        sudo make install
    )

    sudo install -D -o root -g root -m 0755 "$(readlink -f -- "$0")" "$HELPER_PATH"
    sudo "$HELPER_PATH" -A
    printf 'Installed %s. Log out of ThinLinc fully, then log back in to mount client drives.\n' "$HELPER_PATH"
}

tl-mount-personal()
{
    local option connection_string local_mountpoint otp_point fuse_mount_source override_opts

    while getopts 'o:Dv' option; do
        case "$option" in
            o|D|v) ;;
            *) return 2 ;;
        esac
    done
    shift "$((OPTIND - 1))"
    if (( $# != 2 )); then
        printf 'Usage: %s [-o NFS_OPTS] SERVER_PATH LOCAL_PATH\n' "$0" >&2
        return 2
    fi

    connection_string=$1
    local_mountpoint=$2
    otp_point="${connection_string##*@}"
    otp_point="${otp_point//\'/}"
    fuse_mount_source="nfs://127.0.0.1/@${otp_point}"
    override_opts='version=3&nfsport=5004&mountport=5004&rawmountpath=1&debug=9'

    "$LOADER" --library-path "$LIB_DIR" "${PREFIX}/bin/fuse-nfs" \
        -n "${fuse_mount_source}?${override_opts}" -m "$local_mountpoint"
}

tl-umount-localdrives()
{
    local local_mountpoint
    local -a mount_points
    mapfile -t mount_points < <(grep -E '^nfs.*@otp:.*fuse-nfs' /proc/mounts | awk '{print $2}')
    for local_mountpoint in "${mount_points[@]}"; do
        fusermount -uz "$local_mountpoint"
    done
}

case "${0##*/}" in
    "$MOUNT_COMMAND") tl-mount-personal "$@" ;;
    "$UMOUNT_COMMAND") tl-umount-localdrives ;;
    *)
        set -e
        case "$#:${1-}" in
            0:) setup ;;
            1:-A) autogen_links ;;
            1:-h|1:--help)
                printf 'Usage: %s [-A]\n' "$0"
                printf 'Without options, build and install libnfs and fuse-nfs, then install the ThinLinc helpers.\n'
            printf 'Use sudo with -A to link the installed helper at %s.\n' "$HELPER_PATH"
                ;;
            *) abort_message "Use $0 --help for usage" ;;
        esac
        ;;
esac
