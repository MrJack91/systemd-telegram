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

[telegram]: https://telegram.org/
[botfather]: https://core.telegram.org/bots#6-botfather
[systemd]: https://manpages.ubuntu.com/manpages/bionic/man1/systemd.1.html
[systemd.service]: https://manpages.ubuntu.com/manpages/bionic/man5/systemd.service.5.html
[make]: https://manpages.ubuntu.com/manpages/bionic/man1/make.1.html
[install]: https://manpages.ubuntu.com/manpages/bionic/man1/install.1.html

## Tests

`test/run.sh` starts systemd in a Docker container (privileged), lets a system
unit and a user unit fail, and checks that the attached journal contains the
unit's output. `curl` is replaced by a stub, so nothing is sent to Telegram.

```sh
docker build --build-context src=. -t systemd-telegram-test test/
test/run.sh persistent volatile nosplit
```
