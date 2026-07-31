#! /bin/bash

if [ $# -lt 2 ]; then
  echo Usage: $0 stage SubjectID [optarg]
  echo Example: $0 coreg R1001P [NOREG]
  echo Example: $0 loc  R1001P
  echo Example: $0 norm R1001P
  echo Example: $0 walk R1001P
  exit 1
fi
if [ -z $RAMROOT ]; then
  echo "Please define RAMROOT to point to the top level image analysis directory"
  exit 1
fi

# TODO: make this more portable
source activate event_creation

oldcwd=$PWD
SDIR=$(dirname $0)
cd $SDIR
export SDIR=$PWD

stg=$1

shift
for i in $1;do
  cd $RAMROOT/${i}
  echo "working in ${PWD}"
  rm ${stg}.log
  # qsub -P RAM_DCC -q RAM.q -l h_vmem=30.1G,s_vmem=30G -cwd -j y -o ${stg}.log -V -N ${stg}$i $SDIR/${stg}.sh $*;
  qsub -q RAM.q -l h_vmem=30.1G,s_vmem=30G -cwd -sync y -j y -o ${stg}.log -V -N ${stg}$i $SDIR/${stg}.sh "$@" &
  # no DCC #  qsub -l h_vmem=20.1G,s_vmem=20G -cwd -j y -o ${stg}.log -V -N ${stg}$i $SDIR/${stg}.sh $*; 
done

