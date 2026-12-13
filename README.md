# systemd-telegram - Telegram notifications for systemd units

_Disclaimer_: This project is not affiliated with [systemd][systemd]. The name
may suggest it, but I just could not come up with something better.

This repository provides a script and systemd service to send notifications via
[Telegram][telegram] after a unit completes.

## Requirements

- [systemd][systemd]


## Changes made by MrJack
- just added a example for optaining chat_id from telegram
- add a general explanation


## Explanation
- to monitor a specify service (s1), add the `OnFailure` prop on s1.
    - if will call the telegram service, where the s1 name as instance name.
    - service will send message containing log as attachment just from the according InvocationID (execution id) -> fancy!
- can be executed as sys or user service -> needed to monitor according service types
- to manage existinct dependents of notifier: (all for recursion, reverse for dependents instead of dependencies)
    - will only work for exactly one instance at a time
    - ```sudo systemctl list-dependencies --all --reverse systemd-telegram@monit.service.service```


## Installation

The script, as well as a systemd [service][systemd.service], can be installed
with the provided `Makefile`.

You may need root privileges to execute the `Makefile`.
As with everything coming from the internet, please review the files before
executing anything!

```sh
git clone https://github.com/lukasdietrich/systemd-telegram
cd systemd-telegram/
sudo make install
```

If you want to update, but not override the configuration, you can install only
the script and systemd unit.

```sh
git pull
sudo make update
```

The `Makefile` creates backups when overriding files. If you wish to change
that, you can set the `BACKUP` variable.
See the documentation of [install][install] for further details.

```sh
sudo make update BACKUP=none
```

## Configuration

To send notifications via [Telegram][telegram] you need a bot `token` and your
personal `chat_id`. To create both, please see the documentation of the
[BotFather][botfather].

`chat_id` can be optained with:
```bash
curl \
    "https://api.telegram.org/bot<TOKEN>/getUpdates""
```

Once obtained, both secrets need to be configured in
`/usr/local/etc/systemd-telegram/telegram.env`.

### Using `--user` units

To send notifications with `--user` units, you need to add the above bot secrets
(or a new pair) to `~/.config/systemd-telegram/telegram.env`.

The attached journal is read as your user. If journald does not write per-user
journal files (`Storage=volatile`, or `SplitMode=none` in `journald.conf`),
user unit logs end up in the system journal, and your user needs to be in the
`systemd-journal` group to read them:

```sh
sudo usermod -aG systemd-journal "$USER"   # re-login afterwards
```

### Send notifications on failure

To send a notification on failure (including the journal logs), you must create
a drop-in for the [service][systemd.service] in question.

```sh
systemctl edit my-service.service

# [Unit]
# OnFailure=systemd-telegram@%n.service
```


### Send notifications on success

If you want to send notifications on success, too, add another line with
`OnSuccess` instead of `OnFailure`. Successful executions do not include journal
logs.

## Testing

### On your system

Install the current version from the repository root:

```sh
sudo make update
```

For `--user` units, check whether journald writes per-user journal files. If it
does not, you need the `systemd-journal` group (see
[Using `--user` units](#using---user-units)):

```sh
ls /var/log/journal/*/user-$(id -u).journal 2>/dev/null \
  || echo "no per-user journal files: systemd-journal group required"
id -nG | grep -qw systemd-journal && echo "in group systemd-journal"
```

After adding the group, log out and in again. With lingering enabled, also
restart your user manager (`sudo systemctl restart user@$(id -u).service`) or
reboot.

Create a unit that fails, e.g. `~/.config/systemd/user/tg-test.service` (or
`/etc/systemd/system/tg-test.service` to test a system unit, then use
`sudo systemctl` without `--user` below):

```ini
[Unit]
Description=Telegram test
OnFailure=systemd-telegram@%n.service

[Service]
ExecStart=/bin/sh -c 'echo "hello from tg-test"; exit 1'
```

Start it:

```sh
systemctl --user daemon-reload
systemctl --user start tg-test.service
```

You should receive a Telegram message with a `.txt` attachment like this:

```
... systemd[...]: Started tg-test.service - Telegram test.
... sh[...]: hello from tg-test
... systemd[...]: tg-test.service: Main process exited, code=exited, status=1/FAILURE
... systemd[...]: tg-test.service: Failed with result 'exit-code'.
```

If no message arrives, check the notification unit:

```sh
systemctl --user status systemd-telegram@tg-test.service.service
journalctl --user -u systemd-telegram@tg-test.service.service -n 20
```

If the attachment says `No journal entries found for unit ...`, your user most
likely cannot read the journal that holds the logs (see the group above).

Clean up:

```sh
rm ~/.config/systemd/user/tg-test.service
systemctl --user daemon-reload
systemctl --user reset-failed
```

### Automated test

`test/run.sh` starts systemd in a Docker container (privileged), lets a system
unit and a user unit fail, and checks that the attached journal contains the
unit's output. `curl` is replaced by a stub, so nothing is sent to Telegram.
Each journald mode is tested in a fresh container: `persistent`
(`SplitMode=uid`), `volatile` and `nosplit` (`SplitMode=none`).

```sh
docker build --build-context src=. -t systemd-telegram-test test/
test/run.sh persistent volatile nosplit
```

All checks print `ok` and the run ends with `all checks passed`. Set `KEEP=1` to
keep the container of a failed mode for debugging, or `SCRIPT=<path>` to test
another version of the script without rebuilding the image.

[telegram]: https://telegram.org/
[botfather]: https://core.telegram.org/bots#6-botfather
[systemd]: https://manpages.ubuntu.com/manpages/bionic/man1/systemd.1.html
[systemd.service]: https://manpages.ubuntu.com/manpages/bionic/man5/systemd.service.5.html
[make]: https://manpages.ubuntu.com/manpages/bionic/man1/make.1.html
[install]: https://manpages.ubuntu.com/manpages/bionic/man1/install.1.html
