#!/bin/bash 
# set -x

usage () {
  echo Usage: $0 SubjectID

}
if [ -z $RAMROOT ]; then
  echo "Please define RAMROOT to point to the top level image analysis directory"
  exit 1
fi

if [ $# -lt 1 ]; then
  usage
  exit 1
fi

while getopts ":h" opt; do
    case ${opt} in
    h ) usage; exit 0;;
    \?) ;;
    \:) ;;
    esac
done

suff=""
# Subject id passed on the command line
sid=$1

# ASHS_ROOT=~sudas/bin/localization/ashs-fastashs
# ATLAS=~sudas/bin/localization/ashs_atlases/mtlatlas-ashs-fast
ASHS_ROOT=~sudas/bin/localization/ashs
ATLAS=~sudas/bin/localization/ashs_atlases/mtlatlas
export ASHS_ROOT
export PATH=~sudas/bin:$PATH

IDS=($sid)

# ASHS is invoked without -Q, so it takes its own serial code path
# (ashs_lib.sh fake_qsub) instead of fanning out with qsub. That path also
# creates its own per-task TMPDIR, so nothing here needs to.
#
# ashs_lib.sh only pins ITK to a single thread when running under qsub, so
# without -Q we must cap the thread count ourselves or ITK will spawn one
# thread per hardware core (40) inside our much smaller cgroup.
NTHREADS="${SLURM_CPUS_PER_TASK:-1}"
export ITK_GLOBAL_DEFAULT_NUMBER_OF_THREADS="$NTHREADS"
export OMP_NUM_THREADS="$NTHREADS"

rc=0
for ((i=0;i<${#IDS[*]};i++)); do
  id=${IDS[i]}
  tp=T00
  scan=$tp
  # for scan in T00 T01; do
    WDIR=$RAMROOT/${id}/${scan}/sfseg

    MPRAGE=${RAMROOT}/${id}/${scan}_${id}_mprage.nii.gz
    TSE=${RAMROOT}/${id}/${scan}_${id}_tse.nii.gz

    # rm -rf $WDIR
    if [ -f $TSE ]; then
      echo "Running ashs (serial, ${NTHREADS} threads): $id $tp"
      mkdir -p $WDIR/dump

      $ASHS_ROOT/bin/ashs_main.sh \
        -N -a $ATLAS -s 0-7 -d -T -I $id -g $MPRAGE -f $TSE -w $WDIR || rc=1

      # ashs_main.sh's serial path does not propagate child failures, so it can
      # exit 0 having produced nothing. Check the output explicitly, otherwise
      # sbatch --wait reports success on a failed run.
      if [ ! -f $WDIR/final/${id}_right_lfseg_corr_nogray.nii.gz ]; then
        echo "ASHS produced no final segmentation for $id" >&2
        rc=1
      fi
    else
      echo "Image $TSE not present: $id $tp" >&2
      rc=1
    fi

done
exit $rc
