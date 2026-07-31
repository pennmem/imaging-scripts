# Imaging Shell Scripts

Exported from ~sudas/DARPA/scripts on Rhino, and depends on scripts and
binaries in ~sudas.

To see a usage message, use either of the following forms:
```bash
COMMAND_NAME
COMMAND_NAME -h
```

## Running a stage

Everything is submitted through `runpipeline.sh`, which creates one SLURM job
per (stage, subject):

```bash
export RAMROOT=/data10/RAM/subjects/<subject>/imaging
./runpipeline.sh coreg R1001P
./runpipeline.sh coreg R1001P NOREG
./runpipeline.sh loc   R1001P
./runpipeline.sh norm  R1001P
./runpipeline.sh walk  R1001P
./runpipeline.sh mtlseg R1001P
./runpipeline.sh wholebrainseg R1001P
```

Submission blocks until the job finishes (`sbatch --wait`, the equivalent of
SGE's `qsub -sync y`), and `runpipeline.sh` exits nonzero if any subject's job
did. Pass several subjects as one quoted argument to run them concurrently:

```bash
./runpipeline.sh coreg "R1001P R1002P R1003P"
```

Each job runs with its working directory set to `$RAMROOT/<subject>` and writes
its combined stdout/stderr to `$RAMROOT/<subject>/<stage>.log`.

## Resources

`runpipeline.sh` picks `--cpus-per-task`, `--mem` and `--time` per stage:

| stage | cpus | mem | time |
| --- | --- | --- | --- |
| `coreg` | 4 | 16G | 4h |
| `loc`, `loct1` | 2 | 12G | 4h |
| `walk`, `walkt1` | 1 | 8G | 8h |
| `brainx` | 8 | 16G | 8h |
| `norm` | 8 | 24G | 1d |
| `mtlseg` | 8 | 32G | 1d12h |
| `mtlt1seg` | 4 | 16G | 12h |
| `wholebrainseg` | 8 | 48G | 3d |
| `copyresults` | 1 | 4G | 1h |

Override any of them per run:

```bash
IMG_MEM=64G IMG_TIME=5-00:00:00 ./runpipeline.sh wholebrainseg R1001P
```

`IMG_CPUS`, `IMG_MEM`, `IMG_TIME`, `IMG_PARTITION` and `IMG_PYTHON` are all
honoured. The numbers above are estimates and should be re-tuned from measured
usage:

```bash
squeue -u $USER -o "%.10i %.24j %.2t %.10M %.6C %.10m %R"
sacct -j <jobid> --format=JobID,JobName%24,State,ExitCode,Elapsed,AllocCPUS,ReqMem,MaxRSS
```

`--mem` is not optional here: this cluster schedules with `CR_CPU_MEMORY`, so a
job that does not request memory takes the node's whole allocation and blocks
anything else from being co-scheduled. The scheduler is also FIFO with no
backfill, so an over-large request sits at the head of the queue and blocks
smaller jobs behind it — do not inflate these values "just in case".

## mtlseg and wholebrainseg

These two stages used to fan work out across the cluster themselves — ASHS with
`ashs_main.sh -Q`, and AHEAD by qsubbing 34 pairwise registrations and waiting
on them with `waitForSGEQJobs.pl`. Both trees live under `~sudas` and are not
writable by us, so instead of reimplementing their fan-out we invoke the serial
code paths they already ship (`ashs_main.sh` without `-Q`; `hippo_seg_..._v3.sh`
with `sequential=1`) and run the whole thing inside a single SLURM job.

The cost is wall clock. `wholebrainseg` in particular runs 34 whole-brain SyN
registrations back to back, so **budget most of a day per subject**, possibly
two. If a job is killed by its time limit, the partial `registration/` tree is
left in place and resubmitting resumes from where it stopped; a successful run
deletes it, so a re-run after success starts from scratch.

## Known gaps

`runallwalks.sh` invokes a `walkt1` stage, but `walkt1.sh` is not in this
repository. `runpipeline.sh` now reports this as `Unknown stage 'walkt1'`
rather than failing obscurely at submission time.
