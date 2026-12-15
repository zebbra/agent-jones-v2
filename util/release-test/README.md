# Release test scripts

Scripts to test a new Agent Jones image next to production before switching over.
They were used for 1.4.0 and 1.4.1 on v1pneops. The full procedure (build, release
candidate, switch-over, rollback) is on the wiki page "Agent Jones".

All three scripts only read: they send GET requests to Agent Jones and read logs.
Nothing is changed on the devices.

| Script | What it does |
|---|---|
| `aj-compare.sh` | Runs a fixed set of API calls (device, interfaces incl. the neops parameters, vlans, macs, trunk, cdp, arp, oidpump) against one Agent Jones and saves every answer to `./aj-test/<label>/` |
| `aj-diff.py` | Compares two result folders and ignores values that change on their own (durations, counters, uptime; MAC and ARP tables are compared as sets) |
| `aj-logcheck.sh` | Log check of the production replicas after a switch-over |

## Usage

Copy the scripts to the server (e.g. `/opt/aj/`) and work from there.

```bash
cd /opt/aj
read -rsp 'ajuser password: ' AJ_PASS; echo    # paste alone, then type the password

# 1. Baseline: production, through Traefik (needs the Host header)
AJ_AUTH="ajuser:$AJ_PASS" AJ_HOST=v1pneops.net.be.ch \
  ./aj-compare.sh 1.4.1-prod http://localhost:4971 <lan-switch> <other-device>

# 2. Release candidate, running as an extra container on 127.0.0.1:4980
AJ_AUTH="ajuser:$AJ_PASS" ./aj-compare.sh 1.4.2-rc1 http://localhost:4980 <lan-switch> <other-device>

# 3. Compare
python3 aj-diff.py aj-test/1.4.1-prod aj-test/1.4.2-rc1

# after the switch-over (about 10 min later)
./aj-logcheck.sh
```

Pick one `*.lan.*` device and one other device: `credentials.py` on v1pneops has a
credential set for each. Device names neops uses are in the containers'
`/var/log/aj/actions.log`.

## Reading the `aj-diff.py` output

- `TYPE` (a value changed type, e.g. number → text) or `KEYS` (fields added or missing):
  **stop**, most likely a library change. Check what neops expects.
- `values` only: expected for DHCP `leased_time`, `poePower` / `measured_power`, and MAC and
  ARP entries. The uplink port (hundreds of MACs) always differs a little.
- `xdoc.json: not comparable as JSON` is normal (it is the HTML documentation page).

Run the baseline and the release candidate shortly after each other: MAC and ARP tables
change by the minute.
