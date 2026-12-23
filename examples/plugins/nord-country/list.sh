# The devices on the tailnet and the country nord-exit sends each through:
# ./list.sh CHECKOUT
routes=$("$1/shared" list) || { echo 'nord-exit does not answer' >&2; exit 1; }
devices=$(tailscale status) || { echo 'Tailscale does not answer' >&2; exit 1; }
{ printf '%s\n' "$routes"; echo --; printf '%s\n' "$devices"; } | awk '
  BEGIN {
    printf "{\"version\":1,\"options\":[{\"id\":\"Germany\",\"label\":\"Germany\"},"
    printf "{\"id\":\"Japan\",\"label\":\"Japan\"},{\"id\":\"off\",\"label\":\"Blocked\"}],\"subjects\":["
  }
  $0 == "--" { devices = 1; next }
  !devices { if ($2 == "Germany" || $2 == "Japan") country[$1] = $2; next }
  # The exits themselves leave from nowhere else.
  $1 ~ /^100[.][0-9.]+$/ && $2 !~ /^nord/ && count < 64 {
    gsub(/[^A-Za-z0-9._-]/, "", $2)
    if ($2 == "") next
    printf "%s{\"id\":\"%s\",\"label\":\"%s\",\"option\":\"%s\"}", (count++ ? "," : ""), $1, substr($2, 1, 40), (($1 in country) ? country[$1] : "off")
  }
  END { print "]}" }
'
