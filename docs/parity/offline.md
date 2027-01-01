# Offline TickTick tests

[Ordinary connected QA](ticktick-qa.md) · [History](history/README.md#installed-ticktick-host-checks)

## Keep the reference offline

This alternative applies **only to a case that explicitly requires network isolation**. It is unverified on this Mac. Do not disconnect the current account for ordinary comparisons. When an offline case cannot be prepared, block only that state and continue connected checks.

### Host inventory

For a disconnected experiment, use a separate disposable standard Mac login and synthetic TickTick profile. Record the primary login’s UID with `id -u` before switching. Run the [inventory](../../scripts/check_ticktick_host.py) in the test login with `--primary-uid "$PRIMARY_UID"` instead of `--connected`. This mode refuses the primary login, elevated execution and non-console sessions. The two modes are mutually exclusive. Both check signed components and report routes. Neither configures the firewall or certifies isolation.

### Outbound isolation

Before offline seeding, verify a persistent outbound block covering the app, extensions, independently started helpers and delegated services, or verify complete physical disconnection. Check IPv4, IPv6, tunnels, relays and automatic reconnection. Use controlled endpoints with no account data and repeat after relaunch. A route count, the [incoming Mac firewall](https://support.apple.com/en-gb/guide/mac-help/-mh11783/mac) or one restricted process alone cannot verify this. See the [host controls](history/README.md#installed-ticktick-host-checks).

Keep experimental data offline through interruptions and disposal. Stop all writers, discard only authorized disposable state and verify no pending transfers before restoring connectivity. Leave an uncertain offline profile disconnected. These restrictions concern offline experiments. They do not apply to the authorized connected session.

Limit direct SQLite experiments to generated scratch files. Never use them to seed an interactive session or suppress sync. Keep the database, WAL, SHM, sync flags and credentials untouched. A personal profile backup and restore, a main-process firewall rule or an empty update table cannot establish network isolation.
