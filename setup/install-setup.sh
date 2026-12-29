#!/bin/sh
# Run inside the newly installed system: the next start shows the setup assistant.
set -e
useradd -m -s /bin/bash -c "ArcOS Setup" arcos-setup
echo 'arcos-setup ALL=(root) NOPASSWD: /usr/local/bin/arcos-setup-helper' > /etc/sudoers.d/20-arcos-setup
chmod 0440 /etc/sudoers.d/20-arcos-setup
mkdir -p /var/lib/arcos /usr/share/wayland-sessions /etc/sddm.conf.d /etc/systemd/system/plymouth-quit.service.d
touch /var/lib/arcos/needs-setup
printf '[Desktop Entry]\nName=ArcOS Setup\nExec=/usr/local/bin/arcos-setup-session\nType=Application\n' \
  > /usr/share/wayland-sessions/arcos-setup.desktop
printf '[Autologin]\nUser=arcos-setup\nSession=arcos-setup\n' > /etc/sddm.conf.d/20-arcos-autologin.conf
# keep the last frame of the boot animation on screen until the setup page draws over it
printf '[Service]\nExecStart=\nExecStart=-/usr/bin/plymouth quit --retain-splash\n' \
  > /etc/systemd/system/plymouth-quit.service.d/arcos.conf
cat > /etc/systemd/system/arcos-setup-cleanup.service <<'UNIT'
[Unit]
Description=Remove first-start setup leftovers
Before=display-manager.service
ConditionPathExists=!/var/lib/arcos/needs-setup

[Service]
Type=oneshot
ExecStart=/bin/sh /usr/local/bin/arcos-setup-cleanup

[Install]
WantedBy=multi-user.target
UNIT
systemctl enable arcos-setup-cleanup.service
