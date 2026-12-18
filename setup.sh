#!/bin/bash

########################################################################
# INIT
########################################################################

# BASE_DIR="$(dirname "$(readlink -f "$0")")"
# SCRIPT_BASE_NAME="$(basename "$(readlink -f "$0")")"

########################################################################
#/INIT
########################################################################

########################################################################
#
# CONSTANTS
#
########################################################################

# colors
ESC=$(printf "\e")

BOLD="${ESC}[1m"
GREEN="${ESC}[32m"
LIGHTGREEN="${BOLD}${GREEN}"
RED="${ESC}[31m"
LIGHTRED="${BOLD}${RED}"
BLUE="${ESC}[34m"
LIGHTBLUE="${BOLD}${BLUE}"
YELLOW="${ESC}[33m"
LIGHTYELLOW="${BOLD}${YELLOW}"
# PURPLE="${ESC}[35m"
#WHITE="\033[0;37m"
RESET="\033[0;00m"
# PEACH="${ESC}[48;5;209m"
# BACKGROUND_RED='\033[0;41m'

# DATE_MINUTE="$(date +%M)"
# DATE_DAY="$(date +%d)"
# DATE_HOUR="$(date +%H)"
# DATE_MONTH="$(date +%m)"
# DATE_YEAR="$(date +%Y)"
# DATE_SECOND="$(date +%S)"
# NOW="${DATE_YEAR}${DATE_MONTH}${DATE_DAY}${DATE_HOUR}${DATE_MINUTE}${DATE_SECOND}"

# set to 0 to output messages without colors
# NOCOLOR=0

# set to 0 for debugging
DEBUG=0
#DEBUG=1

EXITCODE=0

########################################################################
#
# / CONSTANTS
#
########################################################################



########################################################################
#
# VARIABLES
#
########################################################################

PREFIX=/usr/local
LIB_DIR="${PREFIX}/lib"
HELPER_PATH="${PREFIX}/libexec/thinlic-nfuse.sh"
LOADER=/lib64/ld-linux-x86-64.so.2
MOUNT_EXEC_PATH=/opt/thinlinc/libexec
MOUNT_COMMAND=tl-mount-personal
UMOUNT_EXEC_PATH=/opt/thinlinc/bin
UMOUNT_COMMAND=tl-umount-localdrives
LIBNFS_PATCH=1cba84b5d55c9fa0359065076bceb34ee0050e83

########################################################################
#
# / VARIABLES
#
########################################################################

########################################################################
#
# FUNCTIONS
#
########################################################################

printmsg()
{
    if [[ "${DEBUG}" && ${DEBUG} -eq 0 ]] ; then
        echo -e "$*"
    fi
}

abort_message()
{
    local ABORTCODE=1
    [[ ${EXITCODE} -ne 0 ]] && ABORTCODE=${EXITCODE}
    printmsg "${LIGHTRED}ERROR${RESET}: $*"
    exit "${ABORTCODE}"
}

# debug_me uses variable ${DEBUG}
debug_me()
{
    printmsg "${LIGHTBLUE}[DEBUG]${RESET}: $*"
}

ok_message()
{
    printmsg "${LIGHTGREEN}[OK]${RESET}: $*"
}

warning_message()
{
    printmsg "${LIGHTYELLOW}[WARNING]${RESET}: $*"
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
        cd "$BUILD_DIR/libnfs" || abort_message "Unable to jump to BUILD_DIR"
        git merge-base --is-ancestor "$LIBNFS_PATCH" HEAD ||
            abort_message "The libnfs checkout does not contain PR #648"
        ./bootstrap
        ./configure --prefix="$PREFIX" --libdir="$LIB_DIR"
        make
        warning_message "Installing libnfs, sudo access needed"
        sudo make install
    )

    printf 'Building fuse-nfs\n'
    git clone --single-branch --branch master https://github.com/sahlberg/fuse-nfs.git "$BUILD_DIR/fuse-nfs"
    (
        cd "$BUILD_DIR/fuse-nfs" || abort_message "Unable to jump to BUILD_DIR"
        ./setup.sh
        CPPFLAGS="-I${PREFIX}/include ${fuse_cflags}${CPPFLAGS:+ $CPPFLAGS}" \
            LDFLAGS="-L${LIB_DIR} -Wl,-rpath,${LIB_DIR}${LDFLAGS:+ $LDFLAGS}" \
            ./configure --prefix="$PREFIX"
        make
        warning_message "Installing fuse-nfs, sudo access needed"
        sudo make install
    )

    sudo install -D -o root -g root -m 0755 "$(readlink -f -- "$0")" "$HELPER_PATH"
    if sudo "$HELPER_PATH" -A ; then
        ok_message "Installed ${HELPER_PATH}. Log out of ThinLinc fully, then log back in to mount client drives."
    else
        abort_message "Unable to install ${HELPER_PATH}"
    fi
}

########################################################################
#
# / FUNCTIONS
#
########################################################################

########################################################################
#
# MAIN
#
########################################################################

setup
