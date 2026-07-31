#! /bin/bash
#
# Submit one pipeline stage for one or more subjects to SLURM and block until
# the jobs finish. One sbatch job per (stage, subject).
#
# Submission is blocking (sbatch --wait), so this script's exit status reflects
# the jobs' exit statuses -- the same behaviour SGE's "qsub -sync y" gave us.

set -uo pipefail   # deliberately not -e: one failing subject must not abort the rest

usage() {
  cat >&2 <<EOF
Usage: $0 stage SubjectID [optarg]
       $0 stage "SubjectID SubjectID ..." [optarg]

Example: $0 coreg R1001P [NOREG]
Example: $0 loc  R1001P
Example: $0 norm R1001P
Example: $0 walk R1001P

Environment:
  RAMROOT         (required) top level image analysis directory
  IMG_PARTITION   SLURM partition                   (default: RAM)
  IMG_CPUS        override the per-stage --cpus-per-task
  IMG_MEM         override the per-stage --mem
  IMG_TIME        override the per-stage --time
  IMG_PYTHON      interpreter used for rastransform.py
EOF
  exit 1
}

if [ $# -lt 2 ]; then
  usage
fi
if [ -z "${RAMROOT:-}" ]; then
  echo "Please define RAMROOT to point to the top level image analysis directory" >&2
  exit 1
fi

SDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SDIR

# Interpreter for rastransform.py (needs numpy + nibabel). Resolved as an
# absolute path rather than via "conda activate"/"conda run": conda run writes
# into the environment prefix and fails for accounts that did not build the
# environment, and this pipeline runs as RAM_maint.
export IMG_PYTHON="${IMG_PYTHON:-/usr/global/ubuntu/miniforge3/25.3.1/envs/workshop_311_rhino2b/bin/python}"

stg=$1; shift
subjects=$1; shift
extra=("$@")

if [ ! -x "$SDIR/${stg}.sh" ]; then
  echo "Unknown stage '${stg}': no executable $SDIR/${stg}.sh" >&2
  exit 1
fi

# Per-stage resources. SLURM here uses CR_CPU_MEMORY, so a job with no --mem
# takes the node's whole memory and blocks co-scheduling -- always pass it.
# These are starting estimates; re-tune them from "sacct --format=MaxRSS,Elapsed"
# once a real subject has run.
case "$stg" in
  coreg)                       CPUS=4; MEM=16G; TIME=04:00:00 ;;
  loc|loct1)                   CPUS=2; MEM=12G; TIME=04:00:00 ;;
  walk|walkt1|walk_electrode)  CPUS=1; MEM=8G;  TIME=08:00:00 ;;
  brainx)                      CPUS=8; MEM=16G; TIME=08:00:00 ;;
  norm)                        CPUS=8; MEM=24G; TIME=1-00:00:00 ;;
  mtlseg)                      CPUS=8; MEM=32G; TIME=1-12:00:00 ;;
  mtlt1seg)                    CPUS=4; MEM=16G; TIME=12:00:00 ;;
  wholebrainseg)               CPUS=8; MEM=48G; TIME=3-00:00:00 ;;
  copyresults)                 CPUS=1; MEM=4G;  TIME=01:00:00 ;;
  *)                           CPUS=4; MEM=30G; TIME=1-00:00:00 ;;  # old one-size default
esac
CPUS="${IMG_CPUS:-$CPUS}"
MEM="${IMG_MEM:-$MEM}"
TIME="${IMG_TIME:-$TIME}"

pids=()
names=()
for i in $subjects; do
  wd="$RAMROOT/$i"
  if [ ! -d "$wd" ]; then
    echo "SKIP $i: no such directory $wd" >&2
    continue
  fi
  rm -f "$wd/${stg}.log"
  echo "submitting stage=${stg} subject=${i} cwd=${wd} cpus=${CPUS} mem=${MEM} time=${TIME}"

  # --chdir replaces SGE's -cwd, and makes --output land at
  # $RAMROOT/$i/${stg}.log exactly as -o ${stg}.log used to.
  # ITK defaults to one thread per hardware core (40 here), which would badly
  # oversubscribe the cgroup, so pin it to what we actually allocated.
  sbatch --wait \
      --partition="${IMG_PARTITION:-RAM}" \
      --job-name="${stg}_${i}" \
      --chdir="$wd" \
      --output="${stg}.log" \
      --cpus-per-task="$CPUS" \
      --mem="$MEM" \
      --time="$TIME" \
      --export=ALL,SDIR="$SDIR",IMG_PYTHON="$IMG_PYTHON",ITK_GLOBAL_DEFAULT_NUMBER_OF_THREADS="$CPUS",OMP_NUM_THREADS="$CPUS" \
      "$SDIR/${stg}.sh" "$i" ${extra[@]+"${extra[@]}"} &

  pids+=("$!")
  names+=("$i")
done

rc=0
for n in "${!pids[@]}"; do
  if ! wait "${pids[$n]}"; then
    echo "FAILED: stage ${stg} subject ${names[$n]} (see $RAMROOT/${names[$n]}/${stg}.log)" >&2
    rc=1
  fi
done
exit $rc
