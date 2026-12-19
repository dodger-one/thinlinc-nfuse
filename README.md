# thinlinc-nfuse

`thinlinc-nfuse` replaces the ThinLinc server's local-drive mount and unmount
helpers with a Bash wrapper around `fuse-nfs`. It uses ThinLinc's existing SSH
forwarding and one-time password (OTP) to mount client drives through FUSE. This
lets local-drive redirection work in an unprivileged LXC container where the
kernel blocks native NFS mounts. The project author confirmed it working in this
setup. [ThinLinc community discussion](https://community.thinlinc.com/t/thinlinc-local-drive-redirection-inside-unprivileged-lxc-containers/2143)

## Requirements

- An x86-64 Linux ThinLinc server or session host. The helper uses Bash and
  invokes the glibc loader at `/lib64/ld-linux-x86-64.so.2`.
- Working FUSE support in the container, including access to `/dev/fuse` and
  `fusermount` on the ThinLinc user's `PATH`.
- [fuse-nfs](https://github.com/sahlberg/fuse-nfs) built against a libnfs version
  that includes the upstream patch below. The helper looks for `fuse-nfs` on
  `PATH`, then falls back to `/usr/local/sbin/fuse-nfs`. It passes
  `/usr/local/lib` to the dynamic loader as its library search path, so make sure
  the patched library is installed there or resolves through the loader's
  default search paths.
- Local-drive redirection enabled in the ThinLinc client, with at least one
  local drive or directory selected for sharing. The helper uses the forwarded
  port `5004` for both NFSv3 and MOUNT.

### Upstream libnfs patch

The helper sets `rawmountpath=1` so libnfs strips the leading slash from the
NFSv3 export path and sends ThinLinc's `@otp:…` path in the format its server
expects. Use a build from [sahlberg/libnfs master](https://github.com/sahlberg/libnfs/tree/master)
that includes [PR #648, Add optional raw NFSv3 mount path support](https://github.com/sahlberg/libnfs/pull/648)
(merge commit `1cba84b`), or a release containing that change.

## Build and install with setup.sh

Run the setup script on the ThinLinc session host as a user with `sudo` access.
Install Git, a C compiler and Make, Autoconf, Automake, Libtool, pkg-config,
FUSE 2 and its development headers, xsltproc, and the DocBook XSL stylesheets
used to build the fuse-nfs man page. For example, on Debian:

```sh
sudo apt install build-essential git autoconf automake libtool pkg-config fuse libfuse-dev xsltproc docbook-xsl
./setup.sh
```

The script checks that upstream libnfs `master` includes PR #648, builds and
installs it under `/usr/local`, and then builds
[sahlberg/fuse-nfs](https://github.com/sahlberg/fuse-nfs) against that library.
It installs `fuse-nfs` in `/usr/local/bin` and copies its embedded ThinLinc
helper to `/usr/local/libexec/thinlinc-nfuse.sh`. The two ThinLinc symlinks point
directly to that helper, so the helper directory can stay outside `PATH`.
The build runs as your user. The script uses `sudo` for `make install`, copying
the helper, and installing the symlinks.

To recreate the symlinks without rebuilding either project:

```sh
sudo /usr/local/libexec/thinlinc-nfuse.sh -A
```

The setup installer preserves the original regular files as `.bck` backups.
It refuses to overwrite an existing backup when replacing a regular file.
If you already use custom symlinks, save them before running setup.

## Install only the standalone helper

Run these commands from the repository directory on the ThinLinc session host.
The first command puts the helper in a permanent, root-owned location. The
second command creates the symlinks.

```sh
sudo install -o root -g root -m 0755 thinlinc-nfuse.sh /usr/local/sbin/thinlinc-nfuse.sh
sudo /usr/local/sbin/thinlinc-nfuse.sh -A
```

Both installation methods replace the same ThinLinc entry points.

| ThinLinc entry point | Original file backup |
| --- | --- |
| `/opt/thinlinc/libexec/tl-mount-personal` | `/opt/thinlinc/libexec/tl-mount-personal.bck` |
| `/opt/thinlinc/bin/tl-umount-localdrives` | `/opt/thinlinc/bin/tl-umount-localdrives.bck` |

`-A` backs up existing regular files and replaces existing symlinks directly.
If you already have custom symlinks or `.bck` files at these paths, save them
before running the installer.

## Start a fresh ThinLinc session

1. Fully log out of the existing desktop session on the ThinLinc server.
   Disconnecting leaves the session running.
2. Log in again from the ThinLinc client with local-drive redirection enabled.
   ThinLinc calls the replacement mount helper and mounts the selected drives
   automatically.
3. Log out of the new session to trigger automatic unmounting.

## Restore the original helpers

Log out of the ThinLinc session first. If both `.bck` files are the original
ThinLinc helpers, restore them with the commands below. If you saved custom
symlinks, restore those from your copies.

```sh
sudo mv /opt/thinlinc/libexec/tl-mount-personal.bck /opt/thinlinc/libexec/tl-mount-personal
sudo mv /opt/thinlinc/bin/tl-umount-localdrives.bck /opt/thinlinc/bin/tl-umount-localdrives
```

## License

The helper is available under the [MIT License](LICENSE). Cendio and anyone
else may use, modify, and redistribute it commercially, including in a
proprietary product, provided they retain the copyright and permission notices
in copies or substantial portions of the helper. Dependencies have their own
licenses.
