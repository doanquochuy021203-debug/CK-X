#!/usr/bin/env bash
set -u
cidrs=$(kubectl --context cka-c3 get ippools.crd.projectcalico.org -o jsonpath='{.items[*].spec.cidr}' 2>/dev/null || true)
case " $cidrs " in *" 10.246.0.0/16 "*) exit 0 ;; esac
exit 1
