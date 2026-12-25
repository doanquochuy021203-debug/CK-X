#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace ops
remove -n ops cronjob daily-backup --cascade=foreground
