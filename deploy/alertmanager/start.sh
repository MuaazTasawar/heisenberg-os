#!/bin/sh
# Writes Alertmanager's configuration from the environment (it cannot read variables itself) and
# starts it. Set any of these in .env:
#
#   ALERT_EMAIL_TO        address for alerts, sent through the SMTP_* server of the API
#   ALERT_SLACK_WEBHOOK   Slack incoming-webhook URL
#   ALERT_HEARTBEAT_URL   a dead man's switch (healthchecks.io, Dead Man's Snitch, ...), called every
#                         5 minutes. It raises the alarm when the calls stop: this whole server is down
set -eu
umask 077
cfg=/tmp/alertmanager.yml

# As a single-quoted YAML string.
quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/''/g")"; }

if [ -n "${ALERT_EMAIL_TO:-}" ] && [ -z "${SMTP_HOST:-}" ]; then
  echo "ALERT_EMAIL_TO needs SMTP_HOST" >&2
  exit 1
fi
if [ -z "${ALERT_EMAIL_TO:-}${ALERT_SLACK_WEBHOOK:-}" ]; then
  echo "WARNING: alerts reach nobody. Set ALERT_EMAIL_TO or ALERT_SLACK_WEBHOOK." >&2
fi

{
  echo "route:"
  echo "  receiver: team"
  echo "  group_by: [alertname]"
  echo "  group_wait: 30s"
  echo "  group_interval: 5m"
  echo "  repeat_interval: 4h"
  echo "  routes:"
  echo "    - matchers: ['alertname = Heartbeat']"
  echo "      receiver: heartbeat"
  echo "      group_wait: 0s"
  echo "      group_interval: 1m"
  echo "      repeat_interval: 5m"
  echo "receivers:"
  echo "  - name: heartbeat"
  if [ -n "${ALERT_HEARTBEAT_URL:-}" ]; then
    echo "    webhook_configs:"
    echo "      - url: $(quote "$ALERT_HEARTBEAT_URL")"
    echo "        send_resolved: false"
  fi
  echo "  - name: team"
  if [ -n "${ALERT_EMAIL_TO:-}" ]; then
    echo "    email_configs:"
    echo "      - to: $(quote "$ALERT_EMAIL_TO")"
    echo "        from: $(quote "${MAIL_FROM:?ALERT_EMAIL_TO needs MAIL_FROM}")"
    echo "        smarthost: $(quote "$SMTP_HOST:${SMTP_PORT:-587}")"
    echo "        send_resolved: true"
    # Port 465 always uses TLS; otherwise require STARTTLS, except for SMTP_TLS=none.
    [ "${SMTP_TLS:-starttls}" = none ] && echo "        require_tls: false"
    if [ -n "${SMTP_USERNAME:-}" ]; then
      printf '%s' "${SMTP_PASSWORD:-}" > /tmp/smtp-password
      echo "        auth_username: $(quote "$SMTP_USERNAME")"
      echo "        auth_password_file: /tmp/smtp-password"
    fi
  fi
  if [ -n "${ALERT_SLACK_WEBHOOK:-}" ]; then
    printf '%s' "$ALERT_SLACK_WEBHOOK" > /tmp/slack-webhook
    echo "    slack_configs:"
    echo "      - api_url_file: /tmp/slack-webhook"
    echo "        send_resolved: true"
    echo "        title: '{{ .Status | toUpper }}: {{ .CommonLabels.alertname }}'"
    echo "        text: '{{ range .Alerts }}{{ .Annotations.summary }}. {{ .Annotations.description }}{{ \"\\n\" }}{{ end }}'"
  fi
} > "$cfg"

amtool check-config "$cfg" > /dev/null
[ "${1:-}" = check ] && exit 0
exec alertmanager --config.file="$cfg" --storage.path=/alertmanager --cluster.listen-address=
