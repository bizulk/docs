# Memo - Mount an rclone remote with user systemd

## Goal

Automatically mount an rclone remote when the Linux user session starts, without using fstab and without requiring root privileges.

This method:

- works with user systemd
- uses the ~/.config/rclone/rclone.conf configuration
- respects user permissions
- works with graphical login or SSH

---

## 1. Prerequisites

### Install rclone

```bash
sudo apt install rclone
```

Check:

```bash
rclone version
```

### Configure rclone

For this example, we assume access to Google Drive will be configured.

```bash
rclone config
```

The configuration file is stored in:

```text
~/.config/rclone/rclone.conf
```

Test:

```bash
rclone ls gdrive:
```

## 2. Create the mount point

```bash
mkdir -p ~/mnt/gdrive
```

## 3. Create the user systemd service

File:

```text
~/.config/systemd/user/rclone-gdrive.service
```

Content:

```ini
[Unit]
Description=Rclone mount gdrive
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/rclone mount gdrive: /home/%u/mnt/gdrive \
    --config=/home/%u/.config/rclone/rclone.conf \
    --vfs-cache-mode writes \
    --cache-dir=/home/%u/.cache/rclone
ExecStop=/bin/fusermount -u /home/%u/mnt/gdrive
Restart=on-failure
RestartSec=10

[Install]
WantedBy=default.target
```

## 4. Enable the service

Reload user systemd:

```bash
systemctl --user daemon-reload
```

Enable the service at session startup:

```bash
systemctl --user enable rclone-gdrive
```

Start immediately:

```bash
systemctl --user start rclone-gdrive
```

Check the mount:

```bash
mount | grep rclone
```

Useful commands:

Check status:

```bash
systemctl --user status rclone-gdrive
```

View logs:

```bash
journalctl --user -u rclone-gdrive
```

Restart the service:

```bash
systemctl --user restart rclone-gdrive
```

Stop the mount:

```bash
systemctl --user stop rclone-gdrive
```

## 5. Option: enable user services at boot

By default, `systemctl --user` services start only when a user session is opened.

To start them at boot even without an active session, enable linger:

```bash
sudo loginctl enable-linger $USER
```

Check:

```bash
loginctl show-user $USER
```

Look for:

```text
Linger=yes
```

## 6. Export and import rclone configuration

### On the source machine (export)

Display the exact path of the configuration file:

```bash
rclone config file
```

Copy the file to a transfer location:

```bash
mkdir -p ~/backup-rclone
cp ~/.config/rclone/rclone.conf ~/backup-rclone/rclone.conf
chmod 600 ~/backup-rclone/rclone.conf
```

Transfer to another machine (example with scp):

```bash
scp ~/backup-rclone/rclone.conf user@other-machine:~/rclone.conf
```

Tip: store this file in your password manager (for example KeePassXC).

### On the target machine (import)

Create the configuration folder if needed:

```bash
mkdir -p ~/.config/rclone
```

Place the file in the correct path:

```bash
mv ~/rclone.conf ~/.config/rclone/rclone.conf
chmod 600 ~/.config/rclone/rclone.conf
```

Check that remotes are recognized:

```bash
rclone listremotes
```

Test a remote:

```bash
rclone ls gdrive:
```

Note: the rclone.conf file contains secrets. Share it only through a secure channel.
