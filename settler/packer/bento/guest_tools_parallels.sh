#!/bin/sh -eux

# set a default HOME_DIR environment variable if not set
OS_NAME=$(uname -s)
if [ "$OS_NAME" = "Darwin" ]; then
  HOME_DIR="/Users/vagrant"
else
  HOME_DIR="${HOME_DIR:-/home/vagrant}"
fi

case "$PACKER_BUILDER_TYPE" in
parallels-iso|parallels-pvm|parallels-ipsw)
  echo "Installing Parallels Tools..."
  if [ "$OS_NAME" = "FreeBSD" ]; then
    pkg update
    pkg install -y parallels-tools
  elif [ "$OS_NAME" = "Darwin" ]; then
    installer -pkg /Volumes/Parallels\ Tools/Install.app/Contents/Resources/Install.mpkg -target /
    # This usually works but gives a failed to eject error
    hdiutil detach /Volumes/Parallels\ Tools || echo "exit code $? is suppressed"
  else
    # Check kernel version
    KERNEL_VERSION=$(uname -r | cut -d. -f1,2)
    KERNEL_MAJOR=$(echo "$KERNEL_VERSION" | cut -d. -f1)
    KERNEL_MINOR=$(echo "$KERNEL_VERSION" | cut -d. -f2)
    if [ "$KERNEL_MAJOR" -lt 5 ] || { [ "$KERNEL_MAJOR" -eq 5 ] && [ "$KERNEL_MINOR" -lt 10 ]; }; then
      echo "Skipping Parallels Tools installation: kernel version $KERNEL_VERSION is below 5.10"
    else
      # Packer replays all provisioners when a later step is retried.
      if systemctl is-active --quiet prltoolsd && modinfo prl_fs >/dev/null 2>&1; then
        echo "Parallels Tools already installed"
        exit 0
      fi
      mkdir -p /tmp/parallels;
      if mountpoint -q /tmp/parallels; then umount /tmp/parallels; fi
      if [ "$(uname -m)" = "aarch64" ] ; then
        mount -o loop "$HOME_DIR"/prl-tools-lin-arm.iso /tmp/parallels;
      else
        mount -o loop "$HOME_DIR"/prl-tools-lin.iso /tmp/parallels;
      fi
      VER="$(cat /tmp/parallels/version)";
      echo "Parallels Tools Version: $VER";
      tools=/tmp/parallels
      # Homestead 2027: adapt only the known 19.1 ARM driver to the 6.8 inode API.
      if [ "$VER" = 19.1.0.54729 ] && [ "$KERNEL_VERSION" = 6.8 ] && [ "$(uname -m)" = aarch64 ]; then
        stage=$(mktemp -d)
        tools="$stage/tools"
        mkdir "$tools" "$stage/modules"
        cp -a /tmp/parallels/. "$tools/"
        tar -xzf "$tools/kmods/prl_mod.tar.gz" -C "$stage/modules"
        driver="$stage/modules/prl_fs/SharedFolders/Guest/Linux/prl_fs/inode.c"
        echo "3232aebc2410ec3ac9d507ddf9b9f4293451c0558a60e4bb1a3dc1de0cdadbc9  $driver" | sha256sum -c -
        sed -i -E '
          s/SET_INODE_TIME\(inode->i_([am]time), attr->([am]time)\);/inode_set_\1(inode, attr->\2, 0);/
          /inode->i_atime = inode->i_mtime =/ {
            N
            s/inode->i_atime = inode->i_mtime =[[:space:]]*(prlfs_inode_set_ctime_to_ts.*);/inode_set_atime_to_ts(inode, inode_set_mtime_to_ts(inode, \1));/
          }
        ' "$driver"
        if grep -Eq 'inode->i_[am]time' "$driver"; then exit 1; fi
        freeze="$stage/modules/prl_fs_freeze/Snapshot/Guest/Linux/prl_freeze/prlfs_freeze_compat.h"
        echo "01db43f418e0c8cffc63ec916dd125442b1d2fec61592c075f443d02d2601cc2  $freeze" | sha256sum -c -
        sed -i 's/ freeze_bdev(bdev)/ bdev_freeze(bdev)/;s/ thaw_bdev(bdev)/ bdev_thaw(bdev)/' "$freeze"
        tar -czf "$tools/kmods/prl_mod.tar.gz" -C "$stage/modules" .
      fi
      "$tools/install" --install-unattended-with-deps || (
        code="$?";
        echo "Parallels tools installation exited $code, attempting to output /var/log/parallels-tools-install.log";
        cat /var/log/parallels-tools-install.log;
        exit $code
      );
      if [ -n "${stage:-}" ]; then rm -rf -- "$stage"; fi
      umount /tmp/parallels;
      rm -rf /tmp/parallels;
      rm -f "$HOME_DIR"/*.iso;
      echo "removing kernel dev packages and compilers we no longer need"
      if command -v dnf >/dev/null 2>&1; then
        dnf remove -y install checkpolicy selinux-policy-devel gcc kernel-devel kernel-headers make
      fi
      shutdown -r now
      sleep 60
    fi
  fi

  REBOOT_NEEDED=false
  # Check for the /var/run/reboot-required file (common on Debian/Ubuntu)
  if [ -f /var/run/reboot-required ]; then
    REBOOT_NEEDED=true
  # Check for the needs-restarting command (common on RHEL based systems)
  elif command -v needs-restarting > /dev/null 2>&1; then
    # needs-restarting -r: indicates a full reboot is needed (exit code 1)
    # needs-restarting -s: indicates a service restart is needed (exit code 1)
    if needs-restarting -r > /dev/null 2>&1 || needs-restarting -s > /dev/null 2>&1; then
      REBOOT_NEEDED=true
    fi
  else
    echo "Unable to determine if a reboot is needed defaulting to reboot anyway"
    REBOOT_NEEDED=true
  fi

  if [ "$REBOOT_NEEDED" = true ]; then
    echo "pkgs installed needing reboot"
    shutdown -r now
    sleep 60
  else
    echo "no pkgs installed needing reboot"
  fi
  ;;
esac
