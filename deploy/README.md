# Server setup (Debian VM `youtubesuite`)

## 1. Make the share mount reliably
Put the credentials in a root-only file instead of /etc/fstab:

    sudo sh -c 'printf "username=andru\npassword=YOUR_PASSWORD\n" > /root/.smbcreds && chmod 600 /root/.smbcreds'

Then replace the UBERVAULT line in /etc/fstab with:

    //192.168.1.102/UBERVAULT /mnt/UBERVAULT cifs credentials=/root/.smbcreds,uid=1000,gid=1000,_netdev,nofail,x-systemd.automount,x-systemd.requires=network-online.target 0 0

    sudo systemctl daemon-reload && sudo mount -a

## 2. Install the daily run

    sudo cp deploy/youtube-suite.service deploy/youtube-suite.timer /etc/systemd/system/
    sudo systemctl daemon-reload
    sudo systemctl enable --now youtube-suite.timer

Run one pass now: `sudo systemctl start youtube-suite.service`
Watch it:         `journalctl -u youtube-suite.service -f`

## 3. Settings, alerts and safety checks (optional)
`run.sh` reads `~/.config/youtube-suite/env` (keep it `chmod 600`, it is not in git):

    # Notification queue on Darr services (the watch app). Alerts are off if unset.
    NOTIFY_URL=http://192.168.1.125:8420/publish
    NOTIFY_TOKEN=<the queue's WRITE token>
    # Skip the run (and alert) if the NAS has less free space than this.
    MIN_FREE_GB=50

Each run:
- refuses to run (and alerts) if the NAS isn't mounted or is below `MIN_FREE_GB`;
- updates yt-dlp first (YouTube changes often, and old versions quietly break);
- pauses a few seconds between downloads so YouTube is less likely to block it;
- sends one message at the end: high priority if downloads failed or YouTube
  blocked it, a normal "N new" list if new files arrived, nothing otherwise.
  Private/deleted videos are expected and never alert.
