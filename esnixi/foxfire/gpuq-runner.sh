#!/run/current-system/sw/bin/bash
# FOXFIRE GPU queue runner (homelab operating policy of 2026-12-09, docs/OPERATING_POLICY.md). Runs on esnixi as root, one instance.
# One job at a time, in submission order. Per job: take /run/foxfire-gpu.lock (mutual exclusion with any other GPU user, so overlapping
# experiments cannot invalidate measurements; a holder is simply waited for), stop the conflicting inference service if it is running,
# run the job immediately, kill whatever the job left behind, record the outcome, start the next one. No deadman, no quiet period, no
# duration cap unless the job names one, no restore between jobs, no manual marker: the state files are the markers.
# Job states: queued, running, succeeded, unsuccessful (ran to completion, the job wrote a verdict file that does not say "pass"), failed (non-zero exit), retry (re-queued automatically after exit 75, at most MAX_ATTEMPTS), blocked (a job it
# is `after` failed, was unsuccessful or was blocked: its prerequisite failed technically, so it cannot run; resubmit after fixing the prerequisite).
export PATH=/run/current-system/sw/bin:/run/wrappers/bin:$PATH
Q=${GPUQ_DIR:-/var/lib/foxfire/gpuq}; MAX_ATTEMPTS=${GPUQ_MAX_ATTEMPTS:-3}
mkdir -p $Q/jobs
log() { echo "$(date -Is) $*" >> $Q/runner.log; }
setstate() { printf '%s\n' "$2" > "$1/state.tmp" && mv -f "$1/state.tmp" "$1/state"; }
result() { printf '%s\n' "$2" > "$1/result.json.tmp" && mv -f "$1/result.json.tmp" "$1/result.json"; }
state_of() { cat "$Q/jobs/$1/state" 2>/dev/null || echo missing; }
next_job() {   # the oldest queued job whose prerequisites are not failed; marks blocked ones
  for d in $(ls -1 $Q/jobs | sort); do
    J=$Q/jobs/$d; [ "$(cat $J/state 2>/dev/null)" = queued ] || continue
    ok=1
    if [ -f $J/after ]; then
      for dep in $(cat $J/after); do
        case "$(state_of $dep)" in
          succeeded) ;;
          failed|unsuccessful|blocked|missing) setstate $J blocked; result $J "{\"state\":\"blocked\",\"reason\":\"prerequisite $dep is $(state_of $dep)\"}"; log "blocked $d: prerequisite $dep is $(state_of $dep)"; ok=0; break ;;
          *) ok=0; break ;;   # still queued or running: wait
        esac
      done
    fi
    [ $ok = 1 ] && { echo $d; return; }
  done
}
# AFTERSHOCK AS-05: the primary endpoint resumes as soon as the queue has nothing left to run (no delay, no quiet period). It is not started when
# the queue still holds a runnable job, when Inkling holds the GPU, or when /var/lib/foxfire/primary.disabled exists.
resume_primary() {
  [ -n "$(next_job_peek)" ] && return 0
  [ -e /var/lib/foxfire/primary.disabled ] && return 0
  systemctl is-active --quiet inkling2-rtx && return 0
  systemctl is-active --quiet foxfire-qwen4 && return 0
  log "queue empty ($1): starting foxfire-qwen4"; systemctl start --no-block foxfire-qwen4 || log "start foxfire-qwen4 failed"
}
next_job_peek() {   # a queued job exists (prerequisites aside): the queue is not idle
  for d in $(ls -1 $Q/jobs | sort); do [ "$(cat $Q/jobs/$d/state 2>/dev/null)" = queued ] && { echo $d; return; }; done
}
log "runner start pid $$"
resume_primary "runner start"
while :; do
  d=$(next_job); [ -z "$d" ] && { sleep 5; continue; }
  J=$Q/jobs/$d
  exec 9>/run/foxfire-gpu.lock; flock 9
  attempt=$(( $(cat $J/attempt 2>/dev/null || echo 0) + 1 )); echo $attempt > $J/attempt
  setstate $J running; date -Is > $J/started; log "start $d attempt $attempt"
  for svc in inkling2-rtx foxfire-qwen4; do if systemctl is-active --quiet $svc; then log "stopping $svc for $d"; systemctl stop $svc; sleep 8; fi; done
  cap=$(cat $J/cap 2>/dev/null || echo 0)
  ( cd $J; if [ "$cap" -gt 0 ]; then exec setsid timeout -k 30 $cap bash $J/cmd > $J/stdout 2> $J/stderr; else exec setsid bash $J/cmd > $J/stdout 2> $J/stderr; fi ) &
  pid=$!; wait $pid; rc=$?
  pkill -9 -g $pid 2>/dev/null   # abandoned processes of this job (its own process group); the next job starts clean
  # processes that left the job's process group (setsid / start_new_session servers) still carry GPUQ_JOB=$d in their
  # environment: find and kill them too, so an orphaned server cannot hold the GPU into the next job
  for e in /proc/[0-9]*/environ; do
    tr '\0' '\n' < "$e" 2>/dev/null | grep -qx "GPUQ_JOB=$d" || continue
    q=${e#/proc/}; q=${q%/environ}; log "killing $q left behind by $d"; kill -9 "$q" 2>/dev/null
  done
  fin=$(date -Is)
  if [ $rc = 0 ]; then st=succeeded; [ -f $J/verdict ] && ! grep -qix "pass" $J/verdict && st=unsuccessful   # ran to the end; a verdict file that does not say exactly "pass" (fail, empty, garbled: a grader that crashed) is a failure
  elif [ $rc = 75 ] && [ $attempt -lt $MAX_ATTEMPTS ]; then st=retry
  else st=failed; fi
  result $J "{\"state\":\"$st\",\"rc\":$rc,\"attempt\":$attempt,\"started\":\"$(cat $J/started)\",\"finished\":\"$fin\"}"
  if [ $st = retry ]; then setstate $J queued; else setstate $J $st; fi
  log "end $d rc $rc -> $st"
  flock -u 9; exec 9>&-
  resume_primary "after $d"
done
