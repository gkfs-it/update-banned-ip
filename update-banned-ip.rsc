# Script:      update-banned-ip.rsc
# Description: Downloads CIDR lists directly from ipdeny.com using HTTP Range
#              requests (64 KB chunks) and adds each line as a firewall address.
#              No external preprocessing. No GitHub.
# RouterOS:    7.x (/tool fetch output=user + http-header-field required)
# Usage:       /import update-banned-ip.rsc

# ── Configuration ─────────────────────────────────────────────────────────────
:local listName         "banned-ip"
:local scheduleTime     "03:00:00"
:local scheduleInterval "7d"
# lines to skip at top of file (0 for ipdeny.com — pure CIDRs, no headers)
:local skipLines        0
:local baseUrl          "https://www.ipdeny.com/ipblocks/data/countries/"

# Index-paired: ccLower for URL, ccUpper for address-list comment
:local ccLower {"ru";"by"}
:local ccUpper {"RU";"BY"}

# ── Update address lists ───────────────────────────────────────────────────────
:log info "update-banned-ip: starting update"

:local i 0
:while ($i < [:len $ccLower]) do={
    :local ccl ($ccLower->$i)
    :local cc  ($ccUpper->$i)
    :set i ($i + 1)

    :local url  ($baseUrl . $ccl . ".zone")
    :local offset  0
    :local cleared false
    :local count   0
    :local skipped 0
    :local done    false

    :log info ("update-banned-ip: fetching " . $cc)

    :while (!$done) do={
        :local rangeEnd ($offset + 63999)
        :local data    ""
        :local fetchOk false

        :do {
            :local r [/tool fetch url=$url \
                http-header-field=("Range: bytes=" . $offset . "-" . $rangeEnd) \
                output=user as-value]
            :set data ($r->"data")
            :set fetchOk true
        } on-error={
            :log error ("update-banned-ip: fetch error for " . $cc . " at offset " . $offset)
            :set done true
        }

        :if ($fetchOk) do={
            :local dataLen [:len $data]

            :if ($dataLen = 0) do={
                :set done true
            } else={
                # process lines in this chunk
                :while ([:len $data] > 0) do={
                    :local nl [:find $data "\n"]
                    :local line ""
                    :if ($nl = -1) do={
                        :set line $data
                        :set data ""
                    } else={
                        :set line [:pick $data 0 $nl]
                        :set data [:pick $data ($nl+1) [:len $data]]
                    }

                    # strip \r
                    :if ([:len $line] > 0) do={
                        :if ([:pick $line ([:len $line]-1) [:len $line]] = "\r") do={
                            :set line [:pick $line 0 ([:len $line]-1)]
                        }
                    }

                    # skip N header lines
                    :if ($skipped < $skipLines) do={
                        :set skipped ($skipped + 1)
                        :continue
                    }

                    # skip empty and comment lines
                    :if ([:len $line] = 0) do={ :continue }
                    :if ([:pick $line 0 1] = "#") do={ :continue }

                    # lazy clear: remove old entries on first valid CIDR
                    :if (!$cleared) do={
                        /ip firewall address-list remove [find list=$listName comment=$cc]
                        :set cleared true
                    }

                    # add — ignore errors from partial lines at chunk boundaries
                    :do {
                        /ip firewall address-list add list=$listName address=$line comment=$cc
                        :set count ($count + 1)
                    } on-error={}
                }

                :set offset ($offset + $dataLen)

                # last chunk: server returned fewer bytes than requested
                :if ($dataLen < 64000) do={
                    :set done true
                }
            }
        }
    }

    :if ($cleared) do={
        :log info ("update-banned-ip: " . $cc . " — " . $count . " entries loaded")
    } else={
        :log warning ("update-banned-ip: " . $cc . " — no entries, existing list preserved")
    }
}

:log info "update-banned-ip: done"

# ── Scheduler (idempotent) ─────────────────────────────────────────────────────
:if ([:len [/system scheduler find name="update-banned-ip"]] = 0) do={
    /system scheduler add \
        name=update-banned-ip \
        interval=$scheduleInterval \
        start-time=$scheduleTime \
        on-event="/import update-banned-ip.rsc" \
        comment="Weekly refresh of banned-ip list"
    :log info ("update-banned-ip: scheduler created")
} else={
    /system scheduler set [find name="update-banned-ip"] \
        start-time=$scheduleTime \
        interval=$scheduleInterval
}
