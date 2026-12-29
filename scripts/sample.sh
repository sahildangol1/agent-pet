#!/bin/bash
# Manual profiling on a logged-in Mac. Never reads command arguments or terminal content.
set -euo pipefail
[[ ${1:-60} =~ ^[0-9]+$ ]] || exit 2
pid=$(pgrep -x AgentPet)
[[ "$pid" =~ ^[0-9]+$ ]] || { echo 'Expected one running AgentPet.' >&2; exit 1; }
echo 'sample,processes,cpuPercent,rssKiB'
for (( i=1; i<=${1:-60}; i++ )); do
    LC_ALL=C ps -axo pid=,ppid=,%cpu=,rss= | awk -v root="$pid" -v sample="$i" '
        { parent[$1]=$2; cpu[$1]=$3; rss[$1]=$4 }
        END {
            for (pid in parent) {
                p=pid
                while (p>1 && p!=root && p in parent) p=parent[p]
                if (p==root) { n++; c+=cpu[pid]; r+=rss[pid] }
            }
            if (!n) exit 1
            printf "%d,%d,%.2f,%d\n",sample,n,c,r
        }'
    sleep 1
done
