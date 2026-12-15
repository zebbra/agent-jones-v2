#!/usr/bin/env bash
# aj-compare.sh - read-only Agent Jones API check, to compare two versions.
#
# Usage:  AJ_AUTH='user:pass' ./aj-compare.sh <label> <base-url> <device> [<device> ...]
# e.g.:   AJ_AUTH='user:pass' AJ_HOST=v1pneops.net.be.ch ./aj-compare.sh 1.3.2 http://localhost:4971 switch-v2 switch-v3
#
# AJ_HOST (optional): Host header to send, needed when going through Traefik, which routes by hostname.
#
# Only GET requests: nothing is changed on the devices.
# Saves one JSON file per call to ./aj-test/<label>/ and prints status and time.
set -u
label=$1; base=$2; shift 2
out=./aj-test/$label; mkdir -p "$out"
auth=(); [ -n "${AJ_AUTH:-}" ] && auth=(-u "$AJ_AUTH")
[ -n "${AJ_HOST:-}" ] && auth+=(-H "Host: $AJ_HOST")

call() {  # call <name> <path>
  local f="$out/$1.json"
  read -r code t < <(curl -s -m 300 "${auth[@]}" -o "$f" -w '%{http_code} %{time_total}' "$base$2")
  local err; err=$(grep -o '"code": *"[A-Z_]*"' "$f" 2>/dev/null | head -1)
  printf '%-40s HTTP %s %7.1fs %6s bytes %s\n' "$1" "$code" "$t" "$(wc -c <"$f")" "$err"
}

echo "== $label  $base  $(date -Is)"
call xdoc /xdoc/
for d in "$@"; do
  call "$d.device"     /aj/api/v1/device/$d
  call "$d.interfaces" /aj/api/v1/interfaces/$d
  call "$d.interfaces-neops" "/aj/api/v1/interfaces/$d?showmac=1&showvlannames=1&showpoe=1&showcdp=0&showdhcp=1&showtrunks=1"
  call "$d.vlans"      /aj/api/v1/vlans/$d
  call "$d.macs"       /aj/api/v1/macs/$d
  call "$d.trunk"      /aj/api/v1/trunk/$d
  call "$d.cdp"        /aj/api/v1/cdp/$d
  call "$d.arp"        /aj/api/v1/arp/$d
  call "$d.oid-get"    /aj/api/v1/oidpump/$d/get/1.3.6.1.2.1.1.5.0
  call "$d.oid-walk"   /aj/api/v1/oidpump/$d/walk/1.3.6.1.2.1.2.2.1.6
done
