. ./build14375.sh
three() { local name=$1 pids=() i; shift; for i in 1 2 3; do one $name-$i "$@" & pids+=($!); done; wait "${pids[@]}"; }
three commitstall-oldpoll COMMITSTALL14375=1 OLDPOLL14375=1
three commitstall-fixed COMMITSTALL14375=1
for i in 1 2 3 4 5 6; do one trace-$i TRACE14375=1; done
for i in 1 2 3 4 5 6; do echo "=== trace-$i"; uniq -c logs/trace-$i.log | grep -m1 -A22 ENTER; done
echo "=== commitstall-oldpoll-1"; uniq -c logs/commitstall-oldpoll-1.log | head -30 | cut -c1-200
exit 0
