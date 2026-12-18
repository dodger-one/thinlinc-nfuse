#!/bin/bash

# Exit codes:
#  1 : 
#  2 : 
#  3 : 
#  4 : 

########################################################################
# INIT
########################################################################

BASE_DIR="$(dirname "$(readlink -f "$0")")"
SCRIPT_BASE_NAME="$(basename "$(readlink -f "$0")")"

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
# YELLOW="${ESC}[33m"
# LIGHTYELLOW="${BOLD}${YELLOW}"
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
NOCOLOR=0

# set to 0 for debugging
DEBUG=0
DEBUG=1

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

# LOG_DIR="/tmp/thinlic-nfuse-logs"
# LOG_NAME="${SCRIPT_BASE_NAME}_script_"
# SCRIPTLOG="${LOG_DIR}/${LOG_NAME}${NOW}.log"
# SCRIPTLOGERR="${LOG_DIR}/${LOG_NAME}${NOW}.err"

LD_LIBRARY_PATH="/usr/local/lib"
export LD_LIBRARY_PATH

# MOUNT_NFS="$(command -v mount.nfs)"
MOUNT_FUSE="$(command -v fuse-nfs)"
MOUNT_FUSE="${MOUNT_FUSE:-/usr/local/sbin/fuse-nfs}"

FUSERMOUNT="$(command -v fusermount)"

ACCEPTED_COMMANDS=(
    "thinlic-nfuse.sh"
    "thinlinc-fuse.sh"
    "tl-mount-personal"
    "tl-umount-localdrives"
)

MOUNT_EXEC_PATH="/opt/thinlinc/libexec"
MOUNT_COMMAND="tl-mount-personal"
UMOUNT_EXEC_PATH="/opt/thinlinc/bin"
UMOUNT_COMMAND="tl-umount-localdrives"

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

usage()
{
    printf "%s${LIGHTRED}USAGE:${RESET}
    $0 -o nfs_opts SERVER_PATH LOCAL_PATH [-h] [-D]
    
    -o NFS_OPTS         exatly what it looks like...
    -A                  Autogen (Install) symlinks, will backup original files
    -h                  this help
    -D                  DEBUG mode
"
    # VERY INITIAL CHECKS
}

# shellcheck disable=SC2329
no_colors_output()
{
    if [[ ${NOCOLOR} -eq 0 ]] ; then
        # colors
        BOLD=""
        GREEN=""
        LIGHTGREEN=""
        LIGHTRED=""
        BLUE=""
        LIGHTBLUE=""
        # YELLOW=""
        # LIGHTYELLOW=""
        RESET=""
    fi
}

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

autogen_links()
{

    if [[ ${UID} -ne 0 ]] ; then
        abort_message "This option need sudo rights"
    fi
    
    for LINK in "${MOUNT_EXEC_PATH}/${MOUNT_COMMAND}" "${UMOUNT_EXEC_PATH}/${UMOUNT_COMMAND}" ; do
        if [[ -f "${LINK}" ]] ; then
            if [[ -h "${LINK}" ]] ; then
                rm -f "${LINK}"
            else
                debug_me "Backing up ${LINK}"
                mv -f "${LINK}" "${LINK}.bck"
            fi
        elif [[ -h "${LINK}" ]] ; then
                rm -f "${LINK}"
        fi
        ln -s "${BASE_DIR}/${SCRIPT_BASE_NAME}" "${LINK}"
    done
}

# shellcheck disable=SC2329
tl-mount-personal()
{
    local OVERRIDE_OPTS
    OVERRIDE_OPTS="version=3&nfsport=5004&mountport=5004&rawmountpath=1&debug=9"

    /lib64/ld-linux-x86-64.so.2 \
    --library-path "${LD_LIBRARY_PATH}" \
    "${MOUNT_FUSE}" \
    -n "${FUSE_MOUNT_SOURCE}?${OVERRIDE_OPTS}" \
    -m "${LOCAL_MOUNTPOINT}"
}

# shellcheck disable=SC2329
tl-umount-localdrives()
{
    mapfile -t MOUNT_POINTS < <(grep -E "^nfs.*@otp:.*fuse-nfs" /proc/mounts | awk '{print $2}')
    for LOCAL_MOUNTPOINT in "${MOUNT_POINTS[@]}" ; do
        "${FUSERMOUNT}" -uz "${LOCAL_MOUNTPOINT}"
    done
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

# # no_colors_output
# [[ ! -d "${LOG_DIR}" ]] && mkdir -p "${LOG_DIR}"
# if [[ "${DEBUG}" && ${DEBUG} -eq 0 ]] ; then
#     # echo -e "${BLUE}DEBUGMODE${RESET} is on"
#     # echo -e "\t SCRIPTLOG will be ${SCRIPTLOG}"
#     # echo -e "\t SCRIPTLOGERR will be ${SCRIPTLOGERR}"
#     set -x
#     exec 2> >(tee "${SCRIPTLOGERR}" >&2)
#     exec > >(tee "${SCRIPTLOG}" >&1)
# fi

COMMAND_ACTION="$(basename "$0")"

case ${COMMAND_ACTION} in
    "thinlic-nfuse.sh"|"thinlinc-fuse.sh"|"tl-mount-personal" )
        debug_me "Standard workflow"
        ;;
    "tl-umount-localdrives" )
            ${COMMAND_ACTION}
            exit 0
        ;;
    * )
        abort_message "Command not found"
        ;;
esac

if [[ ! "$*" ]] ; then
    usage
    exit 0
fi

while getopts "o:vAhDF" arg; do
  case $arg in
    o)
        # NFS_OPTS+=( '-o' "${OPTARG}" )
        NFS_OPTS+=( "${OPTARG}" )
        ;;
    A)
        autogen_links
        exit 0
        ;;
    h)
        usage
        ;;
    F)
        MAYTHEFORCEBEWITHYOU=true
        echo -e "${LIGHTBLUE}The force is strong in you?${RESET}->${MAYTHEFORCEBEWITHYOU}"
        ;;
    D|v)
        DEBUG=0
        ;;
    *)
        usage
        exit 0
        ;;
  esac
done

shift "$((OPTIND - 1))"

if (( $# != 2 )); then
    usage
    exit 2
fi

CONNECTION_STRING="$1"
LOCAL_MOUNTPOINT="$2"

COMMAND_ACTION="$(basename "$0")"

if echo "${ACCEPTED_COMMANDS[@]}" | grep -q -- "${COMMAND_ACTION}"  ; then
    ok_message "Accepted comand"
else
    abort_message "Command not found"
fi

OTP_POINT="${CONNECTION_STRING##*@}"
OTP_POINT="${OTP_POINT//\'/}"
FUSE_MOUNT_SOURCE="nfs://127.0.0.1/@${OTP_POINT}"

# log_maintenance
${COMMAND_ACTION}

exit ${EXITCODE}

########################################################################
#
# / MAIN
#
########################################################################
