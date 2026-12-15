#!/bin/bash

S=examples/sensitivity_test          # the scripts
R=results/sensitivity_test/high      # the run directories
P=~/O/Simulations/LHC3/inprogress/unsteady_mixer/steep/unsteady_200_delay_8               # .../steep/unsteady_200_delay_8
O=~/Agent-Workspaces/Projects/Neko-TOP/.claude/scratch/sens-test-scripts

if [ ! -f $O/check-prod.txt ]; then
    python3 $S/weight_scan.py $R/f-111 $R/f-100 $R/f-010 $R/f-001 \
    --factors 0.082548:1.103194 --check $R/f-prod --check $P > $O/check-prod.txt 2>&1
fi

if [ ! -f $O/check-b01.txt ]; then
    python3 $S/weight_scan.py $R/f-111 $R/f-100 $R/f-010 $R/f-001 \
    --factors 0.082548:0.1103194 --check $R/f-prod-b01 > $O/check-b01.txt 2>&1
fi

if [ ! -f $O/check-b001.txt ]; then
    python3 $S/weight_scan.py $R/f-111 $R/f-100 $R/f-010 $R/f-001 \
    --factors 0.082548:0.01103194 --check $R/f-prod-b001 > $O/check-b001.txt 2>&1
fi

for c in f-prod-b01 f-prod-b001 f-prod; do
    if [ ! -f $O/report-$c.txt ]; then
        python3 $S/sd_report.py $R/$c > $O/report-$c.txt 2>&1
    fi
done

if [ ! -f $O/scan-fine.txt ]; then
    python3 $S/weight_scan.py $R/f-111 $R/f-100 $R/f-010 $R/f-001 \
    --factors "0.082548:1.103194,0.082548:0.5,0.082548:0.3,0.082548:0.2,0.082548:0.1103194,0.082548:0.05,0.082548:0.03,0.082548:0.01103194,0.3:0.3,0.2:0.2,0.1:0.1,0.05:0.05,0.02:0.02" > $O/scan-fine.txt 2>&1
fi

if [ ! -f $O/scan-knee.txt ]; then
    python3 $S/weight_scan.py $R/f-111 $R/f-100 $R/f-010 $R/f-001 \
    --factors "0.082548:0.15,0.082548:0.181,0.082548:0.2206,0.082548:0.25,0.082548:0.275,0:0.2,0.2:0.2,0.5:0.2,1:0.2" > $O/scan-knee.txt 2>&1
fi
