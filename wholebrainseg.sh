#!/bin/bash
# set -x

usage(){
    echo Usage: $0 SubjectID [brain]
    exit 1
}
if [ -z $RAMROOT ]; then
  echo "Please define RAMROOT to point to the top level image analysis directory"
  exit 1
fi

if [ $# -lt 1 ]; then
  usage
fi

while getopts ":h" opt; do
    case ${opt} in
    h ) usage;;
    \? ) ;;
    \: ) ;;
    esac
done

suff=_with_post_implant_MRI
suff=""
atlassuff=""

# Subject id passed on the command line
sid=$1

AHEAD_ROOT=~sudas/bin/localization/ahead_joint/turnkey
export PATH=~sudas/bin:$PATH

# hippo_seg_WholeBrain_itkv4_v3.sh's sequential branch passes $MOD positionally
# ahead of $AtlasRoot, while registerPairsWholeBrain_itkv4_v3.sh reads
# AtlasRoot=$4. It works only because an empty unquoted $MOD word-splits away;
# any exported MOD silently shifts the arguments and swaps in the ADNI atlas.
unset MOD

# The registration and label fusion scripts never set a thread count, and ITK
# defaults to one thread per hardware core (40), which would oversubscribe our
# cgroup badly now that everything runs inside a single job.
NTHREADS="${SLURM_CPUS_PER_TASK:-1}"
export ITK_GLOBAL_DEFAULT_NUMBER_OF_THREADS="$NTHREADS"
export OMP_NUM_THREADS="$NTHREADS"

IDS=($sid)


if [ $# == 2 ]; then
  echo "Using brain from Brain Extraction"
  suff=_brainBrainExtractionBrain
  atlassuff=_brainonly
fi

rc=0
for ((i=0;i<${#IDS[*]};i++)); do
  id=${IDS[i]}
  TP=T00

    MPRAGE_PREF=${TP}_${id}_mprage
    MPRAGE_PREF=${TP}_${id}_mprage${suff}

    echo "Running ahead (sequential, ${NTHREADS} threads): $id $TP"

    subdir=$RAMROOT/$id
    mkdir -p $subdir/${TP}_${id}_mprage/dump
    mkdir -p $subdir/${TP}_${id}_mprage${suff}/dump

    # Final argument is "sequential": 1 runs the 34 pairwise registrations and
    # the label fusion inline, 0 fans them out with qsub. SGE is gone, so 1.
    # A run killed by --time leaves the partial registration/ tree behind and
    # resumes on resubmit; a successful run deletes it.
    $AHEAD_ROOT/bin/hippo_seg_WholeBrain_itkv4_v3.sh $subdir $subdir  $MPRAGE_PREF  $AHEAD_ROOT/data/WholeBrain${atlassuff} 1 || rc=1

    # The label fusion step globs whatever registrations happen to exist rather
    # than failing when some are missing, so check the output explicitly.
    out=$subdir/${MPRAGE_PREF}/${MPRAGE_PREF}_wholebrainseg.nii.gz
    if [ ! -f "$out" ]; then
      echo "AHEAD produced no whole-brain segmentation: $out missing" >&2
      rc=1
    fi

done
exit $rc
