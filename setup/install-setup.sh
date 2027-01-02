#!/bin/sh
# Run inside the newly installed system: the next start shows the setup assistant.
set -e
useradd -m -s /bin/bash -c "ArcOS Setup" arcos-setup
echo 'arcos-setup ALL=(root) NOPASSWD: /usr/local/bin/arcos-setup-helper' > /etc/sudoers.d/20-arcos-setup
chmod 0440 /etc/sudoers.d/20-arcos-setup
mkdir -p /var/lib/arcos /usr/share/wayland-sessions /etc/sddm.conf.d
touch /var/lib/arcos/needs-setup
printf '[Desktop Entry]\nName=ArcOS Setup\nExec=/usr/local/bin/arcos-setup-session\nType=Application\n' \
  > /usr/share/wayland-sessions/arcos-setup.desktop
printf '[Autologin]\nUser=arcos-setup\nSession=arcos-setup\n' > /etc/sddm.conf.d/20-arcos-autologin.conf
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
