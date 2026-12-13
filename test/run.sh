#!/usr/bin/env bash
# Integration test: runs systemd in a Docker container, lets a system unit and
# a user unit fail, and checks that the journal attached by systemd-telegram
# contains the unit's output. curl is replaced by a stub (see curl-stub), so
# nothing is sent to Telegram.
#
# usage: test/run.sh [journal-mode ...]
#   journal-mode: persistent (Storage=persistent, SplitMode=uid, default)
#                 volatile   (Storage=volatile)
#                 nosplit    (Storage=persistent, SplitMode=none)
#
# env:
#   IMAGE  image to test (default: systemd-telegram-test, build it first:
#          docker build --build-context src=. -t systemd-telegram-test test/)
#   SCRIPT systemd-telegram script to test (default: the one in the image)
#   KEEP   if set, keep the container of a failed mode for debugging

set -o errexit -o pipefail -o nounset

IMAGE="${IMAGE:-systemd-telegram-test}"
SCRIPT="${SCRIPT:-}"
modes=("${@:-persistent}")
failures=0

in_ct() { docker exec "${ct}" "$@"; }
as_alice() {
  docker exec -u alice -e XDG_RUNTIME_DIR=/run/user/1001 "${ct}" "$@"
}

wait_for() {
  for _ in $(seq 50); do "$@" >/dev/null 2>&1 && return 0; sleep 0.2; done
  return 1
}

check() {
  local name="$1" expected="$2" file="$3"
  if in_ct grep -q -- "${expected}" "${file}" 2>/dev/null; then
    echo "  ok   ${name}"
  else
    echo "  FAIL ${name}: '${expected}' not in attachment:"
    in_ct cat "${file}" 2>/dev/null | sed 's/^/       | /' || echo "       | (no attachment)"
    failures=$((failures + 1))
  fi
}

# Waits for the attachment the stub wrote for the given UID, prints its path.
attachment_of() {
  local uid="$1" f=""
  for _ in $(seq 50); do
    f="$(in_ct sh -c "ls /tmp/tg-out/*-${uid}.txt 2>/dev/null | tail -n 1" || true)"
    [[ -n "${f}" ]] && break
    sleep 0.2
  done
  echo "${f:-/nonexistent}"
}

run_mode() {
  local mode="$1"
  ct="systemd-telegram-test-${mode}-$$"
  echo "== ${mode}"
  docker run -d --name "${ct}" --privileged --cgroupns=private \
    --tmpfs /run --tmpfs /run/lock "${IMAGE}" >/dev/null
  local failures_before="${failures}"
  trap 'if [[ -n "${KEEP:-}" && "${failures}" != "${failures_before}" ]]; then
          echo "  kept container ${ct}"
        else docker rm -f "${ct}" >/dev/null 2>&1; fi' RETURN
  wait_for in_ct systemctl is-system-running --wait || true

  if [[ -n "${SCRIPT}" ]]; then
    docker cp "${SCRIPT}" "${ct}:/var/tmp/systemd-telegram"
    in_ct install -m 0755 -o root -g root /var/tmp/systemd-telegram /usr/local/bin/
  fi

  case "${mode}" in
    persistent) conf=$'[Journal]\nStorage=persistent\nSplitMode=uid' ;;
    volatile)   conf=$'[Journal]\nStorage=volatile' ;;
    nosplit)    conf=$'[Journal]\nStorage=persistent\nSplitMode=none' ;;
    *) echo "unknown mode ${mode}" >&2; return 1 ;;
  esac
  in_ct sh -c "mkdir -p /etc/systemd/journald.conf.d \
    && printf '%s\n' '${conf}' > /etc/systemd/journald.conf.d/test.conf \
    && rm -rf /var/log/journal/* /run/log/journal/* \
    && systemctl restart systemd-journald"

  # telegram secrets (dummy values, curl is stubbed)
  in_ct sh -c 'printf "TELEGRAM_BOT_TOKEN=x\nTELEGRAM_CHAT_ID=1\n" \
    > /usr/local/etc/systemd-telegram/telegram.env'

  # system unit
  in_ct sh -c 'cat > /etc/systemd/system/tg-test.service <<EOF
[Unit]
Description=system test
OnFailure=systemd-telegram@%n.service
[Service]
ExecStart=/bin/sh -c "echo hello from system tg-test; exit 1"
EOF
systemctl daemon-reload'
  in_ct systemctl start tg-test.service || true
  check "system unit" "hello from system tg-test" "$(attachment_of 0)"

  # user unit, needs a running user manager (linger). Without per-user journal
  # files the user needs the systemd-journal group (see README).
  if [[ "${mode}" != "persistent" ]]; then
    in_ct usermod -aG systemd-journal alice
  fi
  in_ct loginctl enable-linger alice
  wait_for as_alice systemctl --user is-system-running || true
  as_alice sh -c 'mkdir -p ~/.config/systemd-telegram ~/.config/systemd/user \
    && printf "TELEGRAM_BOT_TOKEN=x\nTELEGRAM_CHAT_ID=1\n" \
      > ~/.config/systemd-telegram/telegram.env \
    && cat > ~/.config/systemd/user/tg-test.service <<EOF
[Unit]
Description=user test
OnFailure=systemd-telegram@%n.service
[Service]
ExecStart=/bin/sh -c "echo hello from user tg-test; exit 1"
EOF
systemctl --user daemon-reload'
  as_alice systemctl --user start tg-test.service || true
  check "user unit" "hello from user tg-test" "$(attachment_of 1001)"
}

for mode in "${modes[@]}"; do
  run_mode "${mode}"
done

if ((failures > 0)); then
  echo "${failures} check(s) failed"
  exit 1
fi
echo "all checks passed"
